import 'package:flutter_test/flutter_test.dart';

import 'package:battletech_combat_helper_v2/lance.dart';
import 'package:battletech_combat_helper_v2/mech_columns.dart';
import 'package:battletech_combat_helper_v2/mech_data.dart';
import 'package:battletech_combat_helper_v2/mech_gear.dart';
import 'package:battletech_combat_helper_v2/mech_library.dart';
import 'package:battletech_combat_helper_v2/mech_list_query.dart';

void main() {
  const mechs = [
    Mech(
      id: 'locust',
      name: 'Locust',
      variant: 'LCT-1V',
      tonnage: 20,
      battleValue: 432,
      role: Role.scout,
    ),
    Mech(
      id: 'wolverine',
      name: 'Wolverine',
      variant: 'WVR-6R',
      tonnage: 55,
      battleValue: 1101,
      role: Role.skirmisher,
    ),
    Mech(
      id: 'archer',
      name: 'Archer',
      variant: 'ARC-2R',
      tonnage: 70,
      battleValue: 1353,
      role: Role.missileBoat,
    ),
  ];
  final library = MechLibrary(mechs);

  List<String> ids(MechListQuery q) => [
    for (final m in q.apply(library).mechs) m.id,
  ];

  test('defaults sort by BV, highest first, and show every mech', () {
    const q = MechListQuery();
    expect(ids(q), ['archer', 'wolverine', 'locust']);
    expect(q.apply(library).total, 3);
  });

  test('toggleSort flips the current column and starts a new one by type', () {
    const q = MechListQuery();
    expect(q.toggleSort(MechColumn.battleValue).ascending, isTrue);

    final byName = q.toggleSort(null);
    expect(byName.sortColumn, isNull);
    expect(byName.ascending, isTrue);
    expect(ids(byName), ['archer', 'locust', 'wolverine']);

    final byTons = byName.toggleSort(MechColumn.tons);
    expect(byTons.ascending, isFalse);
    expect(ids(byTons), ['archer', 'wolverine', 'locust']);
  });

  test('sortedBy can clear the sort column back to name', () {
    final q = const MechListQuery().sortedBy(null, ascending: false);
    expect(q.sortColumn, isNull);
    expect(ids(q), ['wolverine', 'locust', 'archer']);
  });

  test('text and weight class filters narrow the list', () {
    const q = MechListQuery();
    expect(ids(q.withText('wvr')), ['wolverine']);

    final lightOrHeavy = q
        .withWeightClass(WeightClass.light, true)
        .withWeightClass(WeightClass.heavy, true);
    expect(ids(lightOrHeavy), ['archer', 'locust']);
    expect(ids(lightOrHeavy.withWeightClass(WeightClass.heavy, false)), [
      'locust',
    ]);
    expect(lightOrHeavy.withAllWeightClasses().weightClasses, isEmpty);
  });

  test('an empty column filter removes the column filter', () {
    final q = const MechListQuery().withColumnFilter(
      MechColumn.role,
      const ColumnFilter(values: {'Scout'}),
    );
    expect(ids(q), ['locust']);
    expect(q.hasChipFilters, isTrue);

    final cleared = q.withColumnFilter(MechColumn.role, ColumnFilter.none);
    expect(cleared.columnFilters, isEmpty);
    expect(q.withoutColumnFilter(MechColumn.role).columnFilters, isEmpty);
  });

  test('changes return a new query and leave the old one alone', () {
    const q = MechListQuery();
    q.withWeightClass(WeightClass.light, true);
    q.withColumnFilter(MechColumn.role, const ColumnFilter(values: {'Scout'}));
    expect(q.weightClasses, isEmpty);
    expect(q.columnFilters, isEmpty);
  });

  test('resetFilters clears filters but keeps sort and columns', () {
    final q = const MechListQuery()
        .withText('loc')
        .withWeightClass(WeightClass.light, true)
        .withGear(const GearFilter(items: {'ECM Suite'}))
        .sortedBy(MechColumn.tons, ascending: true)
        .withColumns([MechColumn.tons]);
    final reset = q.resetFilters(const LanceParameters());
    expect(reset.text, isEmpty);
    expect(reset.weightClasses, isEmpty);
    expect(reset.gear.isEmpty, isTrue);
    expect(reset.sortColumn, MechColumn.tons);
    expect(reset.ascending, isTrue);
    expect(reset.columns, [MechColumn.tons]);
  });
}
