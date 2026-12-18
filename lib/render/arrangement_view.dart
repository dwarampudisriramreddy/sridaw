import 'dart:async';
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

/// A clip on the arrangement timeline.
class ArrangementClip {
  String name;
  int trackIndex;
  int start; // in 16th-note steps
  int length; // in 16th-note steps
  final Color color;
  final String? sourcePatternId; // link to pattern
  bool selected = false;

  ArrangementClip({
    required this.name,
    required this.trackIndex,
    required this.start,
    required this.length,
    required this.color,
    this.sourcePatternId,
  });

  int get end => start + length;

  ArrangementClip copyWith({
    int? trackIndex,
    int? start,
    int? length,
    bool? selected,
  }) => ArrangementClip(
    name: name,
    trackIndex: trackIndex ?? this.trackIndex,
    start: start ?? this.start,
    length: length ?? this.length,
    color: color,
    sourcePatternId: sourcePatternId,
  )..selected = selected ?? this.selected;
}

/// Track in the arrangement (Song-Editor).
class ArrangementTrack {
  String name;
  final Color color;
  final List<ArrangementClip> clips = [];
  bool mute = false;
  bool solo = false;
  bool recArm = false;
  double volume = 0.78; // 0..1 normalized
  double pan = 0.0; // -1..1
  int instrument;
  bool isDrum;

  ArrangementTrack({
    required this.name,
    required this.color,
    this.instrument = 0,
    this.isDrum = false,
  });
}

class ArrangementView extends StatefulWidget {
  final Project project;
  final RollLayout layout;
  final ViewMode view;
  final focus_mgr.FocusManager focusManager;
  final DawAccent accent;
  final List<ArrangementTrack> tracks;
  final int cursorTrack;
  final int cursorStep;
  final int playCol;
  final bool selecting;
  final int? anchorTrack;
  final int? anchorStep;
  final int revision;
  final VoidCallback? onAddTrack;
  final VoidCallback? onAddDrumTrack;
  final void Function(int trackIndex, ArrangementClip)? onClipTap;
  final void Function(int trackIndex, ArrangementClip)? onClipOpen;
  final void Function(int trackIndex, int step)? onTimelineTap;
  final void Function(int trackIndex)? onTrackTap;
  final void Function(int trackIndex)? onTrackOpen;
  final void Function(int trackIndex, ArrangementClip, int newStart, int newLength)? onClipMoveResize;
  final void Function(int trackIndex, ArrangementClip)? onClipDelete;
  final void Function(int trackIndex)? onTrackMute;
  final void Function(int trackIndex)? onTrackSolo;
  final void Function(int trackIndex, double volume, double pan)? onTrackMixChanged;
  final void Function(int trackIndex, String newName)? onTrackRename;
  final void Function(int trackIndex)? onTrackInstrumentTap;

  const ArrangementView({
    super.key,
    required this.project,
    required this.layout,
    required this.view,
    required this.focusManager,
    required this.accent,
    required this.tracks,
    this.cursorTrack = 0,
    this.cursorStep = 0,
    this.playCol = 0,
    this.selecting = false,
    this.anchorTrack,
    this.anchorStep,
    this.revision = 0,
    this.onAddTrack,
    this.onAddDrumTrack,
    this.onClipTap,
    this.onClipOpen,
    this.onTimelineTap,
    this.onTrackTap,
    this.onTrackOpen,
    this.onClipMoveResize,
    this.onClipDelete,
    this.onTrackMute,
    this.onTrackSolo,
    this.onTrackMixChanged,
    this.onTrackRename,
    this.onTrackInstrumentTap,
  });

  @override
  State<ArrangementView> createState() => _ArrangementViewState();
}

class _ArrangementViewState extends State<ArrangementView> {
  List<ArrangementTrack> get _tracks => widget.tracks;

  int _barWidth = 120; // pixels per bar (4 beats = 16 steps)
  final int _trackHeight = 80;
  final int _headerWidth = 180;
  final int _rulerHeight = 32;

  // Manual double-tap detection so single taps stay immediate (GestureDetector
  // would otherwise wait out the double-tap timeout before firing onTap).
  Timer? _timelineTapTimer;
  bool _timelineTapPending = false;
  Offset? _lastTimelineTapPos;
  Timer? _headerTapTimer;
  bool _headerTapPending = false;
  int? _lastHeaderTrack;

  final ScrollController _hTimelineCtrl = ScrollController();
  final ScrollController _hRulerCtrl = ScrollController();
  bool _syncingH = false;

  @override
  void initState() {
    super.initState();
    _hTimelineCtrl.addListener(() {
      if (_syncingH || !_hRulerCtrl.hasClients) return;
      _syncingH = true;
      _hRulerCtrl.jumpTo(
        _hTimelineCtrl.offset.clamp(0.0, _hRulerCtrl.position.maxScrollExtent),
      );
      _syncingH = false;
    });
    _hRulerCtrl.addListener(() {
      if (_syncingH || !_hTimelineCtrl.hasClients) return;
      _syncingH = true;
      _hTimelineCtrl.jumpTo(
        _hRulerCtrl.offset.clamp(0.0, _hTimelineCtrl.position.maxScrollExtent),
      );
      _syncingH = false;
    });
  }

  @override
  void dispose() {
    _timelineTapTimer?.cancel();
    _headerTapTimer?.cancel();
    _hTimelineCtrl.dispose();
    _hRulerCtrl.dispose();
    super.dispose();
  }

  int get _totalSteps => widget.project.totalSteps;
  int get _bars => (_totalSteps / widget.project.stepsPerBar).ceil();

  @override
  Widget build(BuildContext context) {
    final contentWidth = _bars * _barWidth;
    final totalHeight = (_tracks.length * _trackHeight).toDouble();

    return focus_mgr.FocusableWidget(
      key: const Key('arrangement-root'),
      view: widget.view,
      child: Container(
        color: DawColors.bg,
        child: Column(
          children: [
            _buildToolbar(),
            // Fixed corner + horizontally-synced ruler row
            SizedBox(
              height: _rulerHeight.toDouble(),
              child: Row(
                children: [
                  Container(
                    width: _headerWidth.toDouble(),
                    height: _rulerHeight.toDouble(),
                    decoration: const BoxDecoration(
                      color: DawColors.surfaceAlt,
                      border: Border(
                        right: BorderSide(color: DawColors.borderDark),
                        bottom: BorderSide(color: DawColors.borderDark),
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'SONG-EDITOR',
                        style: DawFonts.mono(
                          size: 9.5,
                          weight: FontWeight.w700,
                          color: DawColors.textDim,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = math.max(
                          contentWidth.toDouble(),
                          constraints.maxWidth,
                        );
                        return SingleChildScrollView(
                          controller: _hRulerCtrl,
                          scrollDirection: Axis.horizontal,
                          physics: const ClampingScrollPhysics(),
                          child: SizedBox(
                            width: w,
                            height: _rulerHeight.toDouble(),
                            child: _buildRuler(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            // Track headers and timeline rows share ONE vertical scroll view
            // so track headers and track lanes can never drift out of sync.
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTrackHeaders(totalHeight),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final w = math.max(
                            contentWidth.toDouble(),
                            constraints.maxWidth,
                          );
                          return SingleChildScrollView(
                            controller: _hTimelineCtrl,
                            scrollDirection: Axis.horizontal,
                            physics: const ClampingScrollPhysics(),
                            child: SizedBox(
                              width: w,
                              height: totalHeight,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (d) =>
                                    _handleTimelineTap(d.localPosition),
                                child: CustomPaint(
                                  painter: _ArrangementPainter(
                                    tracks: _tracks,
                                    barWidth: _barWidth,
                                    trackHeight: _trackHeight,
                                    headerWidth: 0,
                                    rulerHeight: _rulerHeight,
                                    stepsPerBar: widget.project.stepsPerBar,
                                    beatsPerBar: widget.project.beatsPerBar,
                                    playheadPos: widget.playCol,
                                    accent: widget.accent,
                                    selection: _selectedClips,
                                    cursorTrack: widget.cursorTrack,
                                    cursorStep: widget.cursorStep,
                                    selecting: widget.selecting,
                                    anchorTrack: widget.anchorTrack,
                                    anchorStep: widget.anchorStep,
                                    revision: widget.revision,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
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

  List<ArrangementClip> get _selectedClips {
    return _tracks.expand((t) => t.clips.where((c) => c.selected)).toList();
  }

  void _handleTimelineTap(Offset local) {
    if (_tracks.isEmpty) return;
    final isDouble = _timelineTapPending &&
        (_lastTimelineTapPos == null ||
            (_lastTimelineTapPos! - local).distance <= 36);
    _lastTimelineTapPos = local;
    _timelineTapTimer?.cancel();
    if (isDouble) {
      _timelineTapPending = false;
    } else {
      _timelineTapPending = true;
      _timelineTapTimer = Timer(const Duration(milliseconds: 300), () {
        _timelineTapPending = false;
      });
    }

    final trackIndex =
        (local.dy / _trackHeight).floor().clamp(0, _tracks.length - 1);
    final step = (local.dx / _barWidth * widget.project.stepsPerBar)
        .floor()
        .clamp(0, widget.project.totalSteps - 1);
    ArrangementClip? clip;
    for (final c in _tracks[trackIndex].clips) {
      if (step >= c.start && step < c.start + c.length) {
        clip = c;
        break;
      }
    }
    if (isDouble) {
      if (clip != null) {
        widget.onClipOpen?.call(trackIndex, clip);
      } else {
        widget.onTrackOpen?.call(trackIndex);
      }
    } else if (clip != null) {
      widget.onClipTap?.call(trackIndex, clip);
    } else {
      widget.onTimelineTap?.call(trackIndex, step);
    }
  }

  void _handleTrackHeaderTap(int index) {
    final isDouble = _headerTapPending && _lastHeaderTrack == index;
    _lastHeaderTrack = index;
    _headerTapTimer?.cancel();
    if (isDouble) {
      _headerTapPending = false;
      widget.onTrackOpen?.call(index);
    } else {
      _headerTapPending = true;
      _headerTapTimer = Timer(const Duration(milliseconds: 300), () {
        _headerTapPending = false;
      });
      widget.onTrackTap?.call(index);
    }
  }

  Future<void> _promptRename(int index) async {
    final controller = TextEditingController(text: _tracks[index].name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DawColors.surface,
        title: Text(
          'RENAME TRACK',
          style: DawFonts.mono(size: 11, weight: FontWeight.w700, color: DawColors.text),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: DawFonts.body(size: 12, color: DawColors.text),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('CANCEL', style: DawFonts.mono(size: 10, color: DawColors.textDim)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text('SAVE', style: DawFonts.mono(size: 10, color: widget.accent.accent)),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && result.trim().isNotEmpty) {
      setState(() => _tracks[index].name = result.trim());
      widget.onTrackRename?.call(index, result.trim());
    }
  }

  Widget _buildToolbar() {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        color: DawColors.surfaceAlt,
        border: Border(bottom: BorderSide(color: DawColors.borderDark)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 260;
          return Row(
            children: [
              _toolbarIcon(Icons.add, 'Add Track', widget.onAddTrack),
              _toolbarIcon(Icons.grid_view_rounded, 'Add Drum Track', widget.onAddDrumTrack),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Bars: $_bars · Steps/Bar: ${widget.project.stepsPerBar}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DawFonts.mono(size: 9.5, color: DawColors.textDim),
                ),
              ),
              if (!compact)
                Text(
                  'Zoom:',
                  style: DawFonts.mono(size: 9, color: DawColors.textFaint),
                ),
              _toolbarIcon(Icons.zoom_out, 'Zoom out', _zoomOut),
              _toolbarIcon(Icons.zoom_in, 'Zoom in', _zoomIn),
            ],
          );
        },
      ),
    );
  }

  Widget _toolbarIcon(IconData icon, String tooltip, VoidCallback? onPressed) {
    return SizedBox(
      width: 26,
      height: 32,
      child: IconButton(
        icon: Icon(icon, size: 16, color: DawColors.textDim),
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
        onPressed: onPressed,
      ),
    );
  }

  void _zoomOut() => setState(() => _barWidth = (_barWidth * 0.8).round().clamp(40, 300));
  void _zoomIn() => setState(() => _barWidth = (_barWidth * 1.25).round().clamp(40, 300));

  Widget _buildRuler() {
    return Container(
      height: _rulerHeight.toDouble(),
      decoration: const BoxDecoration(
        color: DawColors.surfaceAlt,
        border: Border(bottom: BorderSide(color: DawColors.borderDark)),
      ),
      child: CustomPaint(
        painter: _RulerPainter(
          bars: _bars,
          barWidth: _barWidth,
          beatsPerBar: widget.project.beatsPerBar,
          accent: widget.accent,
        ),
      ),
    );
  }

  Widget _buildTrackHeaders(double totalHeight) {
    return Container(
      width: _headerWidth.toDouble(),
      height: totalHeight,
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(right: BorderSide(color: DawColors.borderDark)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < _tracks.length; i++)
            _TrackHeader(
              track: _tracks[i],
              index: i,
              selected: i == widget.cursorTrack,
              height: _trackHeight,
              accent: widget.accent,
              instrument: i < widget.project.tracks.length
                  ? widget.project.tracks[i].instrument
                  : _tracks[i].instrument,
              isDrum: i < widget.project.tracks.length
                  ? isDrumTrack(widget.project.tracks[i])
                  : _tracks[i].isDrum,
              onTap: () => _handleTrackHeaderTap(i),
              onRename: () => _promptRename(i),
              onSelectInstrument: widget.onTrackInstrumentTap != null
                  ? () => widget.onTrackInstrumentTap!(i)
                  : null,
              onMute: () {
                setState(() => _tracks[i].mute = !_tracks[i].mute);
                widget.onTrackMute?.call(i);
              },
              onSolo: () {
                setState(() => _tracks[i].solo = !_tracks[i].solo);
                widget.onTrackSolo?.call(i);
              },
              onRecArm: () =>
                  setState(() => _tracks[i].recArm = !_tracks[i].recArm),
              onMixChanged: (vol, pan) {
                setState(() {
                  _tracks[i].volume = vol;
                  _tracks[i].pan = pan;
                });
                widget.onTrackMixChanged?.call(i, vol, pan);
              },
            ),
        ],
      ),
    );
  }
}

class _TrackHeader extends StatelessWidget {
  final ArrangementTrack track;
  final int index;
  final bool selected;
  final int height;
  final DawAccent accent;
  final int instrument;
  final bool isDrum;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback? onSelectInstrument;
  final VoidCallback onMute;
  final VoidCallback onSolo;
  final VoidCallback onRecArm;
  final void Function(double volume, double pan) onMixChanged;

  const _TrackHeader({
    required this.track,
    required this.index,
    required this.selected,
    required this.height,
    required this.accent,
    required this.instrument,
    required this.isDrum,
    required this.onTap,
    required this.onRename,
    this.onSelectInstrument,
    required this.onMute,
    required this.onSolo,
    required this.onRecArm,
    required this.onMixChanged,
  });

  @override
  Widget build(BuildContext context) {
    final instLabel = isDrum
        ? gmDrumKitName(instrument)
        : gmProgramName(instrument);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height.toDouble(),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? DawColors.surfaceHi : DawColors.surface,
          border: Border(
            bottom: const BorderSide(color: DawColors.borderDark),
            left: BorderSide(
              color: selected ? track.color : track.color.withValues(alpha: 0.4),
              width: 3,
            ),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  '${index + 1}',
                  style: DawFonts.mono(size: 9, color: DawColors.textFaint),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: GestureDetector(
                    onLongPress: onRename,
                    child: Text(
                      track.name,
                      style: DawFonts.body(
                        size: 11,
                        weight: FontWeight.w700,
                        color: selected ? DawColors.text : DawColors.textDim,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: onRename,
                  child: const Icon(Icons.edit, size: 11, color: DawColors.textFaint),
                ),
              ],
            ),
            Row(
              children: [
                LmmsLedButton(
                  label: 'M',
                  active: track.mute,
                  activeColor: DawColors.lmmsRed,
                  width: 19,
                  height: 18,
                  onTap: onMute,
                ),
                const SizedBox(width: 3),
                LmmsLedButton(
                  label: 'S',
                  active: track.solo,
                  activeColor: DawColors.lmmsAmber,
                  width: 19,
                  height: 18,
                  onTap: onSolo,
                ),
                const SizedBox(width: 3),
                LmmsLedButton(
                  label: 'R',
                  active: track.recArm,
                  activeColor: DawColors.lmmsRed,
                  width: 19,
                  height: 18,
                  onTap: onRecArm,
                ),
                const Spacer(),
                LmmsKnob(
                  value: track.volume,
                  defaultValue: 0.78,
                  size: 22,
                  color: track.color,
                  onChanged: (v) => onMixChanged(v, track.pan),
                ),
                const SizedBox(width: 5),
                LmmsKnob(
                  value: (track.pan + 1) / 2,
                  defaultValue: 0.5,
                  size: 22,
                  color: DawColors.lmmsCyan,
                  onChanged: (v) => onMixChanged(track.volume, (v * 2) - 1),
                ),
              ],
            ),
            GestureDetector(
              key: Key('arrange-track-inst-$index'),
              behavior: HitTestBehavior.opaque,
              onTap: onSelectInstrument,
              child: Container(
                height: 20,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: DawColors.lcdBg,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: selected
                        ? track.color.withValues(alpha: 0.65)
                        : DawColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isDrum ? Icons.grid_view_rounded : Icons.piano,
                      size: 11,
                      color: selected ? track.color : DawColors.textDim,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        instLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DawFonts.mono(
                          size: 8.5,
                          color: selected ? DawColors.text : DawColors.textDim,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_drop_down,
                      size: 13,
                      color: DawColors.textFaint,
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

class _ArrangementPainter extends CustomPainter {
  final List<ArrangementTrack> tracks;
  final int barWidth;
  final int trackHeight;
  final int headerWidth;
  final int rulerHeight;
  final int stepsPerBar;
  final int beatsPerBar;
  final int playheadPos;
  final DawAccent accent;
  final List<ArrangementClip> selection;
  final int cursorTrack;
  final int cursorStep;
  final bool selecting;
  final int? anchorTrack;
  final int? anchorStep;
  final int revision;

  const _ArrangementPainter({
    required this.tracks,
    required this.barWidth,
    required this.trackHeight,
    required this.headerWidth,
    required this.rulerHeight,
    required this.stepsPerBar,
    required this.beatsPerBar,
    required this.playheadPos,
    required this.accent,
    required this.selection,
    required this.cursorTrack,
    required this.cursorStep,
    required this.selecting,
    required this.anchorTrack,
    required this.anchorStep,
    this.revision = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Alternating row tint
    for (int t = 0; t < tracks.length; t++) {
      final y = t * trackHeight.toDouble();
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, trackHeight.toDouble()),
        Paint()..color = t.isEven ? DawColors.rowWhite : DawColors.rowBlack,
      );
    }

    final gridPaint = Paint()..color = DawColors.stepLine..strokeWidth = 0.5;
    final beatPaint = Paint()..color = DawColors.beatLine..strokeWidth = 0.7;
    final barPaint = Paint()..color = DawColors.barLine..strokeWidth = 1.1;

    final totalBars = (size.width - headerWidth) / barWidth;
    for (int bar = 0; bar <= totalBars; bar++) {
      final x = headerWidth.toDouble() + bar * barWidth.toDouble();
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        bar % 4 == 0 ? barPaint : (bar % 2 == 0 ? beatPaint : gridPaint),
      );
    }

    // Horizontal track separators
    for (int t = 1; t < tracks.length; t++) {
      final y = t * trackHeight.toDouble();
      canvas.drawLine(
        Offset(headerWidth.toDouble(), y),
        Offset(size.width, y),
        Paint()..color = DawColors.borderDark,
      );
    }

    // Draw LMMS Song-Editor pattern clips
    for (int ti = 0; ti < tracks.length; ti++) {
      final track = tracks[ti];
      final trackY = ti * trackHeight;
      for (final clip in track.clips) {
        final clipX = headerWidth + (clip.start / stepsPerBar) * barWidth;
        final clipW = (clip.length / stepsPerBar) * barWidth;
        final rect = Rect.fromLTWH(clipX + 1, trackY + 4, clipW - 2, trackHeight - 8);
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(3));

        // Recessed body + colored header strip (classic LMMS clip block)
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = clip.selected
                ? accent.accent.withValues(alpha: 0.35)
                : clip.color.withValues(alpha: 0.22),
        );
        final headerRect = Rect.fromLTWH(rect.left, rect.top, rect.width, 16);
        canvas.drawRect(
          headerRect,
          Paint()..color = clip.selected ? accent.accent : clip.color,
        );

        // Mini pattern activity bars inside the clip body
        if (rect.width >= 18) {
          final barPaintMini = Paint()
            ..color = (clip.selected ? accent.accent2 : clip.color).withValues(alpha: 0.7)
            ..strokeWidth = 2;
          for (var sx = rect.left + 6; sx < rect.right - 6; sx += 10) {
            final offset = ((sx.toInt() % 3) - 1) * 7.0;
            final py = rect.top + 32 + offset;
            canvas.drawLine(Offset(sx, py), Offset(sx + 6, py), barPaintMini);
          }
        }

        // Clip border
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = clip.selected ? accent.accent : clip.color.withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = clip.selected ? 2 : 1,
        );

        // Clip name in top strip
        if (rect.width >= 12) {
          final textPainter = TextPainter(
            text: TextSpan(
              text: clip.name,
              style: DawFonts.mono(
                size: 8.5,
                weight: FontWeight.w700,
                color: Colors.black,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          );
          textPainter.layout(maxWidth: rect.width - 8);
          textPainter.paint(canvas, Offset(rect.left + 4, rect.top + 2));
        }
      }
    }

    // Playhead
    if (playheadPos >= 0) {
      final x = headerWidth.toDouble() + (playheadPos / stepsPerBar) * barWidth.toDouble();
      final playheadPaint = Paint()..color = accent.accent..strokeWidth = 2;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), playheadPaint);
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(x - 6, 12)
        ..lineTo(x + 6, 12)
        ..close();
      canvas.drawPath(path, Paint()..color = accent.accent);
    }

    // Box selection rectangle
    if (selecting && anchorTrack != null && anchorStep != null) {
      final aT = anchorTrack!;
      final aS = anchorStep!;
      final loT = aT < cursorTrack ? aT : cursorTrack;
      final hiT = aT > cursorTrack ? aT : cursorTrack;
      final loS = aS < cursorStep ? aS : cursorStep;
      final hiS = aS > cursorStep ? aS : cursorStep;
      final x0 = headerWidth + (loS / stepsPerBar) * barWidth;
      final x1 = headerWidth + ((hiS + 1) / stepsPerBar) * barWidth;
      final y0 = loT * trackHeight.toDouble();
      final y1 = (hiT + 1) * trackHeight.toDouble();
      final box = Rect.fromLTRB(x0, y0, x1, y1);
      canvas.drawRect(box, Paint()..color = accent.accent.withValues(alpha: 0.14));
      canvas.drawRect(
        box,
        Paint()
          ..color = accent.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    // Keyboard cursor
    final cx = headerWidth + (cursorStep / stepsPerBar) * barWidth;
    final cy = cursorTrack * trackHeight.toDouble();
    final cursorRect = Rect.fromLTWH(
      cx,
      cy,
      barWidth / stepsPerBar,
      trackHeight.toDouble(),
    );
    canvas.drawRect(
      cursorRect,
      Paint()..color = accent.accent.withValues(alpha: 0.12),
    );
    canvas.drawRect(
      cursorRect,
      Paint()
        ..color = accent.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawLine(
      Offset(cx, 0),
      Offset(cx, size.height),
      Paint()
        ..color = accent.accent.withValues(alpha: 0.5)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _ArrangementPainter old) =>
      old.revision != revision ||
      old.playheadPos != playheadPos ||
      old.cursorTrack != cursorTrack ||
      old.cursorStep != cursorStep ||
      old.selecting != selecting ||
      old.anchorTrack != anchorTrack ||
      old.anchorStep != anchorStep ||
      old.selection.length != selection.length;
}

class _RulerPainter extends CustomPainter {
  final int bars;
  final int barWidth;
  final int beatsPerBar;
  final DawAccent accent;

  _RulerPainter({
    required this.bars,
    required this.barWidth,
    required this.beatsPerBar,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final textStyle = DawFonts.mono9.copyWith(color: DawColors.textDim);
    for (int bar = 0; bar < bars; bar++) {
      final x = bar * barWidth.toDouble();
      final tp = TextPainter(
        text: TextSpan(text: '${bar + 1}', style: textStyle),
        textDirection: TextDirection.ltr,
      );
      tp.layout();
      tp.paint(canvas, Offset(x + 4, 4));
      for (int beat = 1; beat < beatsPerBar; beat++) {
        final bx = x + (beat / beatsPerBar) * barWidth;
        canvas.drawLine(
          Offset(bx, 18),
          Offset(bx, size.height),
          Paint()..color = DawColors.stepLine..strokeWidth = 0.6,
        );
      }
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()..color = DawColors.barLine..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) =>
      old.bars != bars || old.barWidth != barWidth;
}
