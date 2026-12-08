import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/admin/admin_permit_table.dart';
import 'package:permission_app/features/presentation/widgets/permit_dialog_shell.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/models/permit_model.dart';
import '../../helpers/permit_fixtures.dart';

void main() {
  Future<void> pumpTable(WidgetTester tester, List<PermitModel> rows) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PermitTable(rows: rows)),
      ),
    );
  }

  testWidgets('table shows Review, Check in or View per status', (
    tester,
  ) async {
    await pumpTable(tester, [
      permitModel(PermitStatus.pending),
      permitModel(PermitStatus.active),
      permitModel(PermitStatus.overdue),
      permitModel(PermitStatus.completed, timeIn: DateTime.now()),
      permitModel(PermitStatus.denied),
    ]);

    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Check in'), findsNWidgets(2));
    expect(find.text('View'), findsNWidgets(2));
  });

  testWidgets('late filing shows a ! icon with the filing time tooltip', (
    tester,
  ) async {
    await pumpTable(tester, [permitModel(PermitStatus.pending, late: true)]);

    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Tooltip && (w.message ?? '').startsWith('Filed at'),
      ),
      findsOneWidget,
    );
    expect(find.text('Late filing'), findsNothing);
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(0.6)),
            child: child!,
          ),
          home: PermitDialog(
            permitId: 'p1',
            service: service,
            startCheckIn: startCheckIn,
          ),
        ),
      );
      await settle(tester);
    }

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
