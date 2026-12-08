import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/admin/admin_permit_table.dart';
import 'package:permission_app/features/presentation/widgets/permit_dialog_shell.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/services/permit_service.dart';
import '../../helpers/permit_fixtures.dart';

void main() {
  testWidgets('table shows Review, Check in or View per status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PermitTable(
            rows: [
              permitModel(PermitStatus.pending),
              permitModel(PermitStatus.active),
              permitModel(PermitStatus.overdue),
              permitModel(PermitStatus.completed, timeIn: DateTime.now()),
              permitModel(PermitStatus.denied),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Check in'), findsNWidgets(2));
    expect(find.text('View'), findsNWidgets(2));
  });

  group('permit dialog', () {
    late FakeFirebaseFirestore db;
    late PermitService service;

    Future<void> pump(WidgetTester tester, {bool startCheckIn = false}) async {
      db = FakeFirebaseFirestore();
      service = PermitService(firestore: db);
      await db.collection('permits').doc('p1').set(permitDoc());
      await tester.pumpWidget(
        MaterialApp(
          home: PermitDialog(
            permitId: 'p1',
            service: service,
            startCheckIn: startCheckIn,
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('Check in opens the modal without sending a code', (
      tester,
    ) async {
      await pump(tester, startCheckIn: true);
      expect(find.text('Send check-in code'), findsOneWidget);
      expect(find.text('Record without code'), findsOneWidget);
      expect(
        (await db.collection('checkin_codes').doc('p1').get()).exists,
        isFalse,
      );
    });

    testWidgets('dialog returns to details once the permit completes', (
      tester,
    ) async {
      await pump(tester, startCheckIn: true);
      await tester.runAsync(() => service.recordTimeIn('p1', 'a1'));
      await settle(tester);
      expect(find.text('Permit Details'), findsOneWidget);
      expect(find.text('Send check-in code'), findsNothing);
    });
  });
}
