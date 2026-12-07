// Package imports
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// Project imports
import 'package:permission_app/features/presentation/dormer/permits/start_filing.dart';
import 'package:permission_app/features/presentation/dormer/shell/app_bottom_bar.dart';
import 'package:permission_app/theme/app_theme.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    required this.hasPending,
    required this.displayName,
  });

  final StatefulNavigationShell navigationShell;
  final Future<bool> Function() hasPending;
  final String Function() displayName;

  String _firstName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Dormer';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  String _initialsFor(String raw) {
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'D';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final now = filingNow();
    final rawName = displayName();
    final firstName = _firstName(rawName);
    // Clamp index so switching to /profile (branch 3) doesn't crash BottomTab.values[index].
    final tabIndex =
        navigationShell.currentIndex.clamp(0, BottomTab.values.length - 1);
    final currentTab = BottomTab.values[tabIndex];

    return Theme(
      data: AppTheme.light(),
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 6,
            scrolledUnderElevation: 6,
            shadowColor: Colors.black.withValues(alpha: 0.25),
            titleSpacing: AppSpacing.md,
            title: Row(
              children: [
                // TODO: (replace with Image.asset)
                Icon(
                  Icons.assignment_turned_in_rounded,
                  color: Theme.of(context).colorScheme.primary,
                  size: 28,
                ),
                const Spacer(),
                InkWell(
                  key: const Key('header_profile_button'),
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => navigationShell.goBranch(3),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text.rich(
                              TextSpan(
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.ink,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'Hello, ',
                                    style: TextStyle(
                                      color:
                                          AppColors.ink.withValues(alpha: 0.65),
                                    ),
                                  ),
                                  TextSpan(
                                    text: firstName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'Edit Profile',
                              key: const Key('header_edit_profile_link'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.primary,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: Colors.grey.shade300,
                          child: Text(
                            _initialsFor(rawName),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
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
        ),
      ),
    );
  }
}
