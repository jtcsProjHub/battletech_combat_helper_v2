// File: lib/net/client_protocol.dart
// What the game server and the phone clients agree on: the URL paths and
// the JSON messages sent both ways over a player's WebSocket.
//
// Players are numbered from 0 in code (as in Skirmish.player) and from 1
// in URLs and on screen.
//
// These are wire formats only. The game server decodes a ClientMessage and
// turns it into a command for the game engine (engine/game_command.dart);
// the engine never sees these types.

import '../settings/player_settings.dart';

/// URL paths served by the game server.
abstract final class ClientPaths {
  /// The page a player opens on their phone.
  static String playerPage(int player) => '/player/${player + 1}';

  /// The WebSocket a player's page connects to.
  static String playerSocket(int player) => '/ws/player/${player + 1}';

  /// The player of a [playerPage] path, or null for any other path.
  static int? parsePlayerPage(String path) => _parse(path, '/player/');

  /// The player of a [playerSocket] path, or null for any other path.
  static int? parsePlayerSocket(String path) => _parse(path, '/ws/player/');

  static int? _parse(String path, String prefix) {
    if (!path.startsWith(prefix)) return null;
    final n = int.tryParse(path.substring(prefix.length));
    return n == null || n < 1 ? null : n - 1;
  }
}

/// Placeholder game phases, until the game state machine defines the real
/// ones. Unknown names from a newer server decode as null.
enum GamePhase {
  /// Players are joining. The host has not started the game.
  lobby,

  /// The host started the game.
  playing;

  static GamePhase? fromName(String? name) =>
      values.where((p) => p.name == name).firstOrNull;
}

/// How far a player has got through the setup steps on their phone while
/// the game is in the lobby: choose a call sign, then dice, then look it
/// over and say they are ready. Unknown names decode as null.
enum LobbyProgress {
  /// On the call sign step.
  callSign,

  /// On the dice step.
  dice,

  /// On the last step, not ready yet.
  review,

  /// Ready for the host to start.
  ready;

  static LobbyProgress? fromName(String? name) =>
      values.where((p) => p.name == name).firstOrNull;
}

/// One unit of a player's lance, as their page lists it.
class UnitSummary {
  const UnitSummary({
    required this.name,
    this.tons,
    required this.gunnery,
    required this.piloting,
  });

  /// The 'Mech's name and variant, e.g. "Griffin GRF-1N".
  final String name;

  /// Null when the server could not look the 'Mech up.
  final int? tons;
  final int gunnery;
  final int piloting;

  Map<String, Object?> toJson() => {
    'name': name,
    if (tons != null) 'tons': tons,
    'gunnery': gunnery,
    'piloting': piloting,
  };

  factory UnitSummary.fromJson(Object? json) {
    final m = json is Map ? json : const {};
    return UnitSummary(
      name: m['name'] as String? ?? '',
      tons: (m['tons'] as num?)?.toInt(),
      gunnery: (m['gunnery'] as num?)?.toInt() ?? 0,
      piloting: (m['piloting'] as num?)?.toInt() ?? 0,
    );
  }
}

/// A message from the server to a player's page: a JSON object with a
/// `type` field.
sealed class ServerMessage {
  const ServerMessage();

  Map<String, Object?> toJson();

  /// Null for a message type this client does not know.
  static ServerMessage? fromJson(Map<String, Object?> json) =>
      switch (json['type']) {
        WelcomeMessage.type => WelcomeMessage.fromJson(json),
        PhaseMessage.type => PhaseMessage.fromJson(json),
        PlayerSettingsMessage.type => PlayerSettingsMessage.fromJson(json),
        RosterMessage.type => RosterMessage.fromJson(json),
        RejectedMessage.type => RejectedMessage.fromJson(json),
        LobbyMessage.type => LobbyMessage.fromJson(json),
        _ => null,
      };
}

/// Sent once when a page connects: who the page belongs to.
class WelcomeMessage extends ServerMessage {
  const WelcomeMessage({
    required this.player,
    required this.skirmishName,
    this.lanceName,
    this.units = const [],
  });

  static const type = 'welcome';

  final int player;
  final String skirmishName;
  final String? lanceName;

  /// The player's lance, in order.
  final List<UnitSummary> units;

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'player': player,
    'skirmishName': skirmishName,
    'lanceName': lanceName,
    'units': [for (final u in units) u.toJson()],
  };

  factory WelcomeMessage.fromJson(Map<String, Object?> json) => WelcomeMessage(
    player: (json['player'] as num?)?.toInt() ?? 0,
    skirmishName: json['skirmishName'] as String? ?? '',
    lanceName: json['lanceName'] as String?,
    units: [
      for (final u in json['units'] is List ? json['units'] as List : const [])
        UnitSummary.fromJson(u),
    ],
  );
}

