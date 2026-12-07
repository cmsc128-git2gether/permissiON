import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/models/room_check_row.dart';
import 'package:permission_app/services/room_check_service.dart';

void main() {
  final day = DateTime.utc(2026, 12, 5, 12);
  late FakeFirebaseFirestore db;
  late RoomCheckService service;
  setUp(() {
    db = FakeFirebaseFirestore();
    service = RoomCheckService(firestore: db);
  });

  Future<void> resident(String id, {String room = '101', String surname = 'Carreon', String wing = 'LOWER_GIRLS', int floor = 1}) =>
      db.collection('end_user_profiles').doc(id).set({
        'room_num': room, 'surname': surname, 'given_name': id, 'floor': floor, 'wing': wing,
      });

  Future<void> permit(String id, String user, {DateTime? created, String status = 'ACTIVE', String type = 'LATE', DateTime? expected, DateTime? returned, DateTime? approved}) =>
      db.collection('permits').doc(id).set({
        'user_id': user,
        'created_at': Timestamp.fromDate(created ?? day),
        'expected_time_in': Timestamp.fromDate(expected ?? day.add(const Duration(hours: 2))),
        'actual_time_in': returned == null ? null : Timestamp.fromDate(returned),
        'approved_at': approved != null
            ? Timestamp.fromDate(approved)
            : const ['ACTIVE', 'OVERDUE', 'COMPLETED'].contains(status)
                ? Timestamp.fromDate(created ?? day)
                : null,
        'permit_type': type, 'permit_status': status,
      });

  Future<List<RoomCheckRow>> roster() => service.listenToRoster(day).first;

  test('resident without permit has one no-permit row', () async {
    await resident('a');
    final rows = await roster();
    expect(rows.single.userId, 'a');
    expect(rows.single.permit, isNull);
    expect(rows.single.present, isNull);
  });
  test('one permit produces one row', () async {
    await resident('a');
    await permit('p1', 'a');
    expect((await roster()).single.permit!.id, 'p1');
  });
  test('completed and active permits produce two rows', () async {
    await resident('a');
    await permit('p1', 'a', status: 'COMPLETED',
        created: day.subtract(const Duration(hours: 3)),
        expected: day.subtract(const Duration(hours: 1)),
        returned: day.subtract(const Duration(hours: 1)));
    await permit('p2', 'a');
    final rows = await roster();
    expect(rows.map((r) => r.permit!.id), unorderedEquals(['p1', 'p2']));
  });
  test('sorts numeric room, wing, then surname', () async {
    await resident('a', room: '210', wing: 'UPPER_GIRLS', floor: 2);
    await resident('b', room: '202', wing: 'UPPER_GIRLS', floor: 2, surname: 'Carreon');
    await resident('c', room: '202', wing: 'UPPER_BOYS', floor: 2, surname: 'Gelvezon');
    await resident('d', room: '202', wing: 'UPPER_BOYS', floor: 2, surname: 'De Guzman');

    expect((await roster()).map((r) => r.userId),
        ['d', 'c', 'b', 'a']);
  });
  for (final status in ['PENDING', 'DENIED', 'CANCELLED']) {
    test('excludes $status but retains dormer', () async {
      await resident('a');
      await permit('p1', 'a', status: status);
      final row = (await roster()).single;
      expect(row.userId, 'a');
      expect(row.hasPermit, isFalse);
      expect(row.wing, 'LOWER_GIRLS');
      expect(row.floor, 1);
    });
  }
  test('mixed statuses retain only eligible permits', () async {
    await resident('a');
    await resident('b');
    for (final status in ['PENDING', 'DENIED', 'CANCELLED', 'ACTIVE', 'COMPLETED']) {
      final completed = status == 'COMPLETED';
      await permit(status, 'a', status: status,
          created: completed ? day.subtract(const Duration(hours: 3)) : day,
          expected: completed ? day.subtract(const Duration(hours: 1)) : null,
          returned: completed ? day.subtract(const Duration(hours: 1)) : null);
    }
    await permit('OVERDUE', 'b', status: 'OVERDUE',
        created: day.subtract(const Duration(hours: 3)),
        expected: day.subtract(const Duration(hours: 1)));
    expect((await roster()).map((r) => r.permit!.id),
        unorderedEquals(['ACTIVE', 'OVERDUE', 'COMPLETED']));
  });
  test('mark attaches to all matching rows only', () async {
    await resident('a');
    await resident('b');
    await permit('p1', 'a', status: 'COMPLETED',
        created: day.subtract(const Duration(hours: 3)),
        expected: day.subtract(const Duration(hours: 1)),
        returned: day.subtract(const Duration(hours: 1)));
    await permit('p2', 'a');
    await db.collection('room_checks').doc('2026-12-05_a').set({
      'user_id': 'a', 'date': '2026-12-05', 'present': false,
      'checked_at': Timestamp.fromDate(day),
    });
    await db.collection('room_checks').doc('2026-12-04_b').set({
      'user_id': 'b', 'date': '2026-12-04', 'present': true,
    });
    final rows = await roster();
    expect(rows.where((r) => r.userId == 'a').map((r) => r.present), [false, false]);
    expect(rows.where((r) => r.userId == 'a').map((r) => r.checkedAt!.toUtc()), [day, day]);
    expect(rows.singleWhere((r) => r.userId == 'b').present, isNull);
  });
  test('new permit updates the live roster', () async {
    await resident('a');
    final iterator = StreamIterator(service.listenToRoster(day));
    addTearDown(iterator.cancel);
    expect(await iterator.moveNext(), isTrue);
    expect(iterator.current.single.permit, isNull);
    await permit('p1', 'a');
    do {
      expect(await iterator.moveNext(), isTrue);
    } while (iterator.current.single.permit == null);
    expect(iterator.current.single.permit!.id, 'p1');
  });
  test('excludes permits outside the selected Manila day', () async {
    await resident('a');
    final end = RoomCheckService.cutoff(day);
    final start = end.subtract(const Duration(days: 1));
    await resident('b');
    await resident('c');
    await permit('before', 'a', created: start.subtract(const Duration(seconds: 1)));
    await permit('after', 'b', created: end, expected: end.add(const Duration(hours: 2)));
    await permit('inside', 'c', created: start);
    final rows = await roster();
    expect(rows.singleWhere((r) => r.userId == 'a').permit, isNull);
    expect(rows.singleWhere((r) => r.userId == 'b').permit, isNull);
    expect(rows.singleWhere((r) => r.userId == 'c').permit!.id, 'inside');
  });
  group('multi-day permit carryover', () {
    final start = RoomCheckService.cutoff(day).subtract(const Duration(days: 1));
    final end = RoomCheckService.cutoff(day);
    final previous = start.subtract(const Duration(hours: 6));

    for (final type in ['WEEKEND', 'OVERNIGHT']) {
      test('includes earlier $type permit overlapping the day', () async {
        await resident('a');
        await permit('carryover', 'a', created: previous, type: type,
            expected: start.add(const Duration(hours: 8)));
        expect((await roster()).single.permit!.id, 'carryover');
      });
    }

    test('excludes expired weekend permit', () async {
      await resident('a');
      await permit('expired', 'a', created: previous, type: 'WEEKEND',
          expected: start, status: 'OVERDUE');
      expect((await roster()).single.permit, isNull);
    });

    test('excludes weekend permit when dormer has returned', () async {
      await resident('a');
      await permit('returned', 'a', created: previous, type: 'WEEKEND',
          status: 'COMPLETED', returned: start);
      expect((await roster()).single.permit, isNull);
    });

    test('excludes future weekend permit', () async {
      await resident('a');
      await permit('future', 'a', created: end, type: 'WEEKEND',
          expected: end.add(const Duration(days: 1)));
      expect((await roster()).single.permit, isNull);
    });

    for (final status in ['PENDING', 'DENIED', 'CANCELLED']) {
      test('excludes earlier $status weekend permit', () async {
        await resident('a');
        await permit('excluded', 'a', created: previous, type: 'WEEKEND', status: status);
        expect((await roster()).single.permit, isNull);
      });
    }

    test('combines same-day and carryover permits for different dormers', () async {
      await resident('a');
      await resident('b');
      await permit('carryover', 'a', created: previous, type: 'WEEKEND',
          expected: start.add(const Duration(hours: 8)));
      await permit('sameDay', 'b');
      final rows = await roster();
      expect(rows.map((r) => r.permit!.id),
          unorderedEquals(['carryover', 'sameDay']));
    });

    test('carryover query updates when expected return is corrected', () async {
      await resident('a');
      await permit('carryover', 'a', created: previous, type: 'WEEKEND',
          expected: start.add(const Duration(hours: 8)));
      final iterator = StreamIterator(service.listenToRoster(day));
      addTearDown(iterator.cancel);
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.single.permit!.id, 'carryover');
      await db.collection('permits').doc('carryover').update({
        'expected_time_in': Timestamp.fromDate(start),
        'permit_status': 'OVERDUE',
      });
      // Independent query listeners may emit unchanged intermediate rows.
      do {
        expect(await iterator.moveNext(), isTrue);
      } while (iterator.current.single.permit != null);
      expect(iterator.current.single.userId, 'a');
    });

    test('same-day multi-day permit appears only once', () async {
      await resident('a');
      await permit('sameDay', 'a', type: 'WEEKEND');
      expect((await roster()).single.permit!.id, 'sameDay');
    });

    test('carryover return updates the live roster', () async {
      await resident('a');
      await permit('carryover', 'a', created: previous, type: 'WEEKEND',
          expected: start.add(const Duration(hours: 8)));
      final iterator = StreamIterator(service.listenToRoster(day));
      addTearDown(iterator.cancel);
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.single.permit!.id, 'carryover');
      await db.collection('permits').doc('carryover').update({
        'permit_status': 'COMPLETED',
        'actual_time_in': Timestamp.fromDate(start),
      });
      do {
        expect(await iterator.moveNext(), isTrue);
      } while (iterator.current.single.permit != null);
      expect(iterator.current.single.permit, isNull);
    });
  });
}
