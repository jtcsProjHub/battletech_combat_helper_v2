// File: lib/screens/lobby_screen.dart
// A player's page while the game is in the lobby: three setup steps before
// the host starts. 1. Call sign (their PlayerSettings name). 2. Dice: which
// rolls the app makes, as the roll catalog's groups with expandable rolls,
// the same tree as the desktop settings. 3. Look it over and say ready.
//
// The page tells the server which step it is on, so the host's display can
// show each player's progress. After a reload or a reconnect it picks up
// the step the server has.

import 'package:battletech_logic/battletech_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../client_theme.dart';
import '../player_connection.dart';

class LobbyScreen extends ConsumerStatefulWidget {
  const LobbyScreen({super.key, required this.player});

  /// From 0.
  final int player;

  @override
  ConsumerState<LobbyScreen> createState() => _LobbyScreenState();
}

enum _Step { callSign, dice, review }

class _LobbyScreenState extends ConsumerState<LobbyScreen> {
  _Step _step = _Step.callSign;
  bool _ready = false;

  final _name = TextEditingController();
  RollPreferences _rolls = RollPreferences.automated;

  /// True once the drafts were filled from the server's settings.
  bool _seeded = false;

  /// True once this connection's progress was agreed with the server.
  bool _synced = false;

  /// Groups shown open on the dice step.
  final _open = <String>{};

  PlayerConnection get _connection =>
      ref.read(playerConnectionProvider(widget.player).notifier);

