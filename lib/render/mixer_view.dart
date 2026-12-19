import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../input/daw_input.dart';
import '../model/gm_instruments.dart';
import '../model/project.dart';
import '../ui/daw_theme.dart';
import '../ui/focus_manager.dart' as focus_mgr;
import 'lmms_widgets.dart';
import 'roll_layout.dart';

/// An effect slot inside an LMMS FX-Mixer channel rack.
class FxEffectSlot {
  final String name;
  bool enabled;
  double wet; // 0..1

  FxEffectSlot({required this.name, this.enabled = true, this.wet = 0.35});
}

/// Each channel strip in the mixer.
class MixerChannel {
  final String name;
  final Color color;
  double gain = 0.0; // dB, -60..+12
  double pan = 0.0; // -1..1
  bool mute = false;
  bool solo = false;
  bool recArm = false;
  final List<double> sends = [0.0, 0.0]; // send levels 0..1
  int? program;
  int? bank;
  final List<FxEffectSlot> effects;

  MixerChannel({
    required this.name,
    required this.color,
    List<FxEffectSlot>? effects,
  }) : effects = effects ?? [];
}

class MixerView extends StatefulWidget {
  final Project project;
  final RollLayout layout;
  final ViewMode view;
  final focus_mgr.FocusManager focusManager;
  final DawAccent accent;
  final bool isPlaying;
  final int playCol;
  final ValueChanged<MixerChannel>? onChannelChanged;
  final ValueChanged<double>? onMasterVolumeChanged;
  final void Function(int trackIndex, int volume, int pan, bool mute, bool solo)?
      onTrackSync;

  const MixerView({
    super.key,
    required this.project,
    required this.layout,
    required this.view,
    required this.focusManager,
    required this.accent,
    this.isPlaying = false,
    this.playCol = 0,
    this.onChannelChanged,
    this.onMasterVolumeChanged,
    this.onTrackSync,
  });

  @override
  State<MixerView> createState() => _MixerViewState();
}

class _MixerViewState extends State<MixerView> {
  static const List<Color> _stripColors = [
    Color(0xFF10D868),
    Color(0xFF42C4E8),
    Color(0xFFE5A93B),
    Color(0xFFE05263),
    Color(0xFFA77BFF),
    Color(0xFF28B89A),
    Color(0xFFE67E22),
    Color(0xFF6B8AE8),
  ];

  static const List<String> _availableEffects = [
    '3-Band EQ',
    'Calf Reverb',
    'StereoEnhancer',
    'Echo Delay',
    'Compressor',
    'Chorus',
  ];

  late final List<MixerChannel> _channels = _buildInitialChannels();
  int _selectedChannel = 0;
  bool _showFxDrawer = false;

  List<MixerChannel> _buildInitialChannels() {
    return [
      MixerChannel(
        name: 'MASTER',
        color: DawColors.lmmsGreen,
        effects: [
          FxEffectSlot(name: 'Master Limiter', enabled: true, wet: 0.45),
          FxEffectSlot(name: '3-Band EQ', enabled: true, wet: 0.50),
        ],
      ),
      for (var i = 0; i < 8; i++)
        MixerChannel(
          name: i < widget.project.tracks.length
              ? widget.project.tracks[i].name
              : 'FX ${i + 1}',
          color: _stripColors[i % _stripColors.length],
          effects: i == 0
              ? [FxEffectSlot(name: 'Calf Reverb', enabled: true, wet: 0.28)]
              : [],
        ),
    ];
  }

  void _syncFromProject() {
    for (var i = 0; i < widget.project.tracks.length; i++) {
      final track = widget.project.tracks[i];
      if (i + 1 >= _channels.length) {
        _channels.add(
          MixerChannel(
            name: track.name,
            color: _stripColors[i % _stripColors.length],
          ),
        );
      }
      final ch = _channels[i + 1];
      ch.mute = track.mute;
      ch.solo = track.solo;
      ch.pan = (track.pan / 64.0).clamp(-1.0, 1.0);
      ch.program = track.instrument;
    }
  }

