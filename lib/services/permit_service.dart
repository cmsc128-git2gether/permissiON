import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:clock/clock.dart'; // injects clock
import '../models/data_enums.dart';
import '../models/permit_model.dart';
import '../utils/firestore_utils.dart';
import 'permit_filter.dart';
import '../models/checkin_code.dart';

class PermitService {
  // Optional firestore instance for testing, otherwise use default.
  PermitService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  // Helper shortcut to 'permits/' collection.
  CollectionReference<Map<String, dynamic>> get _permits =>
      _db.collection('permits');

  // ===========================================================================
  // Implemented
  // ===========================================================================

  /// 6 PM filing cutoff (AS5). Pure, so the UI can warn before submitting.
  /// Pass the time in Asia/Manila.
  static bool isAfterFilingCutoff(DateTime now) => manilaHour(now) >= 18;

  static const bool _isDemo = bool.fromEnvironment('DEMO');

  Future<String> createPermit(PermitModel permit, {String? lateReason}) async {
    if (await hasPendingPermit(permit.userId)) {
      throw StateError('You already have a pending permit.');
    }
    final trimmedReason = lateReason?.trim();
    final isLate = permit.isLateFiling ||
        (trimmedReason != null && trimmedReason.isNotEmpty);

    final data = permit.toFirestore()
      ..['permit_status'] = PermitStatus.pending.value
      ..['actual_time_in'] = null
      ..['disapproval_reason'] = null
      ..['approved_by'] = null
      ..['approved_at'] = null
      ..['qr_id'] = null
      ..['is_late_filing'] = isLate
      ..['late_filing_reason'] =
          isLate ? (trimmedReason ?? permit.lateFilingReason) : null
      ..['created_at'] = _isDemo
          ? Timestamp.fromDate(permit.createdAt)
          : FieldValue.serverTimestamp();
    final ref = await _permits.add(data);
    return ref.id;
  }



