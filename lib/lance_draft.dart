// File: lib/lance_draft.dart
// The editable form of a Lance that the builder screen works on. Lance stays
// immutable; each change swaps in a new LanceTotals (the lance plus its
// computed totals) as the notifier state.
//
// lanceDraftProvider is scoped: LanceEditorScreen overrides it with a draft
// seeded from the lance being edited, so each editor session has its own.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'lance.dart';
import 'lance_totals.dart';
import 'mech_data.dart';
import 'mech_library.dart';
import 'pilot_data.dart';

final lanceDraftProvider = NotifierProvider<LanceDraft, LanceTotals>(
  () => throw UnimplementedError(
    'lanceDraftProvider must be overridden, as LanceEditorScreen does.',
  ),
  dependencies: const [],
);

class LanceDraft extends Notifier<LanceTotals> {
  LanceDraft(this._initial, this.library);

  final Lance _initial;
  final MechLibrary library;

  @override
  LanceTotals build() => LanceTotals(_initial, library);

  Lance get _lance => state.lance;
  set _lance(Lance lance) => state = LanceTotals(lance, library);

  void add(Mech mech) {
    if (!state.canAdd(mech)) return;
    _lance = _lance.copyWith(
      slots: [
        ..._lance.slots,
        LanceSlot(mechId: mech.id),
      ],
    );
  }

  void remove(String mechId) {
    if (!state.contains(mechId)) return;
    _lance = _lance.copyWith(
      slots: _lance.slots.where((slot) => slot.mechId != mechId).toList(),
    );
  }

  /// Replaces the pilot of the slot holding [mechId].
  void setPilot(String mechId, Pilot pilot) {
    if (!state.contains(mechId)) return;
    _lance = _lance.copyWith(
      slots: [
        for (final slot in _lance.slots)
          slot.mechId == mechId
              ? LanceSlot(mechId: mechId, pilot: pilot)
              : slot,
      ],
    );
  }

  /// Ignores values of 0 or less.
  void setTargetBattleValue(int value) {
    final parameters = _lance.parameters;
    if (value <= 0 || value == parameters.targetBattleValue) return;
    _lance = _lance.copyWith(
      parameters: parameters.copyWith(targetBattleValue: value),
    );
  }
}
