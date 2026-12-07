import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:clock/clock.dart';
import '../models/room_check_row.dart';
import '../models/end_user_profile_model.dart';
import '../models/permit_model.dart';
import '../models/data_enums.dart';
import 'delinquency_service.dart';

class RoomCheckService {
  // Allows Firestore injection for testing.
  RoomCheckService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Manila calendar date, independent of the device time zone.
  static String dayKey(DateTime day) =>
      day.toUtc().add(const Duration(hours: 8)).toIso8601String().substring(0, 10);

  /// Midnight ending the selected Manila day, expressed in UTC.
  static DateTime cutoff(DateTime day) => DateTime.parse('${dayKey(day)}T00:00:00+08:00')
      .add(const Duration(days: 1));

  /// Combines resident profiles, permits, and room checks into a live roster
  /// for the selected Manila calendar day.
  /// Each resident has one row per permit, or a no-permit row if none exists.
  /// Rows are sorted numerically by room, then by wing and surname.
  Stream<List<RoomCheckRow>> listenToRoster(DateTime day) {
    // Define the selected day's boundaries for filtering permits.
    final start = cutoff(day).subtract(const Duration(days: 1));
    final end = cutoff(day);

    // Store the latest snapshot from each collection.
    QuerySnapshot<Map<String, dynamic>>? profiles, sameDayPermits, carryoverPermits, marks;

    // Track subscriptions so they can be cancelled when no longer needed.
    final subscriptions =
        <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];

    late final StreamController<List<RoomCheckRow>> controller;

    // Rebuild and emit the roster whenever any collection changes.
    void emit() {
      // Wait for all four initial snapshots.
      if (profiles == null || sameDayPermits == null ||
          carryoverPermits == null || marks == null) {
        return;
      }

      try {
        // Group permits by resident ID to support multiple permits per resident.
        final byUser = <String, List<PermitModel>>{};

        // Merge by document ID to avoid duplicate rows across snapshots.
        final permitDocs = {
          for (final doc in carryoverPermits!.docs) doc.id: doc,
          for (final doc in sameDayPermits!.docs) doc.id: doc,
        };
        for (final doc in permitDocs.values) {
          // Exclude permits that do not authorize an absence.
          if (const ['PENDING', 'DENIED', 'CANCELLED']
              .contains(doc.data()['permit_status'] ?? 'PENDING')) {
            continue;
          }
          final permit = PermitModel.fromFirestore(doc, null);
          // Keep same-day permits and eligible multi-day carryovers.
          if (permit.createdAt.isBefore(start)) {
            final multiDay = permit.permitType == PermitType.weekend ||
                permit.permitType == PermitType.overnight;
            final authorizedAt = permit.approvedAt ?? permit.createdAt;
            final returnedAt = permit.actualTimeIn;

            // The authorized interval must overlap the selected day.
            if (!multiDay ||
                !authorizedAt.isBefore(end) ||
                !permit.expectedTimeIn.isAfter(start) ||
                (returnedAt != null && !returnedAt.isAfter(start))) {
              continue;
            }
          }
          (byUser[permit.userId] ??= []).add(permit);
        }

        // Index attendance records by document ID for direct lookup.
        final attendance = {
          for (final doc in marks!.docs) doc.id: doc.data()
        };

        // Sort residents by room number, wing, and surname.
        final residents = profiles!.docs.toList()
          ..sort((a, b) {
            final x = a.data(), y = b.data();

            final roomX = x['room_num'] as String? ?? '';
            final roomY = y['room_num'] as String? ?? '';

            // Extract numeric room numbers so room 2 comes before room 10.
            final digits = RegExp(r'\d+');

            final numberX =
                int.tryParse(digits.firstMatch(roomX)?.group(0) ?? '') ?? 0;

            final numberY =
                int.tryParse(digits.firstMatch(roomY)?.group(0) ?? '') ?? 0;

            // Primary sort: numeric room number.
            var order = numberX.compareTo(numberY);
            if (order != 0) return order;

            // Secondary sort: wing.
            // Missing wing values remain unassigned for legacy profiles.
            final wingX =
                (x['wing'] as String? ?? '')
                    .trim()
                    .toLowerCase();

            final wingY =
                (y['wing'] as String? ?? '')
                    .trim()
                    .toLowerCase();

            order = wingX.compareTo(wingY);
            if (order != 0) return order;

            // Tertiary sort: surname, ignoring capitalization.
            order = (x['surname'] as String? ?? '').toLowerCase().compareTo(
                (y['surname'] as String? ?? '').toLowerCase());

            // Use document ID as a tie-breaker for consistent ordering.
            return order != 0 ? order : a.id.compareTo(b.id);
          });

        final rows = <RoomCheckRow>[];

        // Generate roster rows for every resident.
        for (final doc in residents) {
          final profile =
              EndUserProfileModel.fromFirestore(doc.data(), id: doc.id);

          // Retrieve the resident's attendance mark for the selected day.
          final mark = attendance['${dayKey(day)}_${doc.id}'];

          // Retrieve all permits belonging to this resident.
          final residentPermits = byUser[doc.id] ?? [];

          // Residents without permits receive one row with a null permit.
          // Residents with permits receive one row per permit.
          final rowPermits = residentPermits.isEmpty
              ? <PermitModel?>[null]
              : residentPermits;

          for (final permit in rowPermits) {
            // All rows belonging to the same resident share the same
            // attendance mark because room checks are stored per user per day.
            rows.add(RoomCheckRow(
              userId: doc.id,
              surname: profile.surname,
              givenName: profile.givenName,
              roomNum: profile.roomNum,
              floor: profile.floor,
              wing: profile.wing,
              permit: permit,
              present: mark?['present'] as bool?,
              checkedAt: (mark?['checked_at'] as Timestamp?)?.toDate(),
            ));
          }
        }

        // Emit the updated roster to stream listeners.
        controller.add(rows);
      } catch (error, stack) {
        // Forward roster construction errors to stream listeners.
        controller.addError(error, stack);
      }
    }

