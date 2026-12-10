import 'package:clock/clock.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// Project Imports
import 'package:permission_app/features/presentation/dormer/permits/permit_request.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_summary.dart';
import 'package:permission_app/features/presentation/dormer/permits/permit_validators.dart';
import 'package:permission_app/features/presentation/widgets/error_state.dart';
import 'package:permission_app/features/presentation/widgets/loading_state.dart';
import 'package:permission_app/features/presentation/widgets/range_calendar.dart';
import 'package:permission_app/features/presentation/widgets/step_indicator.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/router/app_router.dart';
import 'package:permission_app/theme/app_theme.dart';
import 'package:permission_app/features/presentation/dormer/permits/late_filing_dialog.dart';
import 'package:permission_app/services/permit_service.dart';
import 'package:permission_app/features/presentation/widgets/app_dialog.dart';


import 'package:permission_app/utils/format.dart' as utils;

typedef PickTime = Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial);
typedef PickDateRange = Future<DateTimeRange?> Function(
    BuildContext context, DateTime first, DateTime last);

DateTime _systemNow() => clock.now();

// ----- WIDGETS -----

/// Weekend calendar: the first day offered is the fixed start.
Future<DateTimeRange?> _pickWeekendRange(BuildContext c, DateTime first, DateTime last) =>
    showRangeCalendar(c, first, last, fixedStart: first);

Future<TimeOfDay?> _systemPickTime(BuildContext c, TimeOfDay initial) =>
    showTimePicker(context: c, initialTime: initial);

const _headingStyle = TextStyle(fontSize: 22, fontWeight: FontWeight.w800);
const _maxContentWidth = 480.0;


class PermitWizardScreen extends StatefulWidget {
  const PermitWizardScreen({
    super.key,
    required this.userId,
    required this.loadFiler,
    required this.createPermit,
    this.now = _systemNow,
    this.pickTime = _systemPickTime,
    this.pickDateRange = _pickWeekendRange,
    this.lateReason,
  });

  /// Null when nobody is signed in. Filing is blocked.
  final String? userId;
  final Future<PermitFiler> Function() loadFiler;
  final Future<void> Function(NewPermitRequest request, {String? lateReason}) createPermit;
  final DateTime Function() now;
  final PickTime pickTime;
  final PickDateRange pickDateRange;
  final String? lateReason;

  @override
  State<PermitWizardScreen> createState() => _PermitWizardScreenState();
}

class _PermitWizardScreenState extends State<PermitWizardScreen> {
  static const _stepLabels = ['Type', 'Details', 'Confirm'];
  static const _autoReturnTime = TimeOfDay(hour: 23, minute: 0); // all by 11 pm

  final _detailsKey = GlobalKey<FormState>();
  // Owned here (not in the step widgets) so Prev keeps what was typed.
  final _purpose = TextEditingController();
  final _destination = TextEditingController();
  final _contactPerson = TextEditingController();
  final _contactNumber = TextEditingController();

  int _step = 0;
  PermitType? _type;
  DateTimeRange? _range;
  PermitFiler? _filer;
  bool _loadingFiler = true;
  bool _loadFailed = false;
  bool _submitting = false;
  late String? _lateReason = widget.lateReason;

  @override
  void initState() {
    super.initState();
    _loadFiler();
  }

  @override
  void dispose() {
    _purpose.dispose();
    _destination.dispose();
    _contactPerson.dispose();
    _contactNumber.dispose();
    super.dispose();
  }

  Future<void> _loadFiler() async {
    try {
      final filer = await widget.loadFiler();
      if (!mounted) return;
      setState(() {
        _filer = filer;
        _loadingFiler = false;
        _loadFailed = false;
      });
    } catch (e) {
      debugPrint('LOAD FILER ERROR: $e');
      if (!mounted) return;
      setState(() {
        _loadingFiler = false;
        _loadFailed = true;
      });
    }
  }

  void _retry() {
    setState(() {
      _loadingFiler = true;
      _loadFailed = false;
    });
    _loadFiler();
  }

  DateTime get _today {
    final n = PermitValidators.manilaWall(widget.now());
    return DateTime(n.year, n.month, n.day);
  }


  /// first day of a weekend permit: the day the permit is filed.
  DateTime get _weekendStart => _today;


  /// The return time used to build the request.
    TimeOfDay get _effectiveTime => _autoReturnTime;  // When overnight/weekend become automatic:
  //   => _type == PermitType.late ? _time : _autoReturnTime;

  DateTime? get _returnAt => _type == null
      ? null
      : PermitSchedule.returnAt(
          _type!,
          now: widget.now(),
          hour: _effectiveTime.hour,
          minute: _effectiveTime.minute,
          endDate: _range?.end,
        );

