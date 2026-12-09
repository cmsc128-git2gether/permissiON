import 'dart:async';
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_app/models/room_check_row.dart';
import 'package:permission_app/services/room_check_service.dart';

enum SaveState { idle, saving, saved, failed }

class _Local {
  const _Local(this.present, this.state);
  final bool present;
  final SaveState state;
}

class RoomCheckController extends ChangeNotifier {
  RoomCheckController({
    required this.service,
    required this.adminId,
    required this.night,
  }) {
    _sub = service
        .listenToRoster(night)
        .listen(
          (r) {
            _rows = r;
            hasError = false;
            // Drop local marks once the stream confirms them.
            _local.removeWhere(
              (id, l) =>
                  l.state == SaveState.saved &&
                  _rows.any(
                    (row) => row.userId == id && row.present == l.present,
                  ),
            );
            notifyListeners();
          },
          onError: (_) {
            hasError = true;
            notifyListeners();
          },
        );
    _scheduleLock();
  }

  final RoomCheckService service;
  final String adminId;
  final DateTime night;

  /// Midnight ending the selected Manila day (same cutoff the service uses).
  late final DateTime cutoff = RoomCheckService.cutoff(night);

  StreamSubscription<List<RoomCheckRow>>? _sub;
  Timer? _lockTimer;
  List<RoomCheckRow> _rows = [];
  final Map<String, _Local> _local = {};

  bool _disposed = false;

  /// True when the roster stream failed; the screen can show a retry message.
  bool hasError = false;

  bool _locked = false;
  bool get locked => _locked;

  String query = '';
  int? floor; // null = all floors
  bool onlyUnanswered = false;
  bool ascending = true;

  void _scheduleLock() {
    final wait = cutoff.difference(clock.now());
    if (wait <= Duration.zero) {
      _locked = true;
    } else {
      _lockTimer = Timer(wait, () {
        _locked = true;
        notifyListeners();
      });
    }
  }

  // ---- derived state ----

  /// true = in the room, false = out, null = not marked yet.
  bool? presentOf(RoomCheckRow r) =>
      _local[r.userId]?.present ??
      r.present ??
      (r.permit?.actualTimeIn != null ? true : null); // pre-fill In

  SaveState saveOf(RoomCheckRow r) => _local[r.userId]?.state ?? SaveState.idle;

  List<int> get floors =>
      (_rows.map((r) => r.floor).whereType<int>().toSet().toList()..sort());

  /// Residents, not rows: a resident with two permits has two rows.
  int get total => _rows.map((r) => r.userId).toSet().length;
  List<RoomCheckRow> get unanswered =>
      _rows.where((r) => presentOf(r) == null).toList();
  int get answeredCount =>
      total - unanswered.map((r) => r.userId).toSet().length;

  /// Unanswered (or failed-to-save) residents in the current view,
  /// one row per resident. This is what "Mark all" acts on.
  List<RoomCheckRow> get unansweredVisible {
    final seen = <String>{};
    return visible
        .where(
          (r) =>
              (presentOf(r) == null || saveOf(r) == SaveState.failed) &&
              seen.add(r.userId),
        )
        .toList();
  }

  /// Out of the room without a permit.
  int get delinquencyCount =>
      _rows.where((r) => presentOf(r) == false && !r.hasPermit).length;

  List<RoomCheckRow> get visible {
    final q = query.trim().toLowerCase();
    // The service already sorts by room, wing and surname.
    final list = _rows.where((r) {
      if (floor != null && r.floor != floor) return false;
      if (onlyUnanswered && presentOf(r) != null) return false;
      if (q.isEmpty) return true;
      return r.fullName.toLowerCase().contains(q) ||
          r.roomNum.toLowerCase().contains(q);
    }).toList();
    return ascending ? list : list.reversed.toList();
  }

  // ---- filters ----
  void setQuery(String v) {
    query = v;
    notifyListeners();
  }

  void setFloor(int? v) {
    floor = v;
    notifyListeners();
  }

  void setOnlyUnanswered(bool v) {
    onlyUnanswered = v;
    notifyListeners();
  }

  void toggleSort() {
    ascending = !ascending;
    notifyListeners();
  }

  // ---- actions ----
  Future<void> setPresent(RoomCheckRow row, bool present) async {
    if (_locked) return;
    final id = row.userId;
    _local[id] = _Local(present, SaveState.saving);
    notifyListeners();
    try {
      await service.markPresent(
        adminId,
        id,
        night,
        present: present,
        hasPermit: row.hasPermit,
      );
      if (_local[id]?.present == present) {
        _local[id] = _Local(present, SaveState.saved);
      }
    } catch (e) {
      debugPrint('markPresent failed for $id: $e');
      if (_local[id]?.present == present) {
        _local[id] = _Local(present, SaveState.failed);
      }
    }
    notifyListeners();
  }

  Future<void> retry(RoomCheckRow row) {
    final p = _local[row.userId]?.present;
    return p == null ? Future.value() : setPresent(row, p);
  }

  /// Marks every unanswered resident in the current view. Writes are
  /// independent, ten at a time, so one rejected write can't block the rest.
  Future<void> markAllUnanswered(bool present) async {
    if (_locked) return;
    final targets = unansweredVisible;
    for (var i = 0; i < targets.length; i += 10) {
      await Future.wait(
        targets.skip(i).take(10).map((r) => setPresent(r, present)),
      );
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _lockTimer?.cancel();
    super.dispose();
  }
}
