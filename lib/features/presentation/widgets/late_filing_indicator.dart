import 'package:material_ui/material_ui.dart';

class LateFilingIndicator extends StatelessWidget {
  const LateFilingIndicator({
    super.key,
    required this.isLateFiling,
    required this.time,
    required this.lateFilingReasonText,
  });

  final bool isLateFiling;
  final String time;
  final String lateFilingReasonText;

  static const _background = Color(0xFFFFF8E1);
  static const _border = Color(0xFFF59E0B);
  static const _icon = Color(0xFFD97706);
  static const _text = Color(0xFF1A1A1A);

  @override
  Widget build(BuildContext context) {
    if (!isLateFiling) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 32, color: _icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Filed past deadline',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Filed at past 6PM deadline',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: _text,
                  ),
                ),
                Text(
                  'Filed at $time',
                  style: const TextStyle(fontSize: 14, color: _text),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: _border),
                ),
                const Text(
                  'Reason',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _text),
                ),
                Text(
                  lateFilingReasonText,
                  style: const TextStyle(fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
