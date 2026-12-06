import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:clock/clock.dart';
import '../models/room_check_row.dart';
import 'delinquency_service.dart';

class RoomCheckService {
  RoomCheckService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Manila calendar date, independent of the device time zone.
  static String dayKey(DateTime day) =>
      day.toUtc().add(const Duration(hours: 8)).toIso8601String().substring(0, 10);

  /// Midnight ending the selected Manila day, expressed in UTC.
  static DateTime cutoff(DateTime day) => DateTime.parse('${dayKey(day)}T00:00:00+08:00')
      .add(const Duration(days: 1));

  /// Roster integration belongs to BE-8.
  Stream<List<RoomCheckRow>> listenToRoster(DateTime day) {
    // TODO(BE-8)
    return Stream.value(const []);
  }

  /// Writes room_checks/{dayKey}_{userId}. Overwrites, so a mistaken tap can be fixed.
  /// Never changes a permit. present == false on a no-permit row also creates
  /// the no-permit delinquency log in the same batch.
  Future<void> markPresent(
    String adminId,
    String userId,
    DateTime day, {
    required bool present,
    required bool hasPermit,
  }) async {
    final key = dayKey(day);
    await _db.collection('room_checks').doc('${key}_$userId').set({
      'user_id': userId,
      'date': key,
      'present': present,
      'has_permit': hasPermit,
      'checked_by': adminId,
      'checked_at': FieldValue.serverTimestamp(),
    });
  }

  /// Finalize a closed day. Safe to retry after midnight or app restart.
  /// Call from an authorized admin integration at or after midnight.
  Future<void> sweepNoPermits(DateTime day, {DateTime? now}) async {
    if ((now ?? clock.now()).isBefore(cutoff(day))) return;
    final marks = await _db.collection('room_checks')
        .where('date', isEqualTo: dayKey(day)).get();
    final service = DelinquencyService(firestore: _db);
    for (final mark in marks.docs) {
      final data = mark.data();
      if (data['present'] == false && data['has_permit'] == false) {
        await service.flagNoPermit(data['user_id'] as String, day,
            data['checked_by'] as String);
      }
    }
  }
}
