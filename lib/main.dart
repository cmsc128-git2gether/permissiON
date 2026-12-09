import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/auth_notifier.dart';
import 'package:permission_app/features/presentation/dormer/permits/start_filing.dart';
import 'package:permission_app/theme/app_theme.dart';
import 'app/router.dart';
import 'features/authentication/data/auth_repository.dart';
import 'firebase_options.dart';

const useEmulator = bool.fromEnvironment('USE_EMULATOR');
const demo = bool.fromEnvironment('DEMO');

final _demoOffset = ValueNotifier<Duration>(Duration.zero);
DateTime _demoNow() => DateTime.now().add(_demoOffset.value);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  if (useEmulator) {
    const host = '127.0.0.1';
    debugPrint('USE_EMULATOR=$useEmulator, host=$host');
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  } else {
    debugPrint('Running on LIVE Firebase (USE_EMULATOR=false)');
  }

  final authRepository = AuthRepository();
  final auth = AuthNotifier(authRepository);
  final router = createRouter(auth, authRepository);

  if (demo) {
    filingNow = _demoNow;
    // Makes every clock.now() in the app (wizard, services) follow the offset.
    withClock(Clock(_demoNow), () => runApp(MyApp(router: router)));
  } else {
    runApp(MyApp(router: router));
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.router});
  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) {
        final app = Theme(
          data: ThemeData.light(),
          child: Localizations(
            locale: const Locale('en', 'US'),
            delegates: const [
              DefaultMaterialLocalizations.delegate,
              DefaultWidgetsLocalizations.delegate,
            ],
            child: child ?? const SizedBox.shrink(),
          ),
        );
        if (!demo) return app;
        return Stack(
          children: [
            // Re-keyed on each change so the bottom bar recomputes late/closed.
            ValueListenableBuilder<Duration>(
              valueListenable: _demoOffset,
              builder: (_, offset, __) =>
                  KeyedSubtree(key: ValueKey(offset), child: app),
            ),
            const _DemoPanel(),
          ],
        );
      },
    );
  }
}

// control panel for time control during demo
class _DemoPanel extends StatelessWidget {
  const _DemoPanel();

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _label() {
    final m = _demoNow().toUtc().add(const Duration(hours: 8));
    final mon = _months[m.month - 1];
    final day = _days[m.weekday - 1];
    final h = m.hour % 12 == 0 ? 12 : m.hour % 12;
    return '$mon ${m.day} ($day) $h:${m.minute.toString().padLeft(2, '0')} ${m.hour >= 12 ? 'PM' : 'AM'}';
  }

  void _add(Duration d) => _demoOffset.value += d;

  @override
  Widget build(BuildContext context) => Positioned(
        bottom: 90,
        left: 8,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: ValueListenableBuilder<Duration>(
              valueListenable: _demoOffset,
              builder: (_, __, ___) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_label()} [${useEmulator ? 'EMU' : 'LIVE'}]',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      ActionChip(
                        label: const Text('+1m'),
                        onPressed: () => _add(const Duration(minutes: 1)),
                      ),
                      ActionChip(
                        label: const Text('+3h'),
                        onPressed: () => _add(const Duration(hours: 3)),
                      ),
                      ActionChip(
                        label: const Text('+1d'),
                        onPressed: () => _add(const Duration(days: 1)),
                      ),
                      ActionChip(
                        label: const Text('-1d'),
                        onPressed: () => _add(const Duration(days: -1)),
                      ),
                      ActionChip(
                        label: const Text('Reset'),
                        onPressed: () => _demoOffset.value = Duration.zero,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}