  void _notifyChange(int index, MixerChannel ch) {
    widget.onChannelChanged?.call(ch);
    if (index == 0) {
      final norm = ((ch.gain + 60.0) / 72.0).clamp(0.0, 1.0);
      widget.onMasterVolumeChanged?.call(norm);
    } else if (index - 1 < widget.project.tracks.length) {
      final vol = (((ch.gain + 60.0) / 72.0) * 127).round().clamp(0, 127);
      final pan = (ch.pan * 63).round().clamp(-64, 63);
      widget.onTrackSync?.call(index - 1, vol, pan, ch.mute, ch.solo);
    }
  }

  double _meterLevelFor(int index) {
    if (!widget.isPlaying) return 0.04;
    final ch = _channels[index];
    if (ch.mute) return 0.0;
    final gainFactor = ((ch.gain + 60.0) / 72.0).clamp(0.0, 1.0);
    if (index == 0) {
      final active = widget.project.tracks
          .where((t) => !t.mute && t.notes.any((n) => n.contains(widget.playCol)))
          .length;
      final pulse = active > 0 ? 0.72 + (widget.playCol % 3) * 0.08 : 0.25;
      return (pulse * gainFactor).clamp(0.05, 0.96);
    }
    final tIdx = index - 1;
    if (tIdx >= widget.project.tracks.length) return 0.04;
    final track = widget.project.tracks[tIdx];
    final hit = track.notes.any((n) => n.contains(widget.playCol));
    final base = hit ? 0.84 : (0.18 + ((widget.playCol + index) % 4) * 0.05);
    return (base * gainFactor).clamp(0.02, 0.95);
  }