  /// True once every field on the details step has something in it. The Next
  /// button stays disabled until then; format checks still run on tap.
  bool get _detailsFilled =>
      _destination.text.trim().isNotEmpty &&
      _purpose.text.trim().isNotEmpty &&
      _contactPerson.text.trim().isNotEmpty &&
      _contactNumber.text.trim().isNotEmpty &&
      (_type != PermitType.weekend || _range != null);

  NewPermitRequest _buildRequest() => NewPermitRequest(
        userId: widget.userId!,
        filer: _filer!,
        type: _type!,
        purpose: _purpose.text.trim(),
        destination: _destination.text.trim(),
        expectedReturn: _returnAt!,
        startDate: _type == PermitType.weekend ? _range!.start : null,
        contactPerson: _contactPerson.text.trim(),
        contactNumber: _contactNumber.text.trim(),
      );

  void _chooseType(PermitType? v) => setState(() {
        if (v == _type) return;
        _type = v;
        _range = null;
      });

Future<void> _next() async {
  if (_step == 1 && !_detailsKey.currentState!.validate()) return;
  setState(() => _step++);
}

  /// The "<" in the app bar and the Prev button: one step back, or home from
  /// the first step.
  void _back() {
    if (_step > 0) {
      setState(() => _step--);
    } else {
      context.go(AppRoutes.home);
    }
  }

