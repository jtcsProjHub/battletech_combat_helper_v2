// File: lib/player_connection.dart
// The page's WebSocket to the game server. Keeps the latest welcome and
// phase, and reconnects after a drop (phones sleep and wander off the
// hotspot).
//
// PlayerSocket does the transport; playerConnectionProvider owns one per
// player and exposes PlayerConnectionState to the screens.

import 'dart:async';
import 'dart:convert';

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'client_target.dart';

enum ConnectionStatus { connecting, connected, reconnecting }

/// Opens a channel to [url]; completes once it is open.
typedef SocketConnector = Future<StreamChannel<dynamic>> Function(Uri url);

Future<StreamChannel<dynamic>> connectWebSocket(Uri url) async {
  final channel = WebSocketChannel.connect(url);
  await channel.ready;
  return channel;
}

/// Which player and server this page is for. Read from the page's URL.
final clientTargetProvider = Provider<ClientTarget>(
  (ref) => ClientTarget.fromUri(Uri.base),
);

/// Replaced by an in-memory channel in tests.
final socketConnectorProvider = Provider<SocketConnector>(
  (ref) => connectWebSocket,
);

/// How long to wait before reconnecting after a drop.
final reconnectDelayProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

/// The connection for one player, opened on first watch and closed when the
/// provider is disposed.
final playerConnectionProvider =
    NotifierProvider.family<PlayerConnection, PlayerConnectionState, int>(
      PlayerConnection.new,
    );

class PlayerConnectionState {
  const PlayerConnectionState({
    this.status = ConnectionStatus.connecting,
    this.welcome,
    this.phase,
  });

  final ConnectionStatus status;

  /// The last welcome, kept across reconnects.
  final WelcomeMessage? welcome;

  final GamePhase? phase;

  PlayerConnectionState copyWith({
    ConnectionStatus? status,
    WelcomeMessage? welcome,
    GamePhase? phase,
  }) => PlayerConnectionState(
    status: status ?? this.status,
    welcome: welcome ?? this.welcome,
    phase: phase ?? this.phase,
  );
}

class PlayerConnection extends Notifier<PlayerConnectionState> {
  PlayerConnection(this.player);

  /// From 0.
  final int player;

  @override
  PlayerConnectionState build() {
    final socket = PlayerSocket(
      ref.watch(clientTargetProvider).socketUrl(player),
      connect: ref.watch(socketConnectorProvider),
      retryDelay: ref.watch(reconnectDelayProvider),
      onStatus: (status) {
        if (state.status != status) state = state.copyWith(status: status);
      },
      onMessage: (message) => state = switch (message) {
        WelcomeMessage m => state.copyWith(welcome: m),
        PhaseMessage m => state.copyWith(phase: m.phase),
      },
    );
    ref.onDispose(socket.close);
    // Opened after build returns, so a failed connect can set the state.
    scheduleMicrotask(socket.open);
    return const PlayerConnectionState();
  }
}

/// One WebSocket to the server that reopens itself after a drop until
/// [close]d. Reports through callbacks, which stop once it is closed.
class PlayerSocket {
  PlayerSocket(
    this.url, {
    required SocketConnector connect,
    required this.retryDelay,
    required this.onStatus,
    required this.onMessage,
  }) : _connect = connect;

  final Uri url;
  final Duration retryDelay;
  final SocketConnector _connect;
  final void Function(ConnectionStatus status) onStatus;
  final void Function(ServerMessage message) onMessage;

  StreamChannel<dynamic>? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  bool _closed = false;

  Future<void> open() async {
    if (_closed) return;
    final StreamChannel<dynamic> channel;
    try {
      channel = await _connect(url);
    } on Object {
      _dropped();
      return;
    }
    if (_closed) {
      await channel.sink.close();
      return;
    }
    _channel = channel;
    onStatus(ConnectionStatus.connected);
    _subscription = channel.stream.listen(
      _receive,
      onDone: _dropped,
      onError: (Object _) => _dropped(),
      cancelOnError: true,
    );
  }

  void _receive(dynamic data) {
    if (_closed || data is! String) return;
    final Object? json;
    try {
      json = jsonDecode(data);
    } on FormatException {
      return;
    }
    if (json is! Map<String, Object?>) return;
    if (ServerMessage.fromJson(json) case final message?) onMessage(message);
  }

  void _dropped() {
    if (_closed) return;
    _subscription?.cancel();
    _subscription = null;
    _channel = null;
    onStatus(ConnectionStatus.reconnecting);
    _retry?.cancel();
    _retry = Timer(retryDelay, open);
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _subscription?.cancel();
    _channel?.sink.close();
  }
}
