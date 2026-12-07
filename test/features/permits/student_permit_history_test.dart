import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/dormer/shell/student_history_screen.dart';
import 'package:permission_app/features/presentation/widgets/permit_card.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';

Future<void> addPermit(
  FakeFirebaseFirestore db,
  String id,
  String status, {
  required DateTime createdAt,
  String userId = 'u1',
}) =>
    db.collection('permits').doc(id).set({
      'user_id': userId,
      'surname': 'Dela Cruz',
      'given_name': 'Juan',
      'room_num': '20',
      'permit_type': 'LATE',
      'destination': 'Iloilo',
      'purpose': 'Study',
      'emergency_contact_person': 'Maria',
      'emergency_contact_num': '09191234567',
      'expected_time_in': Timestamp.fromDate(DateTime(2026, 11, 22, 21)),
      'permit_status': status,
      'disapproval_reason': null,
      'actual_time_in': null,
      'created_at': Timestamp.fromDate(createdAt),
    });

Future<void> pumpHistory(WidgetTester t, FakeFirebaseFirestore db) async {
  t.view.physicalSize = const Size(800, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: StudentHistoryScreen(
        service: PermitService(firestore: db),
        userId: 'u1',
      ),
    ),
  ));
  await t.pumpAndSettle();
}

List<String> shownIds(WidgetTester t) =>
    t.widgetList<PermitCard>(find.byType(PermitCard)).map((c) => c.permit.id).toList();

void main() {
  late FakeFirebaseFirestore db;
  setUp(() => db = FakeFirebaseFirestore());

  testWidgets('empty state when there are no past permits', (t) async {
    await pumpHistory(t, db);
    expect(find.byKey(const Key('history_empty_state')), findsOneWidget);
  });

  testWidgets('shows completed and denied only', (t) async {
    final d = DateTime(2026, 11, 20, 10);
    await addPermit(db, 'done', 'COMPLETED', createdAt: d);
    await addPermit(db, 'nope', 'DENIED', createdAt: d);
    await addPermit(db, 'wait', 'PENDING', createdAt: d);
    await addPermit(db, 'live', 'ACTIVE', createdAt: d);
    await pumpHistory(t, db);

    expect(shownIds(t), unorderedEquals(['done', 'nope']));
  });

  testWidgets("does not show another student's permits", (t) async {
    await addPermit(db, 'mine', 'COMPLETED', createdAt: DateTime(2026, 11, 20));
    await addPermit(db, 'theirs', 'COMPLETED',
        createdAt: DateTime(2026, 11, 20), userId: 'u2');
    await pumpHistory(t, db);

    expect(shownIds(t), ['mine']);
  });

  testWidgets('newest first', (t) async {
    await addPermit(db, 'old', 'COMPLETED', createdAt: DateTime(2026, 11, 1));
    await addPermit(db, 'new', 'DENIED', createdAt: DateTime(2026, 11, 20));
    await addPermit(db, 'mid', 'COMPLETED', createdAt: DateTime(2026, 11, 10));
    await pumpHistory(t, db);

    expect(shownIds(t), ['new', 'mid', 'old']);
  });

  testWidgets('a permit that completes appears without reloading', (t) async {
    await addPermit(db, 'p1', 'ACTIVE', createdAt: DateTime(2026, 11, 20));
    await pumpHistory(t, db);
    expect(find.byType(PermitCard), findsNothing);

    await db.collection('permits').doc('p1').update({'permit_status': 'COMPLETED'});
    await t.pumpAndSettle();
    expect(shownIds(t), ['p1']);
  });
}