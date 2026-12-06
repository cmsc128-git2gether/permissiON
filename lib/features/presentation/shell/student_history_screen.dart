import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/widgets/error_state.dart';
import 'package:permission_app/features/presentation/widgets/loading_state.dart';
import 'package:permission_app/features/presentation/widgets/permit_card.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';

/// Statuses that belong in History (the dashboard shows active and pending).
const _historyStatuses = {PermitStatus.completed, PermitStatus.denied};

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
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

        if (past.isEmpty) {
          return const Center(
            key: Key('history_empty_state'),
            child: Text('No past permits yet'),
          );
        }

        return ListView.separated(
          key: const Key('history_list'),
          padding: const EdgeInsets.all(AppSpacing.md),
          itemCount: past.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (_, i) =>
              PermitCard(permit: past[i], collapsible: true),
        );
      },
    );
  }
}