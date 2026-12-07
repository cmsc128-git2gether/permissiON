// Package imports
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

// Project imports
import 'package:permission_app/features/presentation/dormer/permits/permit_request.dart';
import '../../../errors/auth_failure.dart';
import '../../../errors/login_auth_error_messages.dart';
import '../domain/auth_state.dart';
import '../domain/user_model.dart';

// Handles login state and loads the user's role
class AuthRepository {
  // Constructor declaration
  AuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  // Instance variable declarations
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  static const _secondaryAppName = 'adminCreate';
  static const minPasswordLength = 8; // confirm with the team

  /// Signs an existing user in with email and password.
  ///
  /// The email is trimmed and lowercased so that "User@Mail.com " and
  /// "user@mail.com" resolve to the same account.
  ///
  /// Throws an [AuthFailure] with a user-friendly message if authentication
  /// fails.
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code, friendlyAuthError(e));
    } on FirebaseException catch (e) {
      // Fallback for other Firebase errors such as network or backend issues.
      // Show a generic message while original code is kept for debugging, so
      // internal details are not exposed to the user.
      throw FirebaseAuthException(
        code: e.code,
        message: 'Authentication failed. Please try again.',
      );
    }
  }

  /// Registers a new user and creates their matching Firestore profile.
  ///
  /// 2 Step process
  ///   1. Create the account in Firebase Authentication.
  ///   2. Save the user's profile document in the `users` collection.
  ///
  /// If step 2 fails, the Auth account is deleted so the user is never
  /// left with an account that has no profile.
  Future<void> signUp({required String email, required String password}) async {
    // Normalize the email so the same address is always stored the same way.
    final normalized = email.trim().toLowerCase();
    User? user;
    // Create the Firebase Auth account
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: normalized,
        password: password,
      );
      user = cred.user!; // non-null after a successful sign-up
    } on FirebaseAuthException catch (e) {
      // Map known Auth errors
      throw _mapError(e);
    } on FirebaseException catch (e) {
      // Generic fallback for any other Firebase failure.
      throw FirebaseAuthException(
        code: e.code,
        message: 'Authentication failed. Please try again.',
      );
    }
    // Create the user's profile document, keyed by their Auth ID.
    try {
      await _firestore.collection('users').doc(user.uid).set({
        'email': normalized,
        'access_level': 'end_user', // default role
        'created_at': FieldValue
            .serverTimestamp(), // Server-side time avoids client clock issues.
      });
    } catch (_) {
      // Roll back, so the email is not stranded in an unusable state.
      await user.delete();
      rethrow; // Let the caller know sign-up failed.
    }
  }

  /// Sends a password reset link to [email].
  /// Silently returns if the user does not exist to prevent email enumeration.
  Future<void> sendPasswordReset(String email) async {
    final trimmed = email.trim().toLowerCase();
    if (trimmed.isEmpty) {
      throw AuthFailure('empty-email', 'Enter your email.');
    }
    try {
      await _auth.sendPasswordResetEmail(email: trimmed);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') return; // looks like success
      throw AuthFailure(
        e.code,
        switch (e.code) {
          'invalid-email' => 'Enter a valid email.',
          'too-many-requests' => 'Too many attempts. Try again later.',
          'network-request-failed' => 'No connection. Check your internet.',
          _ => 'Could not send the link. Try again.',
        },
      );
    }
  }

  /// Reauthenticates the current user with [currentPassword] and updates
  /// their password to [newPassword].
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw AuthFailure('unauthenticated', 'You need to be signed in.');
    }
    // Local checks first, so no network call on bad input.
    if (currentPassword.isEmpty) {
      throw AuthFailure('empty-password', 'Enter your current password.');
    }
    if (newPassword.length < minPasswordLength) {
      throw AuthFailure(
        'weak-password',
        'New password must be at least $minPasswordLength characters.',
      );
    }
    if (newPassword == currentPassword) {
      throw AuthFailure(
        'same-password',
        'New password must be different from the current one.',
      );
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: currentPassword),
      );
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(
        e.code,
        switch (e.code) {
          'wrong-password' || 'invalid-credential' =>
            'Current password is incorrect',
          'weak-password' => 'That password is too weak. Choose a stronger one.',
          'requires-recent-login' =>
            'Please sign in again, then try once more.',
          'too-many-requests' => 'Too many attempts. Try again later.',
          'network-request-failed' => 'No connection. Check your internet.',
          _ => 'Could not change your password. Try again.',
        },
      );
    }
  }

  /// Lets a signed-in admin create an account + profile for another admin.
  ///
  /// Uses a temporary secondary Firebase app so the calling admin's own
  /// session is not replaced by the new user's.
  ///
  /// The admin check here is only a UX guard. Real enforcement must be in
  /// Firestore security rules.
  Future<void> createAdminAccount({
    required String email,
    required String password,
  }) async {
    final caller = _auth.currentUser;
    if (caller == null) {
      throw FirebaseAuthException(
        code: 'unauthenticated',
        message: 'You must be signed in.',
      );
    }

    try {
      final callerDoc = await _firestore
          .collection('users')
          .doc(caller.uid)
          .get();
      if (callerDoc.data()?['access_level'] != 'admin') {
        throw FirebaseAuthException(
          code: 'permission-denied',
          message: 'Only admins can create admin accounts.',
        );
      }
    } on FirebaseException catch (e) {
      if (e is FirebaseAuthException) rethrow;
      throw FirebaseAuthException(
        code: e.code,
        message: 'Could not verify permissions. Please try again.',
      );
    }

    final normalized = email.trim().toLowerCase();

    // Reuse the secondary app if a previous run left it behind;
    // initializeApp would throw "duplicate-app" otherwise.
    FirebaseApp secondaryApp;
    try {
      secondaryApp = Firebase.app(_secondaryAppName);
    } catch (_) {
      secondaryApp = await Firebase.initializeApp(
        name: _secondaryAppName,
        options: Firebase.app().options,
      );
    }
    final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);

    try {
      // 1. Create the Auth account on the secondary app.
      final User newUser;
      try {
        final cred = await secondaryAuth.createUserWithEmailAndPassword(
          email: normalized,
          password: password,
        );
        newUser = cred.user!;
      } on FirebaseAuthException catch (e) {
        throw _mapError(e);
      } on FirebaseException catch (e) {
        throw FirebaseAuthException(
          code: e.code,
          message: 'Authentication failed. Please try again.',
        );
      }

      // 2. Write the profile using the calling admin's own session.
      try {
        await _firestore.collection('users').doc(newUser.uid).set({
          'email': normalized,
          'access_level': 'admin',
          'created_at': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        await newUser.delete(); // Roll back the orphaned Auth account.
        rethrow;
      }
    } finally {
      await secondaryAuth.signOut();
      await secondaryApp.delete();
    }
  }

  /// Signs the current user out of Firebase Authentication.
  Future<void> signOut() => _auth.signOut();

  // Emits loading before resolving the current Firebase Authentication state.
  Stream<AuthState> get authStateStream async* {
    yield AuthState.loading;

    await for (final firebaseUser in _auth.authStateChanges()) {
      if (firebaseUser == null) {
        yield AuthState.signedOut;
        continue;
      }

      try {
        final doc = await _firestore
            .collection('users')
            .doc(firebaseUser.uid)
            .get();
        final data = doc.data();
        if (!doc.exists || data == null) {
          yield AuthState.notSetUp;
          continue;
        }

        // Throws if access_level is missing or unknown; handled below as
        // notSetUp, so a bad role never silently becomes end_user.
        yield AuthState.signedIn(
          AppUser.fromFirestore(
            data,
            firebaseUser.uid,
            firebaseUser.email ?? '',
          ),
        );
  } catch (e) {
        debugPrint('Failed to load user doc: $e');
        yield AuthState.notSetUp;
      }
    }
  }

  /// The student's details for permit filing. Throws if the profile is
  /// missing or incomplete, which makes the wizard block filing.
  Future<PermitFiler> loadFiler(String uid) async {
    final d =
        (await _firestore.collection('end_user_profiles').doc(uid).get()).data();
    if (d == null) throw StateError('No profile for $uid');
    final surname = d['surname'];
    final givenName = d['given_name'];
    final roomNum = d['room_num'];
    final floor = d['floor'];
    final wing = d['wing'];
    if (surname is! String ||
        givenName is! String ||
        roomNum is! String ||
        floor is! num) {
      throw StateError('Profile for $uid is incomplete');
    }
    return PermitFiler(
      surname: surname,
      givenName: givenName,
      roomNum: roomNum,
      floor: floor.toInt(),
      wing: wing is String ? wing : '',
    );
  }


  /// Converts a raw [FirebaseAuthException] into one with a user-friendly message.
  ///
  /// The original error code is preserved so callers can still branch on it
  /// such as to highlight a specific form field, while the message is safe to
  /// show directly in the UI.
  FirebaseAuthException _mapError(FirebaseAuthException e) {
    // Sign-in failures share one message on purpose. Telling the user whether
    // the email or the password was wrong would let attackers discover which
    // emails are registered (user enumeration)
    final message = switch (e.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' => 'Incorrect email or password.',
      // Admin account creation errors.
      'email-already-in-use' => 'That email is already registered.',
      'weak-password' => 'Password is too weak (min 8 characters).',
      // Also applies to admin account creation.
      'invalid-email' => 'Please enter a valid email address.',
      // Catch-all for unexpected codes so raw Firebase never reaches the user
      _ => 'Authentication failed. Please try again.',
    };
    // Rebuild the exception with the friendly message, copying over the
    // original metadata so debugging information isn't lost.
    return FirebaseAuthException(
      code: e.code,
      message: message,
      email: e.email,
    );
  }

  /// Updates the signed-in user's phone number in `end_user_profiles/{uid}`.
  Future<void> updatePhoneNum(String newPhoneNum) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw AuthFailure('unauthenticated', 'You need to be signed in.');
    }
    final trimmed = newPhoneNum.trim();
    if (trimmed.isEmpty) {
      throw AuthFailure('empty-phone', 'Enter a valid phone number.');
    }
    try {
      await _firestore.collection('end_user_profiles').doc(user.uid).update({
        'phone_num': trimmed,
      });
    } on FirebaseException catch (e) {
      throw AuthFailure(
        e.code,
        switch (e.code) {
          'permission-denied' => 'You do not have permission to update this profile.',
          'not-found' => 'Profile not found.',
          'network-request-failed' => 'No connection. Check your internet.',
          _ => 'Could not update phone number. Try again.',
        },
      );
    }
  }

}