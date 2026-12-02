// File: lib/server/game_server.dart
// HTTP and WebSocket server for the players' phones. Serves the phone
// client (the Flutter Web build in client/) and keeps a WebSocket open to
// each player's page, so the server can push messages and see who is
// connected. Plain dart:io with no Flutter, so it can be tested with real
// sockets.
//
// Transport only: it encodes and decodes the protocol messages and tags
// each incoming one with the sender's player. What a message means, and
// what to send back, is decided by the game session (game_session.dart).
//
// Every page path (/ and /player/N) gets the client's index.html. The
// client reads its player from the URL. Other paths are the build's files.

import 'dart:async';
import 'dart:convert';
import 'dart:developer' show log;
import 'dart:io';

import 'package:battletech_logic/battletech_logic.dart';

import 'client_bundle.dart';

/// The messages a player's page gets as soon as it connects.
typedef Greeting = List<ServerMessage> Function(int player);

/// A decoded message from a player's page.
typedef PlayerMessage = ({int player, ClientMessage message});

class GameServer {
  GameServer({
    required this.bundle,
    required this.greeting,
    this.playerCount = 2,
  });

  /// The phone client's web build.
  final ClientBundle bundle;

  /// Sent to each page when it connects (and again when it reconnects).
  final Greeting greeting;
  final int playerCount;

  HttpServer? _http;
  late final List<Set<WebSocket>> _sockets = [
    for (var i = 0; i < playerCount; i++) <WebSocket>{},
  ];
  final _presence = StreamController<List<int>>.broadcast();
  final _messages = StreamController<PlayerMessage>.broadcast();

  bool get isRunning => _http != null;

  /// The port actually bound (useful when started on port 0).
  int get port => _http!.port;

  /// Open connections per player. A player can have more than one device.
  List<int> get connected => [for (final s in _sockets) s.length];

  /// Emits [connected] whenever it changes.
  Stream<List<int>> get presence => _presence.stream;

  /// Messages from the pages. Ones this server can't decode are dropped.
  Stream<PlayerMessage> get messages => _messages.stream;

  Future<void> start(InternetAddress address, int port) async {
    if (_http != null) return;
    final http = await HttpServer.bind(address, port);
    // Gzip for browsers that accept it; CanvasKit's wasm shrinks a lot.
    http.autoCompress = true;
    _http = http;
    http.listen(_handle, onError: (Object e) => log('Game server error: $e'));
  }

  /// Sends [message] to every page of [player].
  void send(int player, ServerMessage message) {
    if (!_isPlayer(player)) return;
    final text = jsonEncode(message.toJson());
    for (final s in _sockets[player]) {
      s.add(text);
    }
  }

  /// Sends [message] to every page.
  void broadcast(ServerMessage message) {
    for (var i = 0; i < playerCount; i++) {
      send(i, message);
    }
  }

  Future<void> stop() async {
    final http = _http;
    _http = null;
    for (final sockets in _sockets) {
      for (final s in sockets.toList()) {
        await s.close(WebSocketStatus.goingAway);
      }
      sockets.clear();
    }
    _emit();
    await http?.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    final response = request.response;
    try {
      final socketPlayer = ClientPaths.parsePlayerSocket(path);
      if (_isPlayer(socketPlayer) &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        _accept(socketPlayer!, await WebSocketTransformer.upgrade(request));
        return;
      }
      if (request.method == 'GET' || request.method == 'HEAD') {
        final pagePlayer = ClientPaths.parsePlayerPage(path);
        final file = path == '/' || _isPlayer(pagePlayer)
            ? bundle.indexFile
            : bundle.fileFor(path);
        if (file != null && file.existsSync()) {
          return ClientBundle.serve(file, response);
        }
      }
      response.statusCode = HttpStatus.notFound;
      await response.close();
    } on Object catch (e) {
      log('Game server could not answer $path: $e');
    }
  }

  bool _isPlayer(int? player) =>
      player != null && player >= 0 && player < playerCount;

  void _accept(int player, WebSocket socket) {
    if (_http == null) {
      socket.close(WebSocketStatus.goingAway);
      return;
    }
    // Notices phones that drop off the network without closing.
    socket.pingInterval = const Duration(seconds: 5);
    _sockets[player].add(socket);
    _emit();
    for (final message in greeting(player)) {
      socket.add(jsonEncode(message.toJson()));
    }
    void drop() {
      if (_sockets[player].remove(socket)) _emit();
    }

    socket.listen(
      (data) => _receive(player, data),
      onDone: drop,
      onError: (_) => drop(),
      cancelOnError: true,
    );
  }

  void _receive(int player, Object? data) {
    if (data is! String) return;
    try {
      final json = jsonDecode(data);
      if (json is! Map<String, Object?>) return;
      final message = ClientMessage.fromJson(json);
      if (message == null) {
        log('Player ${player + 1} sent an unknown message: ${json['type']}');
      } else if (!_messages.isClosed) {
        _messages.add((player: player, message: message));
      }
    } on Object catch (e) {
      log('Player ${player + 1} sent a message that could not be read: $e');
    }
  }

  void _emit() {
    if (!_presence.isClosed) _presence.add(connected);
  }
}
