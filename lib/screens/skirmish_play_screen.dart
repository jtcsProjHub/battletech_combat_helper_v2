// File: lib/screens/skirmish_play_screen.dart
// The host's display of the open game (see GameSession, which owns the
// game, the hosting and saving). Shows the join screen first: the network
// QR code in the middle and each player's page QR code at the sides. Start
// Now moves on to the game, still a stub that shows each player's units and
// the map; the join codes stay reachable for phones that reconnect. Quit
// (or Back) asks first, then closes the game and returns to the main menu.
//
// Changes go to the session as commands; this screen keeps only what it
// shows (join codes or game).

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../mech_library_loader.dart';
import '../server/client_bundle.dart';
import '../server/game_session.dart';
import '../server/hotspot.dart';
import '../server/skirmish_host.dart';
import '../widgets/skirmish/join_panels.dart';
import '../widgets/skirmish/skirmish_map_view.dart';
import '../widgets/skirmish/skirmish_panels.dart';
import '../widgets/skirmish/skirmish_scaffold.dart';

/// Shows the game in [gameSessionProvider]; open one before pushing this.
class SkirmishPlayScreen extends ConsumerStatefulWidget {
  const SkirmishPlayScreen({super.key});

  @override
  ConsumerState<SkirmishPlayScreen> createState() => _SkirmishPlayScreenState();
}

class _SkirmishPlayScreenState extends ConsumerState<SkirmishPlayScreen> {
  bool _leaving = false;

  /// Shows the join codes instead of the game.
  bool _showJoin = true;

  GameSession get _session => ref.read(gameSessionProvider.notifier);

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _command(GameCommand command) {
    if (_session.apply(command) case Rejected(:final reason)) _snack(reason);
  }

  void _startNow(GamePhase phase) {
    if (phase == GamePhase.lobby) _command(const StartGame());
    setState(() => _showJoin = false);
  }

  void _rename(String name) => _command(RenameSkirmish(name));

  Future<void> _quit() async {
    if (_leaving) return;
    _leaving = true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the skirmish?'),
        content: const Text(
          'The game is saved and the hotspot is turned off. '
          'Resume it later from Load Skirmish.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('STAY'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('LEAVE'),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) {
      _leaving = false;
      return;
    }
    final error = await _session.close();
    if (!mounted) return;
    if (error != null) {
      _snack('Could not save the skirmish: $error');
      _leaving = false;
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final game = ref.watch(gameSessionProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _quit();
      },
      child: switch (game) {
        // Closed; the route is on its way out.
        null => const Scaffold(),
        GameSessionState(hosting: AsyncError(:final error)) => _buildError(
          game.skirmish,
          error,
        ),
        GameSessionState(hosting: AsyncData(value: final session))
            when _showJoin =>
          _buildJoin(game, session),
        GameSessionState(hosting: AsyncData()) => _buildGame(game),
        _ => _buildStarting(game.skirmish),
      },
    );
  }

  Widget _buildFrame({
    required Skirmish skirmish,
    required String status,
    required Widget body,
  }) {
    return Scaffold(
      appBar: AppBar(
        title: Text(skirmish.name.toUpperCase()),
        automaticallyImplyLeading: false,
      ),
      body: Center(child: body),
      bottomNavigationBar: SkirmishBottomBar(
        status: status,
        children: [OutlinedButton(onPressed: _quit, child: const Text('QUIT'))],
      ),
    );
  }

  Widget _buildStarting(Skirmish skirmish) => _buildFrame(
    skirmish: skirmish,
    status: 'Starting the game network…',
    body: const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(),
        SizedBox(height: 20),
        Text(
          'Turning on the hotspot and the player pages.',
          style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
        ),
      ],
    ),
  );

  Widget _buildError(Skirmish skirmish, Object error) {
    final (message, details) = switch (error) {
      HotspotException e => (e.message, e.details),
      ClientBundleException e => (e.message, e.details),
      _ => ('Could not start the game network.', '$error'),
    };
    return _buildFrame(
      skirmish: skirmish,
      status: 'The game network is off.',
      body: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off, size: 40, color: AppColors.danger),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, color: AppColors.text),
            ),
            if (details != null && details.isNotEmpty) ...[
              const SizedBox(height: 12),
              SelectableText(
                details,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppColors.textDim),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _session.retryHosting,
              child: const Text('RETRY'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJoin(GameSessionState game, HostSession session) {
    final s = game.skirmish;
    final devices = game.connected;
    final engine = game.engine;
    final lobby = engine.lobby;
    final ready = lobby.where((p) => p == LobbyProgress.ready).length;
    // A player's column turns into their pilot card once their page has
    // opened, and stays one if the phone drops.
    Widget player(int i) => devices[i] == 0 && lobby[i] == null
        ? PlayerJoinPanel(
            label: 'Player ${i + 1}',
            lanceName: s.player(i).lance?.name,
            url: session.playerUrl(i),
            devices: devices[i],
          )
        : PlayerLobbyPanel(
            label: 'Player ${i + 1}',
            callSign: engine.displayName(i),
            lanceName: s.player(i).lance?.name,
            progress: lobby[i],
            rolls: describeRolls(engine.settings.players[i].rolls),
            url: session.playerUrl(i),
            devices: devices[i],
          );
    final inLobby = game.phase == GamePhase.lobby;
    return SkirmishScaffold(
      eyebrow: 'Skirmish · Join the game',
      name: s.name,
      onRename: _rename,
      columns: [
        (label: 'PLAYER 1', child: player(0)),
        (
          label: 'NETWORK',
          child: NetworkJoinPanel(
            ssid: session.network.ssid,
            password: session.network.password,
            qrData: session.network.qrPayload,
          ),
        ),
        (label: 'PLAYER 2', child: player(1)),
      ],
      bottomBar: SkirmishBottomBar(
        status: inLobby
            ? '$ready of ${devices.length} players ready.'
            : 'The game is on. Players can rejoin from here.',
        children: [
          OutlinedButton(onPressed: _quit, child: const Text('QUIT')),
          FilledButton(
            onPressed: () => _startNow(game.phase),
            child: Text(switch (game.phase) {
              GamePhase.lobby when engine.allReady => 'START NOW!',
              GamePhase.lobby => 'START ANYWAY',
              GamePhase.playing => 'BACK TO GAME',
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildGame(GameSessionState game) {
    final s = game.skirmish;
    final library = ref.watch(mechLibraryProvider).value;
    final map = s.map;

    Widget units(int i) {
      final p = s.player(i);
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          SkirmishColumnHeader(label: 'Player ${i + 1}', help: p.lance?.name),
          const SizedBox(height: 16),
          if (p.units.isEmpty)
            const Text(
              'No units.',
              style: TextStyle(fontSize: 15, color: AppColors.textDim),
            ),
          for (final u in p.units) ...[
            _UnitCard(unit: u, library: library),
            const SizedBox(height: 10),
          ],
        ],
      );
    }

    return SkirmishScaffold(
      eyebrow: 'Skirmish · Turn ${s.turn}',
      name: s.name,
      onRename: _rename,
      columns: [
        (label: 'PLAYER 1', child: units(0)),
        (
          label: 'MAP',
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: map == null
                ? const SizedBox.shrink()
                : MapPreview(
                    map: map.mergedSaved,
                    thumbnail: SkirmishMapThumbnail(map: map),
                  ),
          ),
        ),
        (label: 'PLAYER 2', child: units(1)),
      ],
      bottomBar: SkirmishBottomBar(
        status: 'Turn tracking is not built yet.',
        children: [
          OutlinedButton(
            onPressed: () => setState(() => _showJoin = true),
            child: const Text('JOIN CODES'),
          ),
        ],
      ),
    );
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({required this.unit, required this.library});

  final SkirmishUnit unit;
  final MechLibrary? library;

  @override
  Widget build(BuildContext context) {
    final mech = library?.byId(unit.mechId);
    final pilot = unit.pilot;
    const dim = TextStyle(fontSize: 13, color: AppColors.textDim);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.panelRaised,
        border: Border(
          left: BorderSide(color: AppColors.accent, width: 4),
          top: BorderSide(color: AppColors.border),
          right: BorderSide(color: AppColors.border),
          bottom: BorderSide(color: AppColors.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            mech == null
                ? unit.mechId
                : '${mech.name} ${mech.variant}'.toUpperCase(),
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${pilot.name.isEmpty ? 'Unnamed pilot' : pilot.name} · '
            'G${pilot.gunnery} / P${pilot.piloting}',
            style: dim,
          ),
          const SizedBox(height: 6),
          Text(
            'Armor ${unit.armorLeft}'
            '${mech == null ? '' : ' / ${mech.armorTotal}'} · '
            'Structure ${unit.structureLeft}'
            '${mech == null ? '' : ' / ${mech.structureTotal}'} · '
            'Heat ${unit.heat}',
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
