import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/widgets/page_header.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/features/presentation/widgets/permit_dialog_shell.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/services/permit_filter.dart';
import 'admin_permit_filter_row.dart';
import 'admin_permit_table.dart';

class PermitLogsScreen extends StatefulWidget {
  const PermitLogsScreen({super.key, this.firestore});

  final FirebaseFirestore? firestore;

  @override
  State<PermitLogsScreen> createState() => _PermitLogsScreenState();
}

class _PermitLogsScreenState extends State<PermitLogsScreen> {
  late Stream<List<PermitModel>> _stream = _buildStream();
  late final Stream<List<PermitModel>> _pendingStream =
      PermitService(firestore: widget.firestore).listenToPendingPermits();
  late final Timer _tick;
  DateTime _manilaNow = _now();

  String _query = '';
  Set<PermitStatus> _statuses = PermitStatus.values.toSet();
  Set<PermitType> _types = PermitType.values.toSet();

  static DateTime _now() =>
      DateTime.now().toUtc().add(const Duration(hours: 8));

  Stream<List<PermitModel>> _buildStream() =>
      PermitService(firestore: widget.firestore).listenToAllPermits(
        filter: PermitFilter(
          statusOptions: _statuses.length == PermitStatus.values.length
              ? null
              : _statuses,
          typeOptions: _types.length == PermitType.values.length
              ? null
              : _types,
        ),
      );

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      setState(() => _manilaNow = _now());
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String get _timeLabel =>
      '${DateFormat('h:mm').format(_manilaNow)} ${_manilaNow.hour >= 12 ? 'pm' : 'am'}, '
      '${DateFormat('EEEE, MMMM d, y').format(_manilaNow)}';

  List<PermitModel> _applyFilters(List<PermitModel> all) {
    final q = _query.trim().toLowerCase();
    return all.where((p) {
      final matchesSearch =
          q.isEmpty ||
          p.fullName.toLowerCase().contains(q) ||
          p.displayName.toLowerCase().contains(q) ||
          p.roomNum.toLowerCase().contains(q);
      return matchesSearch;
    }).toList();
  }

  void _openDetails(PermitModel permit) {
    showPermitDialog(
      context,
      permit.id,
      startCheckIn: permit.needsCheckIn,
      service: PermitService(firestore: widget.firestore),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<PermitModel>>(
      stream: _stream,
      builder: (context, snap) {
        final all = snap.data ?? const <PermitModel>[];
        final rows = _applyFilters(all);

        Widget body;
        if (snap.hasError) {
          body = Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load permits.'),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => setState(() => _stream = _buildStream()),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        } else if (snap.connectionState == ConnectionState.waiting ||
            !snap.hasData) {
          body = const Center(child: CircularProgressIndicator());
        } else if (rows.isEmpty) {
          body = const Center(child: Text('No permits found.'));
        } else {
          body = PermitTable(rows: rows, onOpen: _openDetails);
        }

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StreamBuilder<List<PermitModel>>(
                stream: _pendingStream,
                builder: (context, pendingSnap) => PageHeader(
                  title: 'Permit Logs',
                  subtitle: pendingSnap.hasData
                      ? '$_timeLabel · ${pendingSnap.data!.length} permits waiting for your review.'
                      : _timeLabel,
                ),
              ),
              const SizedBox(height: 16),
              PermitFilterRow(
                statuses: _statuses,
                types: _types,
                onQueryChanged: (v) => setState(() => _query = v),
                onStatusesChanged: (v) => setState(() {
                  _statuses = v;
                  _stream = _buildStream();
                }),
                onTypesChanged: (v) => setState(() {
                  _types = v;
                  _stream = _buildStream();
                }),
              ),
              const SizedBox(height: 24),
              Expanded(child: body),
            ],
          ),
        );
      },
    );
  }
}
