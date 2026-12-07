import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/dormer/permits/start_filing.dart';
import 'package:permission_app/features/presentation/dormer/shell/app_bottom_bar.dart';
import 'package:permission_app/theme/app_theme.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    required this.hasPending,
  });

  final StatefulNavigationShell navigationShell;
  final Future<bool> Function() hasPending;

  @override
  Widget build(BuildContext context) {
    final now = filingNow();
    final currentTab = BottomTab.values[navigationShell.currentIndex];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          currentTab.label,
          style: const TextStyle(
            color: AppColors.ink,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        scrolledUnderElevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.35),
      ),
      body: navigationShell,
      bottomNavigationBar: AppBottomBar(
        selected: currentTab,
        onSelect: (tab) => navigationShell.goBranch(
          tab.index,
          initialLocation: tab.index == navigationShell.currentIndex,
        ),
        onAdd: () => startFiling(context, hasPending: hasPending),
        isLate: isAfterFilingCutoff(now),
        isClosed: isFilingClosed(now),
      ),
    );
  }
}
