// File: lib/widgets/mech_list/mech_list_dialogs.dart
// The mech list's dialogs: one column's filter, the weapons and equipment
// filter, and the column chooser. Each returns the new value, or null on
// Cancel.

import 'dart:math' as math;

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_theme.dart';
import '../../mech_columns.dart';
import '../../mech_gear.dart';
import '../hud.dart';
import 'filter_field_decoration.dart';

/// Edits [column]'s filter. Clear returns an empty filter.
Future<ColumnFilter?> showColumnFilterDialog(
  BuildContext context, {
  required MechColumn column,
  required ColumnFilter initial,
  required List<Mech> mechs,
}) => showDialog<ColumnFilter>(
  context: context,
  builder: (context) =>
      _ColumnFilterDialog(column: column, initial: initial, mechs: mechs),
);

/// Edits the weapons and equipment filter. Clear returns an empty filter.
Future<GearFilter?> showGearFilterDialog(
  BuildContext context, {
  required GearFilter initial,
  required List<Mech> mechs,
}) => showDialog<GearFilter>(
  context: context,
  builder: (context) => _GearFilterDialog(initial: initial, mechs: mechs),
);

/// Picks the optional columns to show, in [MechColumn] order.
Future<List<MechColumn>?> showColumnChooserDialog(
  BuildContext context, {
  required List<MechColumn> selected,
}) => showDialog<List<MechColumn>>(
  context: context,
  builder: (context) => _ColumnDialog(selected: selected),
);

/// Edits one column's filter: a checklist for Role, min and max fields for
/// each number of a numeric column. Pops the new filter (empty from Clear),
/// or null on Cancel.
class _ColumnFilterDialog extends StatefulWidget {
  const _ColumnFilterDialog({
    required this.column,
    required this.initial,
    required this.mechs,
  });

  final MechColumn column;
  final ColumnFilter initial;
  final List<Mech> mechs;

  @override
  State<_ColumnFilterDialog> createState() => _ColumnFilterDialogState();
}

class _ColumnFilterDialogState extends State<_ColumnFilterDialog> {
  late final Set<String> _values = Set.of(widget.initial.values);
  late final Map<String, (TextEditingController, TextEditingController)>
  _fields = {
    for (final f in widget.column.numericFields)
      f.label: (
        TextEditingController(
          text: widget.initial.ranges[f.label]?.min?.toString() ?? '',
        ),
        TextEditingController(
          text: widget.initial.ranges[f.label]?.max?.toString() ?? '',
        ),
      ),
  };

  /// Checklist choices: the values present in the catalog, in name order.
  late final List<String> _choices = {
    for (final m in widget.mechs) ?widget.column.category(m),
  }.toList()..sort();

  @override
  void dispose() {
    for (final (min, max) in _fields.values) {
      min.dispose();
      max.dispose();
    }
    super.dispose();
  }

  NumRange _range(String label) {
    final (min, max) = _fields[label]!;
    return (min: int.tryParse(min.text), max: int.tryParse(max.text));
  }

  bool get _valid => _fields.keys.every((label) {
    final r = _range(label);
    return r.min == null || r.max == null || r.min! <= r.max!;
  });

  void _apply() {
    if (!_valid) return;
    Navigator.of(context).pop(
      ColumnFilter(
        values: _values,
        ranges: {
          for (final label in _fields.keys)
            if (_range(label) case final r when r.min != null || r.max != null)
              label: r,
        },
      ),
    );
  }

  /// The lowest and highest value in the catalog, as a hint. An intro year
  /// of 0 means unknown, so it is left out.
  String _catalogSpan(NumericField f) {
    final unknownZero = widget.column == MechColumn.intro;
    final vs = [
      for (final m in widget.mechs) f.value(m),
    ].where((v) => !unknownZero || v > 0).toList();
    if (vs.isEmpty) return '';
    final lo = vs.reduce(math.min).round();
    final hi = vs.reduce(math.max).round();
    return 'Catalog: $lo–$hi';
  }

