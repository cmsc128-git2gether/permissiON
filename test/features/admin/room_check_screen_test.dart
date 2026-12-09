import 'package:clock/clock.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/admin/room_check_controller.dart';
import 'package:permission_app/features/presentation/admin/room_check_screen.dart';
import 'package:permission_app/services/room_check_service.dart';
import '../../helpers/permit_fixtures.dart';
import '../../helpers/room_check_fixtures.dart';

void main() {
  late FakeFirebaseFirestore db;
  late RoomCheckService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = RoomCheckService(firestore: db);
  });

  Future<RoomCheckController> pump(WidgetTester tester, {DateTime? now}) async {
    tester.view.physicalSize = const Size(1800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = withClock(
      Clock.fixed(now ?? night),
      () => RoomCheckController(service: service, adminId: 'a1', night: night),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RoomCheckScreen(controller: c)),
      ),
    );
    await settle(tester);
    return c;
  }

  /// Unmount the screen before disposing, so no listener or timer is left over.
  Future<void> finish(WidgetTester tester, RoomCheckController c) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  }

  Future<Map<String, dynamic>?> mark(String userId) async =>
      (await db.collection('room_checks').doc('${dayKey}_$userId').get())
          .data();

  testWidgets('shows the roster and the answered count', (tester) async {
    await addResident(db, 'u1', surname: 'Cantos', given: 'Ana', room: '1');
    await addResident(db, 'u2', surname: 'Reyes', given: 'Ben', room: '2');
    final c = await pump(tester);
    expect(find.text('Cantos, Ana'), findsOneWidget);
    expect(find.text('Reyes, Ben'), findsOneWidget);
    expect(find.text('0 of 2 answered'), findsOneWidget);
    await finish(tester, c);
  });

  testWidgets('tapping In saves and shows Saved', (tester) async {
    await addResident(db, 'u1');
    await addPermit(db, 'u1');
    final c = await pump(tester);
    await tester.tap(find.text('In'));
    await settle(tester);
    expect((await mark('u1'))!['present'], true);
    expect(find.text('✓ Saved'), findsOneWidget);
    await finish(tester, c);
  });

  testWidgets('Out on a no-permit row asks first; Cancel saves nothing', (
    tester,
  ) async {
    await addResident(db, 'u1', surname: 'Cantos', given: 'Ana');
    final c = await pump(tester);

    await tester.tap(find.text('Out'));
    await settle(tester);
    expect(find.text('Mark Cantos, Ana as out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(await mark('u1'), isNull);

    await tester.tap(find.text('Out'));
    await settle(tester);
    await tester.tap(find.text('Mark as out'));
    await settle(tester);
    final m = await mark('u1');
    expect(m!['present'], false);
    expect(m['has_permit'], false);
    await finish(tester, c);
  });

  testWidgets('Mark all in marks every unanswered resident', (tester) async {
    await addResident(db, 'u1', room: '1');
    await addResident(db, 'u2', room: '2');
    final c = await pump(tester);
    await tester.tap(find.text('Mark all in'));
    await settle(tester);
    expect((await mark('u1'))!['present'], true);
    expect((await mark('u2'))!['present'], true);
    expect(find.text('2 of 2 answered'), findsOneWidget);
    await finish(tester, c);
  });

  testWidgets('Mark all out confirms with the delinquency count', (
    tester,
  ) async {
    await addResident(db, 'u1', room: '1'); // no permit
    await addResident(db, 'u2', room: '2');
    await addPermit(db, 'u2');
    final c = await pump(tester);

    await tester.tap(find.text('Mark all out'));
    await settle(tester);
    expect(find.text('Mark 2 unanswered residents as out?'), findsOneWidget);
    expect(
      find.textContaining('This will record 1 delinquency'),
      findsOneWidget,
    );
    await tester.tap(find.text('Mark 2 as out'));
    await settle(tester);
    expect((await mark('u1'))!['present'], false);
    expect((await mark('u2'))!['present'], false);
    await finish(tester, c);
  });

  testWidgets('after the cutoff it is locked and nothing can be changed', (
    tester,
  ) async {
    await addResident(db, 'u1');
    await addPermit(db, 'u1');
    final afterCutoff = RoomCheckService.cutoff(
      night,
    ).add(const Duration(minutes: 1));
    final c = await pump(tester, now: afterCutoff);

    expect(
      find.textContaining('Final count recorded at 12:00 AM'),
      findsOneWidget,
    );
    expect(find.text('Mark all in'), findsNothing);
    await tester.tap(find.text('In'));
    await settle(tester);
    expect(await mark('u1'), isNull);
    await finish(tester, c);
  });
}
