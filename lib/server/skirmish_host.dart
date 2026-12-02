// File: lib/server/skirmish_host.dart
// Hosts one skirmish for the players' phones: turns the hotspot on, serves
// the player pages on it, and turns both off again. The game session
// (game_session.dart) owns one while a game is open and decides what is
// sent; the host only carries messages.

import 'dart:async';
import 'dart:io';

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_repository.dart';
import 'client_bundle.dart';
import 'game_server.dart';
import 'hotspot.dart';
import 'nmcli_hotspot.dart';
import 'unsupported_hotspot.dart';

/// Where the players connect, once hosting is up.
class HostSession {
  const HostSession({required this.network, required this.port});

  final HotspotInfo network;
  final int port;

  /// The page player [player] (from 0) opens on their phone.
  Uri playerUrl(int player) => Uri(
    scheme: 'http',
    host: network.address.address,
    port: port,
    path: ClientPaths.playerPage(player),
  );
}

abstract class SkirmishHost {
  /// Turns hosting on. Throws a [ClientBundleException] when the phone
  /// client is not built, a [HotspotException] when the hotspot fails, or
  /// a [SocketException] when the port is taken. Start can be retried.
  Future<HostSession> start();

  /// Open connections per player.
  List<int> get connected;

  /// Emits [connected] whenever it changes.
  Stream<List<int>> get presence;

  /// Messages from the player pages.
  Stream<PlayerMessage> get messages;

  /// Sends [message] to every page of [player].
  void send(int player, ServerMessage message);

  /// Sends [message] to every page.
  void broadcast(ServerMessage message);

  /// Turns hosting off. Safe to call more than once; never throws.
  Future<void> stop();
}

/// Builds a host with the saved hotspot settings; [Greeting] gives the
/// messages each page gets when it connects. Tests override it with a fake
/// so no hotspot or socket is touched.
final skirmishHostFactoryProvider =
    Provider<SkirmishHost Function(Greeting greeting)>(
      (ref) => (greeting) {
        // Loaded before play opens (setup confirm, Load Skirmish).
        final config =
            ref.read(appSettingsProvider).value?.host ?? const HostConfig();
        return NetworkSkirmishHost(
          greeting: greeting,
          hotspot: Platform.isLinux
              ? NmcliHotspot(config)
              : const UnsupportedHotspot(),
          config: config,
        );
      },
    );

class NetworkSkirmishHost implements SkirmishHost {
  NetworkSkirmishHost({
    required this.greeting,
    required this.hotspot,
    this.config = const HostConfig(),
  });

  final Greeting greeting;
  final Hotspot hotspot;
  final HostConfig config;

  /// Created by the first start that finds the client build.
  GameServer? _server;
  final _signals = <StreamSubscription<ProcessSignal>>[];
  bool _hotspotRequested = false;

  @override
  List<int> get connected => _server?.connected ?? [0, 0];

  @override
  Stream<List<int>> get presence => _server?.presence ?? const Stream.empty();

  @override
  Stream<PlayerMessage> get messages =>
      _server?.messages ?? const Stream.empty();

  @override
  void send(int player, ServerMessage message) =>
      _server?.send(player, message);

  @override
  void broadcast(ServerMessage message) => _server?.broadcast(message);

  @override
  Future<HostSession> start() async {
    // Find the client build first, so a missing build doesn't turn the
    // hotspot on for nothing.
    final server = _server ??= GameServer(
      bundle: ClientBundle.locate(configured: config.clientWebRoot),
      greeting: greeting,
    );
    _watchSignals();
    _hotspotRequested = true;
    final network = await hotspot.start();
    await server.start(network.address, config.port);
    return HostSession(network: network, port: server.port);
  }

  @override
  Future<void> stop() async {
    for (final s in _signals) {
      await s.cancel();
    }
    _signals.clear();
    await _server?.stop();
    if (_hotspotRequested) {
      _hotspotRequested = false;
      await hotspot.stop();
    }
  }

  /// Ctrl+C or a kill from the terminal would otherwise leave the hotspot
  /// on. A hard kill (SIGKILL, or stopping the debugger) still can; then
  /// run `nmcli connection down <profile>` by hand.
  void _watchSignals() {
    if (_signals.isNotEmpty || !(Platform.isLinux || Platform.isMacOS)) return;
    for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
      _signals.add(
        signal.watch().listen((_) async {
          await stop();
          exit(0);
        }),
      );
    }
  }
}
