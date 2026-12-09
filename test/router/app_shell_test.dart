import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/features/presentation/dormer/shell/app_bottom_bar.dart';
import 'package:permission_app/theme/app_theme.dart';

Finder tab(String name) => find.byKey(Key('tab-$name'));

Icon iconOf(WidgetTester t, String name) =>
    t.widget<Icon>(find.descendant(of: tab(name), matching: find.byType(Icon)));

Text labelOf(WidgetTester t, String name) =>
    t.widget<Text>(find.descendant(of: tab(name), matching: find.byType(Text)));

final theme = AppTheme.light();
final primary = theme.colorScheme.primary;
final error = theme.colorScheme.error;

Future<void> pumpBar(
  WidgetTester t, {
  BottomTab selected = BottomTab.home,
  ValueChanged<BottomTab>? onSelect,
  VoidCallback? onAdd,
  bool isLate = false,
  bool isClosed = false,
}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: theme as ThemeData?,
      home: Scaffold(
        bottomNavigationBar: AppBottomBar(
          selected: selected,
          onSelect: onSelect ?? (_) {},
          onAdd: onAdd ?? () {},
          isLate: isLate,
          isClosed: isClosed,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  group('tabs', () {
    testWidgets('renders Home and History tabs with active/inactive styling',
        (t) async {
      await pumpBar(t, selected: BottomTab.home);

      expect(tab('home'), findsOneWidget);
      expect(tab('history'), findsOneWidget);

      // Home is selected
      expect(iconOf(t, 'home').icon, Icons.home);
      expect(iconOf(t, 'home').color, primary);
      expect(labelOf(t, 'home').style?.fontWeight, FontWeight.w700);

      // History is unselected
      expect(iconOf(t, 'history').icon, Icons.history);
      expect(iconOf(t, 'history').color, AppColors.ink.withValues(alpha: 0.6));
      expect(labelOf(t, 'history').style?.fontWeight, FontWeight.w500);
    });

    testWidgets('highlights History when selected', (t) async {
      await pumpBar(t, selected: BottomTab.history);

      expect(iconOf(t, 'history').color, primary);
      expect(labelOf(t, 'history').style?.fontWeight, FontWeight.w700);

      expect(iconOf(t, 'home').icon, Icons.home_outlined);
      expect(iconOf(t, 'home').color, AppColors.ink.withValues(alpha: 0.6));
    });

    testWidgets('tapping tabs invokes onSelect with the tapped tab', (t) async {
      BottomTab? tapped;
      await pumpBar(t, onSelect: (tab) => tapped = tab);

      await t.tap(tab('history'));
      await t.pumpAndSettle();
      expect(tapped, BottomTab.history);

      await t.tap(tab('home'));
      await t.pumpAndSettle();
      expect(tapped, BottomTab.home);
    });
  });

 group('"+" button', () {
    testWidgets('has an accessible tooltip, visible label, and calls onAdd',
        (t) async {
      var addCalls = 0;
      await pumpBar(t, onAdd: () => addCalls++);

      expect(find.byTooltip('File new permit'), findsOneWidget);
      expect(find.text('File new permit'), findsOneWidget);

      await t.tap(find.byKey(const Key('tab-add')));
      await t.pumpAndSettle();
      expect(addCalls, 1);
    });

    testWidgets('is disabled and grey when isClosed is true', (t) async {
      var addCalls = 0;
      await pumpBar(t, isClosed: true, onAdd: () => addCalls++);

      final fab = t.widget<Material>(find.byKey(const Key('tab-add')));
      expect(fab.color, Colors.grey.shade400);

      await t.tap(find.byKey(const Key('tab-add')));
      await t.pumpAndSettle();
      expect(addCalls, 0);
    });

    testWidgets('shows error border when isLate is true and not closed',
        (t) async {
      await pumpBar(t, isLate: true, isClosed: false);

      final fab = t.widget<Material>(find.byKey(const Key('tab-add')));
      final shape = fab.shape as CircleBorder;
      expect(shape.side.color, Colors.red);
      expect(shape.side.width, 3);
    });

    testWidgets('omits error border when both isLate and isClosed are true',
        (t) async {
      await pumpBar(t, isLate: true, isClosed: true);

      final fab = t.widget<Material>(find.byKey(const Key('tab-add')));
      final shape = fab.shape as CircleBorder;
      expect(shape.side, BorderSide.none);
    });
  });
}
