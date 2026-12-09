import 'package:clock/clock.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/features/presentation/admin/room_check_controller.dart';
import 'package:permission_app/services/room_check_service.dart';
import '../../helpers/room_check_fixtures.dart';

void main() {
  late FakeFirebaseFirestore db;
  late RoomCheckService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = RoomCheckService(firestore: db);
  });

  /// Builds a controller with the clock frozen at [now] and waits for the roster.
  Future<RoomCheckController> make({DateTime? now}) async {
    final c = withClock(
      Clock.fixed(now ?? night),
      () => RoomCheckController(service: service, adminId: 'a1', night: night),
    );
    addTearDown(c.dispose);
    for (var i = 0; i < 50 && c.total == 0; i++) {
      await Future.delayed(const Duration(milliseconds: 10));
    }
    return c;
  }

  Future<Map<String, dynamic>?> mark(String userId) async =>
      (await db.collection('room_checks').doc('${dayKey}_$userId').get())
          .data();

  group('roster', () {
    test('lists residents sorted by room number, not alphabetically', () async {
      await addResident(db, 'u1', room: '10');
      await addResident(db, 'u2', room: '2');
      await addResident(db, 'u3', room: '3');
      final c = await make();
      expect(c.visible.map((r) => r.roomNum), ['2', '3', '10']);
    });

    test('total counts residents, not permit rows', () async {
      await addResident(db, 'u1');
      await addPermit(db, 'u1');
      await addPermit(db, 'u1');
      final c = await make();
      expect(c.visible.length, 2); // one row per permit
      expect(c.total, 1);
    });

    test('an In is pre-filled when the permit already has a time-in', () async {
      await addResident(db, 'u1');
      await addPermit(db, 'u1', timeIn: night);
      final c = await make();
      expect(c.presentOf(c.visible.single), isTrue);
      expect(c.answeredCount, 1);
      expect(await mark('u1'), isNull); // pre-fill writes nothing
    });
  });

  group('saving', () {
    test('setPresent writes room_checks/{date}_{userId}', () async {
      await addResident(db, 'u1');
      final c = await make();
      await c.setPresent(c.visible.single, true);
      final m = await mark('u1');
      expect(m!['user_id'], 'u1');
      expect(m['date'], dayKey);
      expect(m['present'], true);
      expect(m['has_permit'], false);
      expect(m['checked_by'], 'a1');
      expect(m['checked_at'], isNotNull);
    });

    test('a correction overwrites the same document', () async {
      await addResident(db, 'u1');
      final c = await make();
      await c.setPresent(c.visible.single, true);
      await c.setPresent(c.visible.single, false);
      expect((await mark('u1'))!['present'], false);
      expect((await db.collection('room_checks').get()).docs.length, 1);
    });

    test('has_permit reflects the row', () async {
      await addResident(db, 'u1');
      await addPermit(db, 'u1');
      final c = await make();
      await c.setPresent(c.visible.single, false);
      expect((await mark('u1'))!['has_permit'], true);
    });

    test('delinquencyCount counts only Out rows with no permit', () async {
      await addResident(db, 'u1', room: '1'); // no permit
      await addResident(db, 'u2', room: '2');
      await addPermit(db, 'u2');
      final c = await make();
      for (final r in c.visible) {
        await c.setPresent(r, false);
      }
      expect(c.delinquencyCount, 1);
    });
  });

  group('mark all', () {
    test('only touches unanswered residents', () async {
      await addResident(db, 'u1', room: '1');
      await addResident(db, 'u2', room: '2');
      await addResident(db, 'u3', room: '3');
      final c = await make();
      await c.setPresent(c.visible.first, false); // u1 already Out
      await c.markAllUnanswered(true);
      expect((await mark('u1'))!['present'], false);
      expect((await mark('u2'))!['present'], true);
      expect((await mark('u3'))!['present'], true);
    });

    test('respects the current filters', () async {
      await addResident(db, 'u1', room: '1', floor: 1);
      await addResident(db, 'u2', room: '2', floor: 2);
      await addResident(db, 'u3', room: '3', floor: 2);
      final c = await make();
      c.setFloor(2);
      await c.markAllUnanswered(true);
      expect(await mark('u1'), isNull);
      expect((await mark('u2'))!['present'], true);
      expect((await mark('u3'))!['present'], true);
    });

    test('writes once per resident even with several permit rows', () async {
      await addResident(db, 'u1');
      await addPermit(db, 'u1');
      await addPermit(db, 'u1');
      final c = await make();
      await c.markAllUnanswered(true);
      expect((await db.collection('room_checks').get()).docs.length, 1);
    });
  });

  group('filters', () {
    test('search matches name or room', () async {
      await addResident(db, 'u1', surname: 'Cruz', given: 'Dan', room: '5');
      await addResident(db, 'u2', surname: 'Lim', given: 'Carla', room: '13');
      final c = await make();
      c.setQuery('cruz');
      expect(c.visible.single.userId, 'u1');
      c.setQuery('13');
      expect(c.visible.single.userId, 'u2');
    });

    test('unanswered-only hides answered rows', () async {
      await addResident(db, 'u1', room: '1');
      await addResident(db, 'u2', room: '2');
      final c = await make();
      await c.setPresent(c.visible.first, true);
      c.setOnlyUnanswered(true);
      expect(c.visible.single.userId, 'u2');
      expect(c.unanswered.length, 1);
    });

    test('toggleSort reverses the order', () async {
      await addResident(db, 'u1', room: '1');
      await addResident(db, 'u2', room: '2');
      final c = await make();
      c.toggleSort();
      expect(c.visible.map((r) => r.roomNum), ['2', '1']);
    });
  });

  group('locking', () {
    test('is open during the night', () async {
      await addResident(db, 'u1');
      final c = await make();
      expect(c.locked, isFalse);
    });

    test('locks at the midnight cutoff and ignores writes', () async {
      await addResident(db, 'u1');
      final afterCutoff = RoomCheckService.cutoff(
        night,
      ).add(const Duration(minutes: 1));
      final c = await make(now: afterCutoff);
      expect(c.locked, isTrue);
      await c.setPresent(c.visible.single, true);
      await c.markAllUnanswered(true);
      expect(await mark('u1'), isNull);
    });
  });
}
