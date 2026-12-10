import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/widgets/info_icon.dart';
import 'package:permission_app/features/presentation/widgets/page_header.dart';
import 'delinquency_controller.dart';

const _rose = Color(0xFFA8486A);
const _rowTint = Color(0xFFFBE4E6);
const _repeatRed = Color(0xFF9B1C2E);
const _fieldGray = Color(0xFF9A9A9A); // <-- Add
const _hintGray = Color(0xFF6B616B);

class DelinquencyTrackerScreen extends StatefulWidget {
  const DelinquencyTrackerScreen({super.key, this.controller});

  final DelinquencyController? controller;

  @override
  State<DelinquencyTrackerScreen> createState() =>
      _DelinquencyTrackerScreenState();
}

class _DelinquencyTrackerScreenState extends State<DelinquencyTrackerScreen> {
  late final DelinquencyController _c =
      widget.controller ?? DelinquencyController();

  @override
  void dispose() {
    if (widget.controller == null) _c.dispose();
    super.dispose();
  }

  String _plural(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

  /// Manila calendar date, independent of the device time zone.
  String _date(DateTime? t) => t == null
      ? '-'
      : DateFormat('MMM d, y').format(t.toUtc().add(const Duration(hours: 8)));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final c = _c;
        final rows = c.visible;

        final Widget body;
        if (c.hasError) {
          body = const Center(child: Text('Could not load delinquency logs.'));
        } else if (c.loading) {
          body = const Center(child: CircularProgressIndicator());
        } else if (rows.isEmpty) {
          body = const Center(child: Text('No logs found.'));
        } else {
          body = _table(rows);
        }

        // Material ancestor: TextField, SegmentedButton and DataTable need one.
        return Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHeader(
                  title: 'Delinquency Tracker',
                  subtitle:
                      '${_plural(c.total, 'log')} · '
                      '${_plural(c.studentCount, 'student')} · '
                      '${_plural(c.repeatCount, 'repeat violator')}',
                ),
                const SizedBox(height: 16),
                _filters(c),
                const SizedBox(height: 16),
                Expanded(child: body),
              ],
            ),
          ),
        );
      },
    );
  }

  static OutlineInputBorder _filterBorder(Color color, double width) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: width),
      );

  Widget _filters(DelinquencyController c) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              // 1. Search bar matching PermitFilterRow
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Search by name or room',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: 320,
                    height: 44,
                    child: TextField(
                      onChanged: c.setQuery,
                      style: const TextStyle(fontSize: 15),
                      decoration: InputDecoration(
                        hintText: 'Type a name or room number to search..',
                        hintStyle: const TextStyle(
                          color: _hintGray,
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                        ),
                        suffixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: _filterBorder(_fieldGray, 1),
                        enabledBorder: _filterBorder(_fieldGray, 1),
                        focusedBorder: _filterBorder(_rose, 2),
                      ),
                    ),
                  ),
                ],
              ),

              //  Violation filter matched to 44px height & #9A9A9A border
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Search by violation type',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<DelinquencyFilter>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      backgroundColor: Colors.white,
                      selectedBackgroundColor: _rose,
                      selectedForegroundColor: Colors.white,
                      foregroundColor: Colors.black87,
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      side: const BorderSide(color: _fieldGray, width: 1),
                      textStyle: const TextStyle(fontSize: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    segments: [
                      ButtonSegment(
                        value: DelinquencyFilter.all,
                        label: SizedBox(
                          height: 44,
                          child: Center(
                            child: Text(
                              'All (${c.countFor(DelinquencyFilter.all)})',
                            ),
                          ),
                        ),
                      ),
                      ButtonSegment(
                        value: DelinquencyFilter.lateCheckIn,
                        label: Text(
                          'Late check in '
                          '(${c.countFor(DelinquencyFilter.lateCheckIn)})',
                        ),
                      ),
                      ButtonSegment(
                        value: DelinquencyFilter.noFiledPermit,
                        label: Text(
                          'No filed permit '
                          '(${c.countFor(DelinquencyFilter.noFiledPermit)})',
                        ),
                      ),
                    ],
                    selected: {c.filter},
                    onSelectionChanged: (s) => c.setFilter(s.first),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          height: 44,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text(
                'Highlighted: 3 or more logs',
                style: TextStyle(fontSize: 12),
              ),
              InfoIcon(
                'Students with 3 or more logs are shown with a pink row, a bold name and a warning badge.',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _table(List<DelinquencyRow> rows) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal, // narrow widths
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: SingleChildScrollView(
            child: DataTable(
              dataRowMinHeight: 48,
              dataRowMaxHeight: 56,
              border: TableBorder.all(color: const Color(0xFF9A9A9A)),
              headingRowColor: const WidgetStatePropertyAll(Color(0xFFE6E6EA)),
              headingTextStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
              columnSpacing: 24,
              columns: const [
                DataColumn(label: Text('STUDENT')),
                DataColumn(label: Text('ROOM NO.')),
                DataColumn(label: Text('VIOLATION')),
                DataColumn(label: Text('DESCRIPTION')),
                DataColumn(label: Text('DATE')),
                DataColumn(label: Text('REPORTED BY')),
              ],
              rows: [
                for (final r in rows)
                  DataRow(
                    color: r.isRepeat
                        ? const WidgetStatePropertyAll(_rowTint)
                        : null,
                    cells: [
                      DataCell(_student(r)),
                      DataCell(Text(r.room)),
                      DataCell(_ViolationChip(r.category)),
                      DataCell(Text(r.log.violationDescription)),
                      DataCell(Text(_date(r.log.createdAt))),
                      DataCell(Text(r.reporter)),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _student(DelinquencyRow r) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        r.name,
        style: TextStyle(
          fontWeight: r.isRepeat ? FontWeight.w800 : FontWeight.w400,
        ),
      ),
      const SizedBox(width: 8),
      _CountBadge(
        label:
            '${r.studentLogCount} ${r.studentLogCount == 1 ? 'log' : 'logs'}',
        warning: r.isRepeat,
      ),
    ],
  );
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.label, required this.warning});
  final String label;
  final bool warning;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: warning ? const Color(0xFFF8D0D6) : const Color(0xFFE6E6EA),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (warning) ...[
          const Icon(Icons.warning_amber_rounded, size: 14, color: _repeatRed),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: warning ? _repeatRed : Colors.black87,
          ),
        ),
      ],
    ),
  );
}

class _ViolationChip extends StatelessWidget {
  const _ViolationChip(this.category);
  final DelinquencyFilter category;

  @override
  Widget build(BuildContext context) {
    final late = category == DelinquencyFilter.lateCheckIn;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: late ? const Color(0xFFFFE08A) : const Color(0xFFE1CCF5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        late ? 'LATE CHECK IN' : 'NO FILED PERMIT',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: late ? const Color(0xFF5C4300) : const Color(0xFF4A2A7A),
        ),
      ),
    );
  }
}
