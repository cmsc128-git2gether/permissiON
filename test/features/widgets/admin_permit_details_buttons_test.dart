import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/widgets/admin_permit_details_buttons.dart';

void main() {
  late int approved, denied;
  late Completer<void> gate;

  setUp(() {
    approved = 0;
    denied = 0;
    gate = Completer<void>();
  });

  Future<void> pump(WidgetTester t) => t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PermitActionButtons(
          onApprove: () async {
            approved++;
            await gate.future;
          },
          onDeny: () async {
            denied++;
            await gate.future;
          },
        ),
      ),
    ),
  );

  testWidgets('starts with Deny and Approve', (t) async {
    await pump(t);
    expect(find.text('Deny'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
  });

  testWidgets('first Deny tap expands, does not submit', (t) async {
    await pump(t);
    await t.tap(find.text('Deny'));
    await t.pump();
    expect(find.text('Confirm denial'), findsOneWidget);
    expect(
      find.byIcon(Icons.chevron_left),
      findsOneWidget,
    ); // collapsed Approve
    expect(denied, 0);
  });

  testWidgets('second tap submits and shows Denying..', (t) async {
    await pump(t);
    await t.tap(find.text('Deny'));
    await t.pump();
    await t.tap(find.text('Confirm denial'));
    await t.pump();
    expect(denied, 1);
    expect(find.text('Denying..'), findsOneWidget);
    gate.complete();
    await t.pump();
    await t.pump();
    expect(find.text('Deny'), findsNothing); // resets after finishing
  });

  testWidgets('first Approve tap expands, second submits', (t) async {
    await pump(t);
    await t.tap(find.text('Approve'));
    await t.pump();
    expect(find.text('Confirm approval'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget); // collapsed Deny
    expect(approved, 0);
    await t.tap(find.text('Confirm approval'));
    await t.pump();
    expect(approved, 1);
    expect(find.text('Approving..'), findsOneWidget);
    gate.complete();
    await t.pump();
    await t.pump();
  });

  testWidgets('chevron collapses back to idle', (t) async {
    await pump(t);
    await t.tap(find.text('Approve'));
    await t.pump();
    await t.tap(find.byIcon(Icons.chevron_right));
    await t.pump();
    expect(find.text('Deny'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(approved, 0);
  });

  testWidgets('taps are ignored while busy', (t) async {
    await pump(t);
    await t.tap(find.text('Deny'));
    await t.pump();
    await t.tap(find.text('Confirm denial'));
    await t.pump();
    await t.tap(find.text('Denying..'), warnIfMissed: false);
    await t.pump();
    expect(denied, 1);
    gate.complete();
    await t.pumpAndSettle();
  });
}