    controller = StreamController<List<RoomCheckRow>>(
      onListen: () {
        // Listen to resident profiles so profile changes update the roster.
        subscriptions.add(
          _db.collection('end_user_profiles').snapshots().listen(
            (snapshot) {
              profiles = snapshot;
              emit();
            },
            onError: controller.addError,
          ),
        );

        // Read only permits filed on the selected day.
        subscriptions.add(
          _db.collection('permits')
              .where('created_at', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
              .where('created_at', isLessThan: Timestamp.fromDate(end))
              .snapshots().listen((snapshot) {
            sameDayPermits = snapshot;
            emit();
          }, onError: controller.addError),
        );

        // Read earlier multi-day permits whose expected return overlaps the day.
        subscriptions.add(
          _db.collection('permits')
              .where('permit_type', whereIn: ['WEEKEND', 'OVERNIGHT'])
              .where('expected_time_in', isGreaterThan: Timestamp.fromDate(start))
              .where('created_at', isLessThan: Timestamp.fromDate(start))
              .orderBy('expected_time_in')
              .orderBy('created_at')
              .snapshots().listen((snapshot) {
            carryoverPermits = snapshot;
            emit();
          }, onError: controller.addError),
        );

        // Listen to attendance records for the selected day.
        // New or corrected marks automatically update the roster.
        subscriptions.add(
          _db
              .collection('room_checks')
              .where('date', isEqualTo: dayKey(day))
              .snapshots()
              .listen(
            (snapshot) {
              marks = snapshot;
              emit();
            },
            onError: controller.addError,
          ),
        );
      },

      // Cancel all Firestore subscriptions when the roster listener
      // is cancelled to avoid unnecessary reads and resource usage.
      onCancel: () async {
        await Future.wait(
          subscriptions.map((subscription) => subscription.cancel()),
        );
      },
    );

    return controller.stream;
  }

  /// Writes room_checks/{dayKey}_{userId}.
  /// Overwrites existing marks so mistaken taps can be corrected.
  /// Never modifies permit records.
  /// No-permit delinquency flagging is handled by sweepNoPermits().
  Future<void> markPresent(
    String adminId,
    String userId,
    DateTime day, {
    required bool present,
    required bool hasPermit,
  }) async {
    final key = dayKey(day);

    // Use a deterministic document ID to maintain one attendance
    // record per resident per day.
    await _db.collection('room_checks').doc('${key}_$userId').set({
      'user_id': userId,
      'date': key,
      'present': present,
      'has_permit': hasPermit,
      'checked_by': adminId,

      // Use the Firestore server timestamp instead of the device clock.
      'checked_at': FieldValue.serverTimestamp(),
    });
  }

  /// Finalizes room checks for a closed day.
  /// Safe to retry after midnight or app restart.
  /// Must be called by an authorized admin integration at or after midnight.
  Future<void> sweepNoPermits(DateTime day, {DateTime? now}) async {
    // Prevent premature delinquency flagging before midnight.
    if ((now ?? clock.now()).isBefore(cutoff(day))) return;
    final marks = await _db.collection('room_checks')
        .where('date', isEqualTo: dayKey(day)).get();
    final service = DelinquencyService(firestore: _db);

    for (final mark in marks.docs) {
      final data = mark.data();

      // Flag only residents who remain absent and whose recorded
      // room check indicates that they have no permit.
      if (data['present'] == false && data['has_permit'] == false) {
        await service.flagNoPermit(data['user_id'] as String, day,
            data['checked_by'] as String);
      }
    }
  }
}