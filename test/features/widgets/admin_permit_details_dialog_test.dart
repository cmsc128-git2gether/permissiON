import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/features/presentation/widgets/late_filing_indicator.dart';
import 'package:permission_app/features/presentation/widgets/admin_permit_details_dialog.dart';
import 'package:permission_app/features/presentation/widgets/status_chip.dart';

PermitModel fakePermit({
  DateTime? actualTimeIn,
  DateTime? createdAt,
  PermitStatus status = PermitStatus.pending,
  bool isLateFiling = false,
  String? lateFilingReason,
}) => PermitModel(
  id: 'abc1234',
  userId: 'u1',
  surname: 'De Guzman',
  givenName: 'Mikaela Kristen',
  roomNum: '13',
  permitType: PermitType.late,
  destination: 'SM City',
  purpose: 'Buy materials',
  emergencyContactPerson: 'Maria De Guzman',
  emergencyContactNum: '09124521673',
  expectedTimeIn: DateTime(2026, 11, 3, 22, 45),
  actualTimeIn: actualTimeIn,
  permitStatus: status,
  createdAt: createdAt ?? DateTime(2026, 11, 3, 14),
  isLateFiling: isLateFiling,
  lateFilingReason: lateFilingReason,
);

Future<void> pumpDialog(
  WidgetTester t,
  PermitModel permit, {
  Future<void> Function()? onApprove,
  Future<void> Function()? onDeny,
  VoidCallback? onCheckIn,
}) async {
  await t.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(0.6)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => showDialog(
              context: ctx,
              builder: (_) => PermitDetailsDialog(
                permit: permit,
                onApprove: onApprove,
                onDeny: onDeny,
                onCheckIn: onCheckIn,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  group('fields', () {
    testWidgets('renders every field', (t) async {
      await pumpDialog(t, fakePermit());
      expect(find.text('Permit Details'), findsOneWidget);
      expect(find.text('De Guzman, Mikaela Kristen'), findsOneWidget);
      expect(find.text('Room 13'), findsOneWidget);
      expect(find.byType(StatusChip), findsOneWidget);
      expect(find.text(PermitStatus.pending.value), findsOneWidget);
      expect(find.text('Nov 3, 2026'), findsOneWidget);
      expect(find.text('SM City'), findsOneWidget);
      expect(find.text('Buy materials'), findsOneWidget);
      expect(find.text('10:45 PM'), findsOneWidget);
      expect(find.text('09124521673'), findsOneWidget);
    });

    testWidgets('shows "Not yet in" when actualTimeIn is null', (t) async {
      await pumpDialog(t, fakePermit());
      expect(find.text('Not yet in'), findsOneWidget);
    });

    testWidgets('shows the actual time when set', (t) async {
      await pumpDialog(
        t,
        fakePermit(actualTimeIn: DateTime(2026, 11, 3, 21, 30)),
      );
      expect(find.text('9:30 PM'), findsOneWidget);
      expect(find.text('Not yet in'), findsNothing);
    });
  });

  group('late filing', () {
    testWidgets('shows indicator, filing time and reason when flagged', (
      t,
    ) async {
      await pumpDialog(
        t,
        fakePermit(
          isLateFiling: true,
          lateFilingReason: 'Class ran long',
          createdAt: DateTime(2026, 11, 3, 19, 15),
        ),
      );
      expect(find.byType(LateFilingIndicator), findsOneWidget);
      expect(find.text('Filed past deadline'), findsOneWidget);
      expect(find.text('Filed at 7:15 PM'), findsOneWidget);
      expect(find.text('Class ran long'), findsOneWidget);
    });

    testWidgets('falls back to "No reason given" when blank', (t) async {
      await pumpDialog(
        t,
        fakePermit(isLateFiling: true, lateFilingReason: '  '),
      );
      expect(find.text('No reason given'), findsOneWidget);
    });

    testWidgets('falls back to "No reason given" when null', (t) async {
      await pumpDialog(t, fakePermit(isLateFiling: true));
      expect(find.text('No reason given'), findsOneWidget);
    });

    testWidgets('no indicator when not flagged', (t) async {
      await pumpDialog(t, fakePermit());
      expect(find.byType(LateFilingIndicator), findsNothing);
      expect(
        find.text('Filed past 6PM deadline'),
        findsNothing,
      ); // ...but renders nothing
    });
  });

  group('actions', () {
    testWidgets('pending permit with callbacks shows Deny and Approve', (
      t,
    ) async {
      await pumpDialog(
        t,
        fakePermit(),
        onApprove: () async {},
        onDeny: () async {},
      );
      expect(find.text('Deny'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
    });

    testWidgets('pending permit without callbacks shows no buttons', (t) async {
      await pumpDialog(t, fakePermit());
      expect(find.text('Deny'), findsNothing);
      expect(find.text('Approve'), findsNothing);
    });

    testWidgets('active permit shows Check in student and calls back', (
      t,
    ) async {
      var called = 0;
      await pumpDialog(
        t,
        fakePermit(status: PermitStatus.active),
        onCheckIn: () => called++,
      );
      expect(find.text('Deny'), findsNothing);
      await t.tap(find.text('Check in student'));
      expect(called, 1);
    });

    testWidgets('no Check in student once a time-in exists', (t) async {
      await pumpDialog(
        t,
        fakePermit(
          status: PermitStatus.active,
          actualTimeIn: DateTime(2026, 11, 3, 21, 30),
        ),
        onCheckIn: () {},
      );
      expect(find.text('Check in student'), findsNothing);
    });
  });

  testWidgets('close button dismisses the dialog', (t) async {
    await pumpDialog(t, fakePermit());
    expect(find.byType(PermitDetailsDialog), findsOneWidget);
    await t.tap(find.byIcon(Icons.close)); // match AppDialog's icon
    await t.pumpAndSettle();
    expect(find.byType(PermitDetailsDialog), findsNothing);
  });
}
