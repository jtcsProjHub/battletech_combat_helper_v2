// File: lib/engine/game_event.dart
// What an accepted command changed. The game server reacts to these: it
// saves the skirmish and tells the views (host display and player pages).
//
// Not yet the saved event log. Its format waits for the turn sequence;
// these only describe changes well enough for saving and client updates.

import '../net/client_protocol.dart' show LobbyProgress;
import '../settings/player_settings.dart';

sealed class GameEvent {
  const GameEvent();
}

class SkirmishRenamed extends GameEvent {
  const SkirmishRenamed(this.name);

  final String name;
}

class GameStarted extends GameEvent {
  const GameStarted();
}

class PlayerSettingsChanged extends GameEvent {
  const PlayerSettingsChanged(this.player, this.settings);

  /// From 0.
  final int player;
  final PlayerSettings settings;
}

class LobbyProgressChanged extends GameEvent {
  const LobbyProgressChanged(this.player, this.progress);

  /// From 0.
  final int player;
  final LobbyProgress progress;
}
