import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/features/presentation/widgets/admin_permit_details_buttons.dart';
import 'package:permission_app/features/presentation/widgets/status_chip.dart';
import 'package:permission_app/features/presentation/widgets/app_dialog.dart';
import 'package:permission_app/features/presentation/widgets/late_filing_indicator.dart';
import 'package:permission_app/features/presentation/widgets/info_icon.dart';

class PermitDetailsDialog extends StatelessWidget {
  const PermitDetailsDialog({
    super.key,
    required this.permit,
    this.onApprove,
    this.onDeny,
    this.onCheckIn,
  });

  final PermitModel permit;
  final Future<void> Function()? onApprove;
  final Future<void> Function()? onDeny;
  final VoidCallback? onCheckIn;

  static final _date = DateFormat('MMM d, y');
  static final _time = DateFormat('h:mm a');

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: 'Permit Details',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      permit.fullName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text('Room ${permit.roomNum}'),
                  ],
                ),
              ),
              StatusChip(permit.permitStatus),
            ],
          ),
          const SizedBox(height: 12),
          if (permit.isLateFiling) ...[
            LateFilingIndicator(
              isLateFiling: permit.isLateFiling,
              time: _time.format(permit.createdAt),
              lateFilingReasonText: permit.lateFilingReasonOrDefault,
            ),
            const SizedBox(height: 12),
          ],
          _Row('Date filed', _date.format(permit.createdAt)),
          _Row('Destination', permit.destination),
          _Row('Permit type', permit.permitType.value),
          _Row('Purpose', permit.purpose),
          _Row('Expected time in', _time.format(permit.expectedTimeIn)),
          _Row(
            'Actual time in',
            permit.actualTimeIn == null
                ? 'Not yet in'
                : _time.format(permit.actualTimeIn!),
          ),
          _Row('Contact person phone number', permit.emergencyContactNum),
          const SizedBox(height: 16),
          if (permit.permitStatus == PermitStatus.pending &&
              onApprove != null &&
              onDeny != null)
            PermitActionButtons(onApprove: onApprove!, onDeny: onDeny!)
          else if (permit.needsCheckIn && onCheckIn != null)
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: onCheckIn,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFA8486A),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'Check in student',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
                const InfoIcon(
                  'Opens a 6-digit code for the student to enter.',
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(label),
        const SizedBox(width: 6),
        const Expanded(child: _DottedLine()),
        const SizedBox(width: 6),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    ),
  );
}

class _DottedLine extends StatelessWidget {
  const _DottedLine();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: 4),
    child: CustomPaint(size: Size(double.infinity, 1), painter: _DashPainter()),
  );
}

// helper for printing out the dashed line
class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = Colors.black54
      ..strokeWidth = 1;
    for (double x = 0; x < s.width; x += 5) {
      c.drawLine(Offset(x, 0), Offset(x + 2.5, 0), p);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}
