// File: lib/server/unsupported_hotspot.dart
// Stand-ins for platforms without a hotspot implementation yet. Every
// operation fails with a HotspotException that names the platform.

import 'dart:io';

import 'package:battletech_logic/battletech_logic.dart';

import 'hotspot.dart';

class UnsupportedHotspot implements Hotspot {
  const UnsupportedHotspot();

  @override
  Future<HotspotInfo> start() async => throw HotspotException(
    'Hosting is not supported on ${Platform.operatingSystem} yet.',
  );

  @override
  Future<void> stop() async {}
}

class UnsupportedHotspotProfiles implements HotspotProfiles {
  const UnsupportedHotspotProfiles();

  static final _error = HotspotException(
    'Hotspot profiles are not supported on ${Platform.operatingSystem} yet.',
  );

  @override
  Future<HotspotNetwork> read(String connection) async => throw _error;

  @override
  Future<void> write(String connection, HotspotNetwork network) async =>
      throw _error;
}