  @override
  Widget build(BuildContext context) {
    _syncFromProject();
    return focus_mgr.FocusableWidget(
      key: const Key('mixer-root'),
      view: widget.view,
      child: Container(
        color: DawColors.bg,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showSideRack = constraints.maxWidth >= 560;
            return Column(
              children: [
                _buildHeader(showSideRack, constraints.maxWidth),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.all(8),
                          itemCount: _channels.length,
                          itemBuilder: (context, i) => _buildChannelStrip(i),
                        ),
                      ),
                      if (showSideRack || _showFxDrawer)
                        _buildFxRack(compact: !showSideRack),
                    ],
                  ),
                ),
                _buildFooter(),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(bool wide, double width) {
    final compact = width < 400;
    final selected = _channels[_selectedChannel];
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: DawColors.surfaceAlt,
        border: Border(bottom: BorderSide(color: DawColors.borderDark)),
      ),
      child: Row(
        children: [
          Icon(Icons.tune_rounded, size: 15, color: widget.accent.accent),
          const SizedBox(width: 6),
          Text(
            'FX-MIXER',
            style: DawFonts.mono(
              size: 11,
              weight: FontWeight.w700,
              color: DawColors.text,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: lmmsBevelDecoration(
                color: DawColors.lcdBg,
                recessed: true,
              ),
              child: Text(
                'CH ${_selectedChannel == 0 ? 'M' : _selectedChannel}: ${selected.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DawFonts.mono(size: 9.5, color: widget.accent.accent),
              ),
            ),
          ),
          const Spacer(),
          if (!wide)
            GestureDetector(
              onTap: () => setState(() => _showFxDrawer = !_showFxDrawer),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: lmmsBevelDecoration(
                  color: _showFxDrawer ? widget.accent.accent.withValues(alpha: 0.2) : DawColors.surface,
                  borderColor: _showFxDrawer ? widget.accent.accent : DawColors.border,
                ),
                child: Text(
                  compact
                      ? 'FX'
                      : 'FX RACK (${selected.effects.length})',
                  style: DawFonts.mono(
                    size: 9,
                    weight: FontWeight.w700,
                    color: _showFxDrawer ? widget.accent.accent : DawColors.textDim,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChannelStrip(int index) {
    final ch = _channels[index];
    final isMaster = index == 0;
    final selected = index == _selectedChannel;
    final level = _meterLevelFor(index);
    final displayName = (index > 0 && index - 1 < widget.project.tracks.length)
        ? widget.project.tracks[index - 1].name
        : ch.name;

    return GestureDetector(
      key: Key('channel-$index'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _selectedChannel = index),
      child: Container(
        width: isMaster ? 128 : 104,
        margin: EdgeInsets.only(right: isMaster ? 10 : 6),
        padding: const EdgeInsets.all(7),
        decoration: lmmsBevelDecoration(
          color: selected ? DawColors.surfaceHi : DawColors.surface,
          borderColor: selected ? widget.accent.accent : ch.color.withValues(alpha: 0.35),
          radius: 4,
        ),
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Strip index + color header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(
                  color: DawColors.lcdBg,
                  borderRadius: BorderRadius.circular(3),
                  border: Border(
                    top: BorderSide(color: ch.color, width: 2.5),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      isMaster ? 'M' : '$index',
                      style: DawFonts.mono(
                        size: 9,
                        weight: FontWeight.w700,
                        color: ch.color,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DawFonts.body(
                          size: 10,
                          weight: FontWeight.w700,
                          color: DawColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              // Pan knob + M/S/R LEDs
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  LmmsKnob(
                    value: (ch.pan + 1) / 2,
                    defaultValue: 0.5,
                    size: 28,
                    color: DawColors.lmmsCyan,
                    valueText: ch.pan.abs() < 0.05
                        ? 'C'
                        : (ch.pan < 0
                              ? 'L${(ch.pan.abs() * 100).round()}'
                              : 'R${(ch.pan * 100).round()}'),
                    onChanged: (v) => setState(() {
                      ch.pan = (v * 2) - 1;
                      _notifyChange(index, ch);
                    }),
                  ),
                  Column(
                    children: [
                      LmmsLedButton(
                        label: 'M',
                        active: ch.mute,
                        activeColor: DawColors.lmmsRed,
                        width: 22,
                        height: 16,
                        onTap: () => setState(() {
                          ch.mute = !ch.mute;
                          _notifyChange(index, ch);
                        }),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          LmmsLedButton(
                            label: 'S',
                            active: ch.solo,
                            activeColor: DawColors.lmmsAmber,
                            width: 18,
                            height: 15,
                            fontSize: 8,
                            onTap: () => setState(() {
                              ch.solo = !ch.solo;
                              _notifyChange(index, ch);
                            }),
                          ),
                          const SizedBox(width: 2),
                          LmmsLedButton(
                            label: 'R',
                            active: ch.recArm,
                            activeColor: DawColors.lmmsRed,
                            width: 18,
                            height: 15,
                            fontSize: 8,
                            onTap: () => setState(() => ch.recArm = !ch.recArm),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Fader + dual stereo LED meters
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LmmsFader(
                    value: ch.gain,
                    min: -60,
                    max: 12,
                    color: isMaster ? widget.accent.accent : ch.color,
                    onChanged: (v) => setState(() {
                      ch.gain = v;
                      _notifyChange(index, ch);
                    }),
                  ),
                  const SizedBox(width: 6),
                  LmmsMeter(level: level, width: 9, height: 112),
                  const SizedBox(width: 2),
                  LmmsMeter(
                    level: (level * 0.94).clamp(0.0, 1.0),
                    width: 9,
                    height: 112,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Sends A & B + routing badge
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  LmmsKnob(
                    value: ch.sends[0],
                    defaultValue: 0.0,
                    size: 22,
                    color: DawColors.lmmsCyan,
                    label: 'SND1',
                    onChanged: (v) => setState(() => ch.sends[0] = v),
                  ),
                  LmmsKnob(
                    value: ch.sends[1],
                    defaultValue: 0.0,
                    size: 22,
                    color: const Color(0xFFA77BFF),
                    label: 'SND2',
                    onChanged: (v) => setState(() => ch.sends[1] = v),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                decoration: lmmsBevelDecoration(
                  color: DawColors.lcdBg,
                  recessed: true,
                  radius: 2,
                ),
                child: Text(
                  isMaster
                      ? 'OUT · MAIN'
                      : (ch.program != null
                            ? gmProgramName(ch.program!)
                            : '-> MASTER'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: DawFonts.mono(size: 7.5, color: DawColors.textFaint),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFxRack({bool compact = false}) {
    final ch = _channels[_selectedChannel];
    return Container(
      width: compact ? 185 : 225,
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(left: BorderSide(color: DawColors.borderDark, width: 1.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: DawColors.surfaceAlt,
            child: Row(
              children: [
                Icon(Icons.auto_fix_high, size: 13, color: widget.accent.accent),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'FX CHAIN',
                    style: DawFonts.mono(
                      size: 9.5,
                      weight: FontWeight.w700,
                      color: DawColors.text,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Add Effect',
                  color: DawColors.surfaceAlt,
                  onSelected: (fx) {
                    setState(() {
                      ch.effects.add(FxEffectSlot(name: fx));
                    });
                  },
                  itemBuilder: (_) => [
                    for (final fx in _availableEffects)
                      PopupMenuItem<String>(
                        value: fx,
                        height: 30,
                        child: Text(
                          fx,
                          style: DawFonts.body(size: 11, color: DawColors.text),
                        ),
                      ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: lmmsBevelDecoration(
                      color: DawColors.surface,
                      radius: 3,
                    ),
                    child: Text(
                      '+ FX',
                      style: DawFonts.mono(
                        size: 8.5,
                        weight: FontWeight.w700,
                        color: widget.accent.accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ch.effects.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'No effects on ${ch.name}.\nTap + FX to insert.',
                        textAlign: TextAlign.center,
                        style: DawFonts.body(
                          size: 10,
                          color: DawColors.textFaint,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(6),
                    itemCount: ch.effects.length,
                    itemBuilder: (_, i) {
                      final fx = ch.effects[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 5),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 5,
                        ),
                        decoration: lmmsBevelDecoration(
                          color: DawColors.lcdBg,
                          recessed: true,
                          borderColor: fx.enabled
                              ? widget.accent.accent.withValues(alpha: 0.45)
                              : DawColors.borderDark,
                        ),
                        child: Row(
                          children: [
                            LmmsLedButton(
                              label: 'ON',
                              active: fx.enabled,
                              activeColor: widget.accent.accent,
                              width: 24,
                              height: 18,
                              fontSize: 7.5,
                              onTap: () =>
                                  setState(() => fx.enabled = !fx.enabled),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                fx.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DawFonts.body(
                                  size: 10,
                                  weight: FontWeight.w600,
                                  color: fx.enabled
                                      ? DawColors.text
                                      : DawColors.textFaint,
                                ),
                              ),
                            ),
                            LmmsKnob(
                              value: fx.wet,
                              size: 22,
                              color: widget.accent.accent,
                              onChanged: (v) => setState(() => fx.wet = v),
                            ),
                            const SizedBox(width: 4),
                            GestureDetector(
                              onTap: () =>
                                  setState(() => ch.effects.removeAt(i)),
                              child: const Icon(
                                Icons.close,
                                size: 12,
                                color: DawColors.textFaint,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: DawColors.surfaceAlt,
        border: Border(top: BorderSide(color: DawColors.borderDark)),
      ),
      child: Row(
        children: [
          Text(
            'Master: ${_channels.first.gain.toStringAsFixed(1)} dB',
            style: DawFonts.mono(size: 9.5, color: widget.accent.accent),
          ),
          const Spacer(),
          Text(
            '${widget.project.tracks.length} ACTIVE TRACKS',
            style: DawFonts.mono(size: 9, color: DawColors.textDim),
          ),
        ],
      ),
    );
  }
}

class _LmmsFader extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final Color color;
  final ValueChanged<double> onChanged;

  const _LmmsFader({
    required this.value,
    required this.min,
    required this.max,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    const trackH = 112.0;
    final norm = ((value - min) / (max - min)).clamp(0.0, 1.0);
    final thumbTop = (trackH - 14) * (1 - norm);

    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) {
            final nextNorm = (norm - d.delta.dy / trackH).clamp(0.0, 1.0);
            onChanged((min + nextNorm * (max - min)).roundToDouble());
          },
          onDoubleTap: () => onChanged(0.0),
          child: SizedBox(
            width: 34,
            height: trackH,
            child: Stack(
              children: [
                // Recessed fader slot
                Center(
                  child: Container(
                    width: 6,
                    height: trackH,
                    decoration: BoxDecoration(
                      color: DawColors.lcdBg,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: DawColors.borderDark),
                    ),
                  ),
                ),
                // Green/colored level fill
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: 4,
                    height: math.max(0, trackH * norm),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Metallic LMMS fader cap
                Positioned(
                  left: 3,
                  right: 3,
                  top: thumbTop,
                  child: Container(
                    height: 14,
                    decoration: BoxDecoration(
                      color: DawColors.surfaceHi,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: DawColors.border),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x66000000),
                          offset: Offset(0, 1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: 18,
                        height: 2,
                        color: color,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${value.round()}dB',
          style: DawFonts.mono(size: 8, color: DawColors.textDim),
        ),
      ],
    );
  }
}
