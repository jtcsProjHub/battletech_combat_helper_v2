// File: lib/widgets/mech_list/mech_list_table.dart
// The mech list's table: a header that sorts on tap and offers sort and
// filter on right-click, and a row per mech. Scrolls sideways when the
// columns don't fit. Draws a MechListQuery's sort and columns and reports
// changes; the filter dialog is opened by whoever owns the query.

import 'dart:math' as math;

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../mech_columns.dart';
import '../../mech_labels.dart';
import '../../mech_list_query.dart';

class MechListTable extends StatelessWidget {
  const MechListTable({
    super.key,
    required this.query,
    required this.mechs,
    required this.selectedId,
    required this.isInLance,
    required this.remainingBattleValue,
    required this.onSelect,
    required this.onChanged,
    required this.onEditFilter,
  });

  final MechListQuery query;

  /// Already filtered and sorted.
  final List<Mech> mechs;
  final String? selectedId;
  final bool Function(String mechId) isInLance;

  /// Mechs not in the lance that cost more show their BV in red.
  final int remainingBattleValue;
  final ValueChanged<Mech> onSelect;
  final ValueChanged<MechListQuery> onChanged;
  final ValueChanged<MechColumn> onEditFilter;

  static const double _nameMinWidth = 220;
  static const double _rowHeight = 40;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fixed = query.columns.fold<double>(0, (s, c) => s + c.width);
        final width = math.max(
          constraints.maxWidth,
          fixed + _nameMinWidth + 16,
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            height: constraints.maxHeight,
            child: Column(
              children: [
                _Header(
                  query: query,
                  onChanged: onChanged,
                  onEditFilter: onEditFilter,
                ),
                Expanded(
                  child: mechs.isEmpty
                      ? const Center(
                          child: Text(
                            'No mechs match these filters.',
                            style: TextStyle(color: AppColors.textDim),
                          ),
                        )
                      : ListView.builder(
                          itemCount: mechs.length,
                          itemExtent: _rowHeight,
                          itemBuilder: (context, i) {
                            final m = mechs[i];
                            final inLance = isInLance(m.id);
                            return _MechRow(
                              mech: m,
                              columns: query.columns,
                              selected: m.id == selectedId,
                              inLance: inLance,
                              overBudget:
                                  !inLance && m.bv > remainingBattleValue,
                              onTap: () => onSelect(m),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _HeaderAction { sortAscending, sortDescending, filter, clearFilter }

class _Header extends StatelessWidget {
  const _Header({
    required this.query,
    required this.onChanged,
    required this.onEditFilter,
  });

  final MechListQuery query;
  final ValueChanged<MechListQuery> onChanged;
  final ValueChanged<MechColumn> onEditFilter;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(child: _cell(context, 'Mech', null)),
          for (final c in query.columns)
            SizedBox(
              width: c.width,
              child: _cell(context, c.label, c, right: c.numeric),
            ),
        ],
      ),
    );
  }

  /// [column] is null for the name column.
  Widget _cell(
    BuildContext context,
    String label,
    MechColumn? column, {
    bool right = false,
  }) {
    final active = query.sortColumn == column;
    final filtered = column != null && query.columnFilters.containsKey(column);
    return Semantics(
      label: filtered ? 'Sort by $label, filtered' : 'Sort by $label',
      button: true,
      excludeSemantics: true,
      child: Tooltip(
        message: 'Right-click for sort and filter options',
        waitDuration: const Duration(seconds: 1),
        child: GestureDetector(
          onSecondaryTapUp: (d) =>
              _showMenu(context, column, filtered, d.globalPosition),
          child: InkWell(
            onTap: () => onChanged(query.toggleSort(column)),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: right ? Alignment.centerRight : Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.3,
                        color: active ? AppColors.accent : AppColors.textDim,
                      ),
                    ),
                  ),
                  if (active)
                    Icon(
                      query.ascending
                          ? Icons.arrow_upward
                          : Icons.arrow_downward,
                      size: 12,
                      color: AppColors.accent,
                    ),
                  // Marks a filtered column; the chip above says how.
                  if (filtered)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(left: 4),
                      decoration: const BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Right-click menu on a column header: sort either way, and filter.
  Future<void> _showMenu(
    BuildContext context,
    MechColumn? column,
    bool filtered,
    Offset globalPosition,
  ) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final action = await showMenu<_HeaderAction>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(
          value: _HeaderAction.sortAscending,
          child: _MenuRow(Icons.arrow_upward, 'Sort ascending'),
        ),
        const PopupMenuItem(
          value: _HeaderAction.sortDescending,
          child: _MenuRow(Icons.arrow_downward, 'Sort descending'),
        ),
        if (column != null && column.filterable) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: _HeaderAction.filter,
            child: _MenuRow(Icons.filter_alt_outlined, 'Filter…'),
          ),
          if (filtered)
            const PopupMenuItem(
              value: _HeaderAction.clearFilter,
              child: _MenuRow(Icons.filter_alt_off_outlined, 'Clear filter'),
            ),
        ],
      ],
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case _HeaderAction.sortAscending:
        onChanged(query.sortedBy(column, ascending: true));
      case _HeaderAction.sortDescending:
        onChanged(query.sortedBy(column, ascending: false));
      case _HeaderAction.filter:
        onEditFilter(column!);
      case _HeaderAction.clearFilter:
        onChanged(query.withoutColumnFilter(column!));
    }
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: AppColors.textDim),
      const SizedBox(width: 12),
      Text(label),
    ],
  );
}

class _MechRow extends StatelessWidget {
  const _MechRow({
    required this.mech,
    required this.columns,
    required this.selected,
    required this.inLance,
    required this.overBudget,
    required this.onTap,
  });

  final Mech mech;
  final List<MechColumn> columns;
  final bool selected;
  final bool inLance;
  final bool overBudget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.panelActive : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: selected ? AppColors.accent : Colors.transparent,
                width: 3,
              ),
              bottom: const BorderSide(color: Color(0xFF1E242B)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          mech.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        mech.variant,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textDim,
                        ),
                      ),
                      if (inLance) ...[
                        const SizedBox(width: 8),
                        const _InLanceBadge(),
                      ],
                    ],
                  ),
                ),
              ),
              for (final c in columns)
                SizedBox(
                  width: c.width,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      c.text(mech),
                      textAlign: c.numeric ? TextAlign.right : TextAlign.left,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: c == MechColumn.battleValue && overBudget
                            ? const Color(0xFFFF7A6A)
                            : AppColors.text,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InLanceBadge extends StatelessWidget {
  const _InLanceBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      color: const Color(0xFF5FB35A),
      child: const Text(
        'IN LANCE',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: AppColors.background,
        ),
      ),
    );
  }
}
