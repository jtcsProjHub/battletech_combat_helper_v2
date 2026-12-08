// File: lib/engine/game_engine.dart
// The game engine: the rules for a confirmed skirmish. It is the only thing
// that changes the skirmish once play has opened. Commands go in through
// apply; it checks them against the rules and the current phase, changes
// the skirmish, and returns the events that describe the change. Nothing
// else here: no saving, no sockets, no dice. Those belong to the game
// server and the player clients.
//
// The shape this grows into: a state machine following the sequence of
// play, which stops in "awaiting input" states (a roll, a move, a target)
// until a player's command answers it. Setup (picking lances and the map)
// stays outside the engine; the engine starts at confirm.
//
// The phase is the protocol's placeholder GamePhase and is not saved, so a
// reopened skirmish starts in the lobby again. Lobby progress (each
// player's setup step on their phone) is not saved either. The real phases and their
// saving come with the turn sequence.

import '../net/client_protocol.dart' show GamePhase, LobbyProgress;
import '../settings/skirmish_settings.dart';
import '../skirmish/skirmish.dart';
import 'game_command.dart';
import 'game_event.dart';

/// What [GameEngine.apply] did with a command.
sealed class CommandResult {
  const CommandResult();
}

/// The command was applied. [events] is empty when nothing changed.
class Accepted extends CommandResult {
  const Accepted(this.events);

  final List<GameEvent> events;
}

/// The command broke a rule and changed nothing.
class Rejected extends CommandResult {
  const Rejected(this.reason);

  /// Shown to whoever sent the command.
  final String reason;
}

class GameEngine {
  /// Takes over [skirmish]. Throws an [ArgumentError] unless it is
  /// confirmed and has its settings.
  GameEngine(this.skirmish) {
    if (!skirmish.isActive || skirmish.settings == null) {
      throw ArgumentError.value(
        skirmish.id,
        'skirmish',
        'must be confirmed, with settings',
      );
    }
    _lobby = List.filled(playerCount, null);
  }

  /// Longest player name, in characters.
  static const maxNameLength = 24;

  /// Read freely; change only through [apply].
  final Skirmish skirmish;

  GamePhase _phase = GamePhase.lobby;
  GamePhase get phase => _phase;

  late final List<LobbyProgress?> _lobby;

  /// Each player's setup progress, by player number; null for a player who
  /// has not started.
  List<LobbyProgress?> get lobby => List.unmodifiable(_lobby);

  /// True when every player said they are ready.
  bool get allReady => _lobby.every((p) => p == LobbyProgress.ready);

  SkirmishSettings get settings => skirmish.settings!;

  int get playerCount => settings.players.length;

  /// What to call player [player] (from 0): their name, else their lance's
  /// name, else "Player N".
  String displayName(int player) => settings.players[player].displayName(
    skirmish.player(player).lance?.name ?? 'Player ${player + 1}',
  );

  CommandResult apply(GameCommand command) => switch (command) {
    RenameSkirmish c => _rename(c),
    StartGame() => _start(),
    ChangePlayerSettings c => _changeSettings(c),
    ChangeLobbyProgress c => _changeLobby(c),
  };

  CommandResult _rename(RenameSkirmish c) {
    final name = c.name.trim();
    if (name.isEmpty) return const Rejected('The skirmish needs a name.');
    if (name == skirmish.name) return const Accepted([]);
    skirmish.name = name;
    return Accepted([SkirmishRenamed(name)]);
  }

  CommandResult _start() {
    if (_phase != GamePhase.lobby) {
      return const Rejected('The game has already started.');
    }
    _phase = GamePhase.playing;
    return const Accepted([GameStarted()]);
  }

  CommandResult _changeSettings(ChangePlayerSettings c) {
    if (c.player < 0 || c.player >= playerCount) {
      return Rejected('There is no player ${c.player + 1}.');
    }
    final current = settings.players[c.player];
    // PlayerSettings trims the name and treats blank as none.
    final next = c.settings;
    if (next.name != current.name) {
      if (_phase != GamePhase.lobby) {
        return const Rejected('Names are fixed once the game starts.');
      }
      if ((next.name?.length ?? 0) > maxNameLength) {
        return const Rejected(
          'Names can be at most $maxNameLength characters.',
        );
      }
    }
    if (next == current) return const Accepted([]);
    settings.players[c.player] = next;
    return Accepted([PlayerSettingsChanged(c.player, next)]);
  }

  CommandResult _changeLobby(ChangeLobbyProgress c) {
    if (c.player < 0 || c.player >= playerCount) {
      return Rejected('There is no player ${c.player + 1}.');
    }
    if (_phase != GamePhase.lobby) {
      return const Rejected('The game has already started.');
    }
    if (_lobby[c.player] == c.progress) return const Accepted([]);
    _lobby[c.player] = c.progress;
    return Accepted([LobbyProgressChanged(c.player, c.progress)]);
  }
}
