import 'dart:async';
import 'package:material_ui/material_ui.dart';

class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.until, required this.builder});
  final DateTime until;
  final Widget Function(BuildContext, Duration remaining) builder;
  @override
  State<Countdown> createState() => _CountdownState();
}
class _CountdownState extends State<Countdown> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.until.difference(DateTime.now());
    return widget.builder(context, left.isNegative ? Duration.zero : left);
  }
}

String mmss(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
