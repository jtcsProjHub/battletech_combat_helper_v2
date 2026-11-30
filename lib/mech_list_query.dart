// File: lib/mech_list_query.dart
// What the Lance Builder's mech list shows: its filters, sort, and visible
// columns, and the list they produce from the catalog. A query is immutable;
// each change returns a new one. The widgets in lib/widgets/mech_list/ draw
// it and report changes.

import 'era.dart';
import 'lance.dart';
import 'mech_columns.dart';
import 'mech_data.dart';
import 'mech_gear.dart';
import 'mech_library.dart';

class MechListQuery {
  const MechListQuery({
    this.text = '',
    this.era,
    this.faction,
    this.techBase,
    this.weightClasses = const {},
    this.columnFilters = const {},
    this.gear = GearFilter.none,
    this.sortColumn = MechColumn.battleValue,
    this.ascending = false,
    this.columns = MechColumn.defaults,
  });

  /// Era, faction, and tech base from the lance; everything else default.
  factory MechListQuery.forLance(LanceParameters defaults) => MechListQuery(
    era: defaults.era,
    faction: defaults.faction,
    techBase: defaults.techBase,
  );

  /// Matched against name and variant.
  final String text;

  /// Null means any.
  final Era? era;

  /// Null means any.
  final String? faction;

  /// Null means any.
  final TechBase? techBase;

  /// Empty means every class.
  final Set<WeightClass> weightClasses;

  /// Only non-empty filters are kept.
  final Map<MechColumn, ColumnFilter> columnFilters;
  final GearFilter gear;

  /// Null sorts by name.
  final MechColumn? sortColumn;
  final bool ascending;

  /// The optional columns shown, in [MechColumn] order. The name column is
  /// always shown.
  final List<MechColumn> columns;

  /// True when a column or gear filter is set, which the list shows as chips.
  bool get hasChipFilters => columnFilters.isNotEmpty || !gear.isEmpty;

  MechListQuery withText(String text) => _copy(text: text);

  MechListQuery withEra(Era? era) => _copy(era: era);

  MechListQuery withFaction(String? faction) => _copy(faction: faction);

  MechListQuery withTechBase(TechBase? techBase) => _copy(techBase: techBase);

  /// Adds or removes one class.
  MechListQuery withWeightClass(WeightClass weightClass, bool on) => _copy(
    weightClasses: on
        ? {...weightClasses, weightClass}
        : ({...weightClasses}..remove(weightClass)),
  );

  MechListQuery withAllWeightClasses() => _copy(weightClasses: const {});

  /// An empty [filter] removes the column's filter.
  MechListQuery withColumnFilter(MechColumn column, ColumnFilter filter) =>
      _copy(
        columnFilters: {...columnFilters}
          ..remove(column)
          ..addAll({if (!filter.isEmpty) column: filter}),
      );

  MechListQuery withoutColumnFilter(MechColumn column) =>
      withColumnFilter(column, ColumnFilter.none);

  MechListQuery withGear(GearFilter gear) => _copy(gear: gear);

  /// Sorts by [column], or by name when null. The current sort column flips
  /// direction; a new one starts ascending for names and text, descending
  /// for numbers.
  MechListQuery toggleSort(MechColumn? column) => column == sortColumn
      ? _copy(ascending: !ascending)
      : sortedBy(column, ascending: column == null || !column.numeric);

  MechListQuery sortedBy(MechColumn? column, {required bool ascending}) =>
      _copy(sortColumn: column, ascending: ascending);

  MechListQuery withColumns(List<MechColumn> columns) =>
      _copy(columns: List.unmodifiable(columns));

  /// Every filter back to the lance defaults. Sort and columns stay.
  MechListQuery resetFilters(LanceParameters defaults) => MechListQuery(
    era: defaults.era,
    faction: defaults.faction,
    techBase: defaults.techBase,
    sortColumn: sortColumn,
    ascending: ascending,
    columns: columns,
  );

  /// Runs the query against [library].
  MechListResult apply(MechLibrary library) {
    final eras = library.eras(faction: faction, techBase: techBase);
    final factions = library.factions(era: era, techBase: techBase);
    final techBases = library.techBases(era: era, faction: faction);
    // An era, faction, or tech base that matches no mechs alongside the
    // other two can't be chosen, so it acts as "any".
    final appliedEra = eras.contains(era) ? era : null;
    final appliedFaction = factions.contains(faction) ? faction : null;
    final appliedTechBase = techBases.contains(techBase) ? techBase : null;

    final column = sortColumn;
    int compare(Mech a, Mech b) {
      final result = column == null
          ? '${a.name} ${a.variant}'.compareTo('${b.name} ${b.variant}')
          : column.sortValue(a).compareTo(column.sortValue(b));
      return ascending ? result : -result;
    }

    final mechs = filterMechs(
      library.mechs,
      query: text,
      era: appliedEra,
      faction: appliedFaction,
      techBase: appliedTechBase,
      weightClasses: weightClasses,
      columnFilters: columnFilters,
      gear: gear,
    )..sort(compare);

    return MechListResult(
      eras: eras,
      factions: factions,
      techBases: techBases,
      era: appliedEra,
      faction: appliedFaction,
      techBase: appliedTechBase,
      mechs: mechs,
      total: library.mechs.length,
    );
  }

  static const _keep = Object();

  /// Nullable fields use [_keep] so they can also be set to null.
  MechListQuery _copy({
    String? text,
    Object? era = _keep,
    Object? faction = _keep,
    Object? techBase = _keep,
    Set<WeightClass>? weightClasses,
    Map<MechColumn, ColumnFilter>? columnFilters,
    GearFilter? gear,
    Object? sortColumn = _keep,
    bool? ascending,
    List<MechColumn>? columns,
  }) => MechListQuery(
    text: text ?? this.text,
    era: identical(era, _keep) ? this.era : era as Era?,
    faction: identical(faction, _keep) ? this.faction : faction as String?,
    techBase: identical(techBase, _keep)
        ? this.techBase
        : techBase as TechBase?,
    weightClasses: weightClasses ?? this.weightClasses,
    columnFilters: columnFilters ?? this.columnFilters,
    gear: gear ?? this.gear,
    sortColumn: identical(sortColumn, _keep)
        ? this.sortColumn
        : sortColumn as MechColumn?,
    ascending: ascending ?? this.ascending,
    columns: columns ?? this.columns,
  );
}

/// A [MechListQuery] run against the catalog.
class MechListResult {
  const MechListResult({
    required this.eras,
    required this.factions,
    required this.techBases,
    required this.era,
    required this.faction,
    required this.techBase,
    required this.mechs,
    required this.total,
  });

  /// The choices each dropdown offers, narrowed by the other two filters.
  final List<Era> eras;
  final List<String> factions;
  final Set<TechBase> techBases;

  /// The query's era, faction, and tech base as applied: null where the
  /// query's choice isn't on offer.
  final Era? era;
  final String? faction;
  final TechBase? techBase;

  /// The matching mechs, sorted.
  final List<Mech> mechs;

  /// How many mechs the catalog holds.
  final int total;
}
