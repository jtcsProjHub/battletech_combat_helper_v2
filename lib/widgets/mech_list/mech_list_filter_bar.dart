// File: lib/widgets/mech_list/mech_list_filter_bar.dart
// The controls above the mech list: search, the era, faction, and tech base
// dropdowns, weight class chips, Reset, Columns, More filters, and a chip for
// each active column or gear filter. Draws a MechListQuery and reports each
// change; the dialogs are opened by whoever owns the query.

import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../era.dart';
import '../../lance.dart';
import '../../mech_columns.dart';
import '../../mech_data.dart';
import '../../mech_gear.dart';
import '../../mech_labels.dart';
import '../../mech_list_query.dart';
import '../era_label.dart';
import 'filter_field_decoration.dart';

class MechListFilterBar extends StatelessWidget {
  const MechListFilterBar({
    super.key,
    required this.query,
    required this.result,
    required this.defaults,
    required this.searchController,
    required this.onChanged,
    required this.onReset,
    required this.onChooseColumns,
    required this.onEditFilter,
    required this.onEditGear,
  });

  final MechListQuery query;
  final MechListResult result;

  /// The lance parameters, to mark filters that match them.
  final LanceParameters defaults;

  /// Holds [MechListQuery.text]. Typing reports a new query.
  final TextEditingController searchController;
  final ValueChanged<MechListQuery> onChanged;
  final VoidCallback onReset;
  final VoidCallback onChooseColumns;
  final ValueChanged<MechColumn> onEditFilter;
  final VoidCallback onEditGear;

  static const _techBaseOrder = [
    TechBase.innerSphere,
    TechBase.clan,
    TechBase.mixed,
  ];

  @override
  Widget build(BuildContext context) {
    final era = result.era;
    final faction = result.faction;
    final techBase = result.techBase;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: 200,
                child: TextField(
                  controller: searchController,
                  onChanged: (t) => onChanged(query.withText(t)),
                  decoration: filterFieldDecoration('Search').copyWith(
                    hintText: 'Name or variant',
                    prefixIcon: const Icon(Icons.search, size: 18),
                  ),
                ),
              ),
              _FilterDropdown<Era?>(
                label: 'Era',
                width: 230,
                value: era,
                isDefault: era != null && era == defaults.era,
                items: [
                  const DropdownMenuItem(value: null, child: Text('Any era')),
                  for (final e in result.eras)
                    DropdownMenuItem(value: e, child: EraLabel(e)),
                ],
                onChanged: (e) => onChanged(query.withEra(e)),
              ),
              _FilterDropdown<String?>(
                label: 'Faction',
                width: 230,
                value: faction,
                isDefault: faction != null && faction == defaults.faction,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Any faction'),
                  ),
                  for (final f in result.factions)
                    DropdownMenuItem(value: f, child: Text(f)),
                ],
                onChanged: (f) => onChanged(query.withFaction(f)),
              ),
              _FilterDropdown<TechBase?>(
                label: 'Tech',
                width: 150,
                value: techBase,
                isDefault: techBase != null && techBase == defaults.techBase,
                items: [
                  const DropdownMenuItem(value: null, child: Text('Any tech')),
                  for (final t in _techBaseOrder)
                    if (result.techBases.contains(t))
                      DropdownMenuItem(value: t, child: Text(t.label)),
                ],
                onChanged: (t) => onChanged(query.withTechBase(t)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: const Text('All classes'),
                selected: query.weightClasses.isEmpty,
                showCheckmark: false,
                onSelected: (_) => onChanged(query.withAllWeightClasses()),
              ),
              for (final wc in const [
                WeightClass.light,
                WeightClass.medium,
                WeightClass.heavy,
                WeightClass.assault,
              ])
                FilterChip(
                  label: Text(wc.label),
                  selected: query.weightClasses.contains(wc),
                  showCheckmark: false,
                  onSelected: (on) => onChanged(query.withWeightClass(wc, on)),
                ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onReset,
                child: const Text('Reset filters'),
              ),
              OutlinedButton.icon(
                onPressed: onChooseColumns,
                icon: const Icon(Icons.view_column_outlined, size: 18),
                label: const Text('Columns'),
              ),
              _MoreFiltersMenu(
                query: query,
                onEditFilter: onEditFilter,
                onEditGear: onEditGear,
              ),
            ],
          ),
          if (query.hasChipFilters) ...[
            const SizedBox(height: 10),
            _ActiveFilterChips(
              query: query,
              onChanged: onChanged,
              onEditFilter: onEditFilter,
              onEditGear: onEditGear,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '${result.mechs.length} of ${result.total} mechs'
            '  ·  Orange outline: lance default',
            style: const TextStyle(fontSize: 12, color: AppColors.textDim),
          ),
        ],
      ),
    );
  }
}

