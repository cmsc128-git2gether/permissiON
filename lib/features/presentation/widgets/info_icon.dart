import 'package:material_ui/material_ui.dart';

class InfoIcon extends StatelessWidget {
  const InfoIcon(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: message,
    triggerMode: TooltipTriggerMode.tap,
    showDuration: const Duration(seconds: 4),
    child: const SizedBox(
      width: 44,
      height: 44,
      child: Icon(Icons.info_outline, size: 20),
    ),
  );
}
