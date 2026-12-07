import 'package:material_ui/material_ui.dart';
import 'package:permission_app/theme/app_theme.dart';

enum BottomTab {
  home('Home', Icons.home_outlined, Icons.home),
  history('History', Icons.history, Icons.history);

  const BottomTab(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Home, History, with a floating "+" action button in the center.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    this.isLate = false,
    this.isClosed = false,
  });

  static const double _barHeight = 64;
  static const double _fabSize = 56;
  // How far the button sits above the top edge of the bar.
  static const double _fabLift = 24;

  final BottomTab selected;
  final ValueChanged<BottomTab> onSelect;
  final VoidCallback onAdd;
  final bool isClosed;
  final bool isLate;

  Widget _tab(BottomTab t) => Expanded(
        child: _TabItem(
          key: Key('tab-${t.name}'),
          tab: t,
          selected: t == selected,
          onTap: () => onSelect(t),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        // The bar itself. The top padding makes room for the button inside the
        // Stack's bounds; taps outside a Stack's bounds are not delivered, so
        // a button that sticks out of the Stack can't be tapped on that part.
        Padding(
          padding: const EdgeInsets.only(top: _fabLift),
          child: DecoratedBox(
          // Material's own elevation shadow falls downward, so it's barely
          // visible on a bottom bar. This one is cast upward.
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 14,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: Material(
            color: Colors.white,
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: _barHeight,
                child: Row(children: [
                  _tab(BottomTab.home),
                  // Empty slot under the floating button.
                  const Expanded(child: SizedBox.shrink()),
                  _tab(BottomTab.history),
                ]),
              ),
            ),
          ),
        )),

        // Floating action button + label, overlapping the top edge.
        Positioned(
          top: 0,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Semantics(
              button: true,
              enabled: !isClosed,
              label: isClosed ? 'Filing closed' : 'File new permit',
              excludeSemantics: true,
              child: Tooltip(
                message: isClosed ? 'Filing closed' : 'File new permit',
                child: Material(
                  key: const Key('tab-add'),
                  color: isClosed
                      ? Colors.grey.shade400
                      : theme.colorScheme.primary,
                  shape: CircleBorder(
                    side: isLate && !isClosed
                        ? BorderSide(color: theme.colorScheme.error, width: 3)
                        : BorderSide.none,
                  ),
                  elevation: isClosed ? 0 : 6,
                  shadowColor: Colors.black54,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: isClosed ? null : onAdd,
                    child: SizedBox(
                      width: _fabSize,
                      height: _fabSize,
                      child: Icon(
                        Icons.add,
                        size: 30,
                        color: theme.colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isClosed ? 'Filing closed' : 'File new permit',
              textAlign: TextAlign.center,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: isClosed
                    ? AppColors.ink.withValues(alpha: 0.45)
                    : AppColors.ink,
              ),
            ),
          ]),
        ),
      ],
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    super.key,
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final BottomTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : AppColors.ink.withValues(alpha: 0.6);

    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? tab.activeIcon : tab.icon, color: color),
              const SizedBox(height: 2),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}