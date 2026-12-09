import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:clock/clock.dart';
import '../models/data_enums.dart';
import '../models/permit_model.dart';
import '../models/delinquency_log_model.dart';

class DelinquencyService {
  DelinquencyService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Admin: every log, newest first.
  Stream<List<DelinquencyLogModel>> listenToDelinquencies() {
    return DelinquencyLogModel.collectionOf(_db)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => d.data()).toList());
  }

  /// One student's logs, newest first. Needs index user_id + created_at.
  Stream<List<DelinquencyLogModel>> listenToUserDelinquencies(String userId) {
    return DelinquencyLogModel.collectionOf(_db)
        .where('user_id', isEqualTo: userId)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => d.data()).toList());
  }

  /// Overdue permit. Throws StateError if the permit is missing or not OVERDUE.
  /// Idempotent: doc id '${permitId}_overdue'.
  Future<void> flagOverdue(String permitId) async {
    await flagPermit(permitId, ViolationType.overdue);
  }

  /// NO FILED PERMIT, from a "No" on a no-permit Room Check row.
  /// Idempotent: doc id '${userId}_${manilaDayKey(day)}_no_filed_permit'.
  /// permit_id is null, reported_by is [adminId].
  Future<void> flagNoPermit(String userId, DateTime day, String adminId) async {
    final key = day
        .toUtc()
        .add(const Duration(hours: 8))
        .toIso8601String()
        .substring(0, 10);
    final mark = _db.collection('room_checks').doc('${key}_$userId');
    final log = _db
        .collection('delinquency_logs')
        .doc('${userId}_${key}_no_filed_permit');
    final cutoff = DateTime.parse(
      '${key}T00:00:00+08:00',
    ).add(const Duration(days: 1));
    // Re-read the latest attendance mark before creating an idempotent log.
    await _db.runTransaction((tx) async {
      final snap = await tx.get(mark);
      final data = snap.data();
      if (data == null ||
          data['present'] != false ||
          data['has_permit'] != false) {
        return;
      }
      final checkedAt = data['checked_at'] as Timestamp?;
      if (checkedAt == null || !checkedAt.toDate().isBefore(cutoff)) return;
      if ((await tx.get(log)).exists) {
        return;
      }
      tx.set(
        log,
        DelinquencyLogModel(
          id: log.id,
          userId: userId,
          violationType: ViolationType.noFiledPermit,
          violationDescription: 'Absent without a permit on $key',
          reportedBy: data['checked_by'] as String,
        ).toFirestore(),
      );
    });
  }

  /// Finds permits past their curfew with no on-time check-in, sets still-out
  /// ones to OVERDUE, and flags each. Returns how many logs it created.
  /// Called by the admin dashboard on load.
  Future<int> sweep() async {
    final now = clock.now();
    final permits = _db.collection('permits');
    var created = 0;
    // The active permits past the expected return sets it overdue and flags it.
    final active = await permits
        .where('permit_status', isEqualTo: PermitStatus.active.value)
        .get();
    for (final doc in active.docs) {
      created += await _db.runTransaction<int>((tx) async {
        final snap = await tx.get(doc.reference);
        if (!snap.exists) return 0;
        final permit = PermitModel.fromFirestore(snap, null);
        if (!permit.isOverdueAt(now)) return 0;
        final log = _db
            .collection('delinquency_logs')
            .doc('${doc.id}_late_check_in');
        final existing = await tx.get(log);
        tx.update(doc.reference, {'permit_status': PermitStatus.overdue.value});
        if (existing.exists) return 0;
        tx.set(
          log,
          DelinquencyLogModel(
            id: log.id,
            userId: permit.userId,
            permitId: doc.id,
            violationType: ViolationType.lateCheckIn,
            violationDescription:
                'Not returned by expected date/time of return',
          ).toFirestore(),
        );
        return 1;
      });
    }
    // The completed permits that returned after the expected return time and have no log is also flagged.
    final completed = await permits
        .where('permit_status', isEqualTo: PermitStatus.completed.value)
        .get();
    for (final doc in completed.docs) {
      created += await _db.runTransaction<int>((tx) async {
        final snap = await tx.get(doc.reference);
        if (!snap.exists) return 0;
        final permit = PermitModel.fromFirestore(snap, null);
        if (!permit.isLate) return 0;
        final log = _db
            .collection('delinquency_logs')
            .doc('${doc.id}_late_check_in');
        if ((await tx.get(log)).exists) return 0;
        tx.set(
          log,
          DelinquencyLogModel(
            id: log.id,
            userId: permit.userId,
            permitId: doc.id,
            violationType: ViolationType.lateCheckIn,
            violationDescription: 'Late Return',
          ).toFirestore(),
        );
        return 1;
      });
    }
    return created;
  }

  /// Flag a permit once per reason. Existing logs are never overwritten.
  Future<void> flagPermit(String permitId, ViolationType type) async {
    final ref = _db.collection('permits').doc(permitId);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw StateError('Permit $permitId does not exist');
      final permit = PermitModel.fromFirestore(snap, null);
      final valid = switch (type) {
        ViolationType.overdue => permit.permitStatus == PermitStatus.overdue,
        ViolationType.lateFiling => permit.isLateFiling,
        _ => throw ArgumentError('${type.value} is not a permit violation'),
      };
      if (!valid) throw StateError('Permit does not qualify for ${type.value}');
      final log = _logRef(permitId, type);
      if (!(await tx.get(log)).exists) {
        tx.set(log, _logData(permit, type));
      }
    });
  }

  /// Returns the Firestore reference for a delinquency log.
  DocumentReference<Map<String, dynamic>> _logRef(
    String id,
    ViolationType type,
  ) => _db.collection('delinquency_logs').doc('${id}_${type.name}');

  /// Constructs the delinquency log data to be stored in Firestore.
  Map<String, dynamic> _logData(PermitModel permit, ViolationType type) =>
      DelinquencyLogModel(
        id: _logRef(permit.id, type).id,
        userId: permit.userId,
        permitId: permit.id,
        violationType: type,
        violationDescription: type.value,
      ).toFirestore();

  /// Recent means the preceding 24 hours by actual return time.
  Future<int> sweepOverdue(
    DateTime now, {
    Duration recent = const Duration(days: 1),
  }) async {
    final permits = _db.collection('permits');

    // Find all ACTIVE permits and check if they are overdue. If so, mark them as OVERDUE and create a delinquency log.
    final active = await permits
        .where('permit_status', isEqualTo: PermitStatus.active.value)
        .get();
    var count = 0;
    for (final doc in active.docs) {
      // Atomically transition and flag, so a concurrent check-in cannot be lost.
      final changed = await _db.runTransaction<bool>((tx) async {
        final snap = await tx.get(doc.reference);
        if (!snap.exists) return false;
        final permit = PermitModel.fromFirestore(snap, null);
        if (!permit.isOverdueAt(now)) return false;
        final log = _logRef(doc.id, ViolationType.overdue);
        final existing = await tx.get(log);
        tx.update(doc.reference, {'permit_status': PermitStatus.overdue.value});
        if (!existing.exists) {
          tx.set(log, _logData(permit, ViolationType.overdue));
        }
        return true;
      });
      if (changed) count++;
    }

    // Find all COMPLETED permits that are late and returned within the last 24 hours, and flag them.
    final completed = await permits
        .where('permit_status', isEqualTo: PermitStatus.completed.value)
        .get();
    for (final doc in completed.docs) {
      final permit = PermitModel.fromFirestore(doc, null);
      final at = permit.actualTimeIn;
      if (permit.isLate &&
          at != null &&
          !at.isBefore(now.subtract(recent)) &&
          !at.isAfter(now)) {
        await flagLateCheckIn(doc.id);
      }
    }

    // Find all permits that were filed late and flag them.
    final late = await permits.where('is_late_filing', isEqualTo: true).get();
    for (final doc in late.docs) {
      await flagPermit(doc.id, ViolationType.lateFiling);
    }
    return count;
  }

  /// Late check-in: still out past the curfew, or returned after it.
  /// Throws StateError if the permit is missing, has no curfew, or is not late.
  /// Idempotent: doc id '${permitId}_late_check_in'. reported_by is null.
  Future<void> flagLateCheckIn(String permitId) async {
    final ref = _db.collection('permits').doc(permitId);
    final log = _db
        .collection('delinquency_logs')
        .doc('${permitId}_late_check_in');

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw StateError('Permit $permitId does not exist');
      if (snap.data()?['expected_time_in'] == null) {
        throw StateError('Permit $permitId has no curfew');
      }
      final permit = PermitModel.fromFirestore(snap, null);

      final stillOut = permit.isOverdueAt(clock.now());
      if (!stillOut && !permit.isLate) {
        throw StateError('Permit $permitId is not late');
      }

      if ((await tx.get(log)).exists) return;
      tx.set(
        log,
        DelinquencyLogModel(
          id: log.id,
          userId: permit.userId,
          permitId: permitId,
          violationType: ViolationType.lateCheckIn,
          violationDescription: stillOut
              ? 'Not returned by expected date/time of return'
              : 'Late Return',
        ).toFirestore(),
      );
    });
  }
}
