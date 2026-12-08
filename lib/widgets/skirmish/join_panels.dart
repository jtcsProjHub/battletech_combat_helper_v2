// File: lib/widgets/skirmish/join_panels.dart
// Columns of the join screen: how a player gets their page onto their
// phone, and how to join the hotspot. Each card is a few steps above a QR
// code. Once a player's page is open, their column shows a pilot card
// with their setup progress instead (PlayerLobbyPanel).

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app_theme.dart';
import '../hud.dart';

class _JoinCard extends StatelessWidget {
  const _JoinCard({
    required this.title,
    required this.lines,
    required this.qrData,
    this.status,
  });

  final String title;
  final List<String> lines;
  final String qrData;
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(title.toUpperCase(), style: HudText.sectionLabel),
        const SizedBox(height: 12),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: SelectableText(
              line,
              style: const TextStyle(
                fontSize: 16,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        const SizedBox(height: 16),
        Center(
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: QrImageView(
              data: qrData,
              size: 220,
              padding: EdgeInsets.zero,
            ),
          ),
        ),
        if (status != null) ...[
          const SizedBox(height: 16),
          Center(child: status!),
        ],
      ],
    );
  }
}

/// Step 2 for a player: open their page.
class PlayerJoinPanel extends StatelessWidget {
  const PlayerJoinPanel({
    super.key,
    required this.label,
    required this.lanceName,
    required this.url,
    required this.devices,
  });

  final String label;
  final String? lanceName;
  final Uri url;

  /// Phones connected to this player's page.
  final int devices;

  @override
  Widget build(BuildContext context) {
    final joined = devices > 0;
    return _JoinCard(
      title: '$label start',
      lines: [
        if (lanceName != null) 'Lance: $lanceName',
        '1. Join the game network.',
        '2. Scan the code below, or go to',
        '$url',
      ],
      qrData: '$url',
      status: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            joined ? Icons.check_circle : Icons.hourglass_empty,
            size: 18,
            color: joined ? AppColors.added : AppColors.textDim,
          ),
          const SizedBox(width: 8),
          Text(
            !joined
                ? 'Waiting for $label'
                : devices == 1
                ? '$label joined'
                : '$label joined on $devices devices',
            style: TextStyle(
              fontSize: 15,
              color: joined ? AppColors.added : AppColors.textDim,
            ),
          ),
        ],
      ),
    );
  }
}

/// Step 1 for everyone: join the hotspot.
class NetworkJoinPanel extends StatelessWidget {
  const NetworkJoinPanel({
    super.key,
    required this.ssid,
    required this.password,
    required this.qrData,
  });

  final String ssid;
  final String? password;
  final String qrData;

  @override
  Widget build(BuildContext context) {
    return _JoinCard(
      title: 'Join game network',
      lines: ['Network: $ssid', 'Password: ${password ?? 'ask the host'}'],
      qrData: qrData,
    );
  }
}

/// A player's column once their page is open: their call sign, how far
/// they have got through setup on their phone, and a small code for
/// rejoining or adding another phone.
class PlayerLobbyPanel extends StatelessWidget {
  const PlayerLobbyPanel({
    super.key,
    required this.label,
    required this.callSign,
    required this.lanceName,
    required this.progress,
    required this.rolls,
    required this.url,
    required this.devices,
  });

  final String label;

  /// The player's name, or their lance's name until they choose one.
  final String callSign;
  final String? lanceName;

  /// Null until the page reports a step.
  final LobbyProgress? progress;

  /// Who rolls what, e.g. "All by app".
  final String rolls;
  final Uri url;

  /// Phones connected to this player's page.
  final int devices;

  @override
  Widget build(BuildContext context) {
    final ready = progress == LobbyProgress.ready;
    final (chip, chipColor, chipFill) = switch (progress) {
      LobbyProgress.ready => ('READY', AppColors.added, AppColors.addedFill),
      _ when devices == 0 => ('OFFLINE', AppColors.textDim, null),
      _ => ('SETTING UP', AppColors.accent, null),
    };
    const lineStyle = TextStyle(fontSize: 15, color: AppColors.textSecondary);
    Widget line(bool ok, String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check : Icons.portable_wifi_off,
            size: 18,
            color: ok ? AppColors.added : AppColors.textDim,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: lineStyle)),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(label.toUpperCase(), style: HudText.sectionLabel),
        const SizedBox(height: 16),
        HudFrame(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('CALL SIGN', style: HudText.sectionLabel),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: chipFill,
                      border: Border.all(color: chipColor),
                    ),
                    child: Text(
                      chip,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                        color: chipColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                callSign.toUpperCase(),
                style: const TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: AppColors.text,
                ),
              ),
              if (lanceName != null)
                Text(
                  lanceName!,
                  style: const TextStyle(
                    fontSize: 16,
                    color: AppColors.textSecondary,
                  ),
                ),
              const SizedBox(height: 18),
              LobbyProgressBar(progress: progress),
              const SizedBox(height: 10),
              line(devices > 0, switch (devices) {
                0 => 'Page closed. Waiting for the phone to come back.',
                1 => 'Page open on 1 phone',
                _ => 'Page open on $devices phones',
              }),
              if (ready || progress == LobbyProgress.review)
                line(true, 'Dice: $rolls'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(
                data: '$url',
                size: 100,
                padding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: SelectableText(
                'Lost the page or adding a second phone? Scan again, '
                'or go to $url',
                style: const TextStyle(fontSize: 14, color: AppColors.textDim),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Three segments for the setup steps on a player's phone: call sign,
/// dice, ready. Done steps are green, the current one is accent.
class LobbyProgressBar extends StatelessWidget {
  const LobbyProgressBar({super.key, required this.progress});

  final LobbyProgress? progress;

  static const _labels = ['CALL SIGN', 'DICE', 'READY'];

  @override
  Widget build(BuildContext context) {
    final (done, current) = switch (progress) {
      null => (0, -1),
      LobbyProgress.callSign => (0, 0),
      LobbyProgress.dice => (1, 1),
      LobbyProgress.review => (2, 2),
      LobbyProgress.ready => (3, -1),
    };
    return Semantics(
      label: progress == LobbyProgress.ready
          ? 'Setup done'
          : 'Setup step ${current + 1} of 3',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 6,
                    color: i < done
                        ? AppColors.added
                        : i == current
                        ? AppColors.accent
                        : AppColors.borderStrong,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _labels[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5,
                      color: i == current
                          ? AppColors.accent
                          : i < done
                          ? AppColors.textSecondary
                          : AppColors.textDim,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
