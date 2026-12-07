// Package imports
import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// Project imports
import 'package:permission_app/features/presentation/dormer/dormer_dashboard.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_request.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_wizard_screen.dart';
import 'package:permission_app/features/presentation/dormer/permits/start_filing.dart';
import 'package:permission_app/features/presentation/dormer/shell/student_history_screen.dart';
import 'package:permission_app/router/app_router.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';

/// The code the preview accepts.
final ValueNotifier<String> _validCode = ValueNotifier('123456');

/// Same as PermitService, but the check-in code is whatever the panel says.
class _PreviewService extends PermitService {
  _PreviewService(this._db) : super(firestore: _db);
  final FakeFirebaseFirestore _db;

  @override
  Future<void> submitCheckinCode(
      String userId, String permitId, String code) async {
    if (code != _validCode.value) throw StateError('Wrong or expired code');
    await _db.collection('permits').doc(permitId).update({
      'permit_status': 'COMPLETED',
      'actual_time_in': Timestamp.fromDate(_now.value),
    });
  }
}

const _userId = 'u1';

/// Presets, in Manila time: (label, hour, minute).
const _presets = [
  ('5:00 AM', 5, 0),
  ('10:00 AM', 10, 0),
  ('5:59 PM', 17, 59),
  ('6:00 PM', 18, 0),
  ('8:59 PM', 20, 59),
  ('9:00 PM', 21, 0),
  ('4:59 AM', 4, 59),
];

/// Builds a UTC instant whose Manila wall clock reads h:m,
/// so the preview works on any machine time zone.
DateTime _manila(int h, int m, {int daysAgo = 0}) =>
    DateTime.utc(2026, 11, 19 - daysAgo, h - 8, m);

final ValueNotifier<DateTime> _now = ValueNotifier(_manila(10, 0));

Map<String, dynamic> _permit(
  String status, {
  int daysAgo = 0,
  DateTime? actualTimeIn,
  String? reason,
}) {
  final created = _now.value.subtract(Duration(days: daysAgo));
  return {
    'user_id': _userId,
    'surname': 'Name',
    'given_name': 'Test',
    'full_name': 'Name, Test',
    'room_num': '131',
    'floor': 1,
    'permit_type': 'LATE',
    'destination': 'Bangs',
    'purpose': 'study',
    'emergency_contact_person': 'Contact',
    'emergency_contact_num': '0000000000',
    'expected_time_in': Timestamp.fromDate(_manila(21, 0, daysAgo: daysAgo)),
    'permit_status': status,
    'disapproval_reason': reason,
    'actual_time_in':
        actualTimeIn == null ? null : Timestamp.fromDate(actualTimeIn),
    'is_late_filing': false,
    'late_filing_reason': null,
    'created_at': Timestamp.fromDate(created),
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = FakeFirebaseFirestore();
  final service = _PreviewService(db);

  // The "+" button and the wizard both read this clock.
  filingNow = () => _now.value;

  Future<void> seed(String status, {int daysAgo = 0}) =>
      db.collection('permits').add(_permit(
            status,
            daysAgo: daysAgo,
            actualTimeIn: status == 'COMPLETED'
                ? _now.value.subtract(Duration(days: daysAgo))
                : null,
            reason: status == 'DENIED' ? 'Invalid curfew time.' : null,
          ));

  Future<void> reset() async {
    final docs = await db.collection('permits').get();
    for (final d in docs.docs) {
      await d.reference.delete();
    }
  }

  // Pre-seed permits across Today, Yesterday, and an earlier date so all
  // section headers in StudentHistoryScreen are visible immediately.
  await seed('COMPLETED', daysAgo: 0);
  await seed('DENIED', daysAgo: 1);
  await seed('COMPLETED', daysAgo: 4);

  final router = createRouter(
    initialLocation: AppRoutes.permits,
    hasPending: () => service.hasPendingPermit(_userId),
    homeBuilder: (_) => StudentHomeScreen(
      service: service,
      userId: _userId,
      displayName: 'Test Name',
    ),
    historyBuilder: (_) =>
        StudentHistoryScreen(service: service, userId: _userId),
    newPermitBuilder: (context) {
      final extra = GoRouterState.of(context).extra;
      return PermitWizardScreen(
        userId: _userId,
        now: () => _now.value,
        lateReason: extra is String ? extra : null,
        loadFiler: () async => const PermitFiler(
          surname: 'Name',
          givenName: 'Test',
          roomNum: '131',
          floor: 1,
        ),
        createPermit: (request, {lateReason}) async {
          final data = {
            'user_id': request.userId,
            'surname': request.filer.surname,
            'given_name': request.filer.givenName,
            'full_name': '${request.filer.surname}, ${request.filer.givenName}',
            'room_num': request.filer.roomNum,
            'floor': request.filer.floor,
            'permit_type': request.type.name.toUpperCase(),
            'destination': request.destination,
            'purpose': request.purpose,
            'emergency_contact_person': request.contactPerson,
            'emergency_contact_num': request.contactNumber,
            'expected_time_in': Timestamp.fromDate(request.expectedReturn),
            'permit_status': 'PENDING',
            'disapproval_reason': null,
            'actual_time_in': null,
            'is_late_filing': lateReason != null,
            'late_filing_reason': lateReason,
            'created_at': Timestamp.fromDate(_now.value),
          };
          debugPrint('SAVED PERMIT: $data');
          await db.collection('permits').add(data);
        },
      );
    },
  );

  runApp(MaterialApp.router(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    routerConfig: router,
    builder: (context, child) => Stack(children: [
      // Re-keyed and wrapped in withClock on every time change so the shell
      // and StudentHistoryScreen ("Today" / "Yesterday") stay in sync.
      ValueListenableBuilder<DateTime>(
        valueListenable: _now,
        builder: (_, now, _) => withClock(
          Clock.fixed(now),
          () => KeyedSubtree(key: ValueKey(now), child: child!),
        ),
      ),
      _ControlPanel(onSeed: seed, onReset: reset),
    ]),
  ));
}

class _ControlPanel extends StatefulWidget {
  const _ControlPanel({required this.onSeed, required this.onReset});
  final Future<void> Function(String status, {int daysAgo}) onSeed;
  final Future<void> Function() onReset;

  @override
  State<_ControlPanel> createState() => _ControlPanelState();
}

class _ControlPanelState extends State<_ControlPanel> {
  bool _open = false;
  late final TextEditingController _codeController =
      TextEditingController(text: _validCode.value);

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  String get _label {
    final m = _now.value.add(const Duration(hours: 8));
    final h = m.hour % 12 == 0 ? 12 : m.hour % 12;
    return '$h:${m.minute.toString().padLeft(2, '0')} '
        '${m.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) => Positioned(
        top: 0,
        right: 8,
        child: SafeArea(
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: ValueListenableBuilder<DateTime>(
                valueListenable: _now,
                builder: (_, _, _) => ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () => setState(() => _open = !_open),
                        child: Text(
                          'Preview clock: $_label  ${_open ? '▲' : '▼'}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                      if (_open) ...[
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, runSpacing: 4, children: [
                          for (final p in _presets)
                            ActionChip(
                              label: Text(p.$1,
                                  style: const TextStyle(fontSize: 11)),
                              onPressed: () =>
                                  _now.value = _manila(p.$2, p.$3),
                            ),
                        ]),
                        const Divider(),
                        const Text('Valid check-in code',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                        SizedBox(
                          height: 40,
                          child: TextField(
                            controller: _codeController,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                                counterText: '', isDense: true),
                            onChanged: (v) => _validCode.value = v,
                          ),
                        ),
                        Wrap(spacing: 6, runSpacing: 4, children: [
                          ActionChip(
                            label: const Text('+ Active',
                                style: TextStyle(fontSize: 11)),
                                onPressed: () => widget.onSeed('ACTIVE'),
                                                          ),
                          ActionChip(
                            label: const Text('+ Overdue',
                                style: TextStyle(fontSize: 11)),
                            onPressed: () => widget.onSeed('OVERDUE'),
                          ),
                          ActionChip(
                            label: const Text('+ Pending',
                                style: TextStyle(fontSize: 11)),
                            onPressed: () => widget.onSeed('PENDING'),
                          ),
                          ActionChip(
                            label: const Text('+ Denied (Yesterday)',
                                style: TextStyle(fontSize: 11)),
                            onPressed: () =>
                                widget.onSeed('DENIED', daysAgo: 1),
                          ),
                          ActionChip(
                            label: const Text('+ Completed (Today)',
                                style: TextStyle(fontSize: 11)),
                            onPressed: () =>
                                widget.onSeed('COMPLETED', daysAgo: 0),
                          ),
                          ActionChip(
                            label: const Text('Reset',
                                style: TextStyle(fontSize: 11)),
                            onPressed: widget.onReset,
                          ),
                        ]),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

