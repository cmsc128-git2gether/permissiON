import 'package:clock/clock.dart';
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

  // ---------------------------------------------------------------------
  // Original tests (unchanged): sweepOverdue, flagPermit, flagOverdue
  // ---------------------------------------------------------------------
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
    expect(first['over_overdue'], containsPair('violation_type', 'OVERDUE'));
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
    expect((await logs()).keys, unorderedEquals(['recent_late_check_in', 'boundary_late_check_in']));
    expect((await logs())['recent_late_check_in'], containsPair('violation_type', 'LATE_CHECK_IN'));
    expect(await status('recent'), 'COMPLETED');
  });
  test('late filing is independent and multiple reasons are retained', () async {
    await seed('both', PermitStatus.active, past, lateFiling: true);
    await seed('pending', PermitStatus.pending, past, lateFiling: true);
    await service.sweepOverdue(now);
    final first = await logs();
    expect(first.keys, unorderedEquals(['both_overdue', 'both_lateFiling', 'pending_lateFiling']));
    expect(first['both_lateFiling'], containsPair('violation_type', 'LATE_FILING'));
    expect(await status('pending'), 'PENDING');
    await service.sweepOverdue(now);
    expect(await logs(), first);
  });
  test('flagPermit rejects missing and ineligible permits', () async {
    await seed('pending', PermitStatus.pending, past);
    await expectLater(service.flagPermit('missing', ViolationType.overdue), throwsStateError);
    for (final type in [
      ViolationType.overdue,
      ViolationType.lateFiling,
    ]) { 
      await expectLater(service.flagPermit('pending', type), throwsStateError);
    }
    expect(await logs(), isEmpty);
  });
  test('flagPermit rejects non-permit violation types', () async {
    await seed('over', PermitStatus.overdue, past);
    await expectLater(
      service.flagPermit('over', ViolationType.lateCheckIn), throwsArgumentError);
    });
  test('flagOverdue is idempotent for an already overdue permit', () async {
    await seed('over', PermitStatus.overdue, past);
    await service.flagOverdue('over');
    final first = await logs();
    await service.flagOverdue('over');
    expect(first.keys, unorderedEquals(['over_overdue']));
    expect(await logs(), first);
  });

  // ---------------------------------------------------------------------
  // New tests: AS7 checklist items
  // ---------------------------------------------------------------------
  Future<void> seedLog(String id, String userId, DateTime? createdAt) =>
      db.collection('delinquency_logs').doc(id).set({
        'user_id': userId,
        'permit_id': null,
        'violation_type': ViolationType.lateCheckIn.value,
        'violation_description': 'test',
        if (createdAt != null) 'created_at': Timestamp.fromDate(createdAt),
      });

  group('streams', () {
    test('listenToDelinquencies returns newest first', () async {
      await seedLog('a', 'student1', now.subtract(const Duration(hours: 3)));
      await seedLog('b', 'student2', now.subtract(const Duration(hours: 1)));
      await seedLog('c', 'student1', now.subtract(const Duration(hours: 2)));
      final list = await service.listenToDelinquencies().first;
      expect(list.map((l) => l.id).toList(), ['b', 'c', 'a']);
    });

    test('listenToUserDelinquencies returns only that student, newest first',
        () async {
      await seedLog('a', 'student1', now.subtract(const Duration(hours: 3)));
      await seedLog('b', 'student2', now.subtract(const Duration(hours: 1)));
      await seedLog('c', 'student1', now.subtract(const Duration(hours: 2)));
      final list = await service.listenToUserDelinquencies('student1').first;
      expect(list.map((l) => l.id).toList(), ['c', 'a']);
    });

    test('a log with a null created_at does not crash the stream', () async {
      await seedLog('nodate', 'student1', null);
      final list = await service.listenToDelinquencies().first;
      expect(list.map((l) => l.id), ['nodate']);
    });
  });

  group('flagLateCheckIn', () {
    test('throws StateError for a missing permit', () async {
      await expectLater(service.flagLateCheckIn('missing'), throwsStateError);
      expect(await logs(), isEmpty);
    });

    test('throws StateError for a permit with no curfew', () async {
      await db.collection('permits').doc('nocurfew').set({
        'user_id': 'student1',
        'permit_status': PermitStatus.active.value,
        'permit_type': 'LATE',
        'created_at': Timestamp.fromDate(now.subtract(const Duration(days: 3))),
        'is_late_filing': false,
      });
      await expectLater(service.flagLateCheckIn('nocurfew'), throwsStateError);
      expect(await logs(), isEmpty);
    });

    test('throws StateError for a permit that is not late', () async {
      await seed('future', PermitStatus.active, now.add(const Duration(hours: 1)));
      await seed('ontime', PermitStatus.completed, past, actual: past);
      await withClock(Clock.fixed(now), () async {
        await expectLater(service.flagLateCheckIn('future'), throwsStateError);
        await expectLater(service.flagLateCheckIn('ontime'), throwsStateError);
      });
      expect(await logs(), isEmpty);
    });

    test('flags a permit still out past curfew, once, with null reported_by',
        () async {
      await seed('out', PermitStatus.active, past);
      await withClock(Clock.fixed(now), () async {
        await service.flagLateCheckIn('out');
        await service.flagLateCheckIn('out');
      });
      final all = await logs();
      expect(all.keys, ['out_late_check_in']);
      expect(all['out_late_check_in'], containsPair('user_id', 'student1'));
      expect(all['out_late_check_in'], containsPair('permit_id', 'out'));
      expect(all['out_late_check_in']!['reported_by'], isNull);
    });

    test('flags a permit returned after curfew', () async {
      await seed('back', PermitStatus.completed, past, actual: now);
      await withClock(Clock.fixed(now), () => service.flagLateCheckIn('back'));
      expect((await logs()).keys, ['back_late_check_in']);
    });
  });

  group('flagNoPermit', () {
    const key = '2026-12-01';

    Future<void> seedMark({
      bool present = false,
      bool hasPermit = false,
      DateTime? checkedAt,
    }) =>
        db.collection('room_checks').doc('${key}_student1').set({
          'present': present,
          'has_permit': hasPermit,
          'checked_at': Timestamp.fromDate(checkedAt ?? now),
          'checked_by': 'admin1',
        });

    test('writes the log when absent with no permit, once', () async {
      await seedMark();
      await service.flagNoPermit('student1', now, 'admin1');
      await service.flagNoPermit('student1', now, 'admin1');
      final all = await logs();
      expect(all.keys, ['student1_${key}_no_filed_permit']);
      final log = all['student1_${key}_no_filed_permit']!;
      expect(log, containsPair('user_id', 'student1'));
      expect(log, containsPair('reported_by', 'admin1'));
      expect(log['permit_id'], isNull);
    });

    test('writes nothing when there is no room check mark', () async {
      await service.flagNoPermit('student1', now, 'admin1');
      expect(await logs(), isEmpty);
    });

    test('writes nothing when the student was present', () async {
      await seedMark(present: true);
      await service.flagNoPermit('student1', now, 'admin1');
      expect(await logs(), isEmpty);
    });

    test('writes nothing when the student had a permit', () async {
      await seedMark(hasPermit: true);
      await service.flagNoPermit('student1', now, 'admin1');
      expect(await logs(), isEmpty);
    });

    test('writes nothing when checked_at is after the Manila day cutoff',
        () async {
      await seedMark(checkedAt: DateTime.utc(2026, 12, 1, 16)); // 00:00 Dec 2 PHT
      await service.flagNoPermit('student1', now, 'admin1');
      expect(await logs(), isEmpty);
    });
  });

  group('sweep()', () {
    test('sets ACTIVE permits past curfew to OVERDUE and flags them', () async {
      await seed('over', PermitStatus.active, past);
      await seed('future', PermitStatus.active, now.add(const Duration(hours: 1)));
      final count = await withClock(Clock.fixed(now), () => service.sweep());
      expect(count, 1);
      expect(await status('over'), 'OVERDUE');
      expect(await status('future'), 'ACTIVE');
      expect((await logs()).keys, ['over_late_check_in']);
    });

    test('flags COMPLETED permits returned after curfew that have no log',
        () async {
      await seed('late', PermitStatus.completed, past, actual: now);
      await seed('ontime', PermitStatus.completed, past, actual: past);
      final count = await withClock(Clock.fixed(now), () => service.sweep());
      expect(count, 1);
      expect((await logs()).keys, ['late_late_check_in']);
    });

    test('does not recreate an existing log, and a second run returns 0',
        () async {
      await seed('over', PermitStatus.active, past);
      await seed('late', PermitStatus.completed, past, actual: now);
      await withClock(Clock.fixed(now), () async {
        expect(await service.sweep(), 2);
        expect(await service.sweep(), 0);
      });
      expect((await logs()).keys,
          unorderedEquals(['over_late_check_in', 'late_late_check_in']));
    });
  });
}