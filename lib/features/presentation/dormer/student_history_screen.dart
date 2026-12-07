// Package imports
import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

// Project imports
import 'package:permission_app/features/presentation/dormer/permits/permit_validators.dart';
import 'package:permission_app/features/presentation/widgets/error_state.dart';
import 'package:permission_app/features/presentation/widgets/loading_state.dart';
import 'package:permission_app/features/presentation/widgets/permit_card.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';
import 'package:permission_app/utils/format.dart' as utils;

/// Statuses that belong in History (the dashboard shows active and pending).
const _historyStatuses = {PermitStatus.completed, PermitStatus.denied};

/// Max width to keep the history view feeling like a phone layout on wider screens.
const _maxContentWidth = 480.0;

/// When the permit ended: returned time if completed, otherwise the
/// review time (denied), otherwise the filing time (cancelled, odd data).
DateTime _endedAt(PermitModel p) =>
    p.actualTimeIn ?? p.approvedAt ?? p.createdAt;

class StudentHistoryScreen extends StatefulWidget {
  const StudentHistoryScreen({
    super.key,
    required this.service,
    required this.userId,
  });

  final PermitService service;
  final String userId;

  @override
  State<StudentHistoryScreen> createState() => _StudentHistoryScreenState();
}

class _StudentHistoryScreenState extends State<StudentHistoryScreen> {
  late final Stream<List<PermitModel>> _permits =
      widget.service.listenToUserPermits(widget.userId);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headingColor = AppTheme.sectionHeading.color ?? AppColors.ink;

    return StreamBuilder<List<PermitModel>>(
      stream: _permits,
      builder: (context, snap) {
        if (snap.hasError) {
          return const ErrorState(message: 'Could not load history');
        }
        if (!snap.hasData) return const LoadingState();

        final past = snap.data!
            .where((p) => _historyStatuses.contains(p.permitStatus))
            .toList()
          ..sort((a, b) => _endedAt(b).compareTo(_endedAt(a)));

        if (past.isEmpty) {
          return const Center(
            key: Key('history_empty_state'),
            child: Text('No past permits yet'),
          );
        }

        DateTime dayOf(DateTime t) {
          final m = PermitValidators.manilaWall(t);
          return DateTime(m.year, m.month, m.day);
        }

        String label(DateTime day) {
          final n = PermitValidators.manilaWall(clock.now());
          final today = DateTime(n.year, n.month, n.day);
          final diff = today.difference(day).inDays;
          if (diff == 0) return 'Today';
          if (diff == 1) return 'Yesterday';
          return utils.formatNumericDate(day);
        }

        // Group permits by Manila calendar day in reverse chronological order.
        final groups = <(DateTime, List<PermitModel>)>[];
        for (final p in past) {
          final d = dayOf(_endedAt(p));
          if (groups.isEmpty || groups.last.$1 != d) {
            groups.add((d, [p]));
          } else {
            groups.last.$2.add(p);
          }
        }

        final titleStyle = theme.textTheme.headlineMedium
            ?.copyWith(color: AppColors.heading);

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: ListView(
              key: const Key('history_list'),
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Text(
                  'Permit History',
                  style: titleStyle?.copyWith(
                    fontWeight: FontWeight.w900,
                    shadows: [
                      Shadow(
                        offset: const Offset(0.5, 0),
                        color: titleStyle.color ?? AppColors.ink,
                      ),
                      Shadow(
                        offset: const Offset(-0.5, 0),
                        color: titleStyle.color ?? AppColors.ink,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                for (int g = 0; g < groups.length; g++) ...[
                  if (g > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                      ),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.ink.withValues(alpha: 0.15),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.xs),
                    child: Text(
                      label(groups[g].$1),
                      key: Key(
                        'history_header_${groups[g].$1.toIso8601String()}',
                      ),
                      style: AppTheme.sectionHeading.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w500,
                        shadows: [
                          Shadow(
                            offset: const Offset(0.5, 0),
                            color: headingColor,
                          ),
                          Shadow(
                            offset: const Offset(-0.5, 0),
                            color: headingColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (int i = 0; i < groups[g].$2.length; i++) ...[
                    PermitCard(
                      permit: groups[g].$2[i],
                      collapsible: true,
                    ),
                    if (i < groups[g].$2.length - 1)
                      const SizedBox(height: AppSpacing.md),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
