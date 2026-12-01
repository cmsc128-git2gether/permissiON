import '../models/data_enums.dart';
import 'time_utils.dart';

class Curfew {
  static const lateHour = 23;     // Late Permit: 11 PM
  static const weekendHour = 23;  // Weekend Permit: either 9 PM or 11 PM CONFIRM WITH CLIENT
  // Overnight: CONFIRM W CLIENT IF DEPENDENT W EXPECTED RETURN TIME

  static int? hourFor(PermitType t) => switch (t) {
        PermitType.late => lateHour,
        PermitType.weekend => weekendHour,
        PermitType.overnight => null,
      };

  /// Curfew instant (UTC) on the Manila day of [expectedTimeIn], or null.
  static DateTime? deadline(PermitType t, DateTime expectedTimeIn) {
    final h = hourFor(t);
    if (h == null) return null;
    return manilaDayStart(expectedTimeIn).add(Duration(hours: h));
  }
}