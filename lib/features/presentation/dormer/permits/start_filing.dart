import 'package:clock/clock.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/dormer/permits/late_filing_dialog.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_validators.dart';
import 'package:permission_app/router/app_router.dart';

/// Filing at or after 6:00 PM Manila time is "late filing".
bool isAfterFilingCutoff(DateTime t) =>
    PermitValidators.manilaWall(t).hour >= 18;

// Disable the "file a permit" button after 9:00 PM Manila time, and before 5:00 AM.
bool isFilingClosed(DateTime t) {
  final h = PermitValidators.manilaWall(t).hour;
  return h >= 21 || h < 5;
}

/// The clock used when a filing starts. Previews replace it.
DateTime Function() filingNow = () => clock.now();

/// Call this from every "file a permit" button.
/// Before the cutoff it opens the wizard. After it, the student must give a
/// reason first, and the reason travels to the wizard as the route's `extra`.
Future<void> startFiling(
  BuildContext context, {
  required Future<bool> Function() hasPending,
}) async {
  if (isFilingClosed(filingNow())) return;

  if (await hasPending()) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('You already have a pending permit.')),
    );
    return;
  }
  if (!context.mounted) return;

  String? reason;
  if (isAfterFilingCutoff(filingNow())) {
    reason = await showLateFilingDialog(context);
    if (reason == null || !context.mounted) return; // cancelled
  }
  context.push(AppRoutes.newPermit, extra: reason);
}
