import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:permission_app/models/data_enums.dart';
import 'permit_fixtures.dart';

/// 8 PM on Dec 7, 2026 in Manila: the night being checked.
final night = DateTime.utc(2026, 12, 7, 12);
const dayKey = '2026-12-07';

Future<void> addResident(
  FakeFirebaseFirestore db,
  String id, {
  String surname = 'Cantos',
  String given = 'Ana',
  String room = '1',
  int floor = 1,
  String wing = 'A',
}) => db.collection('end_user_profiles').doc(id).set({
  'surname': surname,
  'given_name': given,
  'room_num': room,
  'floor': floor,
  'wing': wing,
});

/// An approved permit filed on [night], so the resident has a permit row.
Future<void> addPermit(
  FakeFirebaseFirestore db,
  String userId, {
  PermitStatus status = PermitStatus.active,
  DateTime? timeIn,
}) => db.collection('permits').add({
  ...permitDoc(status: status, timeIn: timeIn),
  'user_id': userId,
  'created_at': Timestamp.fromDate(night),
  'expected_time_in': Timestamp.fromDate(night.add(const Duration(hours: 2))),
});
