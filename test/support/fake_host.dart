// Hosting without a hotspot or sockets, for tests of the game session and
// the play screen. Records what the session sends and lets a test play a
// page: connect (get the greeting) and send messages.

import 'dart:async';
import 'dart:io';

import 'package:battletech_logic/battletech_logic.dart';

import 'package:battletech_combat_helper_v2/server/game_server.dart';
import 'package:battletech_combat_helper_v2/server/hotspot.dart';
import 'package:battletech_combat_helper_v2/server/skirmish_host.dart';

class FakeHost implements SkirmishHost {
  int starts = 0;
  int stops = 0;

  /// Set by the factory override, as the real host gets it.
  Greeting greeting = (_) => const [];

  /// What the session sent, in order: (player, message), with a null
  /// player for broadcasts.
  final sent = <(int?, ServerMessage)>[];

  final _connected = [0, 0];
  final _presence = StreamController<List<int>>.broadcast();
  final _messages = StreamController<PlayerMessage>.broadcast();

  /// True once the game-started phase was broadcast.
  bool get announced => sent.any(
    (s) =>
        s.$1 == null &&
        s.$2 is PhaseMessage &&
        (s.$2 as PhaseMessage).phase == GamePhase.playing,
  );

  /// Messages sent to [player], broadcasts included.
  List<ServerMessage> to(int player) => [
    for (final (p, m) in sent)
      if (p == null || p == player) m,
  ];

  /// A page of [player] connects; returns its greeting.
  List<ServerMessage> join(int player) {
    _connected[player]++;
    _presence.add(List.of(_connected));
    return greeting(player);
  }

  /// A page of [player] sends [message].
  void receive(int player, ClientMessage message) =>
      _messages.add((player: player, message: message));

  @override
  Future<HostSession> start() async {
    starts++;
    return HostSession(
      network: HotspotInfo(
        ssid: 'TestNet',
        password: 'secret',
        address: InternetAddress('10.42.0.1'),
      ),
      port: 8080,
    );
  }

  @override
  List<int> get connected => List.of(_connected);

  @override
  Stream<List<int>> get presence => _presence.stream;

  @override
  Stream<PlayerMessage> get messages => _messages.stream;

  @override
  void send(int player, ServerMessage message) => sent.add((player, message));

  @override
  void broadcast(ServerMessage message) => sent.add((null, message));

  @override
  Future<void> stop() async => stops++;
}
