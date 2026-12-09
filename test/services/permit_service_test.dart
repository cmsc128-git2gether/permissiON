import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/utils/firestore_utils.dart';
import 'package:clock/clock.dart';
import 'package:mocktail/mocktail.dart';
import 'package:permission_app/models/checkin_code.dart';

// ignore_for_file: subtype_of_sealed_class
// Mocks used to make `permits/{id}.update()` fail like a rules denial.
// FakeFirebaseFirestore does not enforce security rules, so the real
// permission-denied behaviour is covered by the emulator rules tests instead.
class _MockFirestore extends Mock implements FirebaseFirestore {}

class _MockCollection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockDoc extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

void main() {
  setUpAll(() {
    // mocktail needs a fallback value for any() on a Map argument
    registerFallbackValue(<Object, Object?>{});
  });
  late FakeFirebaseFirestore db;
  late PermitService permitService;

  PermitModel createMockPermit({
    required String id,
    required String userId,
    PermitStatus status = PermitStatus.pending,
    PermitType type = PermitType.late,
  }) {
    return PermitModel(
      id: id,
      userId: userId,
      surname: 'Name',
      givenName: 'Test',
      roomNum: '131',
      permitType: type,
      destination: 'Bangs',
      purpose: 'study',
      emergencyContactPerson: 'Test Contact',
      emergencyContactNum: '0000000000',
      expectedTimeIn: DateTime.now().add(const Duration(hours: 3)),
      permitStatus: status,
      createdAt: DateTime.now(),
    );
  }

  setUp(() {
    db = FakeFirebaseFirestore();
    permitService = PermitService(firestore: db);
  });

  group('PermitService: isAfterFilingCutoff', () {
    test('false before 6 PM Manila, true at and after', () {
      // 17:59 Manila = 09:59 UTC
      expect(
        PermitService.isAfterFilingCutoff(DateTime.utc(2026, 11, 10, 9, 59)),
        isFalse,
      );
      // 18:00 Manila = 10:00 UTC
      expect(
        PermitService.isAfterFilingCutoff(DateTime.utc(2026, 11, 10, 10)),
        isTrue,
      );
    });
  });

  group('PermitService: createPermit', () {
    test(
      'creates a permit document with initialized and defaulted fields for a user',
      () async {
        final inputPermit = createMockPermit(
          id: '',
          userId: 'user_123',
          status: PermitStatus.active,
        );

        final generatedId = await permitService.createPermit(inputPermit);

        expect(generatedId, isNotEmpty);

        final docSnap = await db.collection('permits').doc(generatedId).get();
        final data = docSnap.data()!;

        expect(data['user_id'], 'user_123');
        expect(data['permit_status'], PermitStatus.pending.value);
        expect(data['actual_time_in'], isNull);
        expect(data['disapproval_reason'], isNull);
        expect(data['permit_type'], PermitType.late.value);
        expect(data['approved_by'], isNull);
        expect(data['approved_at'], isNull);
        expect(data['created_at'], isNotNull);
        expect(data['qr_id'], isNull);
      },
    );
  });

  group('PermitService: listenToPermit', () {
    test(
      'emits null for a missing doc, the mapped permit, and again on a status change',
      () async {
        const permitId = 'p_stream_1';
        final stream = permitService.listenToPermit(permitId);

        final futureExpectations = expectLater(
          stream,
          emitsInOrder([
            isNull,
            isA<PermitModel>()
                .having((p) => p.id, 'id', permitId)
                .having((p) => p.permitStatus, 'status', PermitStatus.pending),
            isA<PermitModel>()
                .having((p) => p.id, 'id', permitId)
                .having((p) => p.permitStatus, 'status', PermitStatus.active),
          ]),
        );

        await Future.delayed(Duration.zero);

        final mockPermit = createMockPermit(
          id: permitId,
          userId: 'user_123',
          status: PermitStatus.pending,
        );
        await db
            .collection('permits')
            .doc(permitId)
            .set(mockPermit.toFirestore());

        await Future.delayed(Duration.zero);

        await db.collection('permits').doc(permitId).update({
          'permit_status': PermitStatus.active.value,
        });

        await futureExpectations;
      },
    );
  });

  group('PermitService: listenToUserPermits function', () {
    test(
      'streams lists matching the target userId sorted descending by created_at',
      () async {
        const targetUser = 'user_abc';
        final baseTime = DateTime(2026, 10, 25, 12, 0);

        final olderPermit = createMockPermit(id: 'p1', userId: targetUser);
        final newerPermit = createMockPermit(id: 'p2', userId: targetUser);
        final separateUserPermit = createMockPermit(
          id: 'p3',
          userId: 'user_xyz',
        );

        await db
            .collection('permits')
            .doc('p1')
            .set(
              olderPermit.toFirestore()
                ..['created_at'] = Timestamp.fromDate(baseTime),
            );
        await db
            .collection('permits')
            .doc('p2')
            .set(
              newerPermit.toFirestore()
                ..['created_at'] = Timestamp.fromDate(
                  baseTime.add(const Duration(hours: 1)),
                ),
            );
        await db
            .collection('permits')
            .doc('p3')
            .set(
              separateUserPermit.toFirestore()
                ..['created_at'] = Timestamp.fromDate(baseTime),
            );

        final stream = permitService.listenToUserPermits(targetUser);

        await expectLater(
          stream,
          emits([
            isA<PermitModel>().having((p) => p.id, 'id', 'p2'),
            isA<PermitModel>().having((p) => p.id, 'id', 'p1'),
          ]),
        );
      },
    );
  });

  group('PermitService: updatePermitStatus (fail-fast checks)', () {
    test(
      'throws ArgumentError if disapproval reason is provided when status is not denied',
      () {
        expect(
          () => permitService.updatePermitStatus(
            'admin_1',
            'p1',
            PermitStatus.active.value,
            disapprovalReason: 'Looks good',
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'throws ArgumentError if passing status literals that are not strictly active or denied values',
      () {
        expect(
          () => permitService.updatePermitStatus(
            'admin_1',
            'p1',
            PermitStatus.pending.value,
          ),
          throwsArgumentError,
        );
      },
    );
  });

  group('PermitService - updatePermitStatus (Database Transaction Rules)', () {
    test(
      'throws StateError when attempting to update a non-existent permit ID token',
      () async {
        expect(
          () => permitService.updatePermitStatus(
            'admin_1',
            'missing_id',
            PermitStatus.active.value,
          ),
          throwsStateError,
        );
      },
    );

    test(
      'throws StateError when the permit existing state is already reviewed (not pending)',
      () async {
        final activePermit = createMockPermit(
          id: 'p_active',
          userId: 'u1',
          status: PermitStatus.active,
        );
        await db
            .collection('permits')
            .doc('p_active')
            .set(activePermit.toFirestore());

        expect(
          () => permitService.updatePermitStatus(
            'admin_1',
            'p_active',
            PermitStatus.active.value,
          ),
          throwsStateError,
        );
      },
    );

    test(
      'successfully marks pending permit to active within active transaction constraints',
      () async {
        final pendingPermit = createMockPermit(
          id: 'p_ok',
          userId: 'u1',
          status: PermitStatus.pending,
        );
        await db
            .collection('permits')
            .doc('p_ok')
            .set(pendingPermit.toFirestore());

        await permitService.updatePermitStatus(
          'admin_1',
          'p_ok',
          PermitStatus.active.value,
        );

        final snapshot = await db.collection('permits').doc('p_ok').get();
        final data = snapshot.data()!;

        expect(data['permit_status'], PermitStatus.active.value);
        expect(data['approved_by'], 'admin_1');
        expect(data['approved_at'], isNotNull);
        expect(data['disapproval_reason'], isNull);
      },
    );

    test(
      'successfully stamps denial state accompanied by reason string to firestore',
      () async {
        final pendingPermit = createMockPermit(
          id: 'p_bad',
          userId: 'u1',
          status: PermitStatus.pending,
        );
        await db
            .collection('permits')
            .doc('p_bad')
            .set(pendingPermit.toFirestore());

        await permitService.updatePermitStatus(
          'admin_1',
          'p_bad',
          PermitStatus.denied.value,
          disapprovalReason: 'Invalid curfew time.',
        );

        final snapshot = await db.collection('permits').doc('p_bad').get();
        final data = snapshot.data()!;

        expect(data['permit_status'], PermitStatus.denied.value);
        expect(data['approved_by'], isNull);
        expect(data['approved_at'], isNull);
        expect(data['disapproval_reason'], 'Invalid curfew time.');
      },
    );

    test('denial without a reason is allowed', () async {
      final p = createMockPermit(
        id: 'p_nr',
        userId: 'u1',
        status: PermitStatus.pending,
      );
      await db.collection('permits').doc('p_nr').set(p.toFirestore());

      await permitService.updatePermitStatus(
        'admin_1',
        'p_nr',
        PermitStatus.denied.value,
      );

      final data = (await db.collection('permits').doc('p_nr').get()).data()!;
      expect(data['permit_status'], PermitStatus.denied.value);
      expect(data['disapproval_reason'], isNull);
    });

    test(
      'approve is blocked when the student already has an active permit',
      () async {
        await db
            .collection('permits')
            .doc('p_new')
            .set(
              createMockPermit(
                id: 'p_new',
                userId: 'u1',
                status: PermitStatus.pending,
              ).toFirestore(),
            );
        await db
            .collection('permits')
            .doc('p_cur')
            .set(
              createMockPermit(
                id: 'p_cur',
                userId: 'u1',
                status: PermitStatus.active,
              ).toFirestore(),
            );

        await expectLater(
          permitService.updatePermitStatus(
            'admin_1',
            'p_new',
            PermitStatus.active.value,
          ),
          throwsStateError,
        );
        final data = (await db.collection('permits').doc('p_new').get())
            .data()!;
        expect(data['permit_status'], PermitStatus.pending.value);
      },
    );
  });

  group('PermitService - cancelPermit', () {
    const ownerId = 'user_123';
    const otherId = 'user_999';

    Future<void> seedPermit(
      String id, {
      PermitStatus status = PermitStatus.pending,
      String userId = ownerId,
    }) async {
      final permit = createMockPermit(id: id, userId: userId, status: status);
      await db.collection('permits').doc(id).set(permit.toFirestore());
    }

    Future<Map<String, dynamic>> load(String id) async =>
        (await db.collection('permits').doc(id).get()).data()!;

    //=== success ===
    test('owner cancels a PENDING permit', () async {
      await seedPermit('p1', status: PermitStatus.pending);

      await permitService.cancelPermit(ownerId, 'p1');

      expect((await load('p1'))['permit_status'], 'CANCELLED');
    });

    test('cancelling changes only permit_status and cancelled_by', () async {
      await seedPermit('p1');
      final before = await load('p1');

      await permitService.cancelPermit(ownerId, 'p1');

      final after = await load('p1');
      final changed = after.keys.where((k) => before[k] != after[k]).toSet();
      expect(changed, {'permit_status', 'cancelled_by'});
      expect(after['cancelled_by'], ownerId);
    });

    test('admin cancels a PENDING permit', () async {
      await seedPermit('p1');
      final before = await load('p1');

      await permitService.cancelPermit('admin_1', 'p1', isAdmin: true);

      final after = await load('p1');
      expect(after['user_id'], before['user_id']);
      expect(after['permit_type'], before['permit_type']);
      final data = await load('p1');
      expect(data['permit_status'], 'CANCELLED');
      expect(data['cancelled_by'], 'admin_1');
    });

    test('admin cannot cancel an ACTIVE permit', () async {
      await seedPermit('p1', status: PermitStatus.active);

      await expectLater(
        permitService.cancelPermit('admin_1', 'p1', isAdmin: true),
        throwsStateError,
      );

      expect((await load('p1'))['permit_status'], 'ACTIVE');
    });

    test('owner cannot cancel an ACTIVE permit', () async {
      await seedPermit('p1', status: PermitStatus.active);

      await expectLater(
        permitService.cancelPermit(ownerId, 'p1'),
        throwsStateError,
      );

      expect((await load('p1'))['permit_status'], 'ACTIVE');
    });

    //=== StateError cases ===
    test('throws StateError for a missing permit', () async {
      await expectLater(
        permitService.cancelPermit(ownerId, 'does_not_exist'),
        throwsStateError,
      );
    });

    test('throws StateError when the permit belongs to another user', () async {
      await seedPermit('p1', status: PermitStatus.pending);

      await expectLater(
        permitService.cancelPermit(otherId, 'p1'),
        throwsStateError,
      );

      // and nothing was changed
      expect((await load('p1'))['permit_status'], 'PENDING');
    });

    for (final status in [
      PermitStatus.completed,
      PermitStatus.cancelled,
      PermitStatus.denied,
      PermitStatus.overdue,
    ]) {
      test('throws StateError for a ${status.value} permit', () async {
        await seedPermit('p1', status: status);

        await expectLater(
          permitService.cancelPermit(ownerId, 'p1'),
          throwsStateError,
        );

        expect((await load('p1'))['permit_status'], status.value); // unchanged
      });
    }
  });

  group('PermitService - listenToPendingPermits', () {
    final base = DateTime(2026, 10, 30, 8, 0);

    Future<void> seed(
      String id,
      PermitStatus status, {
      String userId = 'user_123',
      DateTime? createdAt,
    }) async {
      final permit = createMockPermit(id: id, userId: userId, status: status);
      await db.collection('permits').doc(id).set({
        ...permit.toFirestore(),
        'created_at': Timestamp.fromDate(createdAt ?? base),
      });
    }

    test('emits only PENDING permits', () async {
      await seed('p1', PermitStatus.pending);
      await seed('p2', PermitStatus.active);
      await seed('p3', PermitStatus.pending);
      await seed('p4', PermitStatus.cancelled);

      final list = await permitService.listenToPendingPermits().first;

      expect(list.map((p) => p.id), unorderedEquals(['p1', 'p3']));
    });

    test('emits an empty list when nothing is pending', () async {
      await seed('p1', PermitStatus.completed);

      final list = await permitService.listenToPendingPermits().first;

      expect(list, isEmpty);
    });

    test('includes pending permits from all users', () async {
      await seed('p1', PermitStatus.pending, userId: 'user_1');
      await seed('p2', PermitStatus.pending, userId: 'user_2');

      final list = await permitService.listenToPendingPermits().first;

      expect(list.length, 2);
    });

    test('orders oldest first by created_at', () async {
      await seed(
        'newest',
        PermitStatus.pending,
        createdAt: base.add(const Duration(hours: 2)),
      );
      await seed('oldest', PermitStatus.pending, createdAt: base);
      await seed(
        'middle',
        PermitStatus.pending,
        createdAt: base.add(const Duration(hours: 1)),
      );

      final list = await permitService.listenToPendingPermits().first;

      expect(list.map((p) => p.id), ['oldest', 'middle', 'newest']);
    });

    test('limit caps the number of results, keeping the oldest', () async {
      await seed('a', PermitStatus.pending, createdAt: base);
      await seed(
        'b',
        PermitStatus.pending,
        createdAt: base.add(const Duration(hours: 1)),
      );
      await seed(
        'c',
        PermitStatus.pending,
        createdAt: base.add(const Duration(hours: 2)),
      );

      final list = await permitService.listenToPendingPermits(limit: 2).first;

      expect(list.map((p) => p.id), ['a', 'b']);
    });

    test('no limit returns everything', () async {
      for (var i = 0; i < 5; i++) {
        await seed(
          'p$i',
          PermitStatus.pending,
          createdAt: base.add(Duration(minutes: i)),
        );
      }

      final list = await permitService.listenToPendingPermits().first;

      expect(list.length, 5);
    });

    test('emits a new list when a permit stops being pending', () async {
      await seed('p1', PermitStatus.pending);

      final expectation = expectLater(
        permitService.listenToPendingPermits().map((l) => l.length),
        emitsInOrder([1, 0]),
      );

      await db.collection('permits').doc('p1').update({
        'permit_status': PermitStatus.cancelled.value,
      });

      await expectation;
    });

    test('emits a new list when a pending permit is added', () async {
      final expectation = expectLater(
        permitService.listenToPendingPermits().map((l) => l.length),
        emitsInOrder([0, 1]),
      );

      await seed('p1', PermitStatus.pending);

      await expectation;
    });
  });
  group('PermitService - recordTimeIn', () {
    final now = DateTime(2026, 10, 30, 16, 0);
    final timeIn = DateTime(2026, 10, 30, 15, 0);

    test('ACTIVE permit gets actual_time_in and becomes COMPLETED', () async {
      final samplePermit = createMockPermit(
        id: 'p1',
        userId: 'user_123',
        status: PermitStatus.active,
      );
      await db.collection('permits').doc('p1').set(samplePermit.toFirestore());

      // run the service with the clock frozen at `now`
      await withClock(Clock.fixed(now), () async {
        await permitService.recordTimeIn('p1', 'admin1', at: timeIn);
      });

      final data = (await db.collection('permits').doc('p1').get()).data()!;

      expect(data['permit_status'], PermitStatus.completed.value);
      expect(parseTimestamp(data['actual_time_in']), timeIn);
    });

    test(
      'OVERDUE PERMIT can be completed manually with actual_time_in',
      () async {
        final samplePermit = createMockPermit(
          id: 'p1',
          userId: 'user_123',
          status: PermitStatus.overdue,
        );
        await db
            .collection('permits')
            .doc('p1')
            .set(samplePermit.toFirestore());

        // run the service with the clock frozen at `now`
        await withClock(Clock.fixed(now), () async {
          await permitService.recordTimeIn('p1', 'admin1', at: timeIn);
        });

        final data = (await db.collection('permits').doc('p1').get()).data()!;

        expect(data['permit_status'], PermitStatus.completed.value);
        expect(parseTimestamp(data['actual_time_in']), timeIn);
      },
    );

    test('ACTIVE permit with no `at` must be COMPLETED', () async {
      final samplePermit = createMockPermit(
        id: 'p1',
        userId: 'user_123',
        status: PermitStatus.active,
      );
      await db.collection('permits').doc('p1').set(samplePermit.toFirestore());

      // run the service with the clock frozen at `now`
      await withClock(Clock.fixed(now), () async {
        await permitService.recordTimeIn('p1', 'admin1');
      });

      final data = (await db.collection('permits').doc('p1').get()).data()!;

      expect(data['permit_status'], PermitStatus.completed.value);
      expect(parseTimestamp(data['actual_time_in']), now);
    });

    test('at == now is allowed', () async {
      final p = createMockPermit(
        id: 'p1',
        userId: 'u1',
        status: PermitStatus.active,
      );
      await db.collection('permits').doc('p1').set(p.toFirestore());

      await withClock(Clock.fixed(now), () async {
        await permitService.recordTimeIn('p1', 'admin1', at: now);
      });

      final data = (await db.collection('permits').doc('p1').get()).data()!;
      expect(data['permit_status'], PermitStatus.completed.value);
    });

    test('throws ArgumentError if at is in the future', () async {
      final samplePermit = createMockPermit(
        id: 'p1',
        userId: 'user_123',
        status: PermitStatus.active,
      );
      await db.collection('permits').doc('p1').set(samplePermit.toFirestore());

      await withClock(Clock.fixed(now), () async {
        await expectLater(
          () => permitService.recordTimeIn(
            'p1',
            'admin1',
            at: now.add(const Duration(hours: 1)),
          ),
          throwsArgumentError,
        );
      });

      final data = (await db.collection('permits').doc('p1').get()).data()!;
      expect(data['permit_status'], PermitStatus.active.value);
      expect(data['actual_time_in'], isNull);
    });

    test('throws StateError for a missing permit', () async {
      await withClock(Clock.fixed(now), () async {
        await expectLater(
          permitService.recordTimeIn('does_not_exist', 'does_not_exist'),
          throwsStateError,
        );
      });
    });

    test('throws StateError for a non-ACTIVE or non-OVERDUE permit', () async {
      final pending = createMockPermit(
        id: 'p2',
        userId: 'user_123',
        status: PermitStatus.pending,
      );
      await db.collection('permits').doc('p2').set(pending.toFirestore());

      await withClock(Clock.fixed(now), () async {
        await expectLater(
          permitService.recordTimeIn('p2', 'admin1'),
          throwsStateError,
        );
      });
    });

    test('throws StateError if a time-in already exists', () async {
      final permit = createMockPermit(
        id: 'p3',
        userId: 'user_123',
        status: PermitStatus.active,
      );
      await db.collection('permits').doc('p3').set({
        ...permit.toFirestore(),
        'actual_time_in': Timestamp.fromDate(timeIn),
      });

      await withClock(Clock.fixed(now), () async {
        await expectLater(
          permitService.recordTimeIn('p3', 'admin1'),
          throwsStateError,
        );
      });
    });

    test('PENDING permit cannot have a time-in', () async {
      final p = createMockPermit(
        id: 'p2',
        userId: 'user_123',
        status: PermitStatus.pending,
      );
      await db.collection('permits').doc('p2').set(p.toFirestore());

      await expectLater(
        permitService.recordTimeIn('p2', 'admin1', at: timeIn),
        throwsStateError,
      );
    });
  });

  group('listenToAllPermits', () {
    final base = DateTime(2026, 11, 19, 8, 0);

    Future<void> seed(
      String id,
      String userId,
      DateTime createdAt, {
      PermitStatus status = PermitStatus.pending,
    }) async {
      final p = createMockPermit(id: id, userId: userId, status: status);
      await db.collection('permits').doc(id).set({
        ...p.toFirestore(),
        'created_at': Timestamp.fromDate(createdAt),
      });
    }

    test('permits from several users come back newest first', () async {
      await seed('old', 'user_1', base);
      await seed('new', 'user_2', base.add(const Duration(hours: 2)));
      await seed(
        'mid',
        'user_3',
        base.add(const Duration(hours: 1)),
        status: PermitStatus.active,
      );

      final list = await permitService.listenToAllPermits().first;

      expect(list.map((p) => p.id), ['new', 'mid', 'old']);
    });

    test('emits an empty list when there are no permits', () async {
      final list = await permitService.listenToAllPermits().first;

      expect(list, isEmpty);
    });

    test('limit caps the results, keeping the newest', () async {
      await seed('a', 'user_1', base);
      await seed('b', 'user_1', base.add(const Duration(hours: 1)));
      await seed('c', 'user_1', base.add(const Duration(hours: 2)));

      final list = await permitService.listenToAllPermits(limit: 2).first;

      expect(list.map((p) => p.id), ['c', 'b']);
    });
  });
  group('AS5 / AS2 check-in regression', () {
    final now = DateTime.utc(2026, 12, 1, 12);
    Future<void> seed(PermitStatus status, {bool returned = false}) async {
      await db.collection('permits').doc('p').set({
        ...createMockPermit(
          id: 'p',
          userId: 'student1',
          status: status,
        ).toFirestore(),
        'actual_time_in': returned ? Timestamp.fromDate(now) : null,
      });
    }

    test(
      'recordTimeIn completes OVERDUE and rejects duplicate return',
      () async {
        await seed(PermitStatus.overdue);
        await withClock(Clock.fixed(now), () async {
          await permitService.recordTimeIn('p', 'admin1');
          await expectLater(
            permitService.recordTimeIn('p', 'admin1'),
            throwsStateError,
          );
        });
        final data = (await db.collection('permits').doc('p').get()).data()!;
        expect(data['permit_status'], 'COMPLETED');
        expect(data['actual_time_in'], Timestamp.fromDate(now));
      },
    );

    for (final status in [PermitStatus.active, PermitStatus.overdue]) {
      test(
        'generates and replaces six-digit code for ${status.value}',
        () async {
          await seed(status);
          final ref = db.collection('checkin_codes').doc('p');
          await ref.set({'code_status': 'CANCELLED', 'old_field': true});
          final code = await withClock(
            Clock.fixed(now),
            () => permitService.generateCheckinCode('admin1', 'p'),
          );
          expect(code, matches(RegExp(r'^\d{6}$')));
          final data = (await ref.get()).data()!;
          expect(data['code'], code);
          expect(data['generated_by'], 'admin1');
          expect(
            data['expires_at'],
            Timestamp.fromDate(now.add(const Duration(minutes: 5))),
          );
          for (final key in ['code_status', 'checkin_at', 'checkin_by']) {
            expect(data, containsPair(key, null));
          }
          expect(data.containsKey('old_field'), isFalse);
        },
      );
    }
    test(
      'code generation rejects missing, ineligible and returned permits',
      () async {
        await expectLater(
          permitService.generateCheckinCode('admin1', 'missing'),
          throwsStateError,
        );
        for (final status in PermitStatus.values.where(
          (s) => s != PermitStatus.active && s != PermitStatus.overdue,
        )) {
          await seed(status);
          await expectLater(
            permitService.generateCheckinCode('admin1', 'p'),
            throwsStateError,
          );
        }
        await seed(PermitStatus.overdue, returned: true);
        await expectLater(
          permitService.generateCheckinCode('admin1', 'p'),
          throwsStateError,
        );
        expect((await db.collection('checkin_codes').get()).docs, isEmpty);
      },
    );

    test('listenToCheckinCode emits null, then the generated code', () async {
      await seed(PermitStatus.active);
      final expectation = expectLater(
        permitService.listenToCheckinCode('p'),
        emitsInOrder([
          isNull,
          isA<CheckinCode>().having(
            (c) => c.code,
            'code',
            matches(RegExp(r'^\d{6}$')),
          ),
        ]),
      );
      await Future.delayed(Duration.zero);
      await permitService.generateCheckinCode('admin1', 'p');
      await expectation;
    });
  });
  group('PermitService - submitCheckinCode', () {
    Future<void> seedActive() async {
      await db.collection('permits').doc('p').set({
        ...createMockPermit(
          id: 'p',
          userId: 'student1',
          status: PermitStatus.active,
        ).toFirestore(),
        'actual_time_in': null,
      });
    }

    Future<Map<String, dynamic>> load() async =>
        (await db.collection('permits').doc('p').get()).data()!;

    // A service whose permits update() fails with the given Firestore error code.
    // FakeFirebaseFirestore never denies writes, so a mock is needed here.
    PermitService serviceFailingWith(String code) {
      final mockDb = _MockFirestore();
      final col = _MockCollection();
      final doc = _MockDoc();
      when(() => mockDb.collection('permits')).thenReturn(col);
      when(() => col.doc('p')).thenReturn(doc);
      when(() => doc.update(any())).thenAnswer(
        (_) => Future.error(
          FirebaseException(plugin: 'cloud_firestore', code: code),
        ),
      );
      return PermitService(firestore: mockDb);
    }

    //=== payload ===
    test('writes COMPLETED, the submitted code and a server time-in', () async {
      await seedActive();

      await permitService.submitCheckinCode('student1', 'p', '123456');

      final data = await load();
      expect(data['permit_status'], PermitStatus.completed.value);
      expect(data['checkin_code_submitted'], '123456');
      expect(data['actual_time_in'], isA<Timestamp>());
    });

    test('changes only the three allowed fields', () async {
      await seedActive();
      final before = await load();

      await permitService.submitCheckinCode('student1', 'p', '123456');

      final after = await load();
      final changed = after.keys
          .where((k) => !before.containsKey(k) || before[k] != after[k])
          .toSet();
      expect(changed, {
        'permit_status',
        'actual_time_in',
        'checkin_code_submitted',
      });
    });

    test('does not touch checkin_codes (the rules do the comparing)', () async {
      await seedActive();
      await db.collection('checkin_codes').doc('p').set({'code': '123456'});

      await permitService.submitCheckinCode('student1', 'p', '000000');

      final codeDoc = (await db.collection('checkin_codes').doc('p').get())
          .data()!;
      expect(codeDoc, {'code': '123456'});
    });

    //=== error mapping ===
    test(
      'maps permission-denied to StateError("Wrong or expired code")',
      () async {
        await expectLater(
          serviceFailingWith(
            'permission-denied',
          ).submitCheckinCode('student1', 'p', '000000'),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'Wrong or expired code',
            ),
          ),
        );
      },
    );

    test('rethrows other Firebase errors unchanged', () async {
      await expectLater(
        serviceFailingWith(
          'unavailable',
        ).submitCheckinCode('student1', 'p', '123456'),
        throwsA(
          isA<FirebaseException>().having((e) => e.code, 'code', 'unavailable'),
        ),
      );
    });
  });
  group('PermitService - expireStalePending', () {
    // now = 12:00 UTC Dec 1 = 8:00 PM Manila Dec 1.
    // manilaDayStart(now) = 12:00 AM Manila Dec 1 = 16:00 UTC Nov 30.
    final now = DateTime.utc(2026, 12, 1, 12);
    final cutoff = DateTime.utc(2026, 11, 30, 16);
    final before = cutoff.subtract(const Duration(hours: 1));

    Future<void> seedAt(String id, PermitStatus status, DateTime createdAt) =>
        db.collection('permits').doc(id).set({
          ...createMockPermit(
            id: id,
            userId: 'u1',
            status: status,
          ).toFirestore(),
          'created_at': Timestamp.fromDate(createdAt),
        });

    Future<Map<String, dynamic>> load(String id) async =>
        (await db.collection('permits').doc(id).get()).data()!;

    Future<int> run() =>
        withClock(Clock.fixed(now), () => permitService.expireStalePending());

    test('denies PENDING permits created before the cutoff only', () async {
      await seedAt('old', PermitStatus.pending, before);
      await seedAt('atCutoff', PermitStatus.pending, cutoff);
      await seedAt('after', PermitStatus.pending, now);

      expect(await run(), 1);
      expect((await load('old'))['permit_status'], 'DENIED');
      expect((await load('atCutoff'))['permit_status'], 'PENDING');
      expect((await load('after'))['permit_status'], 'PENDING');
    });

    test('leaves non-PENDING permits untouched', () async {
      for (final status in PermitStatus.values.where(
        (s) => s != PermitStatus.pending,
      )) {
        await seedAt(status.value, status, before);
      }

      expect(await run(), 0);
      for (final status in PermitStatus.values.where(
        (s) => s != PermitStatus.pending,
      )) {
        expect((await load(status.value))['permit_status'], status.value);
      }
    });

    test('writes the reason and approved_by system', () async {
      await seedAt('old', PermitStatus.pending, before);

      await run();

      final data = await load('old');
      expect(data['permit_status'], 'DENIED');
      expect(data['disapproval_reason'], 'Not reviewed before 12:00 AM');
      expect(data['approved_by'], 'system');
    });

    test('returns 0 when nothing qualifies', () async {
      await seedAt('after', PermitStatus.pending, now);

      expect(await run(), 0);
    });

    test('denies and counts more than one batch (501 permits)', () async {
      for (var i = 0; i < 501; i++) {
        await seedAt('p$i', PermitStatus.pending, before);
      }

      expect(await run(), 501);
      final stillPending = await db
          .collection('permits')
          .where('permit_status', isEqualTo: 'PENDING')
          .get();
      expect(stillPending.docs, isEmpty);
    });

    test('a second run returns 0', () async {
      await seedAt('old', PermitStatus.pending, before);

      expect(await run(), 1);
      expect(await run(), 0);
    });
  });
}
