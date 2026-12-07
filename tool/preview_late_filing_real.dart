import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/dormer/dormer_dashboard.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_request.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_wizard_screen.dart';
import 'package:permission_app/features/presentation/dormer/permits/start_filing.dart';
import 'package:permission_app/router/app_router.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/theme/app_theme.dart';

// Local preview only: filing a permit LATE. No Firebase, no login.
// Tap the chip in the top-right corner to change the pretend time, then
// file a permit. Times before 6:00 PM file silently; 6:00 PM and later
// open the late filing dialog.

const _userId = 'u1';
const _displayName = 'Test Name';

/// (label, hour, minute).
const _times = [
  ('12:00 PM', 12, 0),
  ('5:59 PM', 17, 59),
  ('6:00 PM', 18, 0),
  ('7:00 PM', 19, 0),
  ('11:30 PM', 23, 30), // after the 11 PM curfew: should be blocked
];

final ValueNotifier<int> _timeIndex = ValueNotifier(3); // start at 7 PM

DateTime _previewNow() {
  final t = _times[_timeIndex.value];
  return DateTime(2026, 11, 10, t.$2, t.$3);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = FakeFirebaseFirestore(); // starts empty so new permits are obvious
  final service = PermitService(firestore: db);

  final router = createRouter(
    hasPending: () => service.hasPendingPermit(_userId),
    homeBuilder: (_) => StudentHomeScreen(
      service: service,
      userId: _userId,
      displayName: _displayName,
    ),
    newPermitBuilder: (c) => PermitWizardScreen(
      userId: _userId,
      now: _previewNow,
      loadFiler: () async => const PermitFiler(
        surname: 'Name',
        givenName: 'Test',
        roomNum: '131',
        floor: 1,
        wing: "LOWER_GIRLS"
      ),
      createPermit: (request, {lateReason}) async {
        final data = {
          'user_id': request.userId,
          'surname': request.filer.surname,
          'given_name': request.filer.givenName,
          'full_name': '${request.filer.givenName} ${request.filer.surname}',
          'room_num': request.filer.roomNum,
          'floor': request.filer.floor,
          'wing': request.filer.wing,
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
          'created_at': Timestamp.fromDate(_previewNow()),
        };
        debugPrint('SAVED PERMIT: $data');
        await db.collection('permits').add(data);
      },
    ),
  );

  filingNow = _previewNow;
  runApp(MaterialApp.router(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    routerConfig: router,
    builder: (context, child) => Stack(
      children: [
        child!,
        Positioned(
          top: 0,
          right: 8,
          child: SafeArea(
            child: Material(
              color: Colors.transparent,
              child: ValueListenableBuilder<int>(
                valueListenable: _timeIndex,
                builder: (_, i, _) => ActionChip(
                  avatar: const Icon(Icons.schedule, size: 16),
                  label: Text('Now: ${_times[i].$1} (tap)'),
                  onPressed: () =>
                      _timeIndex.value = (i + 1) % _times.length,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  ));
}
