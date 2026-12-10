import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_app/features/presentation/widgets/page_header.dart';
import 'package:permission_app/models/room_check_row.dart';
import 'room_check_controller.dart';

const _green = Color(0xFF2E7D32);
const _red = Color(0xFFB00020);
const _rose = Color(0xFFA8486A);
const _fieldGray = Color(0xFF9A9A9A);
const _hintGray = Color(0xFF6B616B);

class RoomCheckScreen extends StatelessWidget {
  const RoomCheckScreen({super.key, required this.controller});
  final RoomCheckController controller;

  /// Time only if it's on the night being checked, otherwise date + time.
  String _contextual(DateTime t) {
    final n = controller.night;
    final today = t.year == n.year && t.month == n.month && t.day == n.day;
    return DateFormat(today ? 'h:mm a' : 'MMM d, h:mm a').format(t);
  }

  String _type(RoomCheckRow r) {
    final t = r.permit?.permitType;
    return t == null ? '-' : t.name[0].toUpperCase() + t.name.substring(1);
  }

  String _expected(RoomCheckRow r) {
    final t = r.permit?.expectedTimeIn;
    return t == null ? '-' : _contextual(t);
  }

  String _actualIn(RoomCheckRow r) {
    if (!r.hasPermit) return '-';
    final t = r.permit!.actualTimeIn;
    return t == null ? 'Not yet' : _contextual(t);
  }