  @override
  Widget build(BuildContext context) {
    final column = widget.column;
    return AlertDialog(
      title: Text('Filter ${column.label}'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (column.hasCategories) ...[
                const Text(
                  'Show mechs with any of the checked values. None checked '
                  'shows all.',
                  style: TextStyle(fontSize: 13, color: AppColors.textDim),
                ),
                const SizedBox(height: 8),
                for (final v in _choices)
                  CheckboxListTile(
                    value: _values.contains(v),
                    title: Text(v),
                    dense: true,
                    onChanged: (on) => setState(() {
                      if (on ?? false) {
                        _values.add(v);
                      } else {
                        _values.remove(v);
                      }
                    }),
                  ),
              ],
              for (final f in column.numericFields) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          f.label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        _catalogSpan(f),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textDim,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(child: _numberField('Min', _fields[f.label]!.$1)),
                    const SizedBox(width: 10),
                    Expanded(child: _numberField('Max', _fields[f.label]!.$2)),
                  ],
                ),
              ],
              if (!_valid)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Min must not be above Max.',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(ColumnFilter.none),
          child: const Text('Clear'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _valid ? _apply : null,
          child: const Text('Apply'),
        ),
      ],
    );
  }

  Widget _numberField(String label, TextEditingController controller) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: filterFieldDecoration(label),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _apply(),
      );
}

/// Searchable checklist of every weapon and equipment name in the catalog,
/// grouped, with how many mechs carry each, and an all/any switch. Pops
/// the new filter (empty from Clear), or null on Cancel.
class _GearFilterDialog extends StatefulWidget {
  const _GearFilterDialog({required this.initial, required this.mechs});

  final GearFilter initial;
  final List<Mech> mechs;

  @override
  State<_GearFilterDialog> createState() => _GearFilterDialogState();
}

class _GearFilterDialogState extends State<_GearFilterDialog> {
  late final Set<String> _items = Set.of(widget.initial.items);
  late GearMatch _match = widget.initial.match;
  final _search = TextEditingController();
  late final _catalog = gearCatalog(widget.mechs);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Widget> _group(String label, Map<String, int> counts) {
    final q = _search.text.trim().toLowerCase();
    final names = [
      for (final n in counts.keys)
        if (q.isEmpty || n.toLowerCase().contains(q)) n,
    ];
    if (names.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
        child: Text(label, style: HudText.sectionLabel),
      ),
      for (final n in names)
        CheckboxListTile(
          value: _items.contains(n),
          dense: true,
          title: Text(n),
          secondary: Text(
            '${counts[n]}',
            style: const TextStyle(fontSize: 12, color: AppColors.textDim),
          ),
          onChanged: (on) => setState(() {
            if (on ?? false) {
              _items.add(n);
            } else {
              _items.remove(n);
            }
          }),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final list = [
      ..._group('WEAPONS', _catalog.weapons),
      ..._group('EQUIPMENT', _catalog.equipment),
    ];
    return AlertDialog(
      title: const Text('Weapons & equipment'),
      content: SizedBox(
        width: 420,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    decoration: filterFieldDecoration(
                      'Search',
                    ).copyWith(prefixIcon: const Icon(Icons.search, size: 18)),
                  ),
                ),
                const SizedBox(width: 10),
                SegmentedButton<GearMatch>(
                  segments: [
                    for (final m in GearMatch.values)
                      ButtonSegment(value: m, label: Text(m.label)),
                  ],
                  selected: {_match},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _match = s.first),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _items.isEmpty
                  ? 'Check items to show only mechs that carry them. The '
                        'number is how many mechs in the catalog do.'
                  : '${_items.length} checked',
              style: const TextStyle(fontSize: 12, color: AppColors.textDim),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Center(
                      child: Text(
                        'Nothing matches the search.',
                        style: TextStyle(color: AppColors.textDim),
                      ),
                    )
                  : ListView(children: list),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(GearFilter.none),
          child: const Text('Clear'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(
            context,
          ).pop(GearFilter(items: _items, match: _match)),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

/// Checklist of optional columns, with a reset to the defaults.
class _ColumnDialog extends StatefulWidget {
  const _ColumnDialog({required this.selected});

  final List<MechColumn> selected;

  @override
  State<_ColumnDialog> createState() => _ColumnDialogState();
}

class _ColumnDialogState extends State<_ColumnDialog> {
  late Set<MechColumn> _on = widget.selected.toSet();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Columns'),
      content: SizedBox(
        width: 280,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CheckboxListTile(
                value: true,
                onChanged: null,
                title: Text('Mech (always shown)'),
                dense: true,
              ),
              for (final c in MechColumn.values)
                CheckboxListTile(
                  value: _on.contains(c),
                  title: Text(c.label),
                  dense: true,
                  onChanged: (v) => setState(() {
                    if (v ?? false) {
                      _on.add(c);
                    } else {
                      _on.remove(c);
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() => _on = MechColumn.defaults.toSet()),
          child: const Text('Reset to default'),
        ),
        FilledButton(
          // Keep the enum order so columns do not jump around.
          onPressed: () => Navigator.of(
            context,
          ).pop(MechColumn.values.where(_on.contains).toList()),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
