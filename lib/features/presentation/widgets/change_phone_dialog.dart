// Package imports
import 'package:material_ui/material_ui.dart';

// Project imports
import 'package:permission_app/errors/auth_failure.dart';
import 'package:permission_app/features/authentication/data/auth_repository.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_validators.dart';
import 'package:permission_app/features/presentation/widgets/app_dialog.dart';
import 'package:permission_app/theme/app_theme.dart';

/// Opens a modal dialog for updating the signed-in user's phone number.
/// Returns `true` if the phone number was updated.
Future<bool?> showChangePhoneDialog(
  BuildContext context, {
  required AuthRepository authRepository,
  required String currentPhone,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ChangePhoneDialog(
      authRepository: authRepository,
      currentPhone: currentPhone,
    ),
  );
}

class _ChangePhoneDialog extends StatefulWidget {
  const _ChangePhoneDialog({
    required this.authRepository,
    required this.currentPhone,
  });

  final AuthRepository authRepository;
  final String currentPhone;

  @override
  State<_ChangePhoneDialog> createState() => _ChangePhoneDialogState();
}

class _ChangePhoneDialogState extends State<_ChangePhoneDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _phoneController =
      TextEditingController(text: widget.currentPhone);
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final next = _phoneController.text.trim();
    if (next == widget.currentPhone.trim()) {
      Navigator.of(context).pop(false);
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.authRepository.updatePhoneNum(next);
      if (mounted) Navigator.of(context).pop(true);
    } on AuthFailure catch (e) {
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
          _errorText = 'Could not update phone number. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      key: const Key('change_phone_dialog'),
      title: 'Change phone number',
      maxWidth: 400,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              key: const Key('change_phone_input'),
              controller: _phoneController,
              enabled: !_submitting,
              autofocus: true,
              keyboardType: TextInputType.phone,
              validator: PermitValidators.phone,
              decoration: InputDecoration(
                labelText: 'Phone number',
                hintText: '09XXXXXXXXX',
                errorText: _errorText,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const Key('change_phone_cancel_button'),
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                ElevatedButton(
                  key: const Key('change_phone_submit_button'),
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
