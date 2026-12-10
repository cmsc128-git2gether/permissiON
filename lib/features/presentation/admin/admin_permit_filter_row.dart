import 'package:material_ui/material_ui.dart';
import 'package:permission_app/models/data_enums.dart';
import 'package:permission_app/features/presentation/widgets/ring_text_field.dart'
    show authRose;

const _fieldWidth = 320.0;
const _fieldGray = Color(0xFF9A9A9A);
const _hintGray = Color(0xFF6B616B);

final _linkStyle = TextButton.styleFrom(
  foregroundColor: authRose,
  minimumSize: const Size(0, 44),
  textStyle: const TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    decoration: TextDecoration.underline,
  ),
);

class PermitFilterRow extends StatelessWidget {
  const PermitFilterRow({
    super.key,
    required this.statuses,
    required this.types,
    required this.onQueryChanged,
    required this.onStatusesChanged,
    required this.onTypesChanged,
  });

  final Set<PermitStatus> statuses;
  final Set<PermitType> types;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<Set<PermitStatus>> onStatusesChanged;
  final ValueChanged<Set<PermitType>> onTypesChanged;

  static String _cap(Enum e) => e.name[0].toUpperCase() + e.name.substring(1);

  static Color _statusColor(PermitStatus status) {
    return switch (status) {
      PermitStatus.overdue => const Color(0xFFF97316),
      PermitStatus.pending => const Color(0xFFEAB308),
      PermitStatus.active => const Color(0xFF16A34A),
      PermitStatus.denied => const Color(0xFFDC2626),
      PermitStatus.cancelled => const Color(0xFF6B7280),
      PermitStatus.completed => const Color(0xFF2563EB),
    };
  }

  static String _summary(int n, int total, String noun) {
    if (n == total) return 'All $noun selected ($total)';
    if (n == 0) return 'No $noun selected';
    return '$n of $total $noun selected';
  }

  static OutlineInputBorder _border(Color color, double width) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        _Labeled(
          label: 'Search by name or room',
          child: SizedBox(
            width: _fieldWidth,
            height: 44,
            child: TextField(
              onChanged: onQueryChanged,
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Type a name or room number to search..',
                hintStyle: const TextStyle(color: _hintGray, fontSize: 14),
                suffixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                border: _border(_fieldGray, 1),
                enabledBorder: _border(_fieldGray, 1),
                focusedBorder: _border(authRose, 2),
              ),
            ),
          ),
        ),
        _Labeled(
          label: 'Search by permit status',
          child: MultiSelectFilter<PermitStatus>(
            options: PermitStatus.values,
            selected: statuses,
            labelOf: _cap,
            colorOf: _statusColor,
            summary: _summary(
              statuses.length,
              PermitStatus.values.length,
              'status',
            ),
            onChanged: onStatusesChanged,
          ),
        ),
        _Labeled(
          label: 'Search by permit types',
          child: MultiSelectFilter<PermitType>(
            options: PermitType.values,
            selected: types,
            labelOf: _cap,
            summary: _summary(types.length, PermitType.values.length, 'types'),
            onChanged: onTypesChanged,
          ),
        ),
      ],
    );
  }
}

class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      child,
    ],
  );
}

/// Dropdown with a checklist; stays open while toggling.
class MultiSelectFilter<T> extends StatefulWidget {
  const MultiSelectFilter({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.summary,
    required this.onChanged,
    this.colorOf,
  });

  final List<T> options;
  final Set<T> selected;
  final String Function(T) labelOf;
  final Color? Function(T)? colorOf;
  final String summary;
  final ValueChanged<Set<T>> onChanged;

  @override
  State<MultiSelectFilter<T>> createState() => _MultiSelectFilterState<T>();
}

class _MultiSelectFilterState<T> extends State<MultiSelectFilter<T>> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(8);
    final color = _open ? authRose : _fieldGray;

    return SizedBox(
      width: _fieldWidth,
      child: MenuAnchor(
        onOpen: () => setState(() => _open = true),
        onClose: () => setState(() => _open = false),
        alignmentOffset: const Offset(0, 4),
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(Colors.white),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          // Same width as the field, never wider or narrower.
          minimumSize: const WidgetStatePropertyAll(Size(_fieldWidth, 0)),
          maximumSize: const WidgetStatePropertyAll(
            Size(_fieldWidth, double.infinity),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 4),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: radius,
              side: const BorderSide(color: _fieldGray),
            ),
          ),
        ),
        menuChildren: [
          CheckboxMenuButton(
            closeOnActivate: false,
            tristate: true,
            value: widget.selected.length == widget.options.length
                ? true
                : (widget.selected.isEmpty ? false : null),
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(_fieldWidth, 44)),
            ),
            onChanged: (_) {
              final allSelected =
                  widget.selected.length == widget.options.length;
              widget.onChanged(allSelected ? <T>{} : widget.options.toSet());
            },
            trailingIcon: TextButton(
              onPressed: widget.selected.isEmpty
                  ? null
                  : () => widget.onChanged(<T>{}),
              style: _linkStyle.copyWith(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Clear filters'),
            ),
            child: const Text(
              'Select all',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE5E7EB)),

          ...widget.options.map((o) {
            final dotColor = widget.colorOf?.call(o);
            return CheckboxMenuButton(
              closeOnActivate: false,
              value: widget.selected.contains(o),
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(_fieldWidth, 44)),
              ),
              onChanged: (v) {
                final next = {...widget.selected};
                v == true ? next.add(o) : next.remove(o);
                widget.onChanged(next);
              },
              child: Row(
                children: [
                  if (dotColor != null) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(widget.labelOf(o), style: const TextStyle(fontSize: 15)),
                ],
              ),
            );
          }),
        ],

        builder: (context, controller, _) => Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            borderRadius: radius,
            onTap: () =>
                controller.isOpen ? controller.close() : controller.open(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: radius,
                boxShadow: _open
                    ? [
                        BoxShadow(
                          color: authRose.withValues(alpha: 0.22),
                          spreadRadius: 3,
                        ),
                      ]
                    : const [],
              ),
              // Drawn on top so the 1px to 2px change never shifts the text.
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: color, width: _open ? 2 : 1),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.summary,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                  Icon(
                    _open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
