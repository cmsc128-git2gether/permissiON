// Package imports
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Project imports
import 'package:permission_app/errors/auth_failure.dart';
import 'package:permission_app/features/authentication/data/auth_repository.dart';
import 'package:permission_app/models/end_user_profile_model.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_request.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_summary.dart';
import 'package:permission_app/features/presentation/dormer/student_profile_screen.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/theme/app_theme.dart';

class _StubAuthRepository implements AuthRepository {
  String? updatedPhone;
  String? changedFrom;
  String? changedTo;
  bool signedOut = false;
  AuthFailure? nextError;

  @override
  Future<void> updatePhoneNum(String newPhoneNum) async {
    if (nextError != null) throw nextError!;
    updatedPhone = newPhoneNum;
  }

  @override
  Future<void> changePassword(String currentPassword, String newPassword) async {
    if (nextError != null) throw nextError!;
    changedFrom = currentPassword;
    changedTo = newPassword;
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const sampleProfile = EndUserProfileModel(
    userId: 'u1',
    surname: 'Santos',
    givenName: 'Ana',
    phoneNum: '09171234567',
    roomNum: '131',
    floor: 1,
    wing: 'LOWER_GIRLS',
  );

  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: child),
      );

  group('StudentProfileScreen', () {
    testWidgets('displays dormer details including formatted wing', (tester) async {
      final repo = _StubAuthRepository();

      await tester.pumpWidget(wrap(
        StudentProfileScreen(
          profile: sampleProfile,
          email: 'ana@up.edu.ph',
          authRepository: repo,
        ),
      ));

      expect(find.text('Ana Santos'), findsOneWidget);
      expect(find.textContaining('Room 131'), findsOneWidget);
      expect(find.textContaining('Lower Girls'), findsOneWidget);
      expect(find.text('ana@up.edu.ph'), findsOneWidget);
      expect(find.text('09171234567'), findsOneWidget);
    });

    testWidgets('opens Change Phone Number dialog and saves valid phone',
        (tester) async {
      final repo = _StubAuthRepository();

      await tester.pumpWidget(wrap(
        StudentProfileScreen(
          profile: sampleProfile,
          email: 'ana@up.edu.ph',
          authRepository: repo,
        ),
      ));

      await tester.tap(find.byKey(const Key('change_phone_tile')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('change_phone_dialog')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('change_phone_input')),
        '09991112222',
      );
      await tester.tap(find.byKey(const Key('change_phone_submit_button')));
      await tester.pumpAndSettle();

      expect(repo.updatedPhone, '09991112222');
      expect(find.text('Phone number updated.'), findsOneWidget);
    });

    testWidgets('opens Change Password dialog and validates mismatch',
        (tester) async {
      final repo = _StubAuthRepository();

      await tester.pumpWidget(wrap(
        StudentProfileScreen(
          profile: sampleProfile,
          email: 'ana@up.edu.ph',
          authRepository: repo,
        ),
      ));

      await tester.tap(find.byKey(const Key('change_password_tile')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('change_password_dialog')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('current_password_input')),
        'oldPass123',
      );
      await tester.enterText(
        find.byKey(const Key('new_password_input')),
        'newPass123',
      );
      await tester.enterText(
        find.byKey(const Key('confirm_password_input')),
        'different123',
      );
      await tester.tap(find.byKey(const Key('change_password_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('New passwords do not match.'), findsOneWidget);
      expect(repo.changedTo, isNull);
    });

    testWidgets('opens Log Out confirmation dialog before signing out',
        (tester) async {
      final repo = _StubAuthRepository();

      await tester.pumpWidget(wrap(
        StudentProfileScreen(
          profile: sampleProfile,
          email: 'ana@up.edu.ph',
          authRepository: repo,
        ),
      ));

      await tester.tap(find.byKey(const Key('logout_tile')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('logout_confirm_dialog')), findsOneWidget);
      expect(repo.signedOut, isFalse);

      await tester.tap(find.byKey(const Key('logout_confirm_button')));
      await tester.pumpAndSettle();

      expect(repo.signedOut, isTrue);
    });
  });

  group('PermitSummary with wing and duration', () {
    testWidgets('renders dormer name, floor, wing, and out-of-dorm duration',
        (tester) async {
      final req = NewPermitRequest(
        userId: 'u1',
        filer: const PermitFiler(
          surname: 'Santos',
          givenName: 'Ana',
          roomNum: '131',
          floor: 1,
          wing: 'LOWER_GIRLS',
        ),
        type: PermitType.weekend,
        purpose: 'Go home',
        destination: 'Iloilo City',
        startDate: DateTime(2026, 11, 20),
        expectedReturn: DateTime(2026, 11, 22, 23, 0),
        contactPerson: 'Maria Santos',
        contactNumber: '09171234567',
      );

      await tester.pumpWidget(wrap(PermitSummary(req)));

      expect(find.text('Ana Santos'), findsOneWidget);
      expect(find.text('Floor 1 (Room 131)'), findsOneWidget);
      expect(find.text('Lower Girls'), findsOneWidget);
      expect(find.text('2 nights'), findsOneWidget);
    });
  });
}
