import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/features/presentation/widgets/app_dialog.dart';
import 'package:permission_app/features/presentation/widgets/admin_permit_details_dialog.dart';
import 'package:permission_app/features/presentation/widgets/admin_checkin_dialog.dart';

/// Single entry point for the table: Review, Check in and View all call this.
Future<void> showPermitDialog(
  BuildContext context,
  String permitId, {
  bool startCheckIn = false,
  PermitService? service,
}) => showDialog(
  context: context,
  builder: (_) => PermitDialog(
    permitId: permitId,
    service: service ?? PermitService(),
    startCheckIn: startCheckIn,
  ),
);

class PermitDialog extends StatefulWidget {
  const PermitDialog({
    super.key,
    required this.permitId,
    required this.service,
    this.startCheckIn = false,
  });

  final String permitId;
  final PermitService service;
  final bool startCheckIn;

  @override
  State<PermitDialog> createState() => _PermitDialogState();
}

class _PermitDialogState extends State<PermitDialog> {
  late bool _checkingIn = widget.startCheckIn;

  String get _adminId => FirebaseAuth.instance.currentUser!.uid;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _approve(PermitModel p) async {
    try {
      await widget.service.updatePermitStatus(
        _adminId,
        p.id,
        PermitStatus.active.value,
      );
    } on StateError catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _deny(PermitModel p) async {
    try {
      await widget.service.updatePermitStatus(
        _adminId,
        p.id,
        PermitStatus.denied.value,
      );
    } on StateError catch (e) {
      _snack(e.message);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<PermitModel?>(
    stream: widget.service.listenToPermit(widget.permitId),
    builder: (context, snap) {
      if (!snap.hasData && snap.connectionState == ConnectionState.waiting) {
        return const Dialog(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: CircularProgressIndicator(),
          ),
        );
      }

      final p = snap.data;
      if (p == null) {
        return const AppDialog(
          title: 'Permit not found',
          child: Text('This permit no longer exists.'),
        );
      }

      // Completed always shows details, so a student's code entry or
      // "Record without code" flips the dialog with no explicit pop.
      if (p.permitStatus == PermitStatus.completed || !_checkingIn) {
        return PermitDetailsDialog(
          permit: p,
          onApprove: () => _approve(p),
          onDeny: () => _deny(p),
          onCheckIn: p.needsCheckIn
              ? () => setState(() => _checkingIn = true)
              : null,
        );
      }

      return AppDialog(
        title: 'Check in student',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.fullName,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text('Room ${p.roomNum}'),
            const SizedBox(height: 12),
            CheckInDialog(permit: p, service: widget.service), // <- this line
          ],
        ),
      );
    },
  );
}
