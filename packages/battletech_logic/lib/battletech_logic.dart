/// Pure Dart game logic shared by the desktop game server and the phone
/// web client. No Flutter, dart:io, or dart:html here, so both can use it.
///
/// The game model lives here: the mech catalog types, lances and pilots,
/// map sheets, and the skirmish state. Loading and saving them is file IO
/// and stays in the server app.
///
/// The settings model lives here too. AppSettings, HostConfig and
/// SkirmishSettings are server data (the hotspot password); only
/// PlayerSettings, GameplaySettings and the roll catalog go to the phones.
library;

export 'engine/game_command.dart';
export 'engine/game_engine.dart';
export 'engine/game_event.dart';
export 'lance/lance.dart';
export 'lance/pilot_data.dart';
export 'maps/map_model.dart';
export 'maps/saved_map.dart';
export 'maps/terrain_type.dart';
export 'mech/era.dart';
export 'mech/location.dart';
export 'mech/mech_data.dart';
export 'mech/mech_library.dart';
export 'net/client_protocol.dart';
export 'settings/dice_rolls.dart';
export 'settings/player_settings.dart';
export 'settings/app_settings.dart';
export 'settings/host_config.dart';
export 'settings/hotspot_network.dart';
export 'settings/settings_draft.dart';
export 'settings/skirmish_settings.dart';
export 'skirmish/skirmish.dart';
export 'skirmish/skirmish_map.dart';