    Future<void> _confirm() async {
    if (_submitting) return; // synchronous guard
    final request = _buildRequest();

    // asks for late reason BEFORE locking _submitting = true
    if (_lateReason == null && PermitService.isAfterFilingCutoff(widget.now())) {
      final reason = await showLateFilingDialog(context);
      if (reason == null || !mounted) return;
      _lateReason = reason;
    }

    setState(() => _submitting = true);
    try {
      await widget.createPermit(request, lateReason: _lateReason);
      if (!mounted) return;
      await _showSuccess(request);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not submit your request. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

    Future<void> _showSuccess(NewPermitRequest request) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AppDialog(
        title: 'Permit request submitted',
        maxWidth: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PermitSummary(request),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                style: AppTheme.flowButton,
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Okay'),
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted) context.go(AppRoutes.home);
  }


  // ---- layout ----

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 6,
          scrolledUnderElevation: 6,
          shadowColor: Colors.black.withValues(alpha: 0.35),
          centerTitle: true,
          leading: IconButton(
            key: const Key('back'),
            tooltip: 'Back',
            icon: const Icon(Icons.chevron_left),
            onPressed: _submitting ? null : () => context.go(AppRoutes.home),
          ),
          title: const Text(
            'Permit Request Form',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        body: _content(),
      );

    Widget _content() {
    if (widget.userId == null) {
      return const ErrorState(message: 'You need to be signed in to file a permit.');
    }
    if (_loadingFiler) return const LoadingState();
    if (_loadFailed || _filer == null) {
      return ErrorState(
        message: "We couldn't load your profile, so you can't file a permit right now.",
        onRetry: _retry,
      );
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxContentWidth),
        child: Column(children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StepIndicator(current: _step, labels: _stepLabels),
                  const SizedBox(height: AppSpacing.lg),
                  switch (_step) {
                    0 => _typeStep(),
                    1 => _detailsStep(),
                    _ => _confirmStep(),
                  },
                ],
              ),
            ),
          ),
          _buttons(),
        ]),
      ),
    );
  }


  Widget _heading(Widget title, String subtitle) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        title,
        const SizedBox(height: AppSpacing.xs),
        Text(subtitle, style: TextStyle(color: AppColors.ink.withValues(alpha: 0.55))),
      ]);

    InputDecoration _decoration({
    String? hint,
    String? helper,
    String? error,
    Widget? suffix,
  }) =>
      InputDecoration(
        hintText: hint,
        hintStyle: _hint,
        helperText: helper,
        errorText: error,
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: const Color.fromARGB(255, 0, 0, 0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: const Color.fromARGB(255, 0, 0, 0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.ink, width: 1.5),
        ),
      );


  Widget _typeStep() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading(const Text('Permit Type', style: _headingStyle),
            'What type of permit would you like to get?'),
        const SizedBox(height: AppSpacing.sm),
        RadioGroup<PermitType>(
          groupValue: _type,
          onChanged: _chooseType,
          child: Column(children: [
            for (final t in PermitType.values)
              RadioListTile<PermitType>(
                contentPadding: EdgeInsets.zero,
                value: t,
                title: Text(t.label),
              ),
          ]),
        ),
      ]);

  Widget _detailsStep() {
    final type = _type!;
    return Form(
      key: _detailsKey,
      onChanged: () => setState(() {}), // keeps the Next button's enabled state current
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading(
          Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: type.label,
                  style: const TextStyle(decoration: TextDecoration.underline)),
              const TextSpan(text: ' Details'),
            ]),
            style: _headingStyle,
          ),
          'Enter details for your ${type.name} permit.',
        ),
        const SizedBox(height: AppSpacing.md),
        _Labeled(
          'Where will you be going?',
          TextFormField(
            key: const Key('destination'),
            controller: _destination,
            decoration: _decoration(hint: 'Iloilo City'),
            validator: (v) => PermitValidators.notBlank(v, 'Destination is required'),
          ),
        ),
        _Labeled(
          'What will you be doing outside?',
          TextFormField(
            key: const Key('purpose'),
            controller: _purpose,
            decoration: _decoration(hint: 'Go home'),
            validator: (v) => PermitValidators.notBlank(v, 'Purpose is required'),
          ),
        ),
        // Weekend only: the start is fixed, the student picks the end date.
        if (type == PermitType.weekend) _endDateField(),
        _returnNote(),
        _Labeled(
          'Who should we contact to ask about you?',
          TextFormField(
            key: const Key('contact-person'),
            controller: _contactPerson,
            decoration: _decoration(hint: 'Juan Dela Cruz'),
            validator: (v) => PermitValidators.notBlank(v, 'Contact person is required'),
          ),
        ),
        _Labeled(
          "What's their contact number?",
          TextFormField(
            key: const Key('contact-number'),
            controller: _contactNumber,
            keyboardType: TextInputType.phone,
            decoration: _decoration(hint: '09XXXXXXXXX'),
            validator: PermitValidators.phone,
          ),
        ),
      ]),
    );
  }

  TextStyle get _hint => TextStyle(
        color: Colors.grey.shade400,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      );

  Widget _endDateField() {
    final start = _weekendStart;
    return _Labeled(
      'When will you return?',
      FormField<DateTimeRange>(
        validator: (_) => PermitValidators.dates(_range?.start, _range?.end),
        builder: (field) {
          final r = _range;
          return InkWell(
            key: const Key('dates'),
            onTap: () async {
              // The calendar opens at the fixed start; only the end moves.
              final picked = await widget.pickDateRange(
                  context, start, start.add(const Duration(days: 365)));
              if (picked == null || !mounted) return;
              final end = DateUtils.dateOnly(picked.end);
              if (end.isBefore(start)) return;
              setState(() => _range = DateTimeRange(start: start, end: end));
              field.didChange(_range);
              field.validate();
            },
            child: InputDecorator(
              decoration: _decoration(
                helper: 'Leaving ${utils.formatNumericDate(start)}',
                error: field.errorText,
                suffix: const Icon(Icons.calendar_today_outlined),
              ),
              child: Text(
                r == null ? 'MM/DD/YYYY' : utils.formatNumericDate(r.end),
                style: r == null ? _hint : null,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _returnNote() {
  final r = _returnAt;
  return Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Row(children: [
      const Icon(Icons.schedule),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Text(
          r == null
              ? 'Return by ${_autoReturnTime.format(context)} on your last day'
              : 'Return by ${utils.formatDateTime(r)}',
        ),
      ),
    ]),
  );
}

  Widget _confirmStep() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading(const Text('Confirm Form Details', style: _headingStyle),
            'Ensure the details you input is correct.'),
        const SizedBox(height: AppSpacing.md),
        PermitSummary(_buildRequest()),
      ]);

  Widget _buttons() => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(children: [
            if (_step > 0)
              OutlinedButton(
                style: AppTheme.flowOutlineButton,
                onPressed: _submitting ? null : _back,
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.chevron_left),
                  Text('Prev'),
                ]),
              ),
            const Spacer(),
            if (_step < 2)
              ElevatedButton(
                style: AppTheme.flowButton,
                // disabled until input is valid
                onPressed: switch (_step) {
                  0 => _type == null ? null : _next,
                  _ => _detailsFilled ? _next : null,
                },
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Next'),
                  Icon(Icons.chevron_right),
                ]),
              )
            else
              ElevatedButton(
                style: AppTheme.flowButton,
                onPressed: _submitting ? null : _confirm,
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Submit'),
                  Icon(Icons.chevron_right),
                ]),
              ),
          ]),
        ),
      );
}

/// label above field
class _Labeled extends StatelessWidget {
  const _Labeled(this.label, this.child);

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: AppSpacing.xs),
          child,
        ]),
      );
}