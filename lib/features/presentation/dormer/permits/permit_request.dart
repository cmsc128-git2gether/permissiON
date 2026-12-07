import 'package:permission_app/models/data_enums.dart';

/// The student's details, taken from the profile.
class PermitFiler {
  const PermitFiler({
    required this.surname,
    required this.givenName,
    required this.roomNum,
    required this.floor,
    this.wing = '',
  });

  final String surname;
  final String givenName;
  final String roomNum;
  final int floor;
  final String wing;

  String get fullName => '$givenName $surname';

  String get wingLabel {
    final trimmed = wing.trim();
    if (trimmed.isEmpty) return 'N/A';
    return trimmed
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }
}

class NewPermitRequest {
  const NewPermitRequest({
    required this.userId,
    required this.filer,
    required this.type,
    required this.purpose,
    required this.destination,
    this.startDate,
    required this.expectedReturn,
    required this.contactPerson,
    required this.contactNumber,
  });

  final String userId;
  final PermitFiler filer;
  final PermitType type;
  final String purpose;
  final String destination;

  /// Manila wall-clock time, as picked. Use [expectedReturnUtc] when storing.
  final DateTime? startDate;
  final DateTime expectedReturn;
  final String contactPerson;
  final String contactNumber;

  /// For weekend permits, the number of nights the student will be away.
  /// Returns null if [startDate] is null.
  int? get nights {
    final s = startDate;
    if (s == null) return null;
    return DateTime.utc(expectedReturn.year, expectedReturn.month, expectedReturn.day)
        .difference(DateTime.utc(s.year, s.month, s.day))
        .inDays;
  }

  /// Human-readable out-of-dorm duration for Step 3 and the confirmation dialog.
  String get durationLabel {
    final n = nights;
    if (n != null) {
      return n == 1 ? '1 night' : '$n nights';
    }
    return switch (type) {
      PermitType.late => 'Same evening (until 11:00 PM)',
      PermitType.overnight => '1 night (overnight)',
      PermitType.weekend => 'Weekend',
    };
  }

  /// The real instant, for Firestore (Manila is UTC+8, no daylight saving).
  DateTime get expectedReturnUtc => DateTime.utc(
          expectedReturn.year,
          expectedReturn.month,
          expectedReturn.day,
          expectedReturn.hour,
          expectedReturn.minute)
      .subtract(const Duration(hours: 8));
}

extension PermitTypeLabel on PermitType {
  String get label => switch (this) {
        PermitType.late => 'Late',
        PermitType.overnight => 'Overnight',
        PermitType.weekend => 'Weekend',
      };
}
