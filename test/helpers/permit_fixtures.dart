import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';

Map<String, dynamic> permitDoc({
  PermitStatus status = PermitStatus.active,
  DateTime? timeIn,
}) => {
  'user_id': 'u1',
  'surname': 'De Guzman',
  'given_name': 'Mikaela',
  'room_num': '13',
  'permit_type': PermitType.late.value,
  'destination': 'SM City',
  'purpose': 'Buy materials',
  'emergency_contact_person': 'Mom',
  'emergency_contact_num': '09124521673',
  'expected_time_in': Timestamp.fromDate(
    DateTime.now().add(const Duration(hours: 2)),
  ),
  'actual_time_in': timeIn == null ? null : Timestamp.fromDate(timeIn),
  'permit_status': status.value,
  'created_at': Timestamp.now(),
};

PermitModel permitModel(
  PermitStatus s, {
  DateTime? timeIn,
  bool late = false,
}) => PermitModel(
  id: 'p-${s.name}',
  userId: 'u1',
  surname: 'Santos',
  givenName: 'Ana',
  roomNum: '13',
  permitType: PermitType.late,
  destination: 'SM City',
  purpose: 'Buy materials',
  emergencyContactPerson: 'Mom',
  emergencyContactNum: '0912',
  expectedTimeIn: DateTime.now().add(const Duration(hours: 2)),
  actualTimeIn: timeIn,
  permitStatus: s,
  createdAt: DateTime.now(),
  isLateFiling: late,
);

/// Not pumpAndSettle: the 1s Countdown timer keeps scheduling frames.
/// runAsync lets the fake Firestore stream emit between pumps.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 100));
  }
}
