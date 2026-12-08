import 'package:battletech_logic/battletech_logic.dart';
import 'package:test/test.dart';

void main() {
  /// A confirmed skirmish without units; the engine's current commands
  /// don't need any.
  Skirmish confirmed() => Skirmish(
    id: 's1',
    name: 'Test',
    createdAt: DateTime(2026),
    phase: SkirmishPhase.active,
    turn: 1,
    player1: SkirmishPlayer(
      lance: Lance(id: 'a', name: 'Alpha'),
    ),
    player2: SkirmishPlayer(
      lance: Lance(id: 'b', name: 'Bravo'),
    ),
    settings: SkirmishSettings(),
  );

  late GameEngine engine;
  setUp(() => engine = GameEngine(confirmed()));

  List<GameEvent> accepted(CommandResult r) => (r as Accepted).events;
  String rejected(CommandResult r) => (r as Rejected).reason;

  test('only takes a confirmed skirmish with settings', () {
    final setup = Skirmish(id: 's2', name: 'Setup', createdAt: DateTime(2026));
    expect(() => GameEngine(setup), throwsArgumentError);
  });

  test('starts in the lobby and starts the game once', () {
    expect(engine.phase, GamePhase.lobby);
    expect(
      accepted(engine.apply(const StartGame())).single,
      isA<GameStarted>(),
    );
    expect(engine.phase, GamePhase.playing);
    expect(rejected(engine.apply(const StartGame())), contains('already'));
  });

  test('renames, trimming, and refuses a blank name', () {
    final events = accepted(engine.apply(const RenameSkirmish('  New  ')));
    expect((events.single as SkirmishRenamed).name, 'New');
    expect(engine.skirmish.name, 'New');
    expect(accepted(engine.apply(const RenameSkirmish('New'))), isEmpty);
    expect(rejected(engine.apply(const RenameSkirmish('  '))), isNotEmpty);
    expect(engine.skirmish.name, 'New');
  });

  group('player settings', () {
    final noHeat = const RollPreferences().withChecked('heat', checked: false);

    test('a name replaces the lance name in the roster', () {
      expect(engine.displayName(0), 'Alpha');
      final events = accepted(
        engine.apply(ChangePlayerSettings(0, PlayerSettings(name: ' Alice '))),
      );
      final changed = events.single as PlayerSettingsChanged;
      expect(changed.player, 0);
      expect(changed.settings.name, 'Alice');
      expect(engine.settings.players[0].name, 'Alice');
      expect(engine.displayName(0), 'Alice');
      expect(engine.displayName(1), 'Bravo');
    });

    test('a blank name clears it', () {
      engine.apply(ChangePlayerSettings(1, PlayerSettings(name: 'Bob')));
      engine.apply(ChangePlayerSettings(1, PlayerSettings(name: '  ')));
      expect(engine.settings.players[1].name, isNull);
      expect(engine.displayName(1), 'Bravo');
    });

    test('no change, no event', () {
      expect(
        accepted(engine.apply(ChangePlayerSettings(0, PlayerSettings()))),
        isEmpty,
      );
    });

    test('refuses long names and unknown players', () {
      final long = 'x' * (GameEngine.maxNameLength + 1);
      expect(
        rejected(
          engine.apply(ChangePlayerSettings(0, PlayerSettings(name: long))),
        ),
        contains('${GameEngine.maxNameLength}'),
      );
      expect(
        rejected(engine.apply(ChangePlayerSettings(2, PlayerSettings()))),
        contains('player 3'),
      );
      expect(engine.settings.players[0], PlayerSettings());
    });

    test('names lock at the start; roll preferences stay open', () {
      engine.apply(ChangePlayerSettings(0, PlayerSettings(name: 'Alice')));
      engine.apply(const StartGame());

      expect(
        rejected(
          engine.apply(ChangePlayerSettings(0, PlayerSettings(name: 'Al'))),
        ),
        contains('fixed'),
      );
      final events = accepted(
        engine.apply(
          ChangePlayerSettings(0, PlayerSettings(name: 'Alice', rolls: noHeat)),
        ),
      );
      expect((events.single as PlayerSettingsChanged).settings.rolls, noHeat);
      expect(engine.settings.players[0].name, 'Alice');
    });
  });

  group('lobby progress', () {
    test('starts empty; each change is an event; ready needs everyone', () {
      expect(engine.lobby, [null, null]);
      expect(engine.allReady, isFalse);

      final events = accepted(
        engine.apply(const ChangeLobbyProgress(1, LobbyProgress.dice)),
      );
      expect(events.single, isA<LobbyProgressChanged>());
      expect(engine.lobby, [null, LobbyProgress.dice]);
      expect(
        accepted(
          engine.apply(const ChangeLobbyProgress(1, LobbyProgress.dice)),
        ),
        isEmpty,
      );

      engine.apply(const ChangeLobbyProgress(0, LobbyProgress.ready));
      expect(engine.allReady, isFalse);
      engine.apply(const ChangeLobbyProgress(1, LobbyProgress.ready));
      expect(engine.allReady, isTrue);
    });

    test('refused for unknown players and once the game starts', () {
      expect(
        rejected(
          engine.apply(const ChangeLobbyProgress(2, LobbyProgress.ready)),
        ),
        contains('no player 3'),
      );
      engine.apply(const StartGame());
      expect(
        rejected(
          engine.apply(const ChangeLobbyProgress(0, LobbyProgress.ready)),
        ),
        contains('already'),
      );
    });
  });
}
