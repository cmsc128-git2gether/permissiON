import 'package:material_ui/material_ui.dart';

const authRose = Color(0xFFA8486A);
const authRoseDark = Color(0xFF7E3350);
const authRed = Color(0xFFB00020);
const _fieldGray = Color(0xFF9A9A9A);
const _hintGray = Color(0xFF6B616B);

/// Labeled text field: gray border, pink focus ring, red error state
/// (red border and ring, plus a message with an icon). Registers with the
/// surrounding Form, so Form.validate() runs its validator.
class RingTextField extends StatefulWidget {
  const RingTextField({
    super.key,
    required this.label,
    required this.controller,
    this.validator,
    this.hint,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.enabled = true,
    this.fieldKey,
  });

  final String label;
  final String? hint;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final bool obscure;

  /// Shown at the right edge of the field, outside the typing area.
  final Widget? suffix;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  /// Key placed on the inner TextField, so tests can enter text with it.
  final Key? fieldKey;

  @override
  State<RingTextField> createState() => _RingTextFieldState();
}

class _RingTextFieldState extends State<RingTextField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (state) {
        final hasError = state.hasError;
        final focused = _focus.hasFocus;
        final color = hasError ? authRed : (focused ? authRose : _fieldGray);
        final radius = BorderRadius.circular(8);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: radius,
                boxShadow: focused
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.22),
                          spreadRadius: 3,
                        ),
                      ]
                    : const [],
              ),
              // Drawn on top so the 1px to 2px change never shifts the text.
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: color,
                  width: (focused || hasError) ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: widget.fieldKey,
                      controller: widget.controller,
                      focusNode: _focus,
                      enabled: widget.enabled,
                      obscureText: widget.obscure,
                      keyboardType: widget.keyboardType,
                      autofillHints: widget.autofillHints,
                      textInputAction: widget.textInputAction,
                      onSubmitted: widget.onSubmitted,
                      style: const TextStyle(fontSize: 16),
                      onChanged: (_) {
                        if (hasError) state.validate(); // clears once fixed
                      },
                      decoration: InputDecoration(
                        hintText: widget.hint,
                        hintStyle: const TextStyle(
                          color: _hintGray,
                          fontSize: 15,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  if (widget.suffix != null) widget.suffix!,
                ],
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline, size: 18, color: authRed),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        state.errorText!,
                        style: const TextStyle(color: authRed, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
