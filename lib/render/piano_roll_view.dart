import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../input/daw_input.dart';
import '../model/project.dart';
import '../music_theory.dart' as theory;
import '../ui/daw_theme.dart';
import 'roll_layout.dart';
import '../model/drum_map.dart';

/// Everything the roll painter needs for one frame. The painter is a pure
/// function of this state, which keeps repaints cheap and tests deterministic.
class RollScene {
  final Project project;
  final GridPointer pointer;
  final RollLayout layout;
  final ViewMode view;
  final InputMode mode;
  final bool blinkOn;
  final int playCol;
  final bool isPlaying;
  final bool ghostOn;
  final bool showScale;
  final String scaleName;
  final int scaleRoot;
  final Color accent;
  final Color accent2;
  final String statusMessage;
  final String showCmd;
  final int revision;

  /// Raga degrees (relative to [scaleRoot]) to tint behind the grid:
  /// Amsas are the melodic anchors, Nyasas the cadence notes, and Varjita the
  /// excluded degrees.
  final Set<int> amsaPcs;
  final Set<int> varjitaPcs;
  final Set<int> nyasaPcs;

  /// Corner a visual/box selection was anchored at, if any. The painter draws
  /// the live rectangle from this corner to the pointer.
  final ({int pitch, int col})? boxAnchor;

  const RollScene({
    required this.project,
    required this.pointer,
    required this.layout,
    required this.view,
    required this.mode,
    required this.blinkOn,
    required this.playCol,
    required this.isPlaying,
    required this.ghostOn,
    required this.showScale,
    required this.scaleName,
    required this.scaleRoot,
    required this.accent,
    required this.accent2,
    required this.statusMessage,
    required this.showCmd,
    required this.revision,
    this.boxAnchor,
    this.amsaPcs = const {},
    this.varjitaPcs = const {},
    this.nyasaPcs = const {},
  });
}

/// Native-resolution piano-roll renderer: crisp vector geometry, a real piano
/// keyboard gutter, a bar/beat ruler and modern note blocks.
class PianoRollPainter extends CustomPainter {
  final RollScene scene;

  PianoRollPainter(this.scene);

  late RollLayout _l;

  static const List<String> _names = [
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    _l = scene.layout;

    canvas.drawRect(Offset.zero & size, Paint()..color = DawColors.rollBg);

    if (scene.view == ViewMode.roll) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(
          _l.gridX.toDouble(),
          _l.gridY.toDouble(),
          _l.gridW.toDouble(),
          _l.gridH.toDouble(),
        ),
      );
      _drawRows(canvas);
      _drawColumns(canvas);
      _drawNotes(canvas);
      _drawBox(canvas);
      _drawPlayhead(canvas);
      _drawCursor(canvas);
      canvas.restore();
      _drawKeys(canvas);
      _drawRuler(canvas);
    } else if (scene.view == ViewMode.help) {
      _drawHelp(canvas, size);
    } else {
      _drawPlaceholder(canvas, size);
    }
  }

  // ------------------------------------------------------------- background
  // The roll is a plain cell grid: one drawn box per pitch row × 16th step.
  // Fill pass shades the rows; the line passes trace every cell border so the
  // grid reads precisely, with beats and bars emphasised.
  void _drawRows(Canvas canvas) {
    final l = _l;
    final intervals = theory.scales[scene.scaleName] ?? theory.scales['Major']!;
    final gx = l.gridX.toDouble();
    final gw = l.gridW.toDouble();
    final h = RollLayout.cellH.toDouble();

    final pitches = l.visiblePitches;
    for (final pitch in pitches) {
      final y = l.yForPitch(pitch).toDouble();
      final pc = ((pitch % 12) + 12) % 12;
      final rel = ((pc - scene.scaleRoot) % 12 + 12) % 12;
      final inScale = intervals.contains(rel);
      final black = _isBlack(pc);

      Color row = black ? DawColors.rowBlack : DawColors.rowWhite;
      if (scene.showScale && inScale && !l.scaleOnly) {
        row = DawColors.rowScale;
      }
      if (scene.varjitaPcs.contains(rel)) {
        row = Color.alphaBlend(
          DawColors.warn.withValues(alpha: 0.10),
          row,
        );
      }
      if (scene.nyasaPcs.contains(rel)) {
        row = Color.alphaBlend(
          scene.accent2.withValues(alpha: 0.10),
          row,
        );
      }
      if (scene.amsaPcs.contains(rel)) {
        row = Color.alphaBlend(
          scene.accent.withValues(alpha: 0.15),
          row,
        );
      }

      canvas.drawRect(Rect.fromLTWH(gx, y, gw, h), Paint()..color = row);
    }

    // Row borders on exact cell boundaries (plus the bottom edge).
    for (final pitch in pitches) {
      final y = l.yForPitch(pitch).toDouble();
      final pc = ((pitch % 12) + 12) % 12;
      final isOctave = l.scaleOnly
          ? pc == ((scene.scaleRoot % 12) + 12) % 12
          : pc == 11 && pitch >= l.viewLowPitch;
      canvas.drawRect(
        Rect.fromLTWH(gx, y, gw, 1),
        Paint()..color = isOctave ? DawColors.octaveLine : DawColors.rowLine,
      );
    }
    if (pitches.isNotEmpty) {
      final bottom = l.yForPitch(pitches.first).toDouble() + h;
      canvas.drawRect(
        Rect.fromLTWH(gx, bottom, gw, 1),
        Paint()..color = DawColors.rowLine,
      );
    }
  }

  bool _isBlack(int pc) => pc == 1 || pc == 3 || pc == 6 || pc == 8 || pc == 10;

  // ------------------------------------------------------------ column grid
  void _drawColumns(Canvas canvas) {
    final l = _l;
    final stepPerBeat = scene.project.stepsPerBeat;
    final stepPerBar = scene.project.stepsPerBar;
    final gridTop = l.gridY.toDouble();
    final gridH = l.gridH.toDouble();

    for (var c = 0; c <= l.cols; c++) {
      final col = l.viewCol + c;
      final x = l.xForCol(col).toDouble();
      final inBar = col % stepPerBar == 0;
      final inBeat = col % stepPerBeat == 0;

      final color = inBar
          ? DawColors.barLine
          : inBeat
          ? DawColors.beatLine
          : DawColors.stepLine;
      canvas.drawRect(
        Rect.fromLTWH(x, gridTop, 1, gridH),
        Paint()..color = color,
      );
    }
  }

  // ------------------------------------------------------------------ notes
  void _drawNotes(Canvas canvas) {
    if (scene.ghostOn) {
      for (final ghost in scene.project.ghostNotes) {
        _drawNote(canvas, ghost.note, ghost: true, selected: false);
      }
    }
    for (final note in scene.project.track.notes) {
      final selected = scene.project.selection.contains(note);
      _drawNote(canvas, note, ghost: false, selected: selected);
    }
  }

  void _drawNote(
    Canvas canvas,
    Note note, {
    required bool ghost,
    required bool selected,
  }) {
    final l = _l;
    if (!l.isPitchVisible(note.pitch)) return;
    final x = l.xForCol(note.start).toDouble();
    final y = l.yForPitch(note.pitch).toDouble();
    final w = note.len * RollLayout.cellW.toDouble();
    final h = RollLayout.cellH - 3.0;
    if (x + w < l.gridX || x > l.gridX + l.gridW) return;

    final rect = Rect.fromLTWH(x + 1, y + 1.5, w - 2, h);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(3));

    if (ghost) {
      canvas.drawRRect(
        rrect,
        Paint()..color = DawColors.textFaint.withValues(alpha: 0.10),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = DawColors.textFaint.withValues(alpha: 0.4),
      );
      return;
    }

    // LMMS-style beveled note block: bright top specular rim + velocity strip
    final hasSelection = scene.project.selection.isNotEmpty;
    final body = selected ? scene.accent2 : DawColors.noteBody;
    final faded = hasSelection && !selected;
    canvas.drawRRect(
      rrect,
      Paint()..color = faded ? body.withValues(alpha: 0.45) : body,
    );

    if (!faded) {
      // Top bevel highlight
      canvas.drawRect(
        Rect.fromLTWH(rect.left + 1.5, rect.top + 1, math.max(0, rect.width - 3), 1.5),
        Paint()..color = const Color(0x44FFFFFF),
      );
      // Bottom velocity bar
      final velW = ((rect.width - 3) * (note.vel / 127.0)).clamp(0.0, rect.width - 3);
      if (velW > 1) {
        canvas.drawRect(
          Rect.fromLTWH(rect.left + 1.5, rect.bottom - 2.5, velW, 1.5),
          Paint()..color = const Color(0x55000000),
        );
      }
    }

    // Selected notes get an accent halo plus a bright outline.
    if (selected) {
      canvas.drawRRect(
        rrect.inflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = scene.accent2.withValues(alpha: 0.9),
      );
    }
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2 : 1
        ..color = selected ? DawColors.text : DawColors.noteEdge,
    );

    // Lyrics take priority over the scale-degree label; the trailing hyphen
    // keeps a word's syllable division visible across adjacent notes.
    final lyric = note.lyric;
    if (lyric != null && w >= 12 && h >= 10) {
      final label = note.lyricContinues ? '$lyric-' : lyric;
      _text(
        canvas,
        label,
        x + 6,
        y + 2.5,
        color: body.computeLuminance() > 0.5
            ? const Color(0xDD000000)
            : const Color(0xF2FFFFFF),
        size: 9.5,
        weight: FontWeight.w700,
        maxWidth: math.max(0, w - 9),
      );
    } else if (w >= 22 && h >= 10) {
      _text(
        canvas,
        _noteLabel(note.pitch),
        x + 7,
        y + 3,
        color: body.computeLuminance() > 0.5
            ? const Color(0xCC000000)
            : const Color(0xE6FFFFFF),
        size: 9,
        weight: FontWeight.w600,
      );
    }
  }

  String _pitchName(int pitch) =>
      '${_names[((pitch % 12) + 12) % 12]}${(pitch ~/ 12) - 1}';

  /// Note label as a scale degree (`1`…`7`, with `b`/`#` for chromatic
  /// alterations) relative to the project key, falling back to the pitch name
  /// when the note has no relationship to the scale.
  String _noteLabel(int pitch) {
    final pc = ((pitch % 12) + 12) % 12;
    final deg = theory.scaleDegree(pc, scene.scaleRoot, scene.scaleName);
    if (deg != null) return '$deg';
    final flat = theory.scaleDegree(pc + 1, scene.scaleRoot, scene.scaleName);
    if (flat != null) return 'b$flat';
    final sharp = theory.scaleDegree(pc - 1, scene.scaleRoot, scene.scaleName);
    if (sharp != null) return '#$sharp';
    return _pitchName(pitch);
  }

  // ------------------------------------------------------------ box select
  void _drawBox(Canvas canvas) {
    final anchor = scene.boxAnchor;
    if (anchor == null) return;
    final l = _l;
    final p0 = math.min(anchor.pitch, scene.pointer.pitch);
    final p1 = math.max(anchor.pitch, scene.pointer.pitch);
    final c0 = math.min(anchor.col, scene.pointer.col);
    final c1 = math.max(anchor.col, scene.pointer.col);
    final rect = Rect.fromLTRB(
      l.xForCol(c0).toDouble(),
      l.yForPitch(p1).toDouble(),
      l.xForCol(c1).toDouble() + RollLayout.cellW,
      l.yForPitch(p0).toDouble() + RollLayout.cellH,
    );
    final box = scene.accent2;
    canvas.drawRect(rect, Paint()..color = box.withValues(alpha: 0.18));
    canvas.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = box,
    );

    // Corner ticks so the dragged region reads even over empty cells.
    const tick = 7.0;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = box;
    for (final c in [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ]) {
      final sx = c.dx == rect.left ? 1.0 : -1.0;
      final sy = c.dy == rect.top ? 1.0 : -1.0;
      canvas.drawLine(c, c.translate(tick * sx, 0), stroke);
      canvas.drawLine(c, c.translate(0, tick * sy), stroke);
    }
  }

  // --------------------------------------------------------------- playhead
  void _drawPlayhead(Canvas canvas) {
    final l = _l;
    final x = l.xForCol(scene.playCol).toDouble();
    if (x < l.gridX || x > l.gridX + l.gridW) return;
    final gridTop = l.gridY.toDouble();
    final gridH = l.gridH.toDouble();

    final color = scene.isPlaying ? DawColors.playhead : DawColors.border;
    canvas.drawRect(
      Rect.fromLTWH(x, gridTop, 1.5, gridH),
      Paint()..color = color,
    );
    if (scene.isPlaying) {
      final tri = Path()
        ..moveTo(x + 0.75, gridTop)
        ..lineTo(x - 4.5, gridTop - 7)
        ..lineTo(x + 6, gridTop - 7)
        ..close();
      canvas.drawPath(tri, Paint()..color = color);
    }
  }

  // ----------------------------------------------------------------- cursor
  void _drawCursor(Canvas canvas) {
    final l = _l;
    final p = scene.pointer;
    final color = scene.boxAnchor == null ? scene.accent : scene.accent2;
    final gridTop = l.gridY.toDouble();
    final gridH = l.gridH.toDouble();
    final gridLeft = l.gridX.toDouble();
    final gridW = l.gridW.toDouble();
    final cellW = RollLayout.cellW.toDouble();
    final cellH = RollLayout.cellH.toDouble();

    // Column + row bands make the cursor position obvious at a glance.
    final cx = l.xForCol(p.col).toDouble();
    canvas.drawRect(
      Rect.fromLTWH(cx, gridTop, cellW, gridH),
      Paint()..color = color.withValues(alpha: 0.06),
    );
    canvas.drawRect(
      Rect.fromLTWH(cx, gridTop, 1.5, gridH),
      Paint()..color = color.withValues(alpha: 0.5),
    );

    if (l.isPitchVisible(p.pitch)) {
      final cy = l.yForPitch(p.pitch).toDouble();
      canvas.drawRect(
        Rect.fromLTWH(gridLeft, cy, gridW, cellH),
        Paint()..color = color.withValues(alpha: 0.06),
      );
      canvas.drawRect(
        Rect.fromLTWH(gridLeft, cy, gridW, 1.5),
        Paint()..color = color.withValues(alpha: 0.5),
      );

      // The cell under the pointer: filled + a bold blinking outline.
      canvas.drawRect(
        Rect.fromLTWH(cx + 1, cy + 1, cellW - 2, cellH - 2),
        Paint()..color = color.withValues(alpha: scene.blinkOn ? 0.28 : 0.14),
      );
      canvas.drawRect(
        Rect.fromLTWH(cx + 1, cy + 1, cellW - 2, cellH - 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: scene.blinkOn ? 1 : 0.5),
      );
    }
  }

  // ------------------------------------------------------------ piano keys
  void _drawKeys(Canvas canvas) {
    final l = _l;
    final keyW = l.gutterW.toDouble();
    final height = l.height.toDouble();
    final drum = isDrumTrack(scene.project.track);

    canvas.drawRect(
      Rect.fromLTWH(0, 0, keyW, height),
      Paint()..color = DawColors.surface,
    );

    if (drum) {
      for (final pitch in l.visiblePitches) {
        final y = l.yForPitch(pitch).toDouble();
        final underCursor = pitch == scene.pointer.pitch;
        final hasNote = scene.project.track.notes.any((n) => n.pitch == pitch);
        final selectedRow = scene.project.selection.any(
          (n) => n.pitch == pitch,
        );
        final short = drumShortFor(pitch) ?? drumNameFor(pitch);
        final isCommon = short != null;

        final rect = Rect.fromLTWH(
          1,
          y + 0.5,
          keyW - 6,
          RollLayout.cellH - 1.0,
        );
        final r = RRect.fromRectAndRadius(rect, const Radius.circular(2.5));
        Color bg = isCommon ? const Color(0xFF262626) : const Color(0xFF1A1A1A);
        if (underCursor) {
          bg = scene.accent;
        } else if (selectedRow) {
          bg = Color.lerp(bg, scene.accent2, 0.4)!;
        } else if (hasNote) {
          bg = Color.lerp(bg, scene.accent, 0.35)!;
        }
        canvas.drawRRect(r, Paint()..color = bg);
        canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = DawColors.border,
        );

        final labelColor = underCursor
            ? const Color(0xE6000000)
            : isCommon
            ? DawColors.text
            : DawColors.textFaint;
        // Drum names read horizontally, centred in the wide gutter.
        _text(
          canvas,
          short ?? pitch.toString(),
          keyW / 2,
          y + (RollLayout.cellH - (isCommon ? 10 : 9)) / 2,
          color: labelColor,
          size: isCommon ? 8.5 : 7.5,
          weight: isCommon ? FontWeight.w700 : FontWeight.w500,
          center: true,
        );
      }
      canvas.drawRect(
        Rect.fromLTWH(keyW - 1, 0, 1, height),
        Paint()..color = DawColors.border,
      );
      return;
    }

    for (final pitch in l.visiblePitches) {
      final y = l.yForPitch(pitch).toDouble();
      final pc = ((pitch % 12) + 12) % 12;
      final black = _isBlack(pc);
      final isRoot = pc == (l.scaleOnly ? scene.scaleRoot % 12 : 0);
      final underCursor = pitch == scene.pointer.pitch;

      if (black) {
        final rect = Rect.fromLTWH(
          2,
          y + 1.5,
          keyW - 18,
          RollLayout.cellH - 3.0,
        );
        final r = RRect.fromRectAndRadius(rect, const Radius.circular(2));
        canvas.drawRRect(
          r,
          Paint()..color = underCursor ? scene.accent : DawColors.keyBlack,
        );
        canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0xFF0A0A0C),
        );
      } else {
        final rect = Rect.fromLTWH(
          1,
          y + 0.5,
          keyW - 6,
          RollLayout.cellH - 1.0,
        );
        final r = RRect.fromRectAndRadius(rect, const Radius.circular(2.5));
        canvas.drawRRect(
          r,
          Paint()..color = underCursor ? scene.accent : DawColors.keyWhite,
        );
        canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = DawColors.keyWhiteEdge.withValues(alpha: 0.6),
        );
      }

      // Every key gets three compact horizontal labels: Western spelling,
      // Sargam syllable and scale degree. Root keys are emphasised.
      final labelColor = underCursor
          ? (black ? const Color(0xE6FFFFFF) : const Color(0xE6000000))
          : black
          ? DawColors.textFaint
          : (isRoot ? DawColors.keyLabel : DawColors.textFaint);
      final rel = ((pc - scene.scaleRoot) % 12 + 12) % 12;
      final intervals =
          theory.scales[scene.scaleName] ?? theory.scales['Major']!;
      final inScale = intervals.contains(rel);
      final isAmsa = scene.amsaPcs.contains(rel);
      final sargamColor = underCursor
          ? labelColor
          : isAmsa
          ? scene.accent
          : inScale
          ? DawColors.text
          : DawColors.textFaint;
      final degree = _noteLabel(pitch);
      final degreeColor = underCursor
          ? labelColor
          : isRoot
          ? scene.accent
          : inScale
          ? DawColors.textDim
          : DawColors.textFaint;
      final top = y + (RollLayout.cellH - 8) / 2;
      // Keep the three columns inside the key shape: black keys are shorter
      // than white keys, so the label band follows the drawn key width.
      final labelLeft = black ? 2.0 : 1.0;
      final labelW = black ? keyW - 18.0 : keyW - 6.0;
      _text(
        canvas,
        _pitchName(pitch),
        labelLeft + labelW * 0.18,
        top,
        color: labelColor,
        size: 7.0,
        weight: isRoot ? FontWeight.w700 : FontWeight.w500,
        center: true,
      );
      _text(
        canvas,
        theory.sargamForPc(pc, scene.scaleRoot),
        labelLeft + labelW * 0.50,
        top,
        color: sargamColor,
        size: 7.0,
        weight: isRoot ? FontWeight.w700 : FontWeight.w500,
        center: true,
      );
      _text(
        canvas,
        degree,
        labelLeft + labelW * 0.82,
        top,
        color: degreeColor,
        size: 7.0,
        weight: isRoot ? FontWeight.w700 : FontWeight.w600,
        center: true,
      );
    }

    // Hard gutter edge separating the keys from the grid.
    canvas.drawRect(
      Rect.fromLTWH(keyW - 1, 0, 1, height),
      Paint()..color = DawColors.border,
    );
  }

  // ------------------------------------------------------------------ ruler
  void _drawRuler(Canvas canvas) {
    final l = _l;
    final width = l.width.toDouble();
    final rulerH = RollLayout.rulerH.toDouble();

    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, rulerH),
      Paint()..color = DawColors.surfaceAlt,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, rulerH - 1, width, 1),
      Paint()..color = DawColors.border,
    );

    final stepPerBar = scene.project.stepsPerBar;
    final stepPerBeat = scene.project.stepsPerBeat;
    for (var c = 0; c <= l.cols; c++) {
      final col = l.viewCol + c;
      final x = l.xForCol(col).toDouble();
      if (x < l.gutterW) continue;

      if (col % stepPerBar == 0) {
        canvas.drawRect(
          Rect.fromLTWH(x, 3, 1, rulerH - 3),
          Paint()..color = DawColors.textDim,
        );
        _text(
          canvas,
          '${col ~/ stepPerBar + 1}',
          x + 5,
          5,
          color: DawColors.text,
          size: 11,
          weight: FontWeight.w700,
        );
      } else if (col % stepPerBeat == 0) {
        canvas.drawRect(
          Rect.fromLTWH(x, 13, 1, rulerH - 13),
          Paint()..color = DawColors.textFaint,
        );
      } else {
        canvas.drawRect(
          Rect.fromLTWH(x, 17, 1, rulerH - 17),
          Paint()..color = DawColors.borderSoft,
        );
      }
    }
  }

  // ------------------------------------------------------------------ misc
  void _drawPlaceholder(Canvas canvas, Size size) {
    _text(
      canvas,
      scene.view.label,
      size.width / 2,
      size.height / 2 - 10,
      color: scene.accent,
      size: 18,
      weight: FontWeight.w700,
      center: true,
    );
    _text(
      canvas,
      'coming in a later milestone',
      size.width / 2,
      size.height / 2 + 12,
      color: DawColors.textFaint,
      size: 12,
      center: true,
    );
  }

  void _drawHelp(Canvas canvas, Size size) {
    const lines = [
      ('h j k l', 'move pointer'),
      ('v b n m', 'bar L · oct down · oct up · bar R'),
      ('shift + move', 'beat / octave'),
      ('w / B', 'next / prev note'),
      ('0 / \$', 'bar start / end'),
      ('gg / G', 'lowest / highest'),
      ('i / space', 'draw · on a selection: cycle note value'),
      ('i (selected)', '1/32 1/16 1/8 1/4 1/2 1'),
      ('x', 'erase'),
      ('r', 'replace pitch'),
      ('CTRL tap', 'note/empty → grab/box · then a = all'),
      ('CTRL hold', 'sticky: a/d/z · r/y · 1-8 views'),
      ('c then M/m', 'chord mode: major / minor'),
      ('c then a/d/s/t', 'aug · dim · 7 · maj7'),
      ('[ / ]', 'shorter / longer note(s)'),
      ('P / V', 'paste after / before'),
      ('d / y / p', 'delete / yank / open clip'),
      ('enter', 'play / pause'),
      ('.', 'stop'),
      ('u / ctrl+z', 'undo · ctrl+r/y redo'),
      (':', 'command line'),
      (':bpm N', 'tempo'),
      (':len N', 'note length'),
      (':scale D Minor', 'project key signature'),
      (':chord m7', 'harmonise selection (Major default)'),
      (':pal name', 'theme'),
      (':ctrl+1.1-E4,1.2-C4', 'box select · grab until CTRL'),
      ('ctrl + 1..7', 'switch view'),
      ('esc', 'back to normal'),
    ];
    var y = 18.0;
    for (final line in lines) {
      _text(canvas, line.$1, 20, y, color: scene.accent, size: 13);
      _text(canvas, line.$2, 170, y, color: DawColors.textDim, size: 13);
      y += 22;
      if (y > size.height - 20) break;
    }
    _text(
      canvas,
      'VIMDAW — key reference',
      size.width / 2,
      size.height - 26,
      color: DawColors.textFaint,
      size: 11,
      center: true,
    );
  }

  void _text(
    Canvas canvas,
    String text,
    double x,
    double y, {
    required Color color,
    double size = 12,
    FontWeight weight = FontWeight.w500,
    bool center = false,
    double? maxWidth,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxWidth == null ? null : 1,
      ellipsis: maxWidth == null ? null : '\u2026',
    )..layout(maxWidth: maxWidth ?? double.infinity);
    tp.paint(canvas, Offset(center ? x - tp.width / 2 : x, y));
  }

  @override
  bool shouldRepaint(covariant PianoRollPainter old) =>
      old.scene.revision != scene.revision ||
      old.scene.blinkOn != scene.blinkOn ||
      old.scene.accent != scene.accent ||
      old.scene.playCol != scene.playCol ||
      old.scene.isPlaying != scene.isPlaying ||
      !setEquals(old.scene.amsaPcs, scene.amsaPcs) ||
      !setEquals(old.scene.varjitaPcs, scene.varjitaPcs) ||
      !setEquals(old.scene.nyasaPcs, scene.nyasaPcs) ||
      old.scene.layout.viewLowPitch != scene.layout.viewLowPitch ||
      old.scene.layout.viewCol != scene.layout.viewCol ||
      old.scene.layout.width != scene.layout.width ||
      old.scene.layout.height != scene.layout.height;
}

/// Interactive scrollbar/slider for navigating the piano roll along one axis.
///
/// For [Axis.horizontal], `value = 0` is at the left edge and `maxValue` is at
/// the right edge. When [inverted] is `true` (used for the vertical pitch
/// axis), `value = 0` sits at the bottom and `maxValue` sits at the top.
class RollSlider extends StatefulWidget {
  final Axis axis;
  final int value;
  final int maxValue;
  final int visibleSpan;
  final int totalSpan;
  final Color accent;
  final bool inverted;
  final ValueChanged<int> onChanged;

  const RollSlider({
    super.key,
    required this.axis,
    required this.value,
    required this.maxValue,
    required this.visibleSpan,
    required this.totalSpan,
    required this.accent,
    required this.onChanged,
    this.inverted = false,
  });

  @override
  State<RollSlider> createState() => _RollSliderState();
}

class _RollSliderState extends State<RollSlider> {
  static const double _trackPad = 2.0;
  static const double _minThumb = 24.0;

  bool _hovered = false;
  bool _dragging = false;
  double? _grabOffset;

  ({double trackLen, double thumbLen, double maxTravel, double thumbStart})
  _metrics(double outerLen) {
    final trackLen = math.max(1.0, outerLen - _trackPad * 2);
    final ratio = widget.totalSpan <= 0
        ? 1.0
        : (widget.visibleSpan / widget.totalSpan).clamp(0.0, 1.0);
    final minThumb = math.min(_minThumb, trackLen);
    final thumbLen = widget.maxValue <= 0
        ? trackLen
        : math.max(minThumb, trackLen * ratio).clamp(minThumb, trackLen);
    final maxTravel = math.max(0.0, trackLen - thumbLen);
    final norm = widget.maxValue <= 0
        ? 0.0
        : (widget.value.clamp(0, widget.maxValue) / widget.maxValue);
    final posFraction = widget.inverted ? (1.0 - norm) : norm;
    return (
      trackLen: trackLen,
      thumbLen: thumbLen,
      maxTravel: maxTravel,
      thumbStart: posFraction * maxTravel,
    );
  }

  double _coord(Offset local) =>
      (widget.axis == Axis.horizontal ? local.dx : local.dy) - _trackPad;

  void _emitForThumbStart(double thumbStart, double maxTravel) {
    if (widget.maxValue <= 0 || maxTravel <= 0) return;
    final posFraction = (thumbStart / maxTravel).clamp(0.0, 1.0);
    final norm = widget.inverted ? (1.0 - posFraction) : posFraction;
    final next = (norm * widget.maxValue).round().clamp(0, widget.maxValue);
    if (next != widget.value) {
      widget.onChanged(next);
    }
  }

  void _onPanDown(DragDownDetails details, double outerLen) {
    final m = _metrics(outerLen);
    final p = _coord(details.localPosition);
    final inThumb = p >= m.thumbStart && p <= m.thumbStart + m.thumbLen;
    setState(() => _dragging = true);
    if (inThumb) {
      _grabOffset = p - m.thumbStart;
      return;
    }
    _grabOffset = m.thumbLen / 2;
    final nextStart = (p - _grabOffset!).clamp(0.0, m.maxTravel);
    _emitForThumbStart(nextStart, m.maxTravel);
  }

  void _onPanUpdate(DragUpdateDetails details, double outerLen) {
    final m = _metrics(outerLen);
    final grab = _grabOffset ?? (m.thumbLen / 2);
    final nextStart = (_coord(details.localPosition) - grab).clamp(
      0.0,
      m.maxTravel,
    );
    _emitForThumbStart(nextStart, m.maxTravel);
  }

  void _endDrag() {
    if (!_dragging && _grabOffset == null) return;
    setState(() {
      _dragging = false;
      _grabOffset = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final outerLen = widget.axis == Axis.horizontal
            ? constraints.maxWidth
            : constraints.maxHeight;
        final m = _metrics(outerLen);
        final cursor = widget.maxValue <= 0
            ? SystemMouseCursors.basic
            : (_dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab);
        return MouseRegion(
          cursor: cursor,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onPanDown: (d) => _onPanDown(d, outerLen),
            onPanUpdate: (d) => _onPanUpdate(d, outerLen),
            onPanEnd: (_) => _endDrag(),
            onPanCancel: _endDrag,
            child: SizedBox.expand(
              child: CustomPaint(
                painter: _RollSliderPainter(
                  axis: widget.axis,
                  thumbStart: _trackPad + m.thumbStart,
                  thumbLen: m.thumbLen,
                  accent: widget.accent,
                  hovered: _hovered,
                  dragging: _dragging,
                  scrollable: widget.maxValue > 0,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RollSliderPainter extends CustomPainter {
  final Axis axis;
  final double thumbStart;
  final double thumbLen;
  final Color accent;
  final bool hovered;
  final bool dragging;
  final bool scrollable;

  const _RollSliderPainter({
    required this.axis,
    required this.thumbStart,
    required this.thumbLen,
    required this.accent,
    required this.hovered,
    required this.dragging,
    required this.scrollable,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final horizontal = axis == Axis.horizontal;

    // Recessed track well + subtle divider edge against the grid.
    canvas.drawRect(Offset.zero & size, Paint()..color = DawColors.lcdBg);
    canvas.drawRect(
      horizontal
          ? Rect.fromLTWH(0, 0, size.width, 1)
          : Rect.fromLTWH(0, 0, 1, size.height),
      Paint()..color = DawColors.border,
    );

    final thumbRect = horizontal
        ? Rect.fromLTWH(thumbStart, 2.5, thumbLen, math.max(2.0, size.height - 4.5))
        : Rect.fromLTWH(2.5, thumbStart, math.max(2.0, size.width - 4.5), thumbLen);
    final rrect = RRect.fromRectAndRadius(thumbRect, const Radius.circular(3));

    final Color fill;
    final Color border;
    if (!scrollable) {
      fill = DawColors.surface;
      border = DawColors.borderSoft;
    } else if (dragging) {
      fill = Color.lerp(DawColors.surfaceHi, accent, 0.25)!;
      border = accent;
    } else if (hovered) {
      fill = DawColors.surfaceHi;
      border = DawColors.textFaint;
    } else {
      fill = DawColors.surfaceAlt;
      border = DawColors.border;
    }

    canvas.drawRRect(rrect, Paint()..color = fill);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = border,
    );

    if (scrollable && thumbLen >= 18) {
      final gripColor = dragging ? accent : DawColors.textFaint;
      final cx = thumbRect.center.dx;
      final cy = thumbRect.center.dy;
      final gripPaint = Paint()
        ..color = gripColor.withValues(alpha: dragging ? 0.9 : 0.65)
        ..strokeWidth = 1;
      for (final offset in const [-3.0, 0.0, 3.0]) {
        if (horizontal) {
          canvas.drawLine(
            Offset(cx + offset, thumbRect.top + 3),
            Offset(cx + offset, thumbRect.bottom - 3),
            gripPaint,
          );
        } else {
          canvas.drawLine(
            Offset(thumbRect.left + 3, cy + offset),
            Offset(thumbRect.right - 3, cy + offset),
            gripPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RollSliderPainter old) =>
      old.axis != axis ||
      old.thumbStart != thumbStart ||
      old.thumbLen != thumbLen ||
      old.accent != accent ||
      old.hovered != hovered ||
      old.dragging != dragging ||
      old.scrollable != scrollable;
}