  Future<void> _onOut(BuildContext context, RoomCheckRow r) async {
    final c = controller;
    // Only a no-permit row asks; skip if already Out (that's just a retry).
    if (!r.hasPermit && c.presentOf(r) != false) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => _ConfirmDialog(
          title: 'Mark ${r.fullName} as out?',
          body: const [
            TextSpan(
              text: 'This will record a delinquency.',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(text: ' They have no filed permit for tonight.'),
          ],
          confirmLabel: 'Mark as out',
        ),
      );
      if (ok != true) return; // cancel leaves it unanswered
    }
    c.setPresent(r, false);
  }

  // Future<void> _markAllOut(BuildContext context) async {
  //   final rows = controller.unansweredVisible;
  //   if (rows.isEmpty) return;
  //   final residents = rows.length;
  //   final delinq = rows.where((r) => !r.hasPermit).length;
  //   final withPermit = residents - delinq;
  //   final ok = await showDialog<bool>(
  //     context: context,
  //     builder: (ctx) => _ConfirmDialog(
  //       title:
  //           'Mark $residents unanswered '
  //           '${residents == 1 ? 'resident' : 'residents'} as out?',
  //       body: [
  //         TextSpan(
  //           text: delinq == 0
  //               ? 'This will not record any delinquencies.'
  //               : 'This will record $delinq ${delinq == 1 ? 'delinquency' : 'delinquencies'}',
  //           style: const TextStyle(fontWeight: FontWeight.bold),
  //         ),
  //         if (delinq > 0)
  //           TextSpan(
  //             text:
  //                 ' (${delinq == 1 ? 'the row' : 'the rows'} with no filed permit). ',
  //           ),
  //         if (delinq > 0 && withPermit > 0)
  //           TextSpan(
  //             text:
  //                 'The other $withPermit have permits and are only marked out. ',
  //           ),
  //         const TextSpan(text: ' Rows already answered will not change.'),
  //       ],
  //       confirmLabel: 'Mark $residents as out',
  //     ),
  //   );
  //   if (ok == true) controller.markAllUnanswered(false);
  // }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final rows = c.visible;
        final date = DateFormat('EEEE, MMMM d, y').format(c.night);
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: 'Room Check',
                subtitle: c.locked
                    ? '$date.'
                    : '$date. Answers can be changed until 12 AM, '
                          'when the count becomes final.',
              ),
              if (c.hasError) ...[
                const SizedBox(height: 8),
                const Text(
                  'Could not load the roster. Check your connection and reopen this screen.',
                  style: TextStyle(color: _red),
                ),
              ],
              if (c.locked) ...[
                const SizedBox(height: 12),
                _LockedBanner(
                  // The cutoff is a UTC instant; show it as Manila time.
                  time: DateFormat(
                    'h:mm a',
                  ).format(c.cutoff.toUtc().add(const Duration(hours: 8))),
                  delinquencies: c.delinquencyCount,
                ),
              ],
              const SizedBox(height: 12),
              _progress(c),
              const SizedBox(height: 12),
              _filters(c),
              const SizedBox(height: 16),
              Expanded(
                child: rows.isEmpty
                    ? const Center(child: Text('No rows match.'))
                    : _table(context, c, rows),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _progress(RoomCheckController c) => Row(
    children: [
      Text(
        '${c.answeredCount} of ${c.total} answered',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      const SizedBox(width: 12),
      SizedBox(
        width: 160,
        child: LinearProgressIndicator(
          value: c.total == 0 ? 0 : c.answeredCount / c.total,
          color: _green,
          backgroundColor: Colors.grey.shade300,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    ],
  );

  static OutlineInputBorder _filterBorder(Color color, double width) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: width),
      );

  Widget _filters(RoomCheckController c) {
    return Wrap(
      spacing: 16,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        // 1. Search bar matching PermitFilterRow (260 x 44)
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

        // Floor dropdown
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Floor', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Container(
              height: 44,
              width: 170,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: _fieldGray, width: 1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int?>(
                  value: c.floor,
                  isExpanded: true,
                  dropdownColor: Colors.white,
                  style: const TextStyle(fontSize: 15, color: Colors.black87),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('All floors'),
                    ),
                    for (final f in c.floors)
                      DropdownMenuItem<int?>(value: f, child: Text('Floor $f')),
                  ],
                  onChanged: c.setFloor,
                ),
              ),
            ),
          ],
        ),

        // Segmented filter
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Status', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                backgroundColor: Colors.white,
                selectedBackgroundColor: _rose,
                selectedForegroundColor: Colors.white,
                foregroundColor: Colors.black87,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 0,
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: const BorderSide(color: _fieldGray, width: 1),
                textStyle: const TextStyle(fontSize: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              segments: [
                ButtonSegment(
                  value: false,
                  label: SizedBox(
                    height: 44,
                    child: Center(child: Text('All (${c.total})')),
                  ),
                ),
                ButtonSegment(
                  value: true,
                  label: SizedBox(
                    height: 44,
                    child: Center(
                      child: Text('Unanswered (${c.unanswered.length})'),
                    ),
                  ),
                ),
              ],
              selected: {c.onlyUnanswered},
              onSelectionChanged: (s) => c.setOnlyUnanswered(s.first),
            ),
          ],
        ),
      ],
    );
  }

  Widget _table(
    BuildContext context,
    RoomCheckController c,
    List<RoomCheckRow> rows,
  ) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal, // narrow widths
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: SingleChildScrollView(
            child: DataTable(
              dataRowMinHeight: 56,
              dataRowMaxHeight: 56,
              border: TableBorder.all(color: const Color(0xFF9A9A9A)),
              headingRowColor: const WidgetStatePropertyAll(Color(0xFFE6E6EA)),
              headingTextStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
              columnSpacing: 24,
              columns: [
                DataColumn(
                  label: Row(
                    children: [
                      const Text('ROOM NO.'),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: c.ascending
                            ? 'Sorted by room, lowest first'
                            : 'Sorted by room, highest first',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: c.toggleSort,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade700),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(Icons.unfold_more, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const DataColumn(label: Text('NAME')),
                const DataColumn(label: Text('TYPE')),
                const DataColumn(label: Text('EXPECTED TIME')),
                const DataColumn(label: Text('ACTUAL IN')),
                DataColumn(label: _answerHeader(context, c)),
              ],
              rows: [
                for (final r in rows)
                  DataRow(
                    cells: [
                      DataCell(Text(r.roomNum)),
                      DataCell(Text(r.fullName)),
                      DataCell(Text(_type(r))),
                      DataCell(Text(_expected(r))),
                      DataCell(Text(_actualIn(r))),
                      DataCell(_answerCell(context, c, r)),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _answerHeader(BuildContext context, RoomCheckController c) =>
      const Text('PERSON IS IN?');

  Widget _answerCell(
    BuildContext context,
    RoomCheckController c,
    RoomCheckRow r,
  ) {
    final a = c.presentOf(r);
    final s = c.saveOf(r);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _InOutToggle(
          value: a,
          locked: c.locked,
          onIn: () => c.setPresent(r, true),
          onOut: () => _onOut(context, r),
        ),
        const SizedBox(width: 8),
        if (!c.locked)
          if (s == SaveState.saving)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (s == SaveState.failed)
            _LinkButton('Not saved. Retry', () => c.retry(r), color: _red)
          else if (a != null)
            const Text(
              '✓ Saved',
              style: TextStyle(color: _green, fontSize: 12),
            ),
      ],
    );
  }
}

/// Small bold underlined text button, like "Mark all in" in the design.
class _LinkButton extends StatelessWidget {
  const _LinkButton(this.label, this.onTap, {this.color});
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.underline,
          color: color,
        ),
      ),
    ),
  );
}

/// Both halves stay tappable after one is selected (until the cutoff).
class _InOutToggle extends StatelessWidget {
  const _InOutToggle({
    required this.value,
    required this.locked,
    required this.onIn,
    required this.onOut,
  });

  /// true = In, false = Out, null = not answered.
  final bool? value;
  final bool locked;
  final VoidCallback onIn, onOut;

  @override
  Widget build(BuildContext context) {
    Widget half(
      String label,
      bool selected,
      Color color,
      VoidCallback onTap,
      BorderRadius br,
    ) {
      final bg = !selected
          ? Colors.white
          : (locked ? Colors.grey.shade600 : color);
      return Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: locked ? null : onTap,
          borderRadius: br,
          child: Container(
            width: 56,
            height: 44, // 44px touch target
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, borderRadius: br),
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: selected ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade700),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          half(
            'In',
            value == true,
            _green,
            onIn,
            const BorderRadius.horizontal(left: Radius.circular(7)),
          ),
          half(
            'Out',
            value == false,
            _red,
            onOut,
            const BorderRadius.horizontal(right: Radius.circular(7)),
          ),
        ],
      ),
    );
  }
}

class _LockedBanner extends StatelessWidget {
  const _LockedBanner({required this.time, required this.delinquencies});
  final String time;
  final int delinquencies;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.grey.shade200,
      border: Border.all(),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        const Icon(Icons.lock_outline, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Final count recorded at $time. ',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(
                  text:
                      '$delinquencies ${delinquencies == 1 ? 'delinquency was' : 'delinquencies were'} '
                      'recorded. Answers can no longer be changed.',
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.title,
    required this.body,
    required this.confirmLabel,
  });
  final String title, confirmLabel;
  final List<InlineSpan> body;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: Text.rich(TextSpan(children: body)),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: _red),
        onPressed: () => Navigator.pop(context, true),
        child: Text(confirmLabel),
      ),
    ],
  );
}
