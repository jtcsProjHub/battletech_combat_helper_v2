// File: lib/engine/game_command.dart
// Requests to change a game in progress. Every change to a confirmed
// skirmish goes through GameEngine.apply as one of these, whether it came
// from the host's display or a player's phone. The game server builds them
// from what it receives; the engine decides whether they are allowed.
//
// Only the commands the app needs so far. Gameplay commands (movement,
// attacks, roll results) come with the engine's turn sequence.

import '../net/client_protocol.dart' show LobbyProgress;
import '../settings/player_settings.dart';

sealed class GameCommand {
  const GameCommand();
}

/// From the host: rename the skirmish.
class RenameSkirmish extends GameCommand {
  const RenameSkirmish(this.name);

  final String name;
}

/// From the host: end the lobby and start play.
class StartGame extends GameCommand {
  const StartGame();
}

/// From a player: replace their own settings. [player] is the sender, which
/// the game server knows from the connection, never from the message.
class ChangePlayerSettings extends GameCommand {
  const ChangePlayerSettings(this.player, this.settings);

  /// From 0.
  final int player;
  final PlayerSettings settings;
}

/// From a player: the setup step they are on, or that they are ready.
/// Only while the game is in the lobby.
class ChangeLobbyProgress extends GameCommand {
  const ChangeLobbyProgress(this.player, this.progress);

  /// From 0.
  final int player;
  final LobbyProgress progress;
}
