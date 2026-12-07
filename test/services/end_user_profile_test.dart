import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/models/end_user_profile_model.dart';
import 'package:permission_app/services/end_user_profile_service.dart';

void main() {
  late FakeFirebaseFirestore fakeDb;
  late EndUserProfileService service;

  setUp(() {
    fakeDb = FakeFirebaseFirestore();
    service = EndUserProfileService(firestore: fakeDb);
  });

  test('getProfile returns null when document does not exist', () async {
    final result = await service.getProfile('missing_user');
    expect(result, isNull);
  });

  test('getProfile parses fields and applies defaults for missing keys', () async {
    await fakeDb.collection('end_user_profiles').doc('user_1').set({
      'surname': 'Dela Cruz',
      'given_name': 'Juan',
      // room_num, floor, and phone_num intentionally omitted
    });

    final profile = await service.getProfile('user_1');

    expect(profile, isNotNull);
    expect(profile!.userId, 'user_1');
    expect(profile.surname, 'Dela Cruz');
    expect(profile.givenName, 'Juan');
    expect(profile.roomNum, '');
    expect(profile.phoneNum, '');
    expect(profile.wing, '');
    expect(profile.floor, 1); // matches ?? 1 default
  });

  test('profile preserves floor and wing in serialization', () async {
    await fakeDb.collection('end_user_profiles').doc('wing_user').set({
      'floor': 2, 'wing': 'UPPER_GIRLS',
    });
    final profile = (await service.getProfile('wing_user'))!;
    expect(profile.floor, 2);
    expect(profile.wing, 'UPPER_GIRLS');
    expect(profile.toJson()['wing'], 'UPPER_GIRLS');
    expect(profile.toJson()['floor'], 2);
  });

  test('listenToProfile emits updates when document changes', () async {
    final stream = service.listenToProfile('user_2');
    final emissions = <EndUserProfileModel?>[];

    final sub = stream.listen(emissions.add);

    // Wait for initial null snapshot.
    await Future<void>.delayed(Duration.zero);
    expect(emissions.last, isNull);

    // Add document to trigger a snapshot update.
    await fakeDb.collection('end_user_profiles').doc('user_2').set({
      'surname': 'Reyes',
      'given_name': 'Maria',
      'room_num': '204',
      'floor': 2,
      'phone_num': '09171234567',
    });

    // Wait for the listener to process the write.
    await Future<void>.delayed(Duration.zero);

    final updated = emissions.last;
    expect(updated, isNotNull);
    expect(updated?.givenName, 'Maria');
    expect(updated?.roomNum, '204');
    expect(updated?.floor, 2);

    await sub.cancel();
  });

  group('updateContact', () {
    late MockFirebaseAuth auth;

    final original = {
      'surname': 'Reyes',
      'phone_num': '09123456789',
      'room_num': '202',
    };

    final filed = {
      'user_id': 'dormer',
      'phone_num': '09123456789',
    };

    setUp(() async {
      auth = MockFirebaseAuth(
        mockUser: MockUser(uid: 'dormer'),
        signedIn: true,
      );

      service = EndUserProfileService(
        firestore: fakeDb,
        auth: auth,
      );

      await fakeDb.collection('end_user_profiles')
          .doc('dormer').set(original);

      await fakeDb.collection('permits')
          .doc('permit1').set(filed);
    });

    test('updates phone only and preserves filed permits', () async {
      await service.updateContact(
        'dormer',
        phone_num: '09987654321',
      );

      expect(
        (await fakeDb.collection('end_user_profiles')
            .doc('dormer').get()).data(),
        {...original, 'phone_num': '09987654321'},
      );

      expect(
        (await fakeDb.collection('permits')
            .doc('permit1').get()).data(),
        filed,
      );
    });

    test('password update does not write profile or permit fields', () async {
      await service.updateContact(
        'dormer',
        password: 'newPassword123',
      );

      expect(
        (await fakeDb.collection('end_user_profiles')
            .doc('dormer').get()).data(),
        original,
      );

      expect(
        (await fakeDb.collection('permits')
            .doc('permit1').get()).data(),
        filed,
      );
    });

    test('accepts both contact fields and preserves filed permits', () async {
      await service.updateContact(
        'dormer',
        password: 'newPassword123',
        phone_num: '09987654321',
      );

      expect(
        (await fakeDb.collection('end_user_profiles')
            .doc('dormer').get()).data(),
        {...original, 'phone_num': '09987654321'},
      );

      expect(
        (await fakeDb.collection('permits')
            .doc('permit1').get()).data(),
        filed,
      );
    });

    test('rejects invalid inputs before writing', () async {
      // Reject empty and untrimmed passwords.
      for (final password in ['', ' padded', 'padded ']) {
        await expectLater(
          service.updateContact(
            'dormer',
            password: password,
            phone_num: '09987654321',
          ),
          throwsArgumentError,
        );
      }

      // Reject empty, untrimmed, and non-digit phone numbers.
      for (final phone in ['', ' 123', '123 ', '12a', '+123', '12 3']) {
        await expectLater(
          service.updateContact('dormer', phone_num: phone),
          throwsArgumentError,
        );
      }

      // Reject calls without contact fields.
      await expectLater(
        service.updateContact('dormer'),
        throwsArgumentError,
      );

      expect(
        (await fakeDb.collection('end_user_profiles')
            .doc('dormer').get()).data(),
        original,
      );

      expect(
        (await fakeDb.collection('permits')
            .doc('permit1').get()).data(),
        filed,
      );
    });

    test('rejects updates for another user', () async {
      await expectLater(
        service.updateContact('other', phone_num: '123'),
        throwsStateError,
      );
    });
  });
}