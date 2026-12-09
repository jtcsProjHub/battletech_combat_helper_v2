// File: lib/server/game_session.dart
// The game server's side of an open game: owns the game engine, the
// hosting (hotspot and player pages), and saving, for as long as the game
// is open. Views never change the skirmish themselves. The host's display
// calls apply with a command; a player's page sends a message, which is
// turned into a command here. Either way the engine decides, and each
// accepted change is saved and sent to the pages that need it.
//
// Opened by whatever starts play (setup confirm, Load Skirmish) and closed
// by Quit or when the app exits. Lives above the screens, so the host's
// display can grow more screens without moving it.

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../mech_library_loader.dart';
import '../settings/settings_repository.dart';
import '../skirmish/skirmish_repository.dart';
import 'game_server.dart';
import 'skirmish_host.dart';

class GameSessionState {
  GameSessionState({
    required this.engine,
    this.hosting = const AsyncLoading(),
    List<int>? connected,
  }) : connected = connected ?? List.filled(engine.playerCount, 0);

  /// Read the game from here; change it only through [GameSession.apply].
  final GameEngine engine;

  /// Where the players connect, once the hotspot and pages are up.
  final AsyncValue<HostSession> hosting;

  /// Open pages per player.
  final List<int> connected;

  Skirmish get skirmish => engine.skirmish;
  GamePhase get phase => engine.phase;
}

/// The open game, or null when none is open.
final gameSessionProvider = NotifierProvider<GameSession, GameSessionState?>(
  GameSession.new,
);

class GameSession extends Notifier<GameSessionState?> {
  SkirmishHost? _host;
  final _subscriptions = <StreamSubscription<Object?>>[];
  AppLifecycleListener? _exitListener;

  /// Saves run one after another.
  Future<void> _saving = Future.value();

  @override
  GameSessionState? build() {
    ref.onDispose(_shutdown);
    return null;
  }

  /// Opens the confirmed [skirmish] for play and starts hosting. Closes
  /// the open game first, if any.
  Future<void> open(Skirmish skirmish) async {
    if (state != null) await close();
    // Saves from before skirmish settings existed have none.
    skirmish.settings ??= SkirmishSettings.snapshot(
      await ref.read(appSettingsProvider.future),
    );
    _host = ref.read(skirmishHostFactoryProvider)(_greeting);
    _exitListener = AppLifecycleListener(
      onExitRequested: () async {
        await save();
        await _shutdown();
        return AppExitResponse.exit;
      },
    );
    state = GameSessionState(engine: GameEngine(skirmish));
    unawaited(_startHosting());
  }

  /// Turns hosting off and on again, after it failed to start.
  Future<void> retryHosting() async {
    final host = _host;
    if (host == null) return;
    _cancelSubscriptions();
    await host.stop();
    await _startHosting();
  }

  /// Applies a command from the host's display (or, through [_receive],
  /// from a player). Accepted changes are saved and sent to the pages.
  CommandResult apply(GameCommand command) {
    final s = state;
    if (s == null) return const Rejected('No game is open.');
    final result = s.engine.apply(command);
    if (result case Accepted(:final events) when events.isNotEmpty) {
      events.forEach(_publish);
      unawaited(save());
      _update();
    }
    return result;
  }

  /// Writes the skirmish. Returns the error, or null.
  Future<Object?> save() {
    final skirmish = state?.skirmish;
    if (skirmish == null) return Future.value();
    final write = _saving.then((_) => _write(skirmish));
    _saving = write;
    return write;
  }

  /// Saves, then stops hosting and closes the game. When the save fails it
  /// returns the error and leaves the game open, still hosting.
  Future<Object?> close() async {
    if (state == null) return null;
    final error = await save();
    if (error != null) return error;
    await _shutdown();
    state = null;
    return null;
  }

  // --- Hosting ------------------------------------------------------------

  Future<void> _startHosting() async {
    final host = _host;
    if (host == null) return;
    _update(hosting: const AsyncLoading());
    try {
      final session = await host.start();
      if (_host != host) return;
      _subscriptions
        ..add(host.presence.listen((c) => _update(connected: c)))
        ..add(host.messages.listen(_receive));
      _update(hosting: AsyncData(session), connected: host.connected);
    } on Object catch (e, stack) {
      if (_host == host) _update(hosting: AsyncError(e, stack));
    }
  }

  Future<void> _shutdown() async {
    _exitListener?.dispose();
    _exitListener = null;
    _cancelSubscriptions();
    final host = _host;
    _host = null;
    await host?.stop();
  }

  /// Not awaited: nothing here waits on the streams being torn down.
  void _cancelSubscriptions() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
  }

  // --- Messages -----------------------------------------------------------

  /// What a page gets when it connects.
  List<ServerMessage> _greeting(int player) {
    final engine = state?.engine;
    if (engine == null) return const [];
    return [
      WelcomeMessage(
        player: player,
        skirmishName: engine.skirmish.name,
        lanceName: engine.skirmish.player(player).lance?.name,
        units: _units(engine.skirmish.player(player)),
      ),
      PhaseMessage(engine.phase),
      _settingsMessage(engine, player),
      _roster(engine),
      LobbyMessage(engine.lobby),
    ];
  }

  /// The player's lance for their page. Without the mech library (still
  /// loading, or failed) the units go by their mech ids, without tonnage.
  List<UnitSummary> _units(SkirmishPlayer p) {
    if (p.units.isEmpty) return const [];
    final library = ref.read(mechLibraryProvider).value;
    return [
      for (final u in p.units)
        if (library?.byId(u.mechId) case final mech?)
          UnitSummary(
            name: '${mech.name} ${mech.variant}',
            tons: mech.tonnage.round(),
            gunnery: u.pilot.gunnery,
            piloting: u.pilot.piloting,
          )
        else
          UnitSummary(
            name: u.mechId,
            gunnery: u.pilot.gunnery,
            piloting: u.pilot.piloting,
          ),
    ];
  }

  /// Turns a page's message into a command for the engine.
  void _receive(PlayerMessage m) {
    final command = switch (m.message) {
      UpdatePlayerSettings(:final settings) => ChangePlayerSettings(
        m.player,
        settings,
      ),
      UpdateLobbyProgress(:final progress?) => ChangeLobbyProgress(
        m.player,
        progress,
      ),
      UpdateLobbyProgress(progress: null) => null,
    };
    if (command == null) {
      _host?.send(
        m.player,
        const RejectedMessage('This page is newer than the game server.'),
      );
      return;
    }
    if (apply(command) case Rejected(:final reason)) {
      _host?.send(m.player, RejectedMessage(reason));
      // So the page can drop the change it showed.
      if (state?.engine case final engine?) {
        _host?.send(
          m.player,
          command is ChangeLobbyProgress
              ? LobbyMessage(engine.lobby)
              : _settingsMessage(engine, m.player),
        );
      }
    }
  }

  /// Tells the pages about a change.
  void _publish(GameEvent event) {
    final host = _host;
    final engine = state?.engine;
    if (host == null || engine == null) return;
    switch (event) {
      case SkirmishRenamed():
        // Pages get the new name with their next welcome.
        break;
      case GameStarted():
        host.broadcast(PhaseMessage(engine.phase));
      case PlayerSettingsChanged(:final player):
        host.send(player, _settingsMessage(engine, player));
        host.broadcast(_roster(engine));
      case LobbyProgressChanged():
        host.broadcast(LobbyMessage(engine.lobby));
    }
  }

  static PlayerSettingsMessage _settingsMessage(GameEngine e, int player) =>
      PlayerSettingsMessage(
        settings: e.settings.players[player],
        defaults: e.settings.defaults,
      );

  static RosterMessage _roster(GameEngine e) =>
      RosterMessage([for (var i = 0; i < e.playerCount; i++) e.displayName(i)]);

  // --- State --------------------------------------------------------------

  /// Swaps in a new state so watchers rebuild, also after the engine
  /// changed the skirmish in place.
  void _update({AsyncValue<HostSession>? hosting, List<int>? connected}) {
    final s = state;
    if (s == null) return;
    state = GameSessionState(
      engine: s.engine,
      hosting: hosting ?? s.hosting,
      connected: connected ?? s.connected,
    );
  }

  Future<Object?> _write(Skirmish skirmish) async {
    try {
      await ref.read(savedSkirmishesProvider.notifier).save(skirmish);
      return null;
    } on Object catch (e) {
      debugPrint('Could not save skirmish ${skirmish.id}: $e');
      return e;
    }
  }
}