/// Every filterable column, hidden or not, and the gear filter. A filled
/// icon marks the ones that are set.
class _MoreFiltersMenu extends StatelessWidget {
  const _MoreFiltersMenu({
    required this.query,
    required this.onEditFilter,
    required this.onEditGear,
  });

  final MechListQuery query;
  final ValueChanged<MechColumn> onEditFilter;
  final VoidCallback onEditGear;

  @override
  Widget build(BuildContext context) {
    Icon icon(IconData outlined, IconData filled, bool set) => Icon(
      set ? filled : outlined,
      size: 18,
      color: set ? AppColors.accent : AppColors.textDim,
    );

    return MenuAnchor(
      menuChildren: [
        for (final c in MechColumn.filterableColumns)
          MenuItemButton(
            onPressed: () => onEditFilter(c),
            leadingIcon: icon(
              Icons.filter_alt_outlined,
              Icons.filter_alt,
              query.columnFilters.containsKey(c),
            ),
            child: Text(c.label),
          ),
        const Divider(height: 1),
        MenuItemButton(
          onPressed: onEditGear,
          leadingIcon: icon(
            Icons.build_outlined,
            Icons.build_outlined,
            !query.gear.isEmpty,
          ),
          child: const Text('Weapons & equipment…'),
        ),
      ],
      builder: (context, controller, _) => OutlinedButton.icon(
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.filter_alt_outlined, size: 18),
        label: const Text('More filters'),
      ),
    );
  }
}

/// A chip per active column or gear filter: tap to edit, delete to remove.
class _ActiveFilterChips extends StatelessWidget {
  const _ActiveFilterChips({
    required this.query,
    required this.onChanged,
    required this.onEditFilter,
    required this.onEditGear,
  });

  final MechListQuery query;
  final ValueChanged<MechListQuery> onChanged;
  final ValueChanged<MechColumn> onEditFilter;
  final VoidCallback onEditGear;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final c in MechColumn.filterableColumns)
          if (query.columnFilters[c] case final f?)
            InputChip(
              avatar: const Icon(
                Icons.filter_alt,
                size: 16,
                color: AppColors.accent,
              ),
              label: Text(f.describe(c)),
              tooltip: 'Edit ${c.label} filter',
              onPressed: () => onEditFilter(c),
              deleteButtonTooltipMessage: 'Remove ${c.label} filter',
              onDeleted: () => onChanged(query.withoutColumnFilter(c)),
            ),
        if (!query.gear.isEmpty)
          InputChip(
            avatar: const Icon(
              Icons.build_outlined,
              size: 16,
              color: AppColors.accent,
            ),
            label: Text(query.gear.describe()),
            tooltip: 'Edit weapons & equipment filter',
            onPressed: onEditGear,
            deleteButtonTooltipMessage: 'Remove weapons & equipment filter',
            onDeleted: () => onChanged(query.withGear(GearFilter.none)),
          ),
      ],
    );
  }
}

/// Labelled dropdown. An orange outline marks a value that matches the lance
/// default.
class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.width,
    required this.value,
    required this.isDefault,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final double width;
  final T value;
  final bool isDefault;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: InputDecorator(
        decoration: filterFieldDecoration(label, isDefault: isDefault),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isDense: true,
            isExpanded: true,
            items: items,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}
