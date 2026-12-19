import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../input/daw_input.dart';
import '../model/drum_map.dart';
import '../model/gm_instruments.dart';
import '../model/project.dart';
import '../ui/daw_theme.dart';
import '../ui/focus_manager.dart' as focus_mgr;
import 'lmms_widgets.dart';
import 'roll_layout.dart';

/// Classic LMMS Beat+Bassline step-sequencer rack: each track row has Mute/Solo
/// LEDs, rotary VOL/PAN knobs, instrument badge, and clickable beat-grouped step
/// pads synced directly with `project.tracks` notes.
class BeatBasslineView extends StatefulWidget {
  final Project project;
  final RollLayout layout;
  final ViewMode view;
  final focus_mgr.FocusManager focusManager;
  final DawAccent accent;
  final int playCol;
  final bool isPlaying;
  final void Function(int trackIndex) onSelectTrack;
  final void Function(int trackIndex) onOpenTrackInRoll;
  final void Function(int trackIndex) onToggleMute;
  final void Function(int trackIndex) onToggleSolo;
  final void Function(int trackIndex, int pitch, int step) onToggleStep;
  final void Function(int trackIndex, int volume, int pan) onTrackMixChanged;
  final VoidCallback onAddTrack;
  final VoidCallback onAddDrumTrack;

  const BeatBasslineView({
    super.key,
    required this.project,
    required this.layout,
    required this.view,
    required this.focusManager,
    required this.accent,
    required this.playCol,
    required this.isPlaying,
    required this.onSelectTrack,
    required this.onOpenTrackInRoll,
    required this.onToggleMute,
    required this.onToggleSolo,
    required this.onToggleStep,
    required this.onTrackMixChanged,
    required this.onAddTrack,
    required this.onAddDrumTrack,
  });

  @override
  State<BeatBasslineView> createState() => _BeatBasslineViewState();
}

class _BeatBasslineViewState extends State<BeatBasslineView> {
  int _selectedBar = 0;
  int _drumPitch = 36; // KICK default for drum rows

  static const List<(int, String)> _drumVoices = [
    (36, 'KICK'),
    (38, 'SNARE'),
    (42, 'CHH'),
    (46, 'OHH'),
    (39, 'CLAP'),
    (45, 'TOM'),
    (49, 'CRASH'),
  ];

  static const List<Color> _trackColors = [
    Color(0xFF10D868),
    Color(0xFF42C4E8),
    Color(0xFFE5A93B),
    Color(0xFFE05263),
    Color(0xFFA77BFF),
    Color(0xFF28B89A),
    Color(0xFFE67E22),
    Color(0xFF6B8AE8),
  ];

  @override
  Widget build(BuildContext context) {
    final totalBars = math.max(1, widget.project.totalBars.ceil());
    if (_selectedBar >= totalBars) _selectedBar = 0;
    final stepsPerBar = math.max(4, widget.project.stepsPerBar);
    final barStartStep = _selectedBar * stepsPerBar;

    return focus_mgr.FocusableWidget(
      key: const Key('beat-bassline-root'),
      view: widget.view,
      child: Container(
        color: DawColors.bg,
        child: Column(
          children: [
            _buildToolbar(totalBars),
            _buildDrumVoiceStrip(),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                itemCount: widget.project.tracks.length,
                itemBuilder: (context, i) => _buildTrackRow(
                  i,
                  widget.project.tracks[i],
                  barStartStep,
                  stepsPerBar,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(int totalBars) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 420;
        return Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(
            color: DawColors.surfaceAlt,
            border: Border(bottom: BorderSide(color: DawColors.borderDark)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.grid_on_rounded,
                size: 15,
                color: widget.accent.accent,
              ),
              if (!compact) ...[
                const SizedBox(width: 6),
                Text(
                  'BEAT+BASSLINE',
                  style: DawFonts.mono(
                    size: 11,
                    weight: FontWeight.w700,
                    color: DawColors.text,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var b = 0; b < totalBars; b++)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedBar = b),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: lmmsBevelDecoration(
                                color: _selectedBar == b
                                    ? widget.accent.accent.withValues(
                                        alpha: 0.2,
                                      )
                                    : DawColors.surface,
                                borderColor: _selectedBar == b
                                    ? widget.accent.accent
                                    : DawColors.border,
                                radius: 3,
                              ),
                              child: Text(
                                'BAR ${b + 1}',
                                style: DawFonts.mono(
                                  size: 9,
                                  weight: FontWeight.w700,
                                  color: _selectedBar == b
                                      ? widget.accent.accent
                                      : DawColors.textDim,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _actionPill(
                '+ TRACK',
                widget.onAddTrack,
                compact: compact,
                compactIcon: Icons.add,
              ),
              const SizedBox(width: 6),
              _actionPill(
                '+ KIT',
                widget.onAddDrumTrack,
                compact: compact,
                compactIcon: Icons.music_note,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _actionPill(
    String label,
    VoidCallback onTap, {
    bool compact = false,
    IconData compactIcon = Icons.add,
  }) {
    return Tooltip(
      message: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 5 : 8,
            vertical: 4,
          ),
          decoration: lmmsBevelDecoration(color: DawColors.surface, radius: 3),
          child: compact
              ? Icon(compactIcon, size: 13, color: widget.accent.accent)
              : Text(
                  label,
                  style: DawFonts.mono(
                    size: 9,
                    weight: FontWeight.w700,
                    color: widget.accent.accent,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildDrumVoiceStrip() {
    final hasDrum = widget.project.tracks.any(isDrumTrack);
    if (!hasDrum) return const SizedBox.shrink();
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(bottom: BorderSide(color: DawColors.borderSoft)),
      ),
      child: Row(
        children: [
          Text(
            'KIT LANE:',
            style: DawFonts.mono(size: 8.5, color: DawColors.textFaint),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (pitch, name) in _drumVoices)
                  Padding(
                    padding: const EdgeInsets.only(right: 5, top: 4, bottom: 4),
                    child: GestureDetector(
                      onTap: () => setState(() => _drumPitch = pitch),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _drumPitch == pitch
                              ? widget.accent.accent.withValues(alpha: 0.22)
                              : DawColors.lcdBg,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: _drumPitch == pitch
                                ? widget.accent.accent
                                : DawColors.border,
                          ),
                        ),
                        child: Text(
                          name,
                          style: DawFonts.mono(
                            size: 8.5,
                            weight: FontWeight.w700,
                            color: _drumPitch == pitch
                                ? widget.accent.accent
                                : DawColors.textDim,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackRow(
    int index,
    Track track,
    int barStartStep,
    int stepsPerBar,
  ) {
    final active = index == widget.project.activeTrack;
    final color = _trackColors[index % _trackColors.length];
    final drum = isDrumTrack(track);
    final stepPitch = drum
        ? _drumPitch
        : (track.notes.isNotEmpty
              ? track.notes.last.pitch
              : 60 + widget.project.scaleRoot);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: lmmsBevelDecoration(
        color: active ? DawColors.surfaceHi : DawColors.surface,
        borderColor: active ? color.withValues(alpha: 0.75) : DawColors.border,
        radius: 4,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 540;
          return Row(
            children: [
              // Track header + controls
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onSelectTrack(index),
                child: SizedBox(
                  width: compact ? 136 : 210,
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 36,
                        decoration: BoxDecoration(
                          color: track.mute ? DawColors.textFaint : color,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              track.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: DawFonts.body(
                                size: 11,
                                weight: FontWeight.w700,
                                color: active
                                    ? DawColors.text
                                    : DawColors.textDim,
                              ),
                            ),
                            Text(
                              drum
                                  ? '${gmDrumKitName(track.instrument)} · ${drumShortFor(_drumPitch) ?? _drumPitch}'
                                  : gmProgramName(track.instrument),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: DawFonts.mono(
                                size: 8,
                                color: DawColors.textFaint,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      LmmsLedButton(
                        label: 'M',
                        active: track.mute,
                        activeColor: DawColors.lmmsRed,
                        width: 18,
                        height: 18,
                        onTap: () => widget.onToggleMute(index),
                      ),
                      const SizedBox(width: 3),
                      LmmsLedButton(
                        label: 'S',
                        active: track.solo,
                        activeColor: DawColors.lmmsAmber,
                        width: 18,
                        height: 18,
                        onTap: () => widget.onToggleSolo(index),
                      ),
                      if (!compact) ...[
                        const SizedBox(width: 6),
                        LmmsKnob(
                          value: track.volume / 127.0,
                          defaultValue: 100 / 127.0,
                          size: 24,
                          color: color,
                          onChanged: (v) => widget.onTrackMixChanged(
                            index,
                            (v * 127).round().clamp(0, 127),
                            track.pan,
                          ),
                        ),
                        const SizedBox(width: 4),
                        LmmsKnob(
                          value: (track.pan + 64) / 127.0,
                          defaultValue: 0.5,
                          size: 24,
                          color: DawColors.lmmsCyan,
                          onChanged: (v) => widget.onTrackMixChanged(
                            index,
                            track.volume,
                            (v * 127 - 64).round().clamp(-64, 63),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Step sequencer pads
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var s = 0; s < stepsPerBar; s++) ...[
                        if (s > 0 && s % widget.project.stepsPerBeat == 0)
                          const SizedBox(width: 5),
                        _buildStepPad(
                          track: track,
                          trackIndex: index,
                          step: barStartStep + s,
                          beatGroup: (s ~/ widget.project.stepsPerBeat).isEven,
                          pitch: stepPitch,
                          color: color,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => widget.onOpenTrackInRoll(index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  decoration: lmmsBevelDecoration(
                    color: DawColors.surfaceAlt,
                    radius: 3,
                  ),
                  child: Icon(
                    Icons.piano,
                    size: 14,
                    color: active ? widget.accent.accent : DawColors.textDim,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStepPad({
    required Track track,
    required int trackIndex,
    required int step,
    required bool beatGroup,
    required int pitch,
    required Color color,
  }) {
    final hasNote = track.notes.any(
      (n) =>
          n.start <= step &&
          n.end > step &&
          (!isDrumTrack(track) || n.pitch == pitch),
    );
    final isPlayhead = widget.isPlaying && widget.playCol == step;
    final baseBg = beatGroup
        ? const Color(0xFF2D3540)
        : const Color(0xFF21262E);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onToggleStep(trackIndex, pitch, step),
      child: Container(
        width: 22,
        height: 32,
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          color: hasNote
              ? color.withValues(alpha: 0.25)
              : (isPlayhead ? DawColors.surfaceHi : baseBg),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: isPlayhead
                ? DawColors.lmmsGreen
                : (hasNote ? color : DawColors.borderDark),
            width: isPlayhead ? 1.5 : 1,
          ),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            width: 12,
            height: 5,
            decoration: BoxDecoration(
              color: hasNote ? color : DawColors.lcdBg,
              borderRadius: BorderRadius.circular(1.5),
              boxShadow: hasNote
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.55),
                        blurRadius: 4,
                      ),
                    ]
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
