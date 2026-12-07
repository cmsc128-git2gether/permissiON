import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:clock/clock.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/services/room_check_service.dart';

void main() {
  final day = DateTime.utc(2026, 12, 1, 12);
  final end = DateTime.utc(2026, 12, 1, 16);
  late FakeFirebaseFirestore db;
  late RoomCheckService service;
  setUp(() { db = FakeFirebaseFirestore(); service = RoomCheckService(firestore: db); });
  Future<void> mark(bool present, bool hasPermit) => withClock(Clock.fixed(day),
      () => service.markPresent('admin1', 'student1', day, present: present, hasPermit: hasPermit));
  Future<int> logs() async => (await db.collection('delinquency_logs').get()).docs.length;
  final path = '2026-12-01_student1';
  Future<void> seed(bool present, bool hasPermit) => db.collection('room_checks').doc(path).set({
    'user_id': 'student1', 'date': '2026-12-01', 'present': present,
    'has_permit': hasPermit, 'checked_by': 'admin1', 'checked_at': Timestamp.fromDate(day),
  });
  test('mark overwrites same document and never changes permit', () async {
    final permit = db.collection('permits').doc('p');
    await permit.set({'permit_status': 'ACTIVE'});
    await mark(false, true);
    await mark(true, true);
    final marks = await db.collection('room_checks').get();
    expect(marks.docs.length, 1);
    expect(marks.docs.single.id, path);
    expect(marks.docs.single.data()['present'], true);
    expect((await permit.get()).data(), {'permit_status': 'ACTIVE'});
    expect(await logs(), 0);
  });
  test('no permit is flagged only after Manila (Ph time zone) midnight, once', () async {
    await seed(false, false);
    await service.sweepNoPermits(day, now: end.subtract(const Duration(seconds: 1)));
    expect(await logs(), 0);
    await service.sweepNoPermits(day, now: end);
    await service.sweepNoPermits(day, now: end);
    expect(await logs(), 1);
  });
  test('corrected Yes and permit rows are not flagged', () async {
    await seed(true, false);
    await service.sweepNoPermits(day, now: end);
    await seed(false, true);
    await service.sweepNoPermits(day, now: end);
    expect(await logs(), 0);
  });
}
