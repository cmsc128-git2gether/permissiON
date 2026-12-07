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

/// When the permit ended: returned time if completed, otherwise the
/// review time (denied), otherwise the filing time (cancelled, odd data).
DateTime _endedAt(PermitModel p) => p.actualTimeIn ?? p.approvedAt ?? p.createdAt;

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

        // Flat list: a DateTime is a day header, a PermitModel is a card.
        final items = <Object>[];
        DateTime? lastDay;
        for (final p in past) {
          final d = dayOf(_endedAt(p));
          if (d != lastDay) {
            items.add(d);
            lastDay = d;
          }
          items.add(p);
        }

        return ListView.builder(
          key: const Key('history_list'),
          padding: const EdgeInsets.all(AppSpacing.md),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final item = items[i];
            if (item is DateTime) {
              return Padding(
                key: Key('history_header_${item.toIso8601String()}'),
                padding: EdgeInsets.only(
                  top: i == 0 ? 0 : AppSpacing.lg, // extra gap between days
                  bottom: AppSpacing.sm,
                ),
                child: Text(label(item), style: AppTheme.sectionHeading),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: PermitCard(permit: item as PermitModel, collapsible: true),
            );
          },
        );
      },
    );
  }
}
