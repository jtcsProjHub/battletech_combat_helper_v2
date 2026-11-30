// File: lib/widgets/mech_list_panel.dart
// Searchable, filterable, sortable mech list for the Lance Builder. The era,
// faction, and tech base filters start from the lance parameters, and each
// one's choices narrow to what the other two still allow. Weight class
// chips pick any mix of classes. Each filterable column also takes its own
// filter (number ranges, or a checklist for Role) from its header's
// right-click menu or the More filters menu, which also reaches hidden
// columns and the weapons and equipment filter.
//
// The panel owns the list's state as a MechListQuery (lib/mech_list_query.dart)
// and opens the dialogs; the filter bar and table in widgets/mech_list/ draw
// it. The selection lives in the screen.

import 'package:flutter/material.dart';

import '../lance.dart';
import '../mech_columns.dart';
import '../mech_data.dart';
import '../mech_library.dart';
import '../mech_list_query.dart';
import 'mech_list/mech_list_dialogs.dart';
import 'mech_list/mech_list_filter_bar.dart';
import 'mech_list/mech_list_table.dart';

class MechListPanel extends StatefulWidget {
  const MechListPanel({
    super.key,
    required this.library,
    required this.defaults,
    required this.selectedId,
    required this.onSelect,
    required this.isInLance,
    required this.remainingBattleValue,
  });

  final MechLibrary library;

  /// The lance parameters. Era, faction, and tech base are the default filters.
  final LanceParameters defaults;
  final String? selectedId;
  final ValueChanged<Mech> onSelect;
  final bool Function(String mechId) isInLance;
  final int remainingBattleValue;

  @override
  State<MechListPanel> createState() => _MechListPanelState();
}

class _MechListPanelState extends State<MechListPanel> {
  late MechListQuery _query = MechListQuery.forLance(widget.defaults);

  /// The search field's text; kept in step with [MechListQuery.text].
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _update(MechListQuery query) => setState(() => _query = query);

  void _reset() {
    _search.clear();
    _update(_query.resetFilters(widget.defaults));
  }

  Future<void> _editFilter(MechColumn column) async {
    final result = await showColumnFilterDialog(
      context,
      column: column,
      initial: _query.columnFilters[column] ?? ColumnFilter.none,
      mechs: widget.library.mechs,
    );
    if (result != null) _update(_query.withColumnFilter(column, result));
  }

  Future<void> _editGear() async {
    final result = await showGearFilterDialog(
      context,
      initial: _query.gear,
      mechs: widget.library.mechs,
    );
    if (result != null) _update(_query.withGear(result));
  }

  Future<void> _chooseColumns() async {
    final chosen = await showColumnChooserDialog(
      context,
      selected: _query.columns,
    );
    if (chosen != null) _update(_query.withColumns(chosen));
  }

  @override
  Widget build(BuildContext context) {
    final result = _query.apply(widget.library);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MechListFilterBar(
          query: _query,
          result: result,
          defaults: widget.defaults,
          searchController: _search,
          onChanged: _update,
          onReset: _reset,
          onChooseColumns: _chooseColumns,
          onEditFilter: _editFilter,
          onEditGear: _editGear,
        ),
        Expanded(
          child: MechListTable(
            query: _query,
            mechs: result.mechs,
            selectedId: widget.selectedId,
            isInLance: widget.isInLance,
            remainingBattleValue: widget.remainingBattleValue,
            onSelect: widget.onSelect,
            onChanged: _update,
            onEditFilter: _editFilter,
          ),
        ),
      ],
    );
  }
}