  LobbyProgress get _progress => _ready
      ? LobbyProgress.ready
      : switch (_step) {
          _Step.callSign => LobbyProgress.callSign,
          _Step.dice => LobbyProgress.dice,
          _Step.review => LobbyProgress.review,
        };

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      playerConnectionProvider(widget.player).select((c) => c.lobby),
      (_, lobby) => _sync(lobby),
    );
    // The lobby may have come before this screen did.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _sync(ref.read(playerConnectionProvider(widget.player)).lobby);
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _seed(PlayerSettings? settings) {
    if (_seeded || settings == null) return;
    _seeded = true;
    _name.text = settings.name ?? '';
    _rolls = settings.rolls;
  }

  /// After (re)connecting: take the server's step when it has one, else
  /// tell it ours.
  void _sync(List<LobbyProgress?>? lobby) {
    if (lobby == null) {
      _synced = false;
      return;
    }
    if (_synced) return;
    _synced = true;
    final server = widget.player < lobby.length ? lobby[widget.player] : null;
    if (server == null) {
      _connection.updateLobbyProgress(_progress);
      return;
    }
    setState(() {
      _ready = server == LobbyProgress.ready;
      _step = switch (server) {
        LobbyProgress.callSign => _Step.callSign,
        LobbyProgress.dice => _Step.dice,
        LobbyProgress.review || LobbyProgress.ready => _Step.review,
      };
    });
  }

  void _goTo(_Step step, {bool ready = false}) {
    setState(() {
      _step = step;
      _ready = ready;
    });
    _connection.updateLobbyProgress(_progress);
  }

  /// Sends the drafts when they differ from what the server has.
  void _saveSettings() {
    final current = ref.read(playerConnectionProvider(widget.player)).settings;
    final next = PlayerSettings(name: _name.text, rolls: _rolls);
    if (current == null || next != current) _connection.updateSettings(next);
  }

  void _next() {
    _saveSettings();
    switch (_step) {
      case _Step.callSign:
        _goTo(_Step.dice);
      case _Step.dice:
        _goTo(_Step.review);
      case _Step.review:
        _goTo(_Step.review, ready: true);
    }
  }

  void _back() => switch (_step) {
    _Step.callSign => null,
    _Step.dice => _goTo(_Step.callSign),
    _Step.review => _goTo(_Step.dice),
  };

  @override
  Widget build(BuildContext context) {
    final connection = ref.watch(playerConnectionProvider(widget.player));
    _seed(connection.settings);
    final welcome = connection.welcome;

    final body = switch (_step) {
      _Step.callSign => _CallSignStep(
        name: _name,
        lanceName: welcome?.lanceName,
        units: welcome?.units ?? const [],
      ),
      _Step.dice => _DiceStep(
        rolls: _rolls,
        defaults: connection.defaults?.rolls,
        open: _open,
        onChanged: (r) => setState(() => _rolls = r),
        onToggle: (id) => setState(
          () => _open.contains(id) ? _open.remove(id) : _open.add(id),
        ),
      ),
      _Step.review => _ReviewStep(
        player: widget.player,
        name: _name.text.trim(),
        lanceName: welcome?.lanceName,
        units: welcome?.units ?? const [],
        rolls: _rolls,
        roster: connection.roster,
        lobby: connection.lobby,
        onEdit: _goTo,
      ),
    };

    final rejection = connection.rejection;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                skirmish: welcome?.skirmishName,
                player: widget.player,
                status: connection.status,
              ),
              const SizedBox(height: 14),
              _Stepper(step: _step, ready: _ready),
              const SizedBox(height: 18),
              Text(switch (_step) {
                _Step.callSign => 'WHAT DO WE CALL YOU?',
                _Step.dice => 'WHO ROLLS THE DICE?',
                _Step.review => 'READY FOR DROP?',
              }, style: titleStyle.copyWith(fontSize: 26, height: 1.15)),
              const SizedBox(height: 8),
              const _HazardStripe(),
              const SizedBox(height: 12),
              Expanded(child: body),
              if (rejection != null) ...[
                const SizedBox(height: 8),
                Text(
                  rejection,
                  style: const TextStyle(
                    fontSize: 14,
                    color: ClientColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (_ready)
                _ReadyBar(onUndo: () => _goTo(_Step.review))
              else
                _NavButtons(
                  onBack: _step == _Step.callSign ? null : _back,
                  onNext: _next,
                  nextLabel: _step == _Step.review ? "I'M READY" : 'NEXT',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.skirmish,
    required this.player,
    required this.status,
  });

  final String? skirmish;
  final int player;
  final ConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final on = status == ConnectionStatus.connected;
    return Row(
      children: [
        Expanded(
          child: Text(
            '${(skirmish ?? 'Combat Helper').toUpperCase()} · '
            'PLAYER ${player + 1}',
            style: eyebrowStyle,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Semantics(
          label: switch (status) {
            ConnectionStatus.connecting => 'Connecting',
            ConnectionStatus.connected => 'Connected',
            ConnectionStatus.reconnecting => 'Reconnecting',
          },
          child: Icon(
            Icons.circle,
            size: 10,
            color: on ? ClientColors.ok : ClientColors.danger,
          ),
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.step, required this.ready});

  final _Step step;
  final bool ready;

  static const _labels = ['CALL SIGN', 'DICE', 'READY'];

  @override
  Widget build(BuildContext context) {
    final current = ready ? 3 : step.index;
    Widget mark(int i) {
      final done = i < current;
      final on = i == current;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done
                  ? ClientColors.okFill
                  : on
                  ? ClientColors.accent
                  : null,
              border: Border.all(
                color: done
                    ? ClientColors.ok
                    : on
                    ? ClientColors.accent
                    : ClientColors.borderStrong,
              ),
            ),
            child: done
                ? const Icon(Icons.check, size: 15, color: ClientColors.ok)
                : Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: on
                          ? ClientColors.background
                          : ClientColors.textDim,
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          Text(
            _labels[i],
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 1,
              color: on ? ClientColors.text : ClientColors.textDim,
            ),
          ),
        ],
      );
    }

    return Semantics(
      label: ready ? 'Setup done' : 'Step ${current + 1} of 3',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0)
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Divider(color: ClientColors.borderStrong),
                ),
              ),
            mark(i),
          ],
        ],
      ),
    );
  }
}

class _HazardStripe extends StatelessWidget {
  const _HazardStripe();

  @override
  Widget build(BuildContext context) => const Align(
    alignment: Alignment.centerLeft,
    child: SizedBox(
      width: 120,
      height: 5,
      child: CustomPaint(painter: _StripePainter()),
    ),
  );
}

