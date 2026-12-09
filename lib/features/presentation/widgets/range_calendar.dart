import 'package:material_ui/material_ui.dart';
import 'package:permission_app/theme/app_theme.dart';

/// Opens the range calendar.
///
/// With [fixedStart], the start day is locked (shown in black) and the
/// student only picks the end day. Used for weekend permits.
Future<DateTimeRange?> showRangeCalendar(
  BuildContext context,
  DateTime first,
  DateTime last, {
  DateTime? fixedStart,
}) =>
    showDialog<DateTimeRange>(
      context: context,
      builder: (_) => RangeCalendarDialog(firstDate: first, lastDate: last, fixedStart: fixedStart),
    );

/// Month grid. Tap a start day, then an end day. Confirm returns the range.
/// With a fixed start, only the end day is chosen.
class RangeCalendarDialog extends StatefulWidget {
  const RangeCalendarDialog({
    super.key,
    required this.firstDate,
    required this.lastDate,
    this.fixedStart,
  });

  final DateTime firstDate;
  final DateTime lastDate;

  /// When set, this day is the permanent start and can't be changed.
  final DateTime? fixedStart;

  @override
  State<RangeCalendarDialog> createState() => _RangeCalendarDialogState();
}

class _RangeCalendarDialogState extends State<RangeCalendarDialog> {
  late DateTime _first, _last, _month;
  DateTime? _start, _end;

  bool get _startFixed => widget.fixedStart != null;

  @override
  void initState() {
    super.initState();
    _first = DateUtils.dateOnly(widget.firstDate);
    _last = DateUtils.dateOnly(widget.lastDate);
    if (_startFixed) _start = DateUtils.dateOnly(widget.fixedStart!);
    _month = DateTime((_start ?? _first).year, (_start ?? _first).month);
  }

  bool get _canGoBack => _month.isAfter(DateTime(_first.year, _first.month));
  bool get _canGoNext => _month.isBefore(DateTime(_last.year, _last.month));

  void _goTo(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  bool _enabled(DateTime d) =>
      !d.isBefore(_first) && !d.isAfter(_last) && (!_startFixed || !d.isBefore(_start!));

  void _tap(DateTime day) => setState(() {
        if (_startFixed) {
          _end = day; // the start never moves; any tap sets the end
        } else if (_start == null || _end != null || day.isBefore(_start!)) {
          _start = day; // first tap, or starting over
          _end = null;
        } else {
          _end = day;
        }
      });

  bool _isEnd(DateTime d) => d == _start || d == _end;
  bool _inRange(DateTime d) =>
      _start != null && _end != null && d.isAfter(_start!) && d.isBefore(_end!);

  Color _endColor(DateTime d) =>
      _startFixed && d == _start ? Colors.black : AppColors.flow;

  Widget _cell(DateTime day) {
    final enabled = _enabled(day);
    final isEnd = _isEnd(day);
    return InkWell(
      key: Key('day-${day.toIso8601String().substring(0, 10)}'),
      onTap: enabled ? () => _tap(day) : null,
      child: Container(
        color: _inRange(day) ? AppColors.fieldBg : Colors.transparent,
        alignment: Alignment.center,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isEnd ? _endColor(day) : Colors.transparent,
          ),
          child: Text(
            '${day.day}',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: isEnd
                  ? Colors.white
                  : enabled
                      ? AppColors.flow
                      : AppColors.ink.withValues(alpha: 0.3),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final blanks = _month.weekday % 7; // weeks start on Sunday
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    // With a fixed start, Confirm needs an end day; otherwise a start is enough.
    final canConfirm = _startFixed ? _end != null : _start != null;
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.flow),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Expanded(
                child: Text(
                  'Select Return Date',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                key: const Key('close-calendar'),
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]),
            const Divider(height: AppSpacing.sm),
            Row(children: [
              IconButton(
                key: const Key('prev-month'),
                tooltip: 'Previous month',
                icon: const Icon(Icons.chevron_left),
                onPressed: _canGoBack ? () => _goTo(-1) : null,
              ),
              Expanded(
                child: Text(
                  MaterialLocalizations.of(context).formatMonthYear(_month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.flow),
                ),
              ),
              IconButton(
                key: const Key('next-month'),
                tooltip: 'Next month',
                icon: const Icon(Icons.chevron_right),
                onPressed: _canGoNext ? () => _goTo(1) : null,
              ),
            ]),
            Row(children: [
              for (final l in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(child: Center(child: Text(l, style: const TextStyle(fontSize: 12)))),
            ]),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < blanks; i++) const SizedBox.shrink(),
                for (var d = 1; d <= days; d++) _cell(DateTime(_month.year, _month.month, d)),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                ElevatedButton(
                  style: AppTheme.flowButton,
                  onPressed: !canConfirm
                      ? null
                      : () => Navigator.of(context)
                          .pop(DateTimeRange(start: _start!, end: _end ?? _start!)),
                  child: const Text('Confirm'),
                ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}
