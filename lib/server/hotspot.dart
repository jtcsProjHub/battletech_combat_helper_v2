// File: lib/server/hotspot.dart
// The laptop's WiFi hotspot, as the rest of the app sees it: interfaces to
// turn it on and off and to edit its stored network, plus the types they
// share. Each platform implements them in its own file
// (nmcli_hotspot.dart on Linux, unsupported_hotspot.dart elsewhere), and the
// providers that create them pick one per platform.

import 'dart:io';

import 'package:battletech_logic/battletech_logic.dart';

/// The hotspot's network, once it is up.
class HotspotInfo {
  const HotspotInfo({
    required this.ssid,
    required this.password,
    required this.address,
  });

  final String ssid;

  /// Null when it could not be read from the profile.
  final String? password;

  /// The laptop's address on the hotspot network.
  final InternetAddress address;

  /// Text for a QR code that joins the network when scanned.
  String get qrPayload => wifiQrPayload(ssid, password);
}

/// The standard "WIFI:" QR text. An open network when [password] is null.
String wifiQrPayload(String ssid, String? password) {
  String esc(String s) =>
      s.replaceAllMapped(RegExp(r'[\\;,:"]'), (m) => '\\${m[0]}');
  return password == null || password.isEmpty
      ? 'WIFI:T:nopass;S:${esc(ssid)};;'
      : 'WIFI:T:WPA;S:${esc(ssid)};P:${esc(password)};;';
}

class HotspotException implements Exception {
  const HotspotException(this.message, [this.details]);

  final String message;

  /// Tool output, for the user to troubleshoot with.
  final String? details;

  @override
  String toString() => details == null ? message : '$message\n$details';
}

abstract class Hotspot {
  /// Turns the hotspot on. Throws a [HotspotException] when it can't.
  Future<HotspotInfo> start();

  /// Turns the hotspot off. Never throws.
  Future<void> stop();
}

/// Reads and writes the network name and password stored in a hotspot
/// profile.
abstract class HotspotProfiles {
  /// Throws a [HotspotException] when the profile is missing or unreadable.
  Future<HotspotNetwork> read(String connection);

  /// Writes [network] into the profile. A null password leaves the
  /// profile's password as it is. Takes effect the next time the hotspot
  /// starts. Throws a [HotspotException] when it fails.
  Future<void> write(String connection, HotspotNetwork network);
}
