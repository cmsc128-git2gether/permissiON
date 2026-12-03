import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/admin/admin_permit_filter_row.dart';
import 'package:permission_app/models/data_enums.dart';

Future<void> pumpRow(
  WidgetTester tester, {
  Set<PermitStatus>? statuses,
  Set<PermitType>? types,
  ValueChanged<String>? onQuery,
  ValueChanged<Set<PermitStatus>>? onStatuses,
  ValueChanged<Set<PermitType>>? onTypes,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PermitFilterRow(
          statuses: statuses ?? PermitStatus.values.toSet(),
          types: types ?? PermitType.values.toSet(),
          onQueryChanged: onQuery ?? (_) {},
          onStatusesChanged: onStatuses ?? (_) {},
          onTypesChanged: onTypes ?? (_) {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('default summaries', (tester) async {
    await pumpRow(tester);
    expect(find.text('All status selected (6)'), findsOneWidget);
    expect(find.text('All types selected (3)'), findsOneWidget);
  });

  testWidgets('partial summary', (tester) async {
    await pumpRow(
      tester,
      statuses: {PermitStatus.pending, PermitStatus.active},
    );
    expect(find.text('2 of 6 status selected'), findsOneWidget);
  });

  testWidgets('typing in search reports the query', (tester) async {
    String? got;
    await pumpRow(tester, onQuery: (v) => got = v);
    await tester.enterText(find.byType(TextField), 'carreon');
    expect(got, 'carreon');
  });

  testWidgets('unchecking a status reports the remaining five', (tester) async {
    Set<PermitStatus>? got;
    await pumpRow(tester, onStatuses: (v) => got = v);
    await tester.tap(find.text('All status selected (6)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pending'));
    await tester.pump();
    expect(got, isNotNull);
    expect(got!.length, 5);
    expect(got!.contains(PermitStatus.pending), isFalse);
  });

  testWidgets('unchecking a type reports the remaining two', (tester) async {
    Set<PermitType>? got;
    await pumpRow(tester, onTypes: (v) => got = v);
    await tester.tap(find.text('All types selected (3)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Late'));
    await tester.pump();
    expect(got!.length, 2);
    expect(got!.contains(PermitType.late), isFalse);
  });
}
