import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/models/room_check_row.dart';
import 'package:permission_app/services/room_check_service.dart';

void main() {
  final day = DateTime.utc(2026, 12, 1, 12);
  late FakeFirebaseFirestore db;
  late RoomCheckService service;
  setUp(() {
    db = FakeFirebaseFirestore();
    service = RoomCheckService(firestore: db);
  });

  Future<void> resident(String id, {String room = '101', String surname = 'Carreon'}) =>
      db.collection('end_user_profiles').doc(id).set({
        'room_num': room, 'surname': surname, 'given_name': id, 'floor': 1,
      });

  Future<void> permit(String id, String user, {DateTime? created}) =>
      db.collection('permits').doc(id).set({
        'user_id': user,
        'created_at': Timestamp.fromDate(created ?? day),
        'expected_time_in': Timestamp.fromDate(day.add(const Duration(hours: 2))),
        'permit_type': 'LATE', 'permit_status': 'PENDING',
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
  test('two permits produce two rows', () async {
    await resident('a');
    await permit('p1', 'a');
    await permit('p2', 'a');
    final rows = await roster();
    expect(rows.map((r) => r.permit!.id), unorderedEquals(['p1', 'p2']));
  });
test('sorts numeric room, wing, then surname', () async {
  await resident('a', room: '210A');
  await resident('b', room: '203B');
  await resident('c', room: '202A', surname: 'Gelvezon');
  await resident('d', room: '202A', surname: 'De Guzman');

  expect((await roster()).map((r) => r.userId),
      ['d', 'c', 'b', 'a']);
});
  test('mark attaches to all matching rows only', () async {
    await resident('a');
    await resident('b');
    await permit('p1', 'a');
    await permit('p2', 'a');
    await db.collection('room_checks').doc('2026-12-01_a').set({
      'user_id': 'a', 'date': '2026-12-01', 'present': false,
      'checked_at': Timestamp.fromDate(day),
    });
    await db.collection('room_checks').doc('2026-11-30_b').set({
      'user_id': 'b', 'date': '2026-11-30', 'present': true,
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
    expect(await iterator.moveNext(), isTrue);
    expect(iterator.current.single.permit!.id, 'p1');
  });
  test('excludes permits outside the selected Manila day', () async {
    await resident('a');
    final end = RoomCheckService.cutoff(day);
    final start = end.subtract(const Duration(days: 1));
    await permit('before', 'a', created: start.subtract(const Duration(seconds: 1)));
    await permit('after', 'a', created: end);
    await permit('inside', 'a', created: start);
    expect((await roster()).single.permit!.id, 'inside');
  });
}
