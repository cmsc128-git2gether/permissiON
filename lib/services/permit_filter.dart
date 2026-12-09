import 'package:permission_app/models/data_enums.dart';

class PermitFilter {
  const PermitFilter({
    this.status,
    this.type,
    this.statusOptions,
    this.typeOptions,
    this.from,
    this.to,
    this.floor,
    this.roomNum,
    this.searchText,
  });

  final PermitStatus? status;
  final PermitType? type;
  // The existing admin UI supports multiple selections. A single-value
  // filter takes precedence if supplied; null means no restriction.
  final Set<PermitStatus>? statusOptions;
  final Set<PermitType>? typeOptions;
  final DateTime? from;       // expected_time_in range, inclusive
  final DateTime? to;
  final int? floor;
  final String? roomNum;
  final String? searchText;   // student name; client-side substring search
}
