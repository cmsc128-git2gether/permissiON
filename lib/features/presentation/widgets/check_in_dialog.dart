import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';
import 'package:permission_app/features/presentation/widgets/app_dialog.dart';

/// Shows a modal dialog prompting the student for the 6-digit admin check-in code.
/// Returns `true` if check-in succeeded, or `false`/`null` if cancelled.
Future<bool?> showCheckinCodeDialog(
  BuildContext context, {
  required PermitService service,
  required String userId,
  required String permitId,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CheckinCodeDialog(
      service: service,
      userId: userId,
      permitId: permitId,
    ),
  );
}

class _CheckinCodeDialog extends StatefulWidget {
  const _CheckinCodeDialog({
    required this.service,
    required this.userId,
    required this.permitId,
  });

  final PermitService service;
  final String userId;
  final String permitId;

  @override
  State<_CheckinCodeDialog> createState() => _CheckinCodeDialogState();
}

class _CheckinCodeDialogState extends State<_CheckinCodeDialog> {
  final _controller = TextEditingController();
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _controller.text.trim();
    if (code.length != 6) {
      setState(() => _errorText = 'Enter the 6-digit code from the guard/admin');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.service.submitCheckinCode(
        widget.userId,
        widget.permitId,
        code,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on StateError catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = 'Failed to submit code. Please try again.';
        });
      }
    }
  }

@override
Widget build(BuildContext context) {
  return AppDialog(
    key: const Key('checkin_code_dialog'),
    title: 'Check in',
    maxWidth: 400,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Enter the 6-digit code from the dorm staff.',
          style: TextStyle(color: AppColors.ink.withValues(alpha: 0.55)),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const Key('checkin_code_input'),
          controller: _controller,
          enabled: !_submitting,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: 8,
          ),
          decoration: _codeDecoration(_errorText),
          onChanged: (_) {
            if (_errorText != null) setState(() => _errorText = null);
          },
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('checkin_cancel_button'),
              onPressed:
                  _submitting ? null : () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: AppSpacing.sm),
            ElevatedButton(
              key: const Key('checkin_submit_button'),
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit'),
            ),
          ],
        ),
      ],
    ),
  );
}

  InputDecoration _codeDecoration(String? error) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: AppColors.ink),
  );
  return InputDecoration(
    hintText: '000000',
    counterText: '',
    errorText: error,
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: const BorderSide(color: AppColors.ink, width: 2),
    ),
  );
}
}