class _StripePainter extends CustomPainter {
  const _StripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = ClientColors.accent;
    canvas.clipRect(Offset.zero & size);
    const stripe = 6.0;
    for (var x = -size.height; x < size.width + size.height; x += stripe * 2) {
      canvas.drawPath(
        Path()
          ..moveTo(x, size.height)
          ..lineTo(x + size.height, 0)
          ..lineTo(x + size.height + stripe, 0)
          ..lineTo(x + stripe, size.height)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Raised panel with a thin border.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding ?? const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: ClientColors.panelRaised,
      border: Border.all(color: ClientColors.border),
    ),
    child: child,
  );
}

// --- Step 1: call sign ------------------------------------------------------

class _CallSignStep extends StatelessWidget {
  const _CallSignStep({
    required this.name,
    required this.lanceName,
    required this.units,
  });

  final TextEditingController name;
  final String? lanceName;
  final List<UnitSummary> units;

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('CALL SIGN', style: sectionLabelStyle),
              const SizedBox(height: 8),
              TextField(
                controller: name,
                maxLength: GameEngine.maxNameLength,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.nickname],
                style: const TextStyle(fontSize: 20),
                decoration: InputDecoration(
                  hintText: lanceName,
                  filled: true,
                  fillColor: ClientColors.background,
                  counterText: '',
                  border: const UnderlineInputBorder(),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: ClientColors.accent,
                      width: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Shown on the host screen and to your opponent. Leave it '
                "blank to go by your lance's name. Locked once the game "
                'starts.',
                style: TextStyle(fontSize: 13, color: ClientColors.textDim),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _LancePanel(lanceName: lanceName, units: units),
      ],
    );
  }
}

class _LancePanel extends StatelessWidget {
  const _LancePanel({required this.lanceName, required this.units});

  final String? lanceName;
  final List<UnitSummary> units;

  @override
  Widget build(BuildContext context) {
    final tons = units.every((u) => u.tons != null)
        ? units.fold<int>(0, (a, u) => a + u.tons!)
        : null;
    const cell = TextStyle(fontSize: 14, color: ClientColors.text);
    const dim = TextStyle(fontSize: 14, color: ClientColors.textDim);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('YOUR LANCE', style: sectionLabelStyle),
              ),
              if (tons != null && units.isNotEmpty)
                Text('$tons tons', style: dim.copyWith(fontSize: 12)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            lanceName ?? 'No lance',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: ClientColors.text,
            ),
          ),
          if (units.isNotEmpty) ...[
            const SizedBox(height: 8),
            Table(
              columnWidths: const {
                0: FlexColumnWidth(),
                1: IntrinsicColumnWidth(),
                2: IntrinsicColumnWidth(),
              },
              children: [
                for (final u in units)
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(u.name, style: cell),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 3,
                        ),
                        child: Text(
                          u.tons == null ? '' : '${u.tons}t',
                          style: dim,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          '${u.gunnery}/${u.piloting}',
                          style: cell.copyWith(
                            color: ClientColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Gunnery / Piloting at right. Set by the host.',
              style: TextStyle(fontSize: 11, color: ClientColors.textDim),
            ),
          ],
        ],
      ),
    );
  }
}

// --- Step 2: dice -----------------------------------------------------------

class _DiceStep extends StatelessWidget {
  const _DiceStep({
    required this.rolls,
    required this.defaults,
    required this.open,
    required this.onChanged,
    required this.onToggle,
  });

  final RollPreferences rolls;

  /// The host's defaults; null until the server sent them.
  final RollPreferences? defaults;
  final Set<String> open;
  final ValueChanged<RollPreferences> onChanged;
  final ValueChanged<String> onToggle;

  static final _allByHand = RollPreferences({
    for (final g in rollCatalog) g.id,
  });

