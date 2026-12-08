import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:battletech_combat_helper_v2/server/game_session.dart';
import 'package:battletech_combat_helper_v2/server/skirmish_host.dart';
import 'package:battletech_combat_helper_v2/settings/settings_repository.dart';
import 'package:battletech_combat_helper_v2/skirmish/skirmish_repository.dart';

import 'support/fake_host.dart';

class _FailingSaves extends MemorySkirmishRepository {
  bool failing = true;

  @override
  Future<void> save(Skirmish skirmish) async {
    if (failing) throw StateError('disk full');
    return super.save(skirmish);
  }
}

void main() {
  // The session listens for the app closing.
  TestWidgetsFlutterBinding.ensureInitialized();

  final noHeat = const RollPreferences().withChecked('heat', checked: false);

  Skirmish confirmed({SkirmishSettings? settings}) => Skirmish(
    id: 's1',
    name: 'Night Raid',
    createdAt: DateTime(2026),
    phase: SkirmishPhase.active,
    turn: 1,
    player1: SkirmishPlayer(
      lance: Lance(id: 'a', name: 'Alpha'),
    ),
    player2: SkirmishPlayer(
      lance: Lance(id: 'b', name: 'Bravo'),
    ),
    settings: settings ?? SkirmishSettings(),
  );

  late FakeHost host;
  late MemorySkirmishRepository skirmishes;
  late ProviderContainer container;

  GameSession session() => container.read(gameSessionProvider.notifier);
  GameSessionState game() => container.read(gameSessionProvider)!;
  Future<Skirmish> saved() async => (await skirmishes.loadAll()).single;

  ProviderContainer containerWith(
    MemorySkirmishRepository repository, {
    AppSettings appSettings = const AppSettings(),
  }) => ProviderContainer.test(
    overrides: [
      skirmishRepositoryProvider.overrideWithValue(repository),
      settingsRepositoryProvider.overrideWithValue(
        MemorySettingsRepository(appSettings),
      ),
      skirmishHostFactoryProvider.overrideWithValue(
        (greeting) => host..greeting = greeting,
      ),
    ],
  );

  setUp(() async {
    host = FakeHost();
    skirmishes = MemorySkirmishRepository();
    container = containerWith(skirmishes);
    container.listen(gameSessionProvider, (_, _) {});
    await session().open(confirmed());
    await pumpEventQueue();
  });

  test('opening starts hosting; a page gets the game when it joins', () {
    expect(host.starts, 1);
    expect(game().hosting.value?.network.ssid, 'TestNet');
    expect(game().phase, GamePhase.lobby);

    final greeting = host.join(1);
    expect(greeting.map((m) => m.runtimeType), [
      WelcomeMessage,
      PhaseMessage,
      PlayerSettingsMessage,
      RosterMessage,
      LobbyMessage,
    ]);
    expect((greeting[0] as WelcomeMessage).lanceName, 'Bravo');
    expect((greeting[4] as LobbyMessage).progress, [null, null]);
    expect((greeting[3] as RosterMessage).names, ['Alpha', 'Bravo']);
  });

  test('presence reaches the state', () async {
    host.join(0);
    await pumpEventQueue();
    expect(game().connected, [1, 0]);
  });

  test('a player\'s settings update is applied, saved, and sent', () async {
    host.receive(1, UpdatePlayerSettings(PlayerSettings(name: 'Bob')));
    await pumpEventQueue();

    expect(game().skirmish.settings!.players[1].name, 'Bob');
    expect((await saved()).settings!.players[1].name, 'Bob');
    // Their own pages get the settings; everyone gets the roster.
    final (to, settings) = host.sent[0];
    expect(to, 1);
    expect((settings as PlayerSettingsMessage).settings.name, 'Bob');
    final (all, roster) = host.sent[1];
    expect(all, isNull);
    expect((roster as RosterMessage).names, ['Alpha', 'Bob']);
  });

  test('a refused update goes back to the sender only', () async {
    final long = 'x' * (GameEngine.maxNameLength + 1);
    host.receive(0, UpdatePlayerSettings(PlayerSettings(name: long)));
    await pumpEventQueue();

    expect(host.sent.map((s) => s.$1), [0, 0]);
    expect(host.sent[0].$2, isA<RejectedMessage>());
    expect(
      (host.sent[1].$2 as PlayerSettingsMessage).settings,
      PlayerSettings(),
    );
    expect(game().skirmish.settings!.players[0].name, isNull);
  });

  test(
    'setup progress goes to every page and is refused after the start',
    () async {
      host.receive(1, const UpdateLobbyProgress(LobbyProgress.ready));
      await pumpEventQueue();
      expect(game().engine.lobby, [null, LobbyProgress.ready]);
      final (to, lobby) = host.sent.single;
      expect(to, isNull);
      expect((lobby as LobbyMessage).progress, [null, LobbyProgress.ready]);

      // A step this server does not know.
      host.sent.clear();
      host.receive(0, const UpdateLobbyProgress(null));
      await pumpEventQueue();
      expect(host.sent.single.$1, 0);
      expect(host.sent.single.$2, isA<RejectedMessage>());

      session().apply(const StartGame());
      host.sent.clear();
      host.receive(0, const UpdateLobbyProgress(LobbyProgress.ready));
      await pumpEventQueue();
      expect(host.sent.map((s) => s.$1), [0, 0]);
      expect(host.sent[0].$2, isA<RejectedMessage>());
      expect(host.sent[1].$2, isA<LobbyMessage>());
    },
  );

  test('starting broadcasts the phase and locks names', () async {
    expect(session().apply(const StartGame()), isA<Accepted>());
    expect(host.announced, isTrue);
    expect(game().phase, GamePhase.playing);

    host.sent.clear();
    host.receive(0, UpdatePlayerSettings(PlayerSettings(name: 'Late')));
    host.receive(0, UpdatePlayerSettings(PlayerSettings(rolls: noHeat)));
    await pumpEventQueue();
    expect(host.sent[0].$2, isA<RejectedMessage>());
    expect(game().skirmish.settings!.players[0].rolls, noHeat);
    expect(game().skirmish.settings!.players[0].name, isNull);
  });

  test('host commands go through the engine', () async {
    expect(session().apply(const RenameSkirmish('  ')), isA<Rejected>());
    expect(session().apply(const RenameSkirmish('Dawn Raid')), isA<Accepted>());
    await pumpEventQueue();
    expect(game().skirmish.name, 'Dawn Raid');
    expect((await saved()).name, 'Dawn Raid');
  });

  test('close saves, stops hosting, and clears the game', () async {
    expect(await session().close(), isNull);
    expect(host.stops, 1);
    expect(container.read(gameSessionProvider), isNull);
    expect(await saved(), isNotNull);
  });

  test('a failed save on close keeps the game open and hosting', () async {
    final failing = _FailingSaves();
    final c = containerWith(failing);
    addTearDown(c.dispose);
    c.listen(gameSessionProvider, (_, _) {});
    host = FakeHost();
    await c.read(gameSessionProvider.notifier).open(confirmed());

    expect(await c.read(gameSessionProvider.notifier).close(), isStateError);
    expect(c.read(gameSessionProvider), isNotNull);
    expect(host.stops, 0);

    failing.failing = false;
    expect(await c.read(gameSessionProvider.notifier).close(), isNull);
    expect(host.stops, 1);
  });

  test('an older save without settings takes the app settings', () async {
    final defaults = GameplaySettings(rolls: noHeat);
    final c = containerWith(
      MemorySkirmishRepository(),
      appSettings: AppSettings(gameplay: defaults),
    );
    addTearDown(c.dispose);
    c.listen(gameSessionProvider, (_, _) {});
    final old = confirmed()..settings = null;
    await c.read(gameSessionProvider.notifier).open(old);

    final settings = c.read(gameSessionProvider)!.skirmish.settings!;
    expect(settings.defaults, defaults);
    expect(settings.players[0].rolls, noHeat);
  });
}
