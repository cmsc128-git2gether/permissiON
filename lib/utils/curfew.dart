import '../models/data_enums.dart';
import 'time_utils.dart';

class Curfew {
  static const curfewHour = 23;     // curfew is 11:00 PM
  static const lateHour = 18;       // late filing cutoff is 6:00

  /// Returns the curfew hour for a given permit type, or null if there is no curfew.
  static int? hourFor(PermitType t) => switch (t) {
        PermitType.late => curfewHour,
        PermitType.weekend => curfewHour,
        PermitType.overnight => curfewHour,
      };

  /// Curfew instant (UTC) on the Manila day of [expectedTimeIn], or null.
  static DateTime? deadline(PermitType t, DateTime expectedTimeIn) {
    final h = hourFor(t);
    if (h == null) return null;
    return manilaDayStart(expectedTimeIn).add(Duration(hours: h));
  }
}