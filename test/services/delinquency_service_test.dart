import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/services/delinquency_service.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1, 12);
  late FakeFirebaseFirestore db;
  late DelinquencyService service;
  setUp(() {
    db = FakeFirebaseFirestore();
    service = DelinquencyService(firestore: db);
  });
  Future<void> seed(String id, PermitStatus status, DateTime expected,
      {DateTime? actual, bool lateFiling = false}) =>
      db.collection('permits').doc(id).set({
        'user_id': 'student1', 'permit_status': status.value,
        'permit_type': 'LATE', 'expected_time_in': Timestamp.fromDate(expected),
        'actual_time_in': actual == null ? null : Timestamp.fromDate(actual),
        'created_at': Timestamp.fromDate(now.subtract(const Duration(days: 3))),
        'is_late_filing': lateFiling,
      });
  Future<String> status(String id) async =>
      (await db.collection('permits').doc(id).get()).data()!['permit_status'] as String;
  Future<Map<String, Map<String, dynamic>>> logs() async => {
    for (final doc in (await db.collection('delinquency_logs').get()).docs)
      doc.id: doc.data(),
  };
  final past = now.subtract(const Duration(hours: 2));
  test('sweep transitions only eligible ACTIVE permits and flags once', () async {
    await seed('over', PermitStatus.active, past);
    await seed('equal', PermitStatus.active, now);
    await seed('future', PermitStatus.active, now.add(const Duration(hours: 1)));
    await seed('returned', PermitStatus.active, past, actual: now);
    await seed('pending', PermitStatus.pending, past);
    expect(await service.sweepOverdue(now), 1);
    expect(await status('over'), 'OVERDUE');
    for (final id in ['equal', 'future', 'returned']) {
      expect(await status(id), 'ACTIVE');
    }
    expect(await status('pending'), 'PENDING');
    final first = await logs();
    expect(first.keys, unorderedEquals(['over_overdue']));
    expect(first['over_overdue'], containsPair('delinquency_reason', 'OVERDUE'));
    expect(first['over_overdue'], containsPair('user_id', 'student1'));
    expect(first['over_overdue'], containsPair('permit_id', 'over'));
    expect(await service.sweepOverdue(now), 0);
    expect(await logs(), first);
  });
  test('recent late returns only, with inclusive 24-hour boundary', () async {
    final boundary = now.subtract(const Duration(days: 1));
    final old = boundary.subtract(const Duration(seconds: 1));
    await seed('recent', PermitStatus.completed, past, actual: now);
    await seed('boundary', PermitStatus.completed, boundary.subtract(const Duration(hours: 1)), actual: boundary);
    await seed('old', PermitStatus.completed, old.subtract(const Duration(hours: 1)), actual: old);
    await seed('ontime', PermitStatus.completed, past, actual: past);
    await seed('future', PermitStatus.completed, past, actual: now.add(const Duration(hours: 1)));
    expect(await service.sweepOverdue(now), 0);
    expect((await logs()).keys, unorderedEquals(['recent_lateReturn', 'boundary_lateReturn']));
    expect((await logs())['recent_lateReturn'], containsPair('delinquency_reason', 'LATE_RETURN'));
    expect(await status('recent'), 'COMPLETED');
  });
  test('late filing is independent and multiple reasons are retained', () async {
    await seed('both', PermitStatus.active, past, lateFiling: true);
    await seed('pending', PermitStatus.pending, past, lateFiling: true);
    await service.sweepOverdue(now);
    final first = await logs();
    expect(first.keys, unorderedEquals(['both_overdue', 'both_lateFiling', 'pending_lateFiling']));
    expect(first['both_lateFiling'], containsPair('delinquency_reason', 'LATE_FILING'));
    expect(await status('pending'), 'PENDING');
    await service.sweepOverdue(now);
    expect(await logs(), first);
  });
  test('flagPermit rejects missing and ineligible permits', () async {
    await seed('pending', PermitStatus.pending, past);
    await expectLater(service.flagPermit('missing', DelinquencyReason.overdue), throwsStateError);
    for (final reason in DelinquencyReason.values) {
      await expectLater(service.flagPermit('pending', reason), throwsStateError);
    }
    expect(await logs(), isEmpty);
  });
  test('flagOverdue is idempotent for an already overdue permit', () async {
    await seed('over', PermitStatus.overdue, past);
    await service.flagOverdue('over');
    final first = await logs();
    await service.flagOverdue('over');
    expect(first.keys, unorderedEquals(['over_overdue']));
    expect(await logs(), first);
  });
}
