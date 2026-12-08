import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/admin/admin_permit_table.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';

PermitModel permit({
  String id = '1',
  String surname = 'Carreon',
  String givenName = 'Angel Mae',
  PermitStatus status = PermitStatus.pending,
  bool late = false,
  String? lateReason,
}) => PermitModel(
  id: id,
  userId: 'u$id',
  surname: surname,
  givenName: givenName,
  roomNum: '22',
  permitType: PermitType.weekend,
  destination: 'Oton',
  purpose: 'Go home',
  emergencyContactPerson: 'Mom',
  emergencyContactNum: '0900',
  expectedTimeIn: DateTime(2026, 11, 4),
  createdAt: DateTime(2026, 11, 3),
  permitStatus: status,
  isLateFiling: late,
  lateFilingReason: lateReason,
);

Future<void> pumpTable(WidgetTester tester, List<PermitModel> rows) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: PermitTable(rows: rows)),
    ),
  );
}

void main() {
  testWidgets('shows all column headers', (tester) async {
    await pumpTable(tester, [permit()]);
    for (final h in [
      'NAME',
      'ROOM NO.',
      'TYPE',
      'DESTINATION',
      'PURPOSE',
      'STATUS',
      'ACTION',
    ]) {
      expect(find.text(h), findsOneWidget);
    }
  });

  testWidgets('shows "Surname, Given" name', (tester) async {
    await pumpTable(tester, [permit()]);
    expect(find.text('Carreon, Angel Mae'), findsOneWidget);
  });

  testWidgets('pending gets Review, active gets Check in, others get View', (
    tester,
  ) async {
    await pumpTable(tester, [
      permit(id: '1'),
      permit(id: '2', status: PermitStatus.denied),
      permit(id: '3', status: PermitStatus.active),
    ]);
    expect(find.widgetWithText(FilledButton, 'Review'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Check in'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'View'), findsOneWidget);
  });

  testWidgets('late filing shows a ! icon with the filing time tooltip', (
    tester,
  ) async {
    await pumpTable(tester, [
      permit(id: '1', late: true, lateReason: 'Class ran long'),
      permit(id: '2', late: true),
    ]);
    expect(find.byIcon(Icons.error_outline), findsNWidgets(2));
    expect(
      find.byWidgetPredicate(
        (w) => w is Tooltip && (w.message ?? '').startsWith('Filed at'),
      ),
      findsNWidgets(2),
    );
    expect(find.text('Late filing'), findsNothing);
  });

  testWidgets('no late filing icon on normal permits', (tester) async {
    await pumpTable(tester, [permit()]);
    expect(find.byIcon(Icons.error_outline), findsNothing);
  });
}