/// Sent after the welcome, and again whenever the phase changes.
class PhaseMessage extends ServerMessage {
  const PhaseMessage(this.phase);

  static const type = 'phase';

  /// Null when the server sent a phase this client does not know.
  final GamePhase? phase;

  @override
  Map<String, Object?> toJson() => {'type': type, 'phase': phase?.name};

  factory PhaseMessage.fromJson(Map<String, Object?> json) =>
      PhaseMessage(GamePhase.fromName(json['phase'] as String?));
}

/// Sent after the welcome, and again whenever the player's own settings
/// change. Goes only to that player's pages.
class PlayerSettingsMessage extends ServerMessage {
  const PlayerSettingsMessage({required this.settings, required this.defaults});

  static const type = 'playerSettings';

  final PlayerSettings settings;

  /// The host's defaults, for a "reset to defaults" choice.
  final GameplaySettings defaults;

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'settings': settings.toJson(),
    'defaults': defaults.toJson(),
  };

  factory PlayerSettingsMessage.fromJson(Map<String, Object?> json) =>
      PlayerSettingsMessage(
        settings: PlayerSettings.fromJson(json['settings']),
        defaults: GameplaySettings.fromJson(json['defaults']),
      );
}

/// What to call each player, by player number. Sent after the welcome and
/// to every page whenever a name changes.
class RosterMessage extends ServerMessage {
  const RosterMessage(this.names);

  static const type = 'roster';

  final List<String> names;

  @override
  Map<String, Object?> toJson() => {'type': type, 'names': names};

  factory RosterMessage.fromJson(Map<String, Object?> json) => RosterMessage([
    for (final n in json['names'] is List ? json['names'] as List : const [])
      if (n is String) n,
  ]);
}

/// The server refused the page's last request, with a reason to show.
class RejectedMessage extends ServerMessage {
  const RejectedMessage(this.reason);

  static const type = 'rejected';

  final String reason;

  @override
  Map<String, Object?> toJson() => {'type': type, 'reason': reason};

  factory RejectedMessage.fromJson(Map<String, Object?> json) =>
      RejectedMessage(json['reason'] as String? ?? '');
}

/// Every player's setup progress, by player number; null for a player
/// who has not started. Sent after the welcome and to every page whenever
/// someone's progress changes, while the game is in the lobby.
class LobbyMessage extends ServerMessage {
  const LobbyMessage(this.progress);

  static const type = 'lobby';

  final List<LobbyProgress?> progress;

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'progress': [for (final p in progress) p?.name],
  };

  factory LobbyMessage.fromJson(Map<String, Object?> json) => LobbyMessage([
    for (final p
        in json['progress'] is List ? json['progress'] as List : const [])
      LobbyProgress.fromName(p is String ? p : null),
  ]);
}

/// A message from a player's page to the server: a JSON object with a
/// `type` field. The server knows which player sent it from the socket, so
/// messages never name their player.
sealed class ClientMessage {
  const ClientMessage();

  Map<String, Object?> toJson();

  /// Null for a message type this server does not know.
  static ClientMessage? fromJson(Map<String, Object?> json) =>
      switch (json['type']) {
        UpdatePlayerSettings.type => UpdatePlayerSettings.fromJson(json),
        UpdateLobbyProgress.type => UpdateLobbyProgress.fromJson(json),
        _ => null,
      };
}

/// The player's whole settings as they want them. A blank name clears it
/// (the lance name stands in). The server answers with a
/// PlayerSettingsMessage, or a RejectedMessage.
class UpdatePlayerSettings extends ClientMessage {
  const UpdatePlayerSettings(this.settings);

  static const type = 'updatePlayerSettings';

  final PlayerSettings settings;

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'settings': settings.toJson(),
  };

  factory UpdatePlayerSettings.fromJson(Map<String, Object?> json) =>
      UpdatePlayerSettings(PlayerSettings.fromJson(json['settings']));
}

/// The setup step the player is on, or that they are ready. The server
/// answers with a LobbyMessage to every page, or a RejectedMessage.
class UpdateLobbyProgress extends ClientMessage {
  const UpdateLobbyProgress(this.progress);

  static const type = 'updateLobbyProgress';

  /// Null when this server does not know the step the page sent.
  final LobbyProgress? progress;

  @override
  Map<String, Object?> toJson() => {'type': type, 'progress': progress?.name};

  factory UpdateLobbyProgress.fromJson(Map<String, Object?> json) =>
      UpdateLobbyProgress(LobbyProgress.fromName(json['progress'] as String?));
}
