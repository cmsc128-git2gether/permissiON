import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/widgets/status_chip.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/models/permit_model.dart';
import 'package:intl/intl.dart';
import 'package:permission_app/features/presentation/widgets/info_icon.dart';

const _rose = Color(0xFFA8486A);
const _actionWidth = 140.0; 
const _actionSize = Size(_actionWidth, 44);
const _buttonShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(6)),
);

String _label(Enum e) => e.name[0].toUpperCase() + e.name.substring(1);

class PermitTable extends StatelessWidget {
  const PermitTable({super.key, required this.rows, this.onOpen});
  final List<PermitModel> rows;
  final void Function(PermitModel permit)? onOpen;

  @override
  Widget build(BuildContext context) {
    final sortedRows = [...rows]
      ..sort((a, b) {
        final aPending = a.permitStatus == PermitStatus.pending ? 0 : 1;
        final bPending = b.permitStatus == PermitStatus.pending ? 0 : 1;
        return aPending.compareTo(bPending);
      });

    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        scrollDirection: Axis.horizontal, // narrow widths
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: c.maxWidth),
          child: SingleChildScrollView(
            child: DataTable(
              dataRowMinHeight: 48,
              dataRowMaxHeight: double.infinity,
              border: TableBorder.all(color: const Color(0xFF9A9A9A)),
              headingRowColor: const WidgetStatePropertyAll(Color(0xFFE6E6EA)),
              headingTextStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
              columnSpacing: 24,
              columns: [
                DataColumn(label: Text('NAME')),
                DataColumn(label: Text('ROOM NO.')),
                DataColumn(label: Text('TYPE')),
                DataColumn(label: Text('DESTINATION')),
                DataColumn(label: Text('PURPOSE')),
                DataColumn(
                  label: Row(
                    children: [
                      Text('STATUS'),
                      InfoIcon('Pending, Active, Completed or Denied'),
                    ],
                  ),
                ),
                DataColumn(
                  label: SizedBox(
                    width: _actionWidth,
                    child: Row(
                      children: [
                      Text('ACTION'),
                      InfoIcon(
                        'Review pending permits, check in active ones, or view the rest',
                      ),
                      ],
                    ),
                  ),
                ),
              ],
              rows: sortedRows
                  .map((p) => _permitRow(p, onOpen: () => onOpen?.call(p)))
                  .toList(),
            ),
          ),
        ),
      ),
    );
  }
}

DataRow _permitRow(PermitModel item, {required VoidCallback onOpen}) {
  final isReview = item.permitStatus == PermitStatus.pending;
  final isCheckIn = item.needsCheckIn;
  final label = isReview ? 'Review' : (isCheckIn ? 'Check in' : 'View');

  return DataRow(
    color: item.isLateFiling
        ? WidgetStatePropertyAll(Colors.amber.withValues(alpha: 0.12))
        : null,
    cells: [
      DataCell(
        Row(
          children: [
            Text(item.fullName),
            if (item.isLateFiling)
              Tooltip(
                message:
                    'Filed at ${DateFormat('h:mm a').format(item.createdAt)}',
                triggerMode: TooltipTriggerMode.tap,
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    Icons.error_outline,
                    size: 20,
                    color: Colors.amber,
                  ),
                ),
              ),
          ],
        ),
      ),
      DataCell(Text(item.roomNum)),
      DataCell(Text(_label(item.permitType))),
      DataCell(Text(item.destination)),
      DataCell(Text(item.purpose)),
      DataCell(StatusChip(item.permitStatus)),
            DataCell(
        SizedBox(
          width: _actionWidth,
          child: (isReview || isCheckIn)
              ? FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _rose,
                    minimumSize: _actionSize,
                    maximumSize: _actionSize,
                    padding: EdgeInsets.zero,
                    shape: _buttonShape,
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: onOpen,
                  child: Text(label),
                )
              : OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _rose,
                    side: const BorderSide(color: _rose),
                    minimumSize: _actionSize,
                    maximumSize: _actionSize,
                    padding: EdgeInsets.zero,
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: onOpen,
                  child: Text(label),
                ),
        ),
      ),
    ],
  );
}
