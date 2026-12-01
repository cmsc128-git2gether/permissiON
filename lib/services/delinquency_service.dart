import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/delinquency_log_model.dart';

class DelinquencyService {
  DelinquencyService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  // ignore: unused_field
  final FirebaseFirestore _db;

  /// Admin: every log, newest first.
  Stream<List<DelinquencyLogModel>> listenToDelinquencies() {
    // TODO(BE-3)
    return Stream.value(const []);
  }

  /// One student's logs, newest first. Needs index user_id + created_at.
  Stream<List<DelinquencyLogModel>> listenToUserDelinquencies(String userId) {
    // TODO(BE-3)
    return Stream.value(const []);
  }

  /// LATE CHECK IN. StateError if the permit is missing, has no curfew, or the
  /// curfew has not passed without a check-in on time. Flags both cases:
  /// still out past the curfew, or returned after it (actual_time_in > deadline).
  /// Idempotent: doc id '${permitId}_late_check_in'. reported_by is null (system).
  Future<void> flagLateCheckIn(String permitId) async {
    // TODO(BE-3)
    throw UnimplementedError('flagLateCheckIn');
  }

  /// NO FILED PERMIT, from a "No" on a no-permit Room Check row.
  /// Idempotent: doc id '${userId}_${manilaDayKey(day)}_no_filed_permit'.
  /// permit_id is null, reported_by is [adminId].
  Future<void> flagNoPermit(String userId, DateTime day, String adminId) async {
    // TODO(BE-3)
    throw UnimplementedError('flagNoPermit');
  }

  /// Finds permits past their curfew with no on-time check-in, sets still-out
  /// ones to OVERDUE, and flags each. Returns how many logs it created.
  /// Called by the admin dashboard on load.
  Future<int> sweep() async {
    // TODO(BE-4)
    throw UnimplementedError('sweep');
  }
}