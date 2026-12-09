// Package imports
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_request.dart';

// Project imports
import 'package:permission_app/features/presentation/widgets/app_dialog.dart';
import 'package:permission_app/features/presentation/widgets/check_in_dialog.dart';
import 'package:permission_app/features/presentation/widgets/error_state.dart';
import 'package:permission_app/features/presentation/widgets/loading_state.dart';
import 'package:permission_app/features/presentation/widgets/permit_card.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';

/// Statuses shown under "Current Active Permit".
const _activeStatuses = {PermitStatus.active, PermitStatus.overdue};

/// The "(0/1)" counters in the section headings.
const _maxActive = 1;
const _maxPending = 1;

/// Max width to keep the dashboard feeling like a phone layout on wider screens.
const _maxContentWidth = 480.0;

/// Homepage for end_user (dormer) accounts.
class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({
    super.key,
    required this.service,
    required this.userId,
    required this.displayName,
  });

  final PermitService service;
  final String userId;
  final String displayName;

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  late final Stream<List<PermitModel>> _permits =
      widget.service.listenToUserPermits(widget.userId);

  /// A section that is always on screen, enclosed in a clean white
  /// container with a pink outline (no drop shadow).
  Widget _section({
    required Key key,
    required String heading,
    required int limit,
    required List<PermitModel> permits,
    required Widget empty,
    bool initiallyOpen = true,
    String? actionLabel,
    void Function(PermitModel)? onAction,
  }) {
    final headingColor = AppTheme.sectionHeading.color ?? AppColors.ink;

    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: const Color.fromARGB(31, 156, 156, 156),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color.fromARGB(255, 255, 255, 255),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: AppTheme.sectionHeading.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: headingColor,
              ),
              children: [
                TextSpan(text: heading),
                TextSpan(
                  text: ' (${permits.length}/$limit)',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w400,
                    color: headingColor,
                    shadows: const [],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (permits.isEmpty)
            empty
          else
            for (int i = 0; i < permits.length; i++) ...[
              PermitCard(
                permit: permits[i],
                collapsible: true,
                initiallyOpen: initiallyOpen,
                actionLabel: actionLabel,
                onAction:
                    onAction == null ? null : () => onAction(permits[i]),
              ),
              if (i < permits.length - 1)
                const SizedBox(height: AppSpacing.md),
            ],
        ],
      ),
    );
  }

  // Opens the check-in dialog for an active/overdue permit.
  Future<void> _openCheckIn(PermitModel p) async {
    final checkedIn = await showCheckinCodeDialog(
      context,
      service: widget.service,
      userId: widget.userId,
      permitId: p.id,
    );
    if (checkedIn == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Checked in successfully!')),
      );
    }
  }

  // Opens the confirmation dialog and cancels a pending permit.
  Future<void> _cancelPermit(PermitModel p) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        key: const Key('cancel_permit_dialog'),
        title: 'Cancel Permit',
        maxWidth: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to cancel your ${p.permitType.label.toLowerCase()} permit to ${p.destination}?',
              style: TextStyle(color: AppColors.ink.withValues(alpha: 0.75)),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const Key('cancel_permit_keep_button'),
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Keep Permit'),
                ),
                const SizedBox(width: AppSpacing.sm),
                ElevatedButton(
                  key: const Key('cancel_permit_confirm_button'),
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('Cancel Permit'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await widget.service.cancelPermit(widget.userId, p.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Permit cancelled.')),
      );
    } on StateError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not cancel permit. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return StreamBuilder<List<PermitModel>>(
      stream: _permits,
      builder: (context, snap) {
        if (snap.hasError) {
          return const ErrorState(message: 'Could not load permits');
        }
        if (!snap.hasData) return const LoadingState();

        final all = snap.data!;
        final active =
            all.where((p) => _activeStatuses.contains(p.permitStatus)).toList();
        final pending =
            all.where((p) => p.permitStatus == PermitStatus.pending).toList();

        final greeting = theme.textTheme.headlineMedium
            ?.copyWith(color: AppColors.heading);

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Text(
                  'Your Current Permits',
                  style: greeting?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _section(
                  key: const Key('active_permit_card'),
                  heading: 'Active',
                  limit: _maxActive,
                  permits: active,
                  initiallyOpen: true,
                  actionLabel: "I'm back",
                  onAction: _openCheckIn,
                  empty: const _SectionEmpty(
                    key: Key('active_empty_state'),
                    title: 'No active permit yet',
                    message: 'Accepted permits will appear here once their '
                        'scheduled time begins.',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _section(
                  key: const Key('pending_permit_card'),
                  heading: 'Pending / Reviewed',
                  limit: _maxPending,
                  permits: pending,
                  initiallyOpen: true,
                  actionLabel: 'Cancel Permit',
                  onAction: _cancelPermit,
                  empty: const _SectionEmpty(
                    key: Key('pending_empty_state'),
                    title: 'Planning to head out?',
                    message: "File a permit request using the '+' button below!",
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Empty state for one dashboard section: icon, title, and short message.
class _SectionEmpty extends StatelessWidget {
  const _SectionEmpty({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 72,
              color: AppColors.flow.withValues(alpha: 0.45),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
 ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}