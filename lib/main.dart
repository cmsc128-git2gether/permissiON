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
              builder: (_, offset, _) =>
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
// control panel for time control during demo
class _DemoPanel extends StatefulWidget {
  const _DemoPanel();

  @override
  State<_DemoPanel> createState() => _DemoPanelState();
}

class _DemoPanelState extends State<_DemoPanel> {
  bool _expanded = false;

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
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 96, right: 8),
          child: Material(
            elevation: 3,
            borderRadius: BorderRadius.circular(12),
            color: Colors.white.withValues(alpha: 0.94),
            child: ValueListenableBuilder<Duration>(
              valueListenable: _demoOffset,
              builder: (_, _, _) => AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _expanded = !_expanded),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.schedule, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              '${_label()} [${useEmulator ? 'EMU' : 'LIVE'}]',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              _expanded
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                      if (_expanded) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          alignment: WrapAlignment.end,
                          children: [
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: const Text('+1m'),
                              onPressed: () =>
                                  _add(const Duration(minutes: 1)),
                            ),
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: const Text('+3h'),
                              onPressed: () => _add(const Duration(hours: 3)),
                            ),
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: const Text('+1d'),
                              onPressed: () => _add(const Duration(days: 1)),
                            ),
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: const Text('-1d'),
                              onPressed: () => _add(const Duration(days: -1)),
                            ),
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: const Text('Reset'),
                              onPressed: () =>
                                  _demoOffset.value = Duration.zero,
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
