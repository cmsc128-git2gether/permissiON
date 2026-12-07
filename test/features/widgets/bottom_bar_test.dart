import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/dormer/shell/app_bottom_bar.dart';
import 'package:permission_app/theme/app_theme.dart';

Future<void> pumpBar(
  WidgetTester t, {
  bool isLate = false,
  bool isClosed = false,
  required VoidCallback onAdd,
}) =>
    t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        bottomNavigationBar: AppBottomBar(
          selected: BottomTab.home,
          onSelect: (_) {},
          onAdd: onAdd,
          isLate: isLate,
          isClosed: isClosed,
        ),
      ),
    ));

CircleBorder addShape(WidgetTester t) =>
    t.widget<Material>(find.byKey(const Key('tab-add'))).shape as CircleBorder;

void main() {
  testWidgets('normal: no outline, tappable', (t) async {
    var taps = 0;
    await pumpBar(t, onAdd: () => taps++);

    expect(addShape(t).side, BorderSide.none);
    expect(find.text('File new permit'), findsOneWidget);

    await t.tap(find.byKey(const Key('tab-add')));
    expect(taps, 1);
  });

  testWidgets('late: red outline, still tappable', (t) async {
    var taps = 0;
    await pumpBar(t, isLate: true, onAdd: () => taps++);

    expect(addShape(t).side.width, 3);
    expect(addShape(t).side.color, isNot(Colors.transparent));

    await t.tap(find.byKey(const Key('tab-add')));
    expect(taps, 1);
  });

  testWidgets('closed: muted, labeled, and not tappable', (t) async {
    var taps = 0;
    await pumpBar(t, isClosed: true, onAdd: () => taps++);

    expect(find.text('Filing closed'), findsOneWidget);
    expect(find.text('File new permit'), findsNothing);

    await t.tap(find.byKey(const Key('tab-add')), warnIfMissed: false);
    expect(taps, 0);
  });

  testWidgets('closed wins over late (no red outline)', (t) async {
    await pumpBar(t, isLate: true, isClosed: true, onAdd: () {});
    expect(addShape(t).side, BorderSide.none);
  });
}