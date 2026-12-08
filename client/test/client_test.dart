import 'dart:convert';

import 'package:battletech_client/client_target.dart';
import 'package:battletech_client/client_theme.dart';
import 'package:battletech_client/player_connection.dart';
import 'package:battletech_client/screens/player_screen.dart';
import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stream_channel/stream_channel.dart';

void main() {
  group('ClientTarget', () {
    test('reads the player and server from the served URL', () {
      final t = ClientTarget.fromUri(
        Uri.parse('http://10.42.0.1:8080/player/2#/'),
      );
      expect(t.player, 1);
      expect(t.socketUrl(1).toString(), 'ws://10.42.0.1:8080/ws/player/2');
    });

    test('the query stands in during development', () {
      final t = ClientTarget.fromUri(
        Uri.parse('http://localhost:5000/?player=1&server=10.42.0.1:8080'),
      );
      expect(t.player, 0);
      expect(t.serverAuthority, '10.42.0.1:8080');
    });

    test('no player at the bare address', () {
      expect(ClientTarget.fromUri(Uri.parse('http://h:1/')).player, isNull);
    });
  });

  /// A container whose sockets are in-memory channels, collected in
  /// [opened] as the connection opens them.
  ProviderContainer containerFor(
    List<StreamChannelController<dynamic>> opened, {
    Duration retryDelay = const Duration(milliseconds: 10),
  }) => ProviderContainer.test(
    overrides: [
      clientTargetProvider.overrideWithValue(
        const ClientTarget(player: 1, serverAuthority: 'h'),
      ),
      reconnectDelayProvider.overrideWithValue(retryDelay),
      socketConnectorProvider.overrideWithValue((_) async {
        final c = StreamChannelController<dynamic>();
        opened.add(c);
        return c.local;
      }),
    ],
  );

  void send(StreamChannelController<dynamic> c, ServerMessage m) =>
      c.foreign.sink.add(jsonEncode(m.toJson()));

  group('PlayerConnection', () {
    late List<StreamChannelController<dynamic>> opened;
    late ProviderContainer container;
    PlayerConnectionState connection() =>
        container.read(playerConnectionProvider(1));

    setUp(() {
      opened = [];
      container = containerFor(opened);
      // Keep it alive and open it, as the player screen would.
      container.listen(playerConnectionProvider(1), (_, _) {});
    });

    test('opens the socket on first watch', () async {
      await pumpEventQueue();
      expect(connection().status, ConnectionStatus.connected);
      expect(opened, hasLength(1));
    });

    test('takes the welcome and phase, then reconnects after a drop', () async {
      await pumpEventQueue();
      expect(connection().status, ConnectionStatus.connected);

      send(
        opened.single,
        const WelcomeMessage(player: 0, skirmishName: 'S', lanceName: 'Alpha'),
      );
      send(opened.single, const PhaseMessage(GamePhase.lobby));
      await pumpEventQueue();
      expect(connection().welcome?.lanceName, 'Alpha');
      expect(connection().phase, GamePhase.lobby);

      await opened.single.foreign.sink.close();
      await pumpEventQueue();
      expect(connection().status, ConnectionStatus.reconnecting);
      // The welcome is kept while reconnecting.
      expect(connection().welcome?.lanceName, 'Alpha');

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(opened, hasLength(2));
      expect(connection().status, ConnectionStatus.connected);
    });

    test('keeps settings and roster, and sends setting updates', () async {
      await pumpEventQueue();
      final sent = <Object?>[];
      opened.single.foreign.stream.listen(sent.add);

      send(
        opened.single,
        PlayerSettingsMessage(
          settings: PlayerSettings(name: 'Bob'),
          defaults: const GameplaySettings(),
        ),
      );
      send(opened.single, const RosterMessage(['Alpha', 'Bob']));
      await pumpEventQueue();
      expect(connection().settings?.name, 'Bob');
      expect(connection().defaults, const GameplaySettings());
      expect(connection().roster, ['Alpha', 'Bob']);

      final connectionNotifier = container.read(
        playerConnectionProvider(1).notifier,
      );
      expect(
        connectionNotifier.updateSettings(PlayerSettings(name: 'B')),
        isTrue,
      );
      await pumpEventQueue();
      final decoded = ClientMessage.fromJson(
        jsonDecode(sent.single as String) as Map<String, Object?>,
      );
      expect((decoded as UpdatePlayerSettings).settings.name, 'B');

      send(opened.single, const RejectedMessage('Names are fixed.'));
      await pumpEventQueue();
      expect(connection().rejection, 'Names are fixed.');
      connectionNotifier.updateSettings(PlayerSettings(name: 'Bob'));
      expect(connection().rejection, isNull);
    });

    test('ignores messages it cannot read', () async {
      await pumpEventQueue();
      opened.single.foreign.sink
        ..add('not json')
        ..add(jsonEncode({'type': 'later'}));
      await pumpEventQueue();
      expect(connection().welcome, isNull);
      expect(connection().status, ConnectionStatus.connected);
    });

    test('disposing the container closes the socket', () async {
      await pumpEventQueue();
      var closed = false;
      opened.single.foreign.stream.listen(null, onDone: () => closed = true);
      container.dispose();
      await pumpEventQueue();
      expect(closed, isTrue);
    });
  });

  testWidgets('the player screen shows the lance, connection, and phase', (
    tester,
  ) async {
    final opened = <StreamChannelController<dynamic>>[];
    final container = containerFor(opened);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildClientTheme(),
          home: const PlayerScreen(player: 1),
        ),
      ),
    );
    // The lobby shows until the game has started.
    expect(find.text('COMBAT HELPER · PLAYER 2'), findsOneWidget);

    await tester.runAsync(() async {
      await pumpEventQueue();
      send(
        opened.single,
        const WelcomeMessage(
          player: 1,
          skirmishName: 'Night Raid',
          lanceName: 'Bravo',
        ),
      );
      send(opened.single, const PhaseMessage(GamePhase.playing));
      await pumpEventQueue();
    });
    await tester.pump();

    expect(find.text('PLAYER 2'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('NIGHT RAID'), findsOneWidget);
    expect(find.text('Bravo'), findsOneWidget);
    expect(find.text('The game has started.'), findsOneWidget);
  });

  group('lobby', () {
    late List<StreamChannelController<dynamic>> opened;
    late ProviderContainer container;
    late List<ClientMessage> sent;

    Future<void> pumpLobby(WidgetTester tester) async {
      opened = [];
      sent = [];
      container = containerFor(opened);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildClientTheme(),
            home: const PlayerScreen(player: 1),
          ),
        ),
      );
    }

    /// The server greets the page, as GameSession does.
    Future<void> greet(
      WidgetTester tester, {
      List<LobbyProgress?> lobby = const [null, null],
    }) async {
      await tester.runAsync(() async {
        await pumpEventQueue();
        opened.single.foreign.stream.listen(
          (data) => sent.add(
            ClientMessage.fromJson(
              jsonDecode(data as String) as Map<String, Object?>,
            )!,
          ),
        );
        for (final m in <ServerMessage>[
          const WelcomeMessage(
            player: 1,
            skirmishName: 'Night Raid',
            lanceName: 'Bravo',
            units: [
              UnitSummary(
                name: 'Griffin GRF-1N',
                tons: 55,
                gunnery: 3,
                piloting: 4,
              ),
            ],
          ),
          const PhaseMessage(GamePhase.lobby),
          PlayerSettingsMessage(
            settings: PlayerSettings(),
            defaults: const GameplaySettings(),
          ),
          const RosterMessage(['Alpha', 'Bravo']),
          LobbyMessage(lobby),
        ]) {
          send(opened.single, m);
        }
        await pumpEventQueue();
      });
      await tester.pumpAndSettle();
    }

    Future<void> flush(WidgetTester tester) async {
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();
    }

    List<LobbyProgress?> progressSent() => [
      for (final m in sent)
        if (m is UpdateLobbyProgress) m.progress,
    ];

    testWidgets('walks call sign, dice and ready, telling the server', (
      tester,
    ) async {
      await pumpLobby(tester);
      await greet(tester);
      expect(find.text('NIGHT RAID · PLAYER 2'), findsOneWidget);
      expect(find.text('WHAT DO WE CALL YOU?'), findsOneWidget);
      expect(find.text('Griffin GRF-1N'), findsOneWidget);
      expect(progressSent(), [LobbyProgress.callSign]);

      await tester.enterText(find.byType(TextField), 'Kade');
      await tester.tap(find.text('NEXT'));
      await flush(tester);
      expect(find.text('WHO ROLLS THE DICE?'), findsOneWidget);
      expect(
        sent.whereType<UpdatePlayerSettings>().single.settings.name,
        'Kade',
      );

      // Groups open to their rolls; unchecking one is a per-roll choice.
      expect(find.text('Skidding'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('open-movement')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skidding'));
      await tester.pumpAndSettle();
      expect(find.text('4 of 5 by app'), findsOneWidget);

      await tester.tap(find.text('NEXT'));
      await flush(tester);
      expect(find.text('READY FOR DROP?'), findsOneWidget);
      expect(find.text('By hand: Movement'), findsOneWidget);
      expect(find.text('Alpha'), findsOneWidget);
      expect(
        sent.whereType<UpdatePlayerSettings>().last.settings.rolls.isAutomated(
          'movement.skid',
        ),
        isFalse,
      );

      await tester.tap(find.text("I'M READY"));
      await flush(tester);
      expect(find.text('Waiting for the host to start the game.'), findsOne);
      await tester.tap(find.text('NOT READY YET'));
      await flush(tester);
      expect(progressSent(), [
        LobbyProgress.callSign,
        LobbyProgress.dice,
        LobbyProgress.review,
        LobbyProgress.ready,
        LobbyProgress.review,
      ]);
    });

    testWidgets('a reloaded page picks up the step the server has', (
      tester,
    ) async {
      await pumpLobby(tester);
      await greet(tester, lobby: const [null, LobbyProgress.ready]);
      expect(find.text('NOT READY YET'), findsOneWidget);
      expect(progressSent(), isEmpty);
    });
  });
}
