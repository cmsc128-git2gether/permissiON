import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:permission_app/models/checkin_code.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/features/presentation/widgets/countdown.dart';
import 'package:permission_app/features/presentation/widgets/info_icon.dart';

class CheckInDialog extends StatelessWidget {
  const CheckInDialog({super.key, required this.permit, required this.service});
  final PermitModel permit;
  final PermitService service;

  String _overdueText(Duration late) {
    final h = late.inHours;
    final m = late.inMinutes % 60;
    return h > 0
        ? 'Overdue by ${h}h ${m}m'
        : 'Overdue by ${late.inMinutes} min';
  }

  static final _expectedFmt = DateFormat('MMM d, h:mm a');

  String get _adminId => FirebaseAuth.instance.currentUser!.uid;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    String? message;
    try {
      await action();
    } on StateError catch (e) {
      message = e.message;
    } on FirebaseException catch (e) {
      message = e.code == 'permission-denied'
          ? 'You do not have permission to do that.'
          : 'Could not reach the server. Please try again.';
    } catch (_) {
      message = 'Something went wrong. Please try again.';
    }

    if (message != null && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Could not complete'),
          content: Text(message!),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final red = Theme.of(context).colorScheme.error;
    return StreamBuilder<CheckinCode?>(
      stream: service.listenToCheckinCode(permit.id),
      builder: (context, snap) {
        final c = snap.data;
        return Countdown(
          until: c?.expiresAt ?? DateTime.now(),
          builder: (context, left) {
            final hasCode = c != null;
            final expired = hasCode && left == Duration.zero;
            final urgent = hasCode && !expired && left.inSeconds <= 30;
            final code = c?.code ?? '';
            final lateBy = DateTime.now().difference(permit.expectedTimeIn);
            final isLate = lateBy.inMinutes >= 1;
            final shown = (!hasCode || expired || code.length != 6)
                ? '- - -   - - -'
                : '${code.substring(0, 3)} ${code.substring(3)}';

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Row(
                  'Expected time in',
                  _expectedFmt.format(permit.expectedTimeIn),
                ),
                if (isLate)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.schedule, size: 16, color: red),
                        const SizedBox(width: 4),
                        Text(
                          _overdueText(lateBy),
                          style: TextStyle(
                            color: red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border.all(),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const Text('Check-in code'),
                      Text(
                        shown,
                        style: const TextStyle(
                          fontSize: 36,
                          letterSpacing: 6,
                          fontFamily: 'monospace',
                        ),
                      ),
                      if (!hasCode)
                        const Text('No code sent yet')
                      else if (expired)
                        Text(
                          'Code expired',
                          style: TextStyle(
                            color: red,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (urgent)
                              Icon(Icons.timer_outlined, size: 16, color: red),
                            Text(
                              'Expires in ${mmss(left)}',
                              style: TextStyle(
                                color: urgent ? red : null,
                                fontSize: urgent ? 18 : 14,
                                fontWeight: urgent ? FontWeight.bold : null,
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: (!hasCode || expired)
                            ? 0
                            : left.inMilliseconds / 300000,
                        color: urgent ? red : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (!hasCode || expired)
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () => _run(
                            context,
                            () => service.generateCheckinCode(
                              _adminId,
                              permit.id,
                            ),
                          ),
                          child: Text(
                            expired
                                ? 'Generate new code'
                                : 'Send check-in code',
                          ),
                        ),
                      ),
                      InfoIcon(
                        expired
                            ? 'Makes a new 6-digit code valid for 5 minutes. The old code stops working.'
                            : 'Sends a 6-digit code to the student, valid for 5 minutes.',
                      ),
                    ],
                  ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _confirmRecord(context),
                        child: const Text('Record without code'),
                      ),
                    ),
                    const InfoIcon(
                      'Checks the student in without the code. Use only if they cannot enter it.',
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _confirmRecord(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record time in without a code?'),
        content: const Text(
          'This checks the student in without them entering the code. Use it only if the student cannot enter it.',
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Record time in'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await _run(context, () => service.recordTimeIn(permit.id, _adminId));
    }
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
