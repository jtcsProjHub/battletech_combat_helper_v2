import 'package:battletech_logic/battletech_logic.dart';
import 'package:test/test.dart';

void main() {
  test('paths round-trip from 0-based players to 1-based URLs', () {
    expect(ClientPaths.playerPage(0), '/player/1');
    expect(ClientPaths.playerSocket(1), '/ws/player/2');
    expect(ClientPaths.parsePlayerPage('/player/2'), 1);
    expect(ClientPaths.parsePlayerSocket('/ws/player/1'), 0);
    expect(ClientPaths.parsePlayerPage('/player/0'), isNull);
    expect(ClientPaths.parsePlayerPage('/player/x'), isNull);
    expect(ClientPaths.parsePlayerPage('/'), isNull);
  });

  test('messages round-trip through JSON', () {
    const welcome = WelcomeMessage(
      player: 1,
      skirmishName: 'Test',
      lanceName: 'Bravo',
    );
    final decoded = ServerMessage.fromJson(welcome.toJson());
    expect(decoded, isA<WelcomeMessage>());
    decoded as WelcomeMessage;
    expect(decoded.player, 1);
    expect(decoded.skirmishName, 'Test');
    expect(decoded.lanceName, 'Bravo');

    final phase = ServerMessage.fromJson(
      const PhaseMessage(GamePhase.playing).toJson(),
    );
    expect((phase as PhaseMessage).phase, GamePhase.playing);
  });

  test('unknown types and phases are tolerated', () {
    expect(ServerMessage.fromJson({'type': 'later'}), isNull);
    final phase = ServerMessage.fromJson({'type': 'phase', 'phase': 'new'});
    expect((phase as PhaseMessage).phase, isNull);
  });

  test('settings, roster and rejection messages round-trip', () {
    final rolls = const RollPreferences().withChecked('heat', checked: false);
    final settings = ServerMessage.fromJson(
      PlayerSettingsMessage(
        settings: PlayerSettings(name: 'Alice', rolls: rolls),
        defaults: const GameplaySettings(),
      ).toJson(),
    );
    settings as PlayerSettingsMessage;
    expect(settings.settings, PlayerSettings(name: 'Alice', rolls: rolls));
    expect(settings.defaults, const GameplaySettings());

    final roster = ServerMessage.fromJson(
      const RosterMessage(['Alice', 'Bravo']).toJson(),
    );
    expect((roster as RosterMessage).names, ['Alice', 'Bravo']);

    final rejected = ServerMessage.fromJson(
      const RejectedMessage('No.').toJson(),
    );
    expect((rejected as RejectedMessage).reason, 'No.');
  });

  test('client messages round-trip, and unknown ones are tolerated', () {
    final update = ClientMessage.fromJson(
      UpdatePlayerSettings(PlayerSettings(name: 'Bob')).toJson(),
    );
    expect((update as UpdatePlayerSettings).settings.name, 'Bob');
    expect(ClientMessage.fromJson({'type': 'later'}), isNull);
  });

  test('lobby progress and lance units round-trip; unknowns are tolerated', () {
    const welcome = WelcomeMessage(
      player: 0,
      skirmishName: 'Test',
      units: [
        UnitSummary(name: 'Griffin GRF-1N', tons: 55, gunnery: 3, piloting: 4),
        UnitSummary(name: 'unknown-id', gunnery: 4, piloting: 5),
      ],
    );
    final units =
        (ServerMessage.fromJson(welcome.toJson()) as WelcomeMessage).units;
    expect(units.map((u) => (u.name, u.tons, u.gunnery, u.piloting)), [
      ('Griffin GRF-1N', 55, 3, 4),
      ('unknown-id', null, 4, 5),
    ]);
    // Older servers send no units.
    expect(
      (ServerMessage.fromJson({'type': 'welcome'}) as WelcomeMessage).units,
      isEmpty,
    );

    final lobby = ServerMessage.fromJson(
      const LobbyMessage([LobbyProgress.ready, null]).toJson(),
    );
    expect((lobby as LobbyMessage).progress, [LobbyProgress.ready, null]);
    final newer = ServerMessage.fromJson({
      'type': 'lobby',
      'progress': ['later', 'dice'],
    });
    expect((newer as LobbyMessage).progress, [null, LobbyProgress.dice]);

    final update = ClientMessage.fromJson(
      const UpdateLobbyProgress(LobbyProgress.review).toJson(),
    );
    expect((update as UpdateLobbyProgress).progress, LobbyProgress.review);
  });
}
