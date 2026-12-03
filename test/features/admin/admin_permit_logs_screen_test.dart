import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/admin/admin_permit_logs_screen.dart';

Future<void> addPermit(
  FakeFirebaseFirestore db, {
  required String surname,
  required String given,
  required String room,
  required String type,
  required String status,
  required DateTime createdAt,
}) => db.collection('permits').add({
  'user_id': 'u',
  'surname': surname,
  'given_name': given,
  'room_num': room,
  'permit_type': type,
  'destination': 'Oton',
  'purpose': 'Go home',
  'emergency_contact_person': 'Mom',
  'emergency_contact_num': '0900',
  'expected_time_in': Timestamp.fromDate(DateTime(2026, 11, 4)),
  'permit_status': status,
  'created_at': Timestamp.fromDate(createdAt),
  'is_late_filing': false,
});

Future<void> pumpScreen(WidgetTester tester, FakeFirebaseFirestore db) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: PermitLogsScreen(firestore: db)),
    ),
  );
  await tester.pump(); // let the stream emit
  await tester.pump();
}

// Unmount so the periodic clock timer is cancelled before the test ends.
Future<void> unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox());

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await addPermit(
      db,
      surname: 'Carreon',
      given: 'Angel Mae',
      room: '22',
      type: 'WEEKEND',
      status: 'PENDING',
      createdAt: DateTime(2026, 11, 3, 9),
    );
    await addPermit(
      db,
      surname: 'Ramos',
      given: 'Arcadia',
      room: '14',
      type: 'LATE',
      status: 'ACTIVE',
      createdAt: DateTime(2026, 11, 3, 10),
    );
    await addPermit(
      db,
      surname: 'Ong',
      given: 'Charlene',
      room: '8',
      type: 'OVERNIGHT',
      status: 'PENDING',
      createdAt: DateTime(2026, 11, 3, 11),
    );
  });

  testWidgets('shows loading, then rows', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PermitLogsScreen(firestore: db)),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump();
    await tester.pump();
    expect(find.text('Carreon, Angel Mae'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('subtitle counts only pending permits', (tester) async {
    await pumpScreen(tester, db);
    expect(
      find.textContaining('2 permits waiting for your review'),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets('newest first', (tester) async {
    await pumpScreen(tester, db);
    final ong = tester.getTopLeft(find.text('Ong, Charlene')).dy;
    final ramos = tester.getTopLeft(find.text('Ramos, Arcadia')).dy;
    final carreon = tester.getTopLeft(find.text('Carreon, Angel Mae')).dy;
    expect(ong, lessThan(ramos));
    expect(ramos, lessThan(carreon));
    await unmount(tester);
  });

  testWidgets('search filters by name', (tester) async {
    await pumpScreen(tester, db);
    await tester.enterText(find.byType(TextField), 'ramos');
    await tester.pump();
    expect(find.text('Ramos, Arcadia'), findsOneWidget);
    expect(find.text('Carreon, Angel Mae'), findsNothing);
    await unmount(tester);
  });

  testWidgets('search filters by room', (tester) async {
    await pumpScreen(tester, db);
    await tester.enterText(find.byType(TextField), '22');
    await tester.pump();
    expect(find.text('Carreon, Angel Mae'), findsOneWidget);
    expect(find.text('Ong, Charlene'), findsNothing);
    await unmount(tester);
  });

  testWidgets('status filter hides unchecked statuses', (tester) async {
    await pumpScreen(tester, db);
    await tester.tap(find.text('All status selected (6)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pending'));
    await tester.pumpAndSettle();
    expect(find.text('Ramos, Arcadia'), findsOneWidget); // ACTIVE stays
    expect(find.text('Carreon, Angel Mae'), findsNothing); // PENDING hidden
    await unmount(tester);
  });

  testWidgets('shows empty state when nothing matches', (tester) async {
    await pumpScreen(tester, db);
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    expect(find.text('No permits found.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('shows empty state with no permits at all', (tester) async {
    await pumpScreen(tester, FakeFirebaseFirestore());
    expect(find.text('No permits found.'), findsOneWidget);
    await unmount(tester);
  });
}
