// ignore_for_file: non_constant_identifier_names

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:permission_app/models/end_user_profile_model.dart';

// fetches end user profiles stored in firestore for read-only services
class EndUserProfileService {
  // Optional instances for testing, otherwise use defaults.
  EndUserProfileService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth;

  final FirebaseFirestore _db;
  final FirebaseAuth? _auth;

  CollectionReference<Map<String, dynamic>> get _endUserProfile =>
    _db.collection('end_user_profiles');
  
  // fetch prof doc for userId, returns null if nonexistent
  Future<EndUserProfileModel?> getProfile(String userId) async {
    final doc = await _endUserProfile.doc(userId).get();
    
    if (!doc.exists) {
      return null;
    }

    return EndUserProfileModel.fromFirestore(
      doc.data() ?? const <String, dynamic> {},
      id: doc.id
    );
  }
  
  // deals with real-time changes for userId's profile document
  // null out when the document does not exist.
  Stream<EndUserProfileModel?> listenToProfile(String userId) {
    return _endUserProfile.doc(userId).snapshots().map((doc) {
      if (!doc.exists) {
        return null;
      }

      return EndUserProfileModel.fromFirestore(
        doc.data() ?? const <String, dynamic>{},
        id: doc.id,
      );
    });
  }
  
  // Updates only the supplied contact fields.
  // Existing permits retain their original filed values.
  Future<void> updateContact(
    String userId, {
    String? password,
    String? phone_num,
  }) async {
    // Validate all supplied inputs before writing.
    if (password == null && phone_num == null) {
      throw ArgumentError('Provide a password or phone number.');
    }

    if (password != null &&
        (password.isEmpty || password != password.trim())) {
      throw ArgumentError('Password must be non-empty and trimmed.');
    }

    if (phone_num != null &&
        (phone_num.isEmpty ||
            phone_num != phone_num.trim() ||
            !RegExp(r'^[0-9]+$').hasMatch(phone_num))) {
      throw ArgumentError('Phone number must contain only digits.');
    }

    // Ensure only the signed-in owner can update contact details.
    final user = (_auth ?? FirebaseAuth.instance).currentUser;

    if (user == null || user.uid != userId) {
      throw StateError(
        'Only the signed-in owner may update contact details.',
      );
    }

    // Update password through Firebase Authentication.
    if (password != null) {
      await user.updatePassword(password);
    }

    // Update only the phone number in Firestore.
    if (phone_num != null) {
      await _endUserProfile.doc(userId).update({
        'phone_num': phone_num,
      });
    }
  }
}