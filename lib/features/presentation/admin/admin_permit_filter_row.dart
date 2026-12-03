import 'package:material_ui/material_ui.dart';
import 'package:permission_app/models/data_enums.dart';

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

  static String _summary(int n, int total, String noun) {
    if (n == total) return 'All $noun selected ($total)';
    if (n == 0) return 'No $noun selected';
    return '$n of $total $noun selected';
  }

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
            width: 240,
            child: TextField(
              onChanged: onQueryChanged,
              decoration: const InputDecoration(
                hintText: 'Type a name or room number to search..',
                suffixIcon: Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ),
        _Labeled(
          label: 'Permit Status',
          child: MultiSelectFilter<PermitStatus>(
            options: PermitStatus.values,
            selected: statuses,
            labelOf: _cap,
            summary: _summary(
              statuses.length,
              PermitStatus.values.length,
              'status',
            ),
            onChanged: onStatusesChanged,
          ),
        ),
        _Labeled(
          label: 'Permit Types',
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
class MultiSelectFilter<T> extends StatelessWidget {
  const MultiSelectFilter({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.summary,
    required this.onChanged,
  });

  final List<T> options;
  final Set<T> selected;
  final String Function(T) labelOf;
  final String summary;
  final ValueChanged<Set<T>> onChanged;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: options
          .map(
            (o) => CheckboxMenuButton(
              closeOnActivate: false,
              value: selected.contains(o),
              onChanged: (v) {
                final next = {...selected};
                v == true ? next.add(o) : next.remove(o);
                onChanged(next);
              },
              child: Text(labelOf(o)),
            ),
          )
          .toList(),
      builder: (context, controller, _) => OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(200, 44)),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(summary),
            const SizedBox(width: 12),
            const Icon(Icons.keyboard_arrow_down),
          ],
        ),
      ),
    );
  }
}