  @override
  Widget build(BuildContext context) {
    Widget preset(String label, RollPreferences? to) => Expanded(
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(44),
          padding: EdgeInsets.zero,
          shape: const RoundedRectangleBorder(),
          side: const BorderSide(color: ClientColors.borderStrong),
          foregroundColor: ClientColors.text,
        ),
        onPressed: to == null ? null : () => onChanged(to),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Checked: the app rolls. Unchecked: you roll at the table and '
          'enter the result. Unchecking a group hands all its rolls to you. '
          'You can change this during play.',
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: ClientColors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            preset('APP ROLLS ALL', RollPreferences.automated),
            const SizedBox(width: 6),
            preset('I ROLL ALL', _allByHand),
            const SizedBox(width: 6),
            preset('HOST DEFAULT', defaults),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.separated(
            itemCount: rollCatalog.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, i) {
              final group = rollCatalog[i];
              return _RollGroup(
                group: group,
                rolls: rolls,
                open: open.contains(group.id),
                onChanged: onChanged,
                onToggle: () => onToggle(group.id),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One group of the roll catalog: a heading with its own check and a
/// summary, which opens to the rolls under it. Unchecking the group greys
/// them out but keeps their own checks, as in the desktop settings.
class _RollGroup extends StatelessWidget {
  const _RollGroup({
    required this.group,
    required this.rolls,
    required this.open,
    required this.onChanged,
    required this.onToggle,
  });

  final RollOption group;
  final RollPreferences rolls;
  final bool open;
  final ValueChanged<RollPreferences> onChanged;
  final VoidCallback onToggle;

  void _set(String id, bool? checked) =>
      onChanged(rolls.withChecked(id, checked: checked ?? false));

  @override
  Widget build(BuildContext context) {
    final options = group.selfAndDescendants.skip(1).toList();
    final byApp = options.where((o) => rolls.isAutomated(o.id)).length;
    final summary = byApp == options.length
        ? 'App rolls all'
        : byApp == 0
        ? 'You roll all'
        : '$byApp of ${options.length} by app';

    final rows = <Widget>[];
    void add(RollOption option, int depth, bool enabled) {
      final checked = rolls.isChecked(option.id);
      rows.add(
        _RollRow(
          option: option,
          depth: depth,
          checked: checked,
          enabled: enabled,
          onChanged: (v) => _set(option.id, v),
        ),
      );
      for (final c in option.children) {
        add(c, depth + 1, enabled && checked);
      }
    }

    if (open) {
      for (final c in group.children) {
        add(c, 0, rolls.isChecked(group.id));
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: ClientColors.panelRaised,
        border: Border.all(color: ClientColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _set(group.id, !rolls.isChecked(group.id)),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: Row(
                      children: [
                        Checkbox(
                          value: rolls.isChecked(group.id),
                          onChanged: (v) => _set(group.id, v),
                          semanticLabel: group.label,
                        ),
                        Flexible(
                          child: Text(
                            group.label.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                              color: ClientColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Semantics(
                container: true,
                button: true,
                expanded: open,
                label: '${open ? 'Hide' : 'Show'} ${group.label} rolls',
                excludeSemantics: true,
                child: InkWell(
                  key: ValueKey('open-${group.id}'),
                  onTap: onToggle,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Text(
                            summary,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: byApp == options.length
                                  ? ClientColors.textDim
                                  : ClientColors.accent,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            open ? Icons.expand_less : Icons.expand_more,
                            size: 20,
                            color: ClientColors.textDim,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (open) ...[
            const Divider(height: 1, color: ClientColors.border),
            ...rows,
          ],
        ],
      ),
    );
  }
}

class _RollRow extends StatelessWidget {
  const _RollRow({
    required this.option,
    required this.depth,
    required this.checked,
    required this.enabled,
    required this.onChanged,
  });

  final RollOption option;
  final int depth;
  final bool checked;
  final bool enabled;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final detail = option.detail;
    return InkWell(
      onTap: enabled ? () => onChanged(!checked) : null,
      child: Padding(
        // Indented under the group's own check, one step per level.
        padding: EdgeInsets.fromLTRB(28 + depth * 28.0, 4, 12, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: checked,
              onChanged: enabled ? onChanged : null,
              semanticLabel: option.label,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: enabled
                            ? ClientColors.text
                            : ClientColors.textDim,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: enabled
                              ? ClientColors.textDim
                              : ClientColors.border,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Step 3: review and ready -----------------------------------------------

class _ReviewStep extends StatelessWidget {
  const _ReviewStep({
    required this.player,
    required this.name,
    required this.lanceName,
    required this.units,
    required this.rolls,
    required this.roster,
    required this.lobby,
    required this.onEdit,
  });

  final int player;
  final String name;
  final String? lanceName;
  final List<UnitSummary> units;
  final RollPreferences rolls;
  final List<String> roster;
  final List<LobbyProgress?>? lobby;
  final void Function(_Step step) onEdit;

  static String _status(LobbyProgress? p) => switch (p) {
    null => 'Not joined yet',
    LobbyProgress.callSign => 'Setting up: call sign',
    LobbyProgress.dice => 'Setting up: dice',
    LobbyProgress.review => 'Looking it over',
    LobbyProgress.ready => 'Ready',
  };

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value, _Step? edit) => Container(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          SizedBox(width: 84, child: Text(label, style: sectionLabelStyle)),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 15, color: ClientColors.text),
            ),
          ),
          if (edit != null)
            TextButton(
              onPressed: () => onEdit(edit),
              child: Text('Edit', semanticsLabel: 'Edit $label'),
            ),
        ],
      ),
    );

    final others = [
      for (var i = 0; i < roster.length; i++)
        if (i != player) i,
    ];
    return ListView(
      children: [
        _Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              row(
                'CALL SIGN',
                name.isEmpty ? '${lanceName ?? 'None'} (lance name)' : name,
                _Step.callSign,
              ),
              const Divider(height: 1, color: ClientColors.border),
              row('DICE', describeRolls(rolls), _Step.dice),
              const Divider(height: 1, color: ClientColors.border),
              row(
                'LANCE',
                [
                  lanceName ?? 'No lance',
                  if (units.isNotEmpty) "${units.length} 'Mechs",
                ].join(' · '),
                null,
              ),
            ],
          ),
        ),
        for (final i in others) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              border: Border.all(color: ClientColors.borderStrong),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('OPPONENT', style: sectionLabelStyle),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        roster[i],
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: ClientColors.text,
                        ),
                      ),
                    ),
                    Text(
                      _status(
                        lobby != null && i < lobby!.length ? lobby![i] : null,
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        color:
                            lobby != null &&
                                i < lobby!.length &&
                                lobby![i] == LobbyProgress.ready
                            ? ClientColors.ok
                            : ClientColors.accent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _NavButtons extends StatelessWidget {
  const _NavButtons({
    required this.onBack,
    required this.onNext,
    required this.nextLabel,
  });

  final VoidCallback? onBack;
  final VoidCallback onNext;
  final String nextLabel;

  @override
  Widget build(BuildContext context) {
    const shape = RoundedRectangleBorder();
    return Row(
      children: [
        if (onBack != null) ...[
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: shape,
                side: const BorderSide(color: ClientColors.borderStrong),
                foregroundColor: ClientColors.text,
              ),
              onPressed: onBack,
              child: const Text(
                'BACK',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          flex: 2,
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: shape,
            ),
            onPressed: onNext,
            child: Text(
              nextLabel,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReadyBar extends StatelessWidget {
  const _ReadyBar({required this.onUndo});

  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ClientColors.okFill,
              border: Border.all(color: ClientColors.ok),
            ),
            child: const Row(
              children: [
                Icon(Icons.check, size: 28, color: ClientColors.ok),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'READY',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: ClientColors.ok,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Waiting for the host to start the game.',
                        style: TextStyle(
                          fontSize: 13,
                          color: ClientColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: const RoundedRectangleBorder(),
            side: const BorderSide(color: ClientColors.borderStrong),
            foregroundColor: ClientColors.text,
          ),
          onPressed: onUndo,
          child: const Text(
            'NOT READY YET',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: 1,
            ),
          ),
        ),
      ],
    );
  }
}
