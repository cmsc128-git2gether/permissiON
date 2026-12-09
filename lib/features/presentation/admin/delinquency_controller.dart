import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/delinquency_log_model.dart';
import 'package:permission_app/models/end_user_profile_model.dart';
import 'package:permission_app/services/delinquency_service.dart';

enum DelinquencyFilter { all, lateCheckIn, noFiledPermit }

/// Which tracker chip a violation belongs to. null = not shown in the tracker.
DelinquencyFilter? categoryOf(ViolationType t) => switch (t) {
  ViolationType.lateCheckIn ||
  ViolationType.overdue => DelinquencyFilter.lateCheckIn,
  ViolationType.noFiledPermit => DelinquencyFilter.noFiledPermit,
  _ => null,
};

/// A log joined with its student and reporter, ready to show.
class DelinquencyRow {
  const DelinquencyRow({
    required this.log,
    required this.category,
    required this.name,
    required this.room,
    required this.reporter,
    required this.studentLogCount,
  });

  final DelinquencyLogModel log;
  final DelinquencyFilter category;
  final String name; // "Surname, Given"
  final String room;
  final String reporter; // "System" when empty
  final int studentLogCount;

  /// 3 or more logs.
  bool get isRepeat => studentLogCount >= 3;
}

class DelinquencyController extends ChangeNotifier {
  DelinquencyController({
    DelinquencyService? service,
    FirebaseFirestore? firestore,
  }) : _db = firestore ?? FirebaseFirestore.instance {
    final svc = service ?? DelinquencyService(firestore: firestore);
    _subs.addAll([
      svc.listenToDelinquencies().listen((l) {
        _logs = l;
        _rebuild();
      }, onError: _fail),
      _db.collection('end_user_profiles').snapshots().listen((s) {
        _students = {
          for (final d in s.docs)
            d.id: EndUserProfileModel.fromFirestore(d.data(), id: d.id),
        };
        _rebuild();
      }, onError: _fail),
      // Names are optional: if this fails the reporter shows as "Admin".
      _db.collection('admin_profiles').snapshots().listen((s) {
        _admins = {for (final d in s.docs) d.id: _adminName(d.data())};
        _rebuild();
      }, onError: (_) {}),
    ]);
  }

  final FirebaseFirestore _db;
  final List<StreamSubscription<dynamic>> _subs = [];

  List<DelinquencyLogModel>? _logs;
  Map<String, EndUserProfileModel>? _students;
  Map<String, String> _admins = {};
  List<DelinquencyRow> _rows = [];
  bool _disposed = false;

  bool loading = true;
  bool hasError = false;

  String query = '';
  DelinquencyFilter filter = DelinquencyFilter.all;

  static String _adminName(Map<String, dynamic> d) {
    final surname = (d['surname'] as String?)?.trim() ?? '';
    return surname.isEmpty ? 'Admin' : 'Admin $surname';
  }

  void _fail(Object _) {
    hasError = true;
    loading = false;
    notifyListeners();
  }

  void _rebuild() {
    final logs = _logs, students = _students;
    if (logs == null || students == null) return;

    final shown = [
      for (final l in logs)
        if (categoryOf(l.violationType) != null) l,
    ];
    final counts = <String, int>{};
    for (final l in shown) {
      counts[l.userId] = (counts[l.userId] ?? 0) + 1;
    }

    _rows = [
      for (final l in shown)
        DelinquencyRow(
          log: l,
          category: categoryOf(l.violationType)!,
          name: _nameOf(students[l.userId]),
          room: students[l.userId]?.roomNum ?? '-',
          reporter: (l.reportedBy == null || l.reportedBy!.isEmpty)
              ? 'System'
              : (_admins[l.reportedBy] ?? 'Admin'),
          studentLogCount: counts[l.userId]!,
        ),
    ];
    loading = false;
    hasError = false;
    notifyListeners();
  }

  static String _nameOf(EndUserProfileModel? p) {
    if (p == null) return 'Unknown student';
    return p.givenName.isEmpty ? p.surname : '${p.surname}, ${p.givenName}';
  }

  // ---- derived state (counts always cover ALL logs, not the filtered view) ----
  int get total => _rows.length;
  int get studentCount => _rows.map((r) => r.log.userId).toSet().length;
  int get repeatCount =>
      _rows.where((r) => r.isRepeat).map((r) => r.log.userId).toSet().length;

  int countFor(DelinquencyFilter f) => f == DelinquencyFilter.all
      ? _rows.length
      : _rows.where((r) => r.category == f).length;

  /// Newest first (the service already orders by created_at).
  List<DelinquencyRow> get visible {
    final q = query.trim().toLowerCase();
    return _rows.where((r) {
      if (filter != DelinquencyFilter.all && r.category != filter) return false;
      if (q.isEmpty) return true;
      return r.name.toLowerCase().contains(q) ||
          r.room.toLowerCase().contains(q);
    }).toList();
  }

  // ---- filters ----
  void setQuery(String v) {
    query = v;
    notifyListeners();
  }

  void setFilter(DelinquencyFilter f) {
    filter = f;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
