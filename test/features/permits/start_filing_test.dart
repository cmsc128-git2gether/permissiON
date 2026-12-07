import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/dormer/permits/late_filing_dialog.dart';
import 'package:permission_app/features/presentation/dormer/permits/start_filing.dart';
import 'package:permission_app/router/app_router.dart';

/// A UTC instant whose Manila wall clock reads h:m.
DateTime manila(int h, int m) => DateTime.utc(2026, 11, 19, h - 8, m);

void main() {
  late DateTime Function() original;

  setUp(() => original = filingNow);
  tearDown(() => filingNow = original);

  group('rules (Manila time)', () {
    test('late filing starts at 6:00 PM', () {
      expect(isAfterFilingCutoff(manila(17, 59)), isFalse);
      expect(isAfterFilingCutoff(manila(18, 0)), isTrue);
    });

    test('filing is closed from 9:00 PM to 4:59 AM', () {
      expect(isFilingClosed(manila(20, 59)), isFalse);
      expect(isFilingClosed(manila(21, 0)), isTrue);
      expect(isFilingClosed(manila(4, 59)), isTrue);
      expect(isFilingClosed(manila(5, 0)), isFalse);
    });
  });

   group('startFiling', () {
    Object? pushedExtra;

    Future<void> pump(WidgetTester t, {bool pending = false}) async {
      pushedExtra = 'unset';
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => startFiling(
                  context,
                  hasPending: () async => pending,
                ),
                child: const Text('plus'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.newPermit,
          builder: (_, state) {
            pushedExtra = state.extra;
            return const Scaffold(body: Text('wizard', key: Key('wizard')));
          },
        ),
      ]);
      addTearDown(router.dispose);
      await t.pumpWidget(MaterialApp.router(routerConfig: router));
    }

    testWidgets('before 6 PM opens the wizard with no dialog', (t) async {
      filingNow = () => manila(10, 0);
      await pump(t);
      await t.tap(find.text('plus'));
      await t.pumpAndSettle();

      expect(find.text('Late filing'), findsNothing);
      expect(find.byKey(const Key('wizard')), findsOneWidget);
      expect(pushedExtra, isNull);
    });

    testWidgets('after 6 PM asks for a reason, then passes it on', (t) async {
      filingNow = () => manila(19, 0);
      await pump(t);
      await t.tap(find.text('plus'));
      await t.pumpAndSettle();

      expect(find.text('Late filing'), findsOneWidget);
      expect(find.byKey(const Key('wizard')), findsNothing);

      await t.enterText(find.byKey(lateReasonFieldKey), 'Class ran late');
      await t.tap(find.widgetWithText(ElevatedButton, 'Submit'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('wizard')), findsOneWidget);
      expect(pushedExtra, 'Class ran late');
    });

    testWidgets('cancelling the dialog never opens the wizard', (t) async {
      filingNow = () => manila(19, 0);
      await pump(t);
      await t.tap(find.text('plus'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('wizard')), findsNothing);
    });

    testWidgets('while closed nothing happens', (t) async {
      filingNow = () => manila(22, 0);
      await pump(t);
      await t.tap(find.text('plus'));
      await t.pumpAndSettle();

      expect(find.text('Late filing'), findsNothing);
      expect(find.byKey(const Key('wizard')), findsNothing);
    });

    testWidgets('when a pending permit exists, blocks opening the wizard',
        (t) async {
      filingNow = () => manila(10, 0);
      await pump(t, pending: true);
      await t.tap(find.text('plus'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('wizard')), findsNothing);
    });
  });
}