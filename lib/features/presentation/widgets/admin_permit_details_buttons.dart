import 'package:material_ui/material_ui.dart';

enum ActionState { idle, denyExpanded, approveExpanded, denying, approving }

const _red = Color(0xFFB00020);
const _green = Color(0xFF2E7D32);

class PermitActionButtons extends StatefulWidget {
  const PermitActionButtons({
    super.key,
    required this.onApprove,
    required this.onDeny,
  });

  final Future<void> Function() onApprove;
  final Future<void> Function() onDeny;

  @override
  State<PermitActionButtons> createState() => _PermitActionButtonsState();
}

class _PermitActionButtonsState extends State<PermitActionButtons> {
  ActionState _state = ActionState.idle;

  Future<void> _run(ActionState busy, Future<void> Function() action) async {
    setState(() => _state = busy);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _state = ActionState.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final denyCollapsed = _state == ActionState.approveExpanded;
    final approveCollapsed = _state == ActionState.denyExpanded;

    return Row(
      children: [
        if (denyCollapsed)
          _SmallButton(
            icon: Icons.chevron_right,
            color: _red,
            onTap: () => setState(() => _state = ActionState.idle),
          )
        else
          Expanded(
            child: _BigButton(
              label: switch (_state) {
                ActionState.denyExpanded => 'Confirm denial',
                ActionState.denying => 'Denying..',
                _ => 'Deny',
              },
              color: _red,
              onTap: switch (_state) {
                ActionState.idle => () => setState(
                  () => _state = ActionState.denyExpanded,
                ),
                ActionState.denyExpanded => () => _run(
                  ActionState.denying,
                  widget.onDeny,
                ),
                _ => null,
              },
            ),
          ),
        const SizedBox(width: 8),
        if (approveCollapsed)
          _SmallButton(
            icon: Icons.chevron_left,
            color: _green,
            onTap: () => setState(() => _state = ActionState.idle),
          )
        else
          Expanded(
            child: _BigButton(
              label: switch (_state) {
                ActionState.approveExpanded => 'Confirm approval',
                ActionState.approving => 'Approving..',
                _ => 'Approve',
              },
              color: _green,
              onTap: switch (_state) {
                ActionState.idle => () => setState(
                  () => _state = ActionState.approveExpanded,
                ),
                ActionState.approveExpanded => () => _run(
                  ActionState.approving,
                  widget.onApprove,
                ),
                _ => null,
              },
            ),
          ),
      ],
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback? onTap; // null = disabled/dimmed

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: color,
        disabledBackgroundColor: color.withValues(alpha: 0.6),
        disabledForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    ),
  );
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    width: 48,
    child: FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        padding: EdgeInsets.zero,
        backgroundColor: color,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Icon(icon, color: Colors.white),
    ),
  );
}