  /// Real-time stream of a user's permits, newest first.
  /// Search is local to this user's results; no other user's permits are read.
  Stream<List<PermitModel>> listenToUserPermits(String userId, {String? query}) {
    final search = query?.trim().toLowerCase() ?? '';
    return _permits
        .where('user_id', isEqualTo: userId)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => PermitModel.fromFirestore(doc, null))
              .where(
                (permit) => search.isEmpty || _matchesUserSearch(permit, search),
              )
              .toList(),
        );
  }

  static bool _matchesUserSearch(PermitModel permit, String search) {
    return [
      permit.permitType.value,
      permit.permitStatus.value,
      permit.destination,
      permit.purpose,
      permit.createdAt.toIso8601String(),
      permit.expectedTimeIn.toIso8601String(),
    ].any((field) => field.toLowerCase().contains(search));
  }

  /// Detail view: live updates for one permit. Emits null if it does not exist.
  Stream<PermitModel?> listenToPermit(String permitId) {
    return _permits.doc(permitId).snapshots().map((snap) {
      if (!snap.exists) return null;
      return PermitModel.fromFirestore(snap, null);
    });
  }

  /// Admin-only (enforced by security rules). Runs in a transaction.
  Future<void> updatePermitStatus(
    String adminId,
    String permitId,
    String status, {
    String? disapprovalReason,
  }) {
    if (status != PermitStatus.denied.value && disapprovalReason != null) {
      throw ArgumentError(
        'disapprovalReason should only be provided when denying a permit',
      );
    }
    if (status != PermitStatus.active.value &&
        status != PermitStatus.denied.value) {
      throw ArgumentError(
        'status must be either active or denied when updating a permit',
      );
    }

    final ref = _permits.doc(permitId);

    final guard = status == PermitStatus.active.value
        ? _ensureNoOtherActive(permitId)
        : Future<void>.value();

    return guard.then(
      (_) => _db.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);

        if (!snapshot.exists) {
          throw StateError('Permit $permitId does not exist');
        }
        if (snapshot.data()!['permit_status'] != PermitStatus.pending.value) {
          throw StateError('Only PENDING permits can be reviewed');
        }

        final isApproved = status == PermitStatus.active.value;

        transaction.update(ref, {
          'permit_status': status,
          'approved_by': isApproved ? adminId : null,
          'approved_at': isApproved ? FieldValue.serverTimestamp() : null,
          'disapproval_reason': isApproved ? null : disapprovalReason,
        });
      }),
    );
  }

  Future<void> _ensureNoOtherActive(String permitId) async {
    final doc = await _permits.doc(permitId).get();
    final userId = doc.data()?['user_id'] as String?;
    if (userId == null) return;
    final others = await _permits
        .where('user_id', isEqualTo: userId)
        .where(
          'permit_status',
          whereIn: [PermitStatus.active.value, PermitStatus.overdue.value],
        )
        .get();
    if (others.docs.any((d) => d.id != permitId)) {
      throw StateError('Student already has an active permit');
    }
  }

  /// Admin manually records the actual return time: ACTIVE/OVERDUE -> COMPLETED.
  /// Uses the injected clock unless [at] is given. Also writes time_in_recorded_by.
  /// Throws ArgumentError if [at] is in the future.
  /// Throws StateError if the permit is missing, not ACTIVE/OVERDUE, or already timed in.
  Future<void> recordTimeIn(
    String permitId,
    String adminId, {
    DateTime? at,
  }) async {
    if (at != null && at.isAfter(clock.now())) {
      throw ArgumentError('Time-in cannot be in the future.');
    }

    final ref = _permits.doc(permitId);

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      if (!snapshot.exists) {
        throw StateError('Permit $permitId does not exist');
      }
      if (snapshot.data()!['permit_status'] != PermitStatus.active.value &&
          snapshot.data()!['permit_status'] != PermitStatus.overdue.value) {
        throw StateError(
          'Only ACTIVE or OVERDUE permits can have a recorded time-in.',
        );
      }
      if (snapshot.data()!['actual_time_in'] != null) {
        throw StateError('Permit $permitId already has a recorded time-in.');
      }

      transaction.update(ref, {
        'actual_time_in': toTimestamp(at ?? clock.now()),
        'time_in_recorded_by': adminId,
        'permit_status': PermitStatus.completed.value,
      });

      transaction.delete(_db.collection('checkin_codes').doc(permitId));
    });
  }

  /// Admin master list, newest first unless filtering by expected return time.
  /// Date bounds are inclusive; a range is ordered by expected_time_in (ascending).
  /// Name search is local, and a limit applies to matching results, not just the
  /// first batch of documents before a name search.
  Stream<List<PermitModel>> listenToAllPermits({
    PermitFilter? filter,
    int? limit,
  }) {
    if (limit != null && limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Must be positive');
    }
    Query<Map<String, dynamic>> query = _permits;
    final status = filter?.status;
    final type = filter?.type;
    final floor = filter?.floor;
    final room = filter?.roomNum?.trim();
    final from = filter?.from;
    final to = filter?.to;
    final search = filter?.searchText?.trim().toLowerCase() ?? '';

    final statuses = status == null ? filter?.statusOptions : {status};
    final types = type == null ? filter?.typeOptions : {type};
    if (statuses?.isEmpty == true || types?.isEmpty == true) {
      return Stream.value(const <PermitModel>[]);
    }
    if (statuses != null) {
      query = statuses.length == 1
          ? query.where('permit_status', isEqualTo: statuses.single.value)
          : query.where('permit_status',
              whereIn: statuses.map((s) => s.value).toList());
    }
    if (types != null) {
      query = types.length == 1
          ? query.where('permit_type', isEqualTo: types.single.value)
          : query.where('permit_type',
              whereIn: types.map((t) => t.value).toList());
    }
    if (floor != null) {
      query = query.where('floor', isEqualTo: floor);
    }
    if (room != null && room.isNotEmpty) {
      query = query.where('room_num', isEqualTo: room);
    }
    if (from != null) {
      query = query.where('expected_time_in',
          isGreaterThanOrEqualTo: Timestamp.fromDate(from));
    }
    if (to != null) {
      query = query.where('expected_time_in',
          isLessThanOrEqualTo: Timestamp.fromDate(to));
    }

    query = from != null || to != null
        ? query.orderBy('expected_time_in')
        : query.orderBy('created_at', descending: true);
    if (limit != null && search.isEmpty) query = query.limit(limit);

    return query.snapshots().map((snap) {
      final permits = snap.docs.map((d) => PermitModel.fromFirestore(d, null));
      if (search.isEmpty) return permits.toList();
      final matches = permits.where((permit) =>
          permit.fullName.toLowerCase().contains(search) ||
          permit.displayName.toLowerCase().contains(search));
      return (limit == null ? matches : matches.take(limit)).toList();
    });
  }

  /// Admin review queue: PENDING only, oldest first.
  Stream<List<PermitModel>> listenToPendingPermits({int? limit}) {
    var query = _permits
        .where('permit_status', isEqualTo: PermitStatus.pending.value)
        .orderBy('created_at');
    if (limit != null) query = query.limit(limit);

    return query.snapshots().map(
      (snap) =>
          snap.docs.map((d) => PermitModel.fromFirestore(d, null)).toList(),
    );
  }

  /// Owner or admin cancels a PENDING permit -> CANCELLED, in a transaction.
  /// Writes cancelled_by.
  /// Throws StateError if missing, [actorId] is neither owner nor admin,
  /// or the status is not PENDING.
  Future<void> cancelPermit(
    String actorId,
    String permitId, {
    bool isAdmin = false,
  }) async {
    final ref = _permits.doc(permitId);

    return _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      if (!snapshot.exists) {
        throw StateError('Permit $permitId does not exist');
      }

      final data = snapshot.data()!;
      if (!isAdmin && data['user_id'] != actorId) {
        throw StateError('Permit $permitId does not belong to user $actorId');
      }

      if (snapshot.data()!['permit_status'] != PermitStatus.pending.value) {
        throw StateError('Only PENDING permits can be cancelled.');
      }

      // THIS CODE IS IMPLEMENTED FOR THE NEXT SEMESTER, KEEP COMMENTED TO AVOID ERRORS
      // ONLY PENDING PERMITS CAN BE CANCELLED AS OF NOW
      // if (snapshot.data()!['permit_status'] != PermitStatus.pending.value &&
      //     snapshot.data()!['permit_status'] != PermitStatus.active.value) {
      //   throw StateError('Only PENDING or ACTIVE permits can be cancelled.');
      // }

      //write
      transaction.update(ref, {
        'permit_status': PermitStatus.cancelled.value,
        'cancelled_by': actorId,
      });
    });
  }

  /// Owner extends an ACTIVE permit's expected return.
  Future<void> extendPermit(
    String userId,
    String permitId,
    DateTime newExpectedTimeIn,
  ) async {
    throw UnimplementedError('extendPermit');
  }

  /// Owner changes the type of a PENDING or ACTIVE permit.
  Future<void> changePermitType(
    String userId,
    String permitId,
    PermitType type,
  ) async {
    throw UnimplementedError('changePermitType');
  }

  /// The 12 AM rule: denies every PENDING permit created before today's
  /// 12:00 AM (Asia/Manila) with reason "Not reviewed before 12:00 AM".
  /// Returns how many were denied. Called by the admin dashboard on load.
  Future<int> expireStalePending() async {
    final cutoff = Timestamp.fromDate(manilaDayStart(clock.now()));
    var denied = 0;

    while (true) {
      final stale = await _permits
          .where('permit_status', isEqualTo: PermitStatus.pending.value)
          .where('created_at', isLessThan: cutoff)
          .limit(500)
          .get();
      if (stale.docs.isEmpty) break;

      final batch = _db.batch();
      for (final doc in stale.docs) {
        batch.update(doc.reference, {
          'permit_status': PermitStatus.denied.value,
          'disapproval_reason': 'Not reviewed before 12:00 AM',
          'approved_by': 'system',
        });
      }
      await batch.commit();
      denied += stale.docs.length;

      if (stale.docs.length < 500) break;
    }
    return denied;
  }
  
  /// Admin generates a 6-digit code (injected Random.secure), valid 5 minutes,
  /// stored in checkin_codes/{permitId}, replacing any older one.
  /// StateError if the permit is missing, not ACTIVE or OVERDUE, or timed in.
  Future<String> generateCheckinCode(String adminId, String permitId) async {
    final code = Random.secure().nextInt(1000000).toString().padLeft(6, '0');
    await _db.runTransaction((tx) async {
      final permit = await tx.get(_permits.doc(permitId));
      final data = permit.data();
      if (data == null ||
          (data['permit_status'] != PermitStatus.active.value &&
              data['permit_status'] != PermitStatus.overdue.value) ||
          data['actual_time_in'] != null) {
        throw StateError('Permit is not eligible for check-in');
      }
      tx.set(_db.collection('checkin_codes').doc(permitId), {
        'permit_id': permitId,
        'code': code,
        'generated_by': adminId,
        'expires_at': Timestamp.fromDate(
          clock.now().add(const Duration(minutes: 5)),
        ),
        'code_status': null,
        'checkin_at': null,
        'checkin_by': null,
      });
    });
    return code;
  }

  /// Checks if the student already has a pending permit.
  Future<bool> hasPendingPermit(String userId) async {
    final snap = await _permits
        .where('user_id', isEqualTo: userId)
        .where('permit_status', isEqualTo: PermitStatus.pending.value)
        .limit(1)
        .get();
    return snap.docs.isNotEmpty;
  }

  /// Student submits the code; the rules compare it and stamp the time.
  /// StateError('Wrong or expired code') on permission-denied.
  Future<void> submitCheckinCode(
    String userId,
    String permitId,
    String code,
  ) async {
    try {
      await _permits.doc(permitId).update({
        'permit_status': PermitStatus.completed.value,
        'actual_time_in': FieldValue.serverTimestamp(),
        'checkin_code_submitted': code,
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw StateError('Wrong or expired code');
      }
      rethrow;
    }
  }

  /// Returns and counts ACTIVE and OVERDUE permits of resident/student.
  Stream<int> countActivePermits(String userId) {
    final query = _permits
        .where(
          'permit_status',
          whereIn: [PermitStatus.active.value, PermitStatus.overdue.value],
        )
        .where('user_id', isEqualTo: userId);

    return query.snapshots().map((snap) => snap.size).distinct();
  }

  /// Admin listens to the check-in code for a permit, if any. Emits null if none.
  Stream<CheckinCode?> listenToCheckinCode(String permitId) =>
      _db.collection('checkin_codes').doc(permitId).snapshots().map((s) {
        final d = s.data();
        if (d == null) return null;
        return CheckinCode(
          code: d['code'] as String,
          expiresAt: (d['expires_at'] as Timestamp).toDate(),
        );
      });
}
