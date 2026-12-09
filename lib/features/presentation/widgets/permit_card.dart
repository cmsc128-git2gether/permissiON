import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/widgets/detail_row.dart';
import 'package:permission_app/features/presentation/widgets/status_chip.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/theme/app_theme.dart';
import 'package:permission_app/utils/format.dart';
import 'package:clock/clock.dart';

// Card that shows the details of a permit, with optional student info and action button.
class PermitCard extends StatefulWidget {
  const PermitCard({
    super.key,
    required this.permit,
    this.showStudent = false,
    this.collapsible = false,
    this.initiallyOpen,
    this.actionLabel,
    this.onAction,
  });

  final PermitModel permit;
  final bool showStudent;
  final bool collapsible;
  final bool? initiallyOpen;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<PermitCard> createState() => _PermitCardState();
}

class _PermitCardState extends State<PermitCard> {
  late bool _open = widget.initiallyOpen ?? !widget.collapsible;

  @override
  Widget build(BuildContext context) {
    final p = widget.permit;
    final reason = p.lateFilingReason?.trim();
    final theme = Theme.of(context);

    // Reduced indent so permit details have more horizontal room
    const double contentIndent = 8.0;

    return Card(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.collapsible
            ? () => setState(() => _open = !_open)
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusChip(p.effectiveStatusAt(clock.now()), expanded: true),
              const SizedBox(height: AppSpacing.md),
              // Header row with chevron on left, permit type and number
              Row(
                children: [
                  if (widget.collapsible) ...[
                    Icon(
                      _open ? Icons.expand_less : Icons.expand_more,
                      size: 24,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${p.permitType.value} PERMIT  ',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          TextSpan(
                            text: '#${p.displayNumber}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              // Collapsed preview row
              if (!_open) ...[
                Padding(
                  padding: EdgeInsets.only(
                    top: AppSpacing.sm,
                    bottom: AppSpacing.xs,
                    left: widget.collapsible ? contentIndent : 0,
                  ),
                  child: DetailRow(
                    'Expected Return',
                    formatDateTime(p.expectedTimeIn),
                  ),
                ),
              ],
              if (_open) ...[
                Padding(
                  padding: EdgeInsets.only(
                    top: AppSpacing.md,
                    left: widget.collapsible ? contentIndent : 0,
                  ),
                  // Show the details of the permit in a column of DetailRow widgets
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.showStudent) ...[
                        DetailRow('Student', p.fullName),
                        DetailRow('Room', p.roomNum),
                      ],
                      DetailRow('Purpose', p.purpose),
                      DetailRow('Destination', p.destination),
                      DetailRow('Filed at', formatDateTime(p.createdAt)),
                      DetailRow(
                        'Expected Return',
                        formatDateTime(p.expectedTimeIn),
                      ),
                      if (p.isLateFiling) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer.withValues(
                              alpha: 0.45,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: theme.colorScheme.error.withValues(
                                alpha: 0.3,
                              ),
                            ),
                          ),
                          child: Text.rich(
                            TextSpan(
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                                fontWeight: FontWeight.w500,
                              ),
                              children: [
                                const TextSpan(
                                  text: 'Late filing: ',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                TextSpan(
                                  text: (reason == null || reason.isEmpty)
                                      ? 'No reason given'
                                      : reason,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Show the action button if provided
                if (widget.actionLabel != null && widget.onAction != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.lg),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: widget.onAction,
                        style: ElevatedButton.styleFrom(
                          shape: const StadiumBorder(),
                        ),
                        child: Text(widget.actionLabel!),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
