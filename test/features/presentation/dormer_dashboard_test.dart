import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/dormer/dormer_dashboard.dart';
import 'package:permission_app/features/presentation/widgets/permit_card.dart';
import 'package:permission_app/router/app_router.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userId = 'u1';
final _filedAt = DateTime(2026, 11, 22, 17, 0);
final _expectedIn = DateTime(2026, 11, 22, 22, 0);

/// Adds one permit for [userId] with the given status ('ACTIVE', 'PENDING'...).
Future<void> addPermit(
  FakeFirebaseFirestore db,
  String id,
  String status, {
  String userId = _userId,
  DateTime? createdAt,
}) {
  return db.collection('permits').doc(id).set({
    'user_id': userId,
    'surname': 'Dela Cruz',
    'given_name': 'Juan',
    'room_num': '20',
    'permit_type': 'OVERNIGHT',
    'destination': 'Puesto, Barangay Sapa, Miagao, Iloilo',
    'purpose': 'Study',
    'emergency_contact_person': 'Maria Dela Cruz',
    'emergency_contact_num': '09191234567',
    'expected_time_in': Timestamp.fromDate(_expectedIn),
    'permit_status': status,
    'disapproval_reason': null,
    'actual_time_in': null,
    'created_at': Timestamp.fromDate(createdAt ?? _filedAt),
  });
}

/// Shows the dashboard alone (no shell). A small router is used so the
/// "File a permit" button can call context.push(AppRoutes.newPermit).
Future<void> pumpDashboard(WidgetTester t, FakeFirebaseFirestore db) async {
  // Tall screen so both sections are built and tappable.
  t.view.physicalSize = const Size(800, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);

  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: StudentHomeScreen(
            service: PermitService(firestore: db),
            userId: _userId,
            displayName: 'Dormer',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.newPermit,
        builder: (_, _) => const Scaffold(
          body: Text('new permit form', key: Key('new-permit-form')),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);

  await t.pumpWidget(
    MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
  await t.pumpAndSettle();
}

/// PermitCards inside one dashboard section.
Finder cardsIn(String sectionKey) => find.descendant(
      of: find.byKey(Key(sectionKey)),
      matching: find.byType(PermitCard),
    );

Finder heading(String text) => find.text(text, findRichText: true);

void main() {
  late FakeFirebaseFirestore db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
  });

  group('StudentHomeScreen', () {
    testWidgets('shows the page header', (t) async {
      await pumpDashboard(t, db);
      expect(find.text('Your Current Permits'), findsOneWidget);
    });

    testWidgets('pending only', (t) async {
      await addPermit(db, 'p1', 'PENDING');
      await pumpDashboard(t, db);

      expect(cardsIn('pending_permit_card'), findsOneWidget);
      expect(find.byKey(const Key('pending_empty_state')), findsNothing);
      expect(cardsIn('active_permit_card'), findsNothing);
      expect(find.byKey(const Key('active_empty_state')), findsOneWidget);
      expect(heading('Awaiting Review (1/1)'), findsOneWidget);
    });

    testWidgets('active and overdue appear in Active section', (t) async {
      await addPermit(db, 'a1', 'ACTIVE');
      await addPermit(db, 'o1', 'OVERDUE');
      await pumpDashboard(t, db);

      expect(cardsIn('active_permit_card'), findsOneWidget);
      expect(find.byKey(const Key('active_empty_state')), findsNothing);
      expect(cardsIn('pending_permit_card'), findsNothing);
      expect(find.byKey(const Key('pending_empty_state')), findsOneWidget);
      expect(heading('Active (1/1)'), findsOneWidget);
    });

    testWidgets('both active and pending', (t) async {
      await addPermit(db, 'a1', 'ACTIVE');
      await addPermit(db, 'p1', 'PENDING');
      await pumpDashboard(t, db);

      expect(cardsIn('active_permit_card'), findsOneWidget);
      expect(cardsIn('pending_permit_card'), findsOneWidget);
      expect(find.byKey(const Key('active_empty_state')), findsNothing);
      expect(find.byKey(const Key('pending_empty_state')), findsNothing);
    });

    testWidgets('a newly filed permit appears without reloading', (t) async {
      await pumpDashboard(t, db); // starts empty

      expect(cardsIn('pending_permit_card'), findsNothing);
      expect(find.byKey(const Key('pending_empty_state')), findsOneWidget);

      // Same thing the permit form does when it submits.
      await addPermit(db, 'p1', 'PENDING');
      await t.pumpAndSettle();

      expect(cardsIn('pending_permit_card'), findsOneWidget);
      expect(find.byKey(const Key('pending_empty_state')), findsNothing);
      expect(heading('Awaiting Review (1/1)'), findsOneWidget);
    });

    testWidgets('a status change on the stream moves the permit', (t) async {
      await addPermit(db, 'p1', 'PENDING');
      await pumpDashboard(t, db);

      expect(cardsIn('pending_permit_card'), findsOneWidget);
      expect(cardsIn('active_permit_card'), findsNothing);

      // Same thing an admin approval does.
      await db.collection('permits').doc('p1').update({
        'permit_status': 'ACTIVE',
      });

      await t.pumpAndSettle();

      expect(cardsIn('active_permit_card'), findsOneWidget);
      expect(cardsIn('pending_permit_card'), findsNothing);
      expect(find.byKey(const Key('pending_empty_state')), findsOneWidget);
    });

    testWidgets('counter changes to (0/1) when pending permit is denied',
        (t) async {
      final now = DateTime(2026, 11, 22, 18, 0);
      await withClock(Clock.fixed(now), () async {
        await addPermit(db, 'p1', 'PENDING', createdAt: _filedAt);
        await pumpDashboard(t, db);

        expect(heading('Awaiting Review (1/1)'), findsOneWidget);

        await db.collection('permits').doc('p1').update({
          'permit_status': 'DENIED',
          'disapproval_reason': 'Incomplete details',
          'approved_at': Timestamp.fromDate(now),
        });
        await t.pump();
        await t.pumpAndSettle();

        expect(cardsIn('pending_permit_card'), findsOneWidget);
        expect(heading('Awaiting Review (0/1)'), findsOneWidget);
        expect(find.text('Got it'), findsOneWidget);
      });
    });


    testWidgets('"I\'m back" opens the check-in code input dialog', (t) async {
      await addPermit(db, 'a1', 'ACTIVE');
      await pumpDashboard(t, db);

      await t.tap(find.text("I'm back"));
      await t.pumpAndSettle();

      final dialog = find.byKey(const Key('checkin_code_dialog'));
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(
          of: dialog,
          matching: find.byKey(const Key('checkin_code_input')),
        ),
        findsOneWidget,
      );

      // Submitting fewer than 6 digits shows the validation message.
      await t.enterText(find.byKey(const Key('checkin_code_input')), '123');
      await t.tap(find.byKey(const Key('checkin_submit_button')));
      await t.pumpAndSettle();

      expect(
        find.text('Enter the 6-digit code from the dorm staff.'),
        findsOneWidget,
      );

      // Cancel closes the dialog.
      await t.tap(find.byKey(const Key('checkin_cancel_button')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('checkin_code_dialog')), findsNothing);
    });
  });
}

