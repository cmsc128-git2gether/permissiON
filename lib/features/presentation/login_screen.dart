import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/authentication/data/auth_repository.dart';
import 'package:permission_app/errors/login_auth_error_messages.dart';
import 'package:permission_app/errors/login_instant_feedback.dart';
import 'package:permission_app/features/presentation/widgets/ring_text_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.authRepository, this.onSuccess});

  final AuthRepository authRepository;
  final VoidCallback? onSuccess;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>(); // lets us call validate()
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loading = false; // true while waiting for Firebase
  String? _error; // red message shown above the button
  bool _showPassword = false;

  @override
  void dispose() {
    // Free the controllers when the screen is closed
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  // LOGIN
  Future<void> _submit() async {
    if (_loading) return;
    // Run the validators
    if (!_formKey.currentState!.validate()) return;

    // Show the spinner and clear old messages
    setState(() {
      _loading = true;
      _error = null;
    });

    String? error;
    try {
      await widget.authRepository.signIn(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
    } catch (e) {
      // Catches any error, not only Firebase ones, so the app never crashes
      error = friendlyAuthError(e);
    }

    // The user may have left the screen while we waited
    if (!mounted) return;

    setState(() {
      _loading = false;
      _error = error;
    });

    if (error == null) widget.onSuccess?.call();
  }

  // TODO: replace with the real forgot password / first-time password setup.
  void _forgotPassword() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forgot password?'),
        content: const Text(
          'Password reset is not available yet. Please contact your system administrator.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // UI
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/logo_ver1.png', height: 150),
              const SizedBox(height: 16),

              // Card: keeps the form a sensible width on wide screens (Chrome)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    // Gray border; use e.g. Color(0xFFF0D9E0) for a pink tint.
                    border: Border.all(color: const Color(0xFFD0D0D6)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Sign in',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Divider(height: 24),
                      _form(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form() {
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Email field
            RingTextField(
              fieldKey: const Key('email_field'), // keys let tests find it
              label: 'Email',
              hint: 'admin@up.edu.ph',
              controller: _emailCtrl,
              validator: validateEmail,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              enabled: !_loading,
            ),
            const SizedBox(height: 16),

            // Password field, with an eye icon and "Show" inside it
            RingTextField(
              fieldKey: const Key('password_field'),
              label: 'Password',
              hint: 'Enter password',
              controller: _passwordCtrl,
              validator: validatePassword,
              obscure: !_showPassword,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              enabled: !_loading,
              suffix: TextButton.icon(
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                ),
                label: Text(_showPassword ? 'Hide' : 'Show'),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.black87,
                  minimumSize: const Size(44, 44),
                  textStyle: const TextStyle(fontSize: 14),
                  overlayColor: Colors.transparent,
                  splashFactory: NoSplash.splashFactory,
                ),
              ),
            ),

            // Error message from the failed sign in
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEF),
                    border: Border.all(color: authRed),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline, size: 20, color: authRed),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          key: const Key('error_message'),
                          style: const TextStyle(color: authRed, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),

            // Sign in button: disabled, with a spinner and words, while loading
            SizedBox(
              height: 48,
              child: ElevatedButton(
                key: const Key('login_button'),
                onPressed: _loading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: authRose,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: authRose.withValues(alpha: 0.6),
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: _loading
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text('Signing in...'),
                        ],
                      )
                    : const Text('Sign in'),
              ),
            ),
            const SizedBox(height: 8),

            // "Keep me signed in" is hidden until it is wired to persistence.
            Center(
              child: TextButton(
                onPressed: _forgotPassword,
                style:
                    TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.underline,
                      ),
                    ).copyWith(
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (s) =>
                            s.contains(WidgetState.hovered) ||
                                s.contains(WidgetState.focused)
                            ? authRoseDark
                            : authRose,
                      ),
                    ),
                child: const Text('Forgot password?'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
