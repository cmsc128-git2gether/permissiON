import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/services/permit_filter.dart';
import 'package:permission_app/services/permit_service.dart';

void main() {
  late FakeFirebaseFirestore db;
  late PermitService service;
  final base = DateTime.utc(2026, 11, 19);

  Future<void> seed(
    String id, {
    String user = 'student1',
    String surname = 'Cruz',
    String givenName = 'Ana',
    String room = '201',
    int floor = 2,
    PermitStatus status = PermitStatus.pending,
    PermitType type = PermitType.late,
    int createdHour = 0,
    int returnHour = 5,
    String destination = 'Library',
  }) async {
    final permit = PermitModel(
      id: id,
      userId: user,
      surname: surname,
      givenName: givenName,
      roomNum: room,
      floor: floor,
      permitStatus: status,
      permitType: type,
      createdAt: base.add(Duration(hours: createdHour)),
      expectedTimeIn: base.add(Duration(hours: returnHour)),
      destination: destination,
      purpose: 'Study',
      emergencyContactPerson: 'Contact',
      emergencyContactNum: '09676767676',
    );
    await db.collection('permits').doc(id).set(permit.toFirestore());
  }

  Future<List<String>> ids({PermitFilter? filter, int? limit}) async =>
      (await service.listenToAllPermits(filter: filter, limit: limit).first)
          .map((p) => p.id)
          .toList();

  setUp(() {
    db = FakeFirebaseFirestore();
    service = PermitService(firestore: db);
  });

  test('each equality filter and their intersection', () async {
    await seed('match');
    await seed('wrong_status', status: PermitStatus.active);
    await seed('wrong_type', type: PermitType.weekend);
    await seed('wrong_floor', floor: 3);
    await seed('wrong_room', room: '201A');

    expect(await ids(filter: const PermitFilter(status: PermitStatus.pending)),
        unorderedEquals(['match', 'wrong_type', 'wrong_floor', 'wrong_room']));
    expect(await ids(filter: const PermitFilter(type: PermitType.late)),
        unorderedEquals(['match', 'wrong_status', 'wrong_floor', 'wrong_room']));
    expect(await ids(filter: const PermitFilter(floor: 2)),
        unorderedEquals(['match', 'wrong_status', 'wrong_type', 'wrong_room']));
    expect(await ids(filter: const PermitFilter(roomNum: '201')),
        unorderedEquals(['match', 'wrong_status', 'wrong_type', 'wrong_floor']));
    expect(await ids(filter: const PermitFilter(
      status: PermitStatus.pending, type: PermitType.late,
      floor: 2, roomNum: '201',
    )), ['match']);
  });

  test('expected-time bounds are inclusive and determine order', () async {
    await seed('before', returnHour: 3);
    await seed('start', createdHour: 2, returnHour: 4);
    await seed('end', createdHour: 1, returnHour: 6);
    await seed('after', returnHour: 7);
    await seed('other_type', type: PermitType.weekend, returnHour: 5);
    final from = base.add(const Duration(hours: 4));
    final to = base.add(const Duration(hours: 6));
    expect(await ids(filter: PermitFilter(from: from, to: to,
      type: PermitType.late)), ['start', 'end']);
    expect(await ids(filter: PermitFilter(from: from)),
        ['start', 'other_type', 'end', 'after']);
    expect(await ids(filter: PermitFilter(to: to)),
        ['before', 'start', 'other_type', 'end']);
    expect(await ids(filter: PermitFilter(from: from, to: to), limit: 1),
        ['start']);
  });

  test('name substring is case-insensitive and limit applies to matches', () async {
    await seed('old_match', createdHour: 1);
    await seed('new_match', createdHour: 2);
    await seed('non_match', surname: 'Santos', createdHour: 3);
    expect(await ids(filter: const PermitFilter(searchText: '  aNa cR  '),
      limit: 1), ['new_match']);
    expect(await ids(filter: const PermitFilter(searchText: 'CRUZ')),
        ['new_match', 'old_match']);
    expect(await ids(filter: const PermitFilter(searchText: '  ')),
        ['non_match', 'new_match', 'old_match']);
  });

  test('multi-select uses OR within a field and AND across fields', () async {
    await seed('late_pending');
    await seed('overnight_active', status: PermitStatus.active,
      type: PermitType.overnight, createdHour: 1);
    await seed('weekend_pending', type: PermitType.weekend);
    await seed('late_denied', status: PermitStatus.denied);
    expect(await ids(filter: const PermitFilter(
      statusOptions: {PermitStatus.pending, PermitStatus.active},
      typeOptions: {PermitType.late, PermitType.overnight},
    )), ['overnight_active', 'late_pending']);
    expect(await ids(filter: const PermitFilter(statusOptions: {})), isEmpty);
  });

  test('student search remains scoped to owner and keeps newest first', () async {
    await seed('old', status: PermitStatus.completed);
    await seed('new', createdHour: 2, status: PermitStatus.completed);
    await seed('other_user', user: 'student2', status: PermitStatus.completed);
    await seed('different', destination: 'Oton', type: PermitType.weekend);
    Future<List<String>> search(String query) async =>
        (await service.listenToUserPermits('student1', query: query).first)
            .map((p) => p.id).toList();
    expect(await search('  LIBR '), ['new', 'old']);
    expect(await search('completed'), ['new', 'old']);
    expect(await search('weekend'), ['different']);
    expect(await search('missing'), isEmpty);
    expect(await search(' '), unorderedEquals(['old', 'new', 'different']));
  });

  test('filtered snapshot stream reacts when a document changes status', () async {
    await seed('p');
    final iterator = StreamIterator(service.listenToAllPermits(
      filter: const PermitFilter(status: PermitStatus.active),
    ));
    try {
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current, isEmpty);
      await db.collection('permits').doc('p').update({
        'permit_status': PermitStatus.active.value,
      });
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.map((p) => p.id), ['p']);
    } finally {
      await iterator.cancel();
    }
  });
}
