// File: lib/main.dart
// Phone client for Combat Helper. The desktop app serves this web build
// over its hotspot at /player/N; the page connects back to the server's
// WebSocket for that player. Build it with scripts/build_client.sh.
// The first tap asks the browser for fullscreen (see fullscreen.dart).

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web/web.dart' as web;

import 'client_theme.dart';
import 'fullscreen.dart';
import 'player_connection.dart';
import 'screens/player_screen.dart';
import 'screens/seat_picker_screen.dart';

void main() {
  runApp(const ProviderScope(child: ClientApp()));
}

class ClientApp extends ConsumerWidget {
  const ClientApp({super.key});

  /// Loads the player's page. Keeps the query, so the development
  /// overrides (see ClientTarget) carry over.
  void _pick(int player) {
    final query = Uri.base.hasQuery ? '?${Uri.base.query}' : '';
    web.window.location.assign('${ClientPaths.playerPage(player)}$query');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(clientTargetProvider).player;
    return MaterialApp(
      title: 'Combat Helper',
      debugShowCheckedModeBanner: false,
      theme: buildClientTheme(),
      // Fullscreen needs a tap; ask on every tap until the page has it.
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerUp: (_) => requestFullscreen(),
        child: child,
      ),
      home: player == null
          ? SeatPickerScreen(playerCount: 2, onPick: _pick)
          : PlayerScreen(player: player),
    );
  }
}
