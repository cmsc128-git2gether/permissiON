import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/widgets/check_in_dialog.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';

class FakeService extends PermitService {
  FakeService() : super(firestore: FakeFirebaseFirestore());
  final codes = <String>[];
  Object? error;
  Completer<void>? gate;

  @override
  Future<void> submitCheckinCode(
      String userId, String permitId, String code) async {
    codes.add(code);
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
  }
}

bool? result = 'unset' as dynamic;

Future<void> openDialog(WidgetTester t, FakeService s) async {
  result = null;
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: Builder(
        builder: (c) => ElevatedButton(
          onPressed: () async => result = await showCheckinCodeDialog(c,
              service: s, userId: 'u1', permitId: 'p1'),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

final input = find.byKey(const Key('checkin_code_input'));
final submit = find.byKey(const Key('checkin_submit_button'));

void main() {
  testWidgets('opens with title, field and buttons', (t) async {
    await openDialog(t, FakeService());
    expect(find.byKey(const Key('checkin_code_dialog')), findsOneWidget);
    expect(find.text('Check in'), findsOneWidget);
    expect(input, findsOneWidget);
    expect(find.byKey(const Key('checkin_cancel_button')), findsOneWidget);
  });

  testWidgets('accepts digits only, max 6', (t) async {
    await openDialog(t, FakeService());
    await t.enterText(input, '12ab34567890');
    expect(t.widget<TextField>(input).controller!.text, '123456');
  });

  testWidgets('a short code shows an error and calls nothing', (t) async {
    final s = FakeService();
    await openDialog(t, s);
    await t.enterText(input, '123');
    await t.tap(submit);
    await t.pumpAndSettle();

    expect(find.text('Enter the 6-digit code'), findsOneWidget);
    expect(s.codes, isEmpty);
  });

  testWidgets('a wrong or expired code shows the error and stays open',
      (t) async {
    final s = FakeService()..error = StateError('internal detail');
    await openDialog(t, s);
    await t.enterText(input, '123456');
    await t.tap(submit);
    await t.pumpAndSettle();

    expect(find.text('Wrong or expired code'), findsOneWidget);
    expect(find.text('internal detail'), findsNothing);
    expect(find.byKey(const Key('checkin_code_dialog')), findsOneWidget);
    expect(t.widget<ElevatedButton>(submit).onPressed, isNotNull);
  });

  testWidgets('typing clears the error', (t) async {
    final s = FakeService()..error = StateError('x');
    await openDialog(t, s);
    await t.enterText(input, '123456');
    await t.tap(submit);
    await t.pumpAndSettle();

    await t.enterText(input, '12345');
    await t.pump();
    expect(find.text('Wrong or expired code'), findsNothing);
  });

  testWidgets('other failures show a generic message', (t) async {
    final s = FakeService()..error = Exception('network');
    await openDialog(t, s);
    await t.enterText(input, '123456');
    await t.tap(submit);
    await t.pumpAndSettle();

    expect(find.text('Failed to submit code. Please try again.'), findsOneWidget);
  });

  testWidgets('success closes the dialog and returns true', (t) async {
    final s = FakeService();
    await openDialog(t, s);
    await t.enterText(input, '123456');
    await t.tap(submit);
    await t.pumpAndSettle();

    expect(s.codes, ['123456']);
    expect(find.byKey(const Key('checkin_code_dialog')), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('submit and cancel are disabled while submitting', (t) async {
    final s = FakeService()..gate = Completer<void>();
    await openDialog(t, s);
    await t.enterText(input, '123456');
    await t.tap(submit);
    await t.pump();

    expect(t.widget<ElevatedButton>(submit).onPressed, isNull);
    expect(
      t.widget<TextButton>(find.byKey(const Key('checkin_cancel_button'))).onPressed,
      isNull,
    );

    s.gate!.complete();
    await t.pumpAndSettle();
    expect(s.codes, hasLength(1));
  });

  testWidgets('cancel closes and returns false', (t) async {
    await openDialog(t, FakeService());
    await t.tap(find.byKey(const Key('checkin_cancel_button')));
    await t.pumpAndSettle();
    expect(result, isFalse);
  });
}