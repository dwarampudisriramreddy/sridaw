import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ui/daw_theme.dart';

/// Classic LMMS beveled panel decoration: subtle highlight on top/left, dark
/// shadow on bottom/right, or inverted for recessed LCD/well surfaces.
BoxDecoration lmmsBevelDecoration({
  Color color = DawColors.surface,
  bool recessed = false,
  double radius = 4,
  Color? borderColor,
}) {
  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: borderColor ?? (recessed ? DawColors.borderDark : DawColors.border),
      width: 1,
    ),
    boxShadow: recessed
        ? null
        : const [
            BoxShadow(
              color: Color(0x33000000),
              offset: Offset(0, 1),
              blurRadius: 2,
            ),
          ],
  );
}

/// Square or rectangular LMMS LED toggle button (Mute, Solo, Rec, FX enable).
class LmmsLedButton extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;
  final double width;
  final double height;
  final double fontSize;

  const LmmsLedButton({
    super.key,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
    this.width = 20,
    this.height = 18,
    this.fontSize = 8.5,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.22)
              : DawColors.lcdBg,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: active ? activeColor : DawColors.border,
            width: 1,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.35),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: DawFonts.mono(
            size: fontSize,
            weight: FontWeight.w700,
            color: active ? activeColor : DawColors.textFaint,
          ),
        ),
      ),
    );
  }
}

/// Authentic LMMS rotary knob: vertical drag adjusts [value] (0..1), double-tap
/// resets to [defaultValue]. Renders a recessed track arc, active colored arc,
/// metallic cap, and indicator needle.
class LmmsKnob extends StatelessWidget {
  final double value; // 0..1
  final double defaultValue;
  final double size;
  final Color color;
  final String? label;
  final String? valueText;
  final ValueChanged<double> onChanged;

  const LmmsKnob({
    super.key,
    required this.value,
    required this.onChanged,
    this.defaultValue = 0.5,
    this.size = 30,
    this.color = DawColors.lmmsGreen,
    this.label,
    this.valueText,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) {
            final next = (clamped - d.delta.dy / 90.0).clamp(0.0, 1.0);
            onChanged(next);
          },
          onDoubleTap: () => onChanged(defaultValue),
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _LmmsKnobPainter(value: clamped, color: color),
            ),
          ),
        ),
        if (label != null || valueText != null) ...[
          const SizedBox(height: 1),
          Text(
            valueText ?? label!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DawFonts.mono(
              size: 7.5,
              weight: FontWeight.w600,
              color: DawColors.textDim,
            ),
          ),
        ],
      ],
    );
  }
}

class _LmmsKnobPainter extends CustomPainter {
  final double value;
  final Color color;

  const _LmmsKnobPainter({required this.value, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = math.min(size.width, size.height) / 2 - 2;
    final capR = outerR * 0.72;
    const startAngle = 135 * math.pi / 180;
    const sweepTotal = 270 * math.pi / 180;

    // Background arc
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerR),
      startAngle,
      sweepTotal,
      false,
      Paint()
        ..color = DawColors.lcdBg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Active value arc
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerR),
      startAngle,
      sweepTotal * value,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Metallic knob cap
    canvas.drawCircle(center, capR, Paint()..color = DawColors.surfaceHi);
    canvas.drawCircle(
      center,
      capR,
      Paint()
        ..color = DawColors.borderDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Indicator needle
    final angle = startAngle + sweepTotal * value;
    final p0 = center + Offset(math.cos(angle) * (capR * 0.25), math.sin(angle) * (capR * 0.25));
    final p1 = center + Offset(math.cos(angle) * (capR * 0.88), math.sin(angle) * (capR * 0.88));
    canvas.drawLine(
      p0,
      p1,
      Paint()
        ..color = color
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LmmsKnobPainter old) =>
      old.value != value || old.color != color;
}

/// Recessed LMMS LCD display showing BPM (with -/+ steppers) and bar:step
/// position in classic green monospace digits.
class LmmsLcdDisplay extends StatelessWidget {
  final int bpm;
  final int bar;
  final int beat;
  final Color accent;
  final ValueChanged<int> onBpmChanged;

  const LmmsLcdDisplay({
    super.key,
    required this.bpm,
    required this.bar,
    required this.beat,
    required this.accent,
    required this.onBpmChanged,
  });

  @override
  Widget build(BuildContext context) {
    final pos = '${bar.toString().padLeft(3, '0')}:${beat.toString().padLeft(2, '0')}';
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: lmmsBevelDecoration(color: DawColors.lcdBg, recessed: true),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _stepBtn('-', () => onBpmChanged((bpm - 1).clamp(20, 300))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$bpm BPM',
                  style: DawFonts.mono(
                    size: 10.5,
                    weight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                Text(
                  pos,
                  style: DawFonts.mono(
                    size: 8.5,
                    weight: FontWeight.w600,
                    color: DawColors.textDim,
                  ),
                ),
              ],
            ),
          ),
          _stepBtn('+', () => onBpmChanged((bpm + 1).clamp(20, 300))),
        ],
      ),
    );
  }

  Widget _stepBtn(String label, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 16,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: DawColors.surface,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: DawColors.border),
        ),
        child: Text(
          label,
          style: DawFonts.mono(
            size: 10,
            weight: FontWeight.w700,
            color: DawColors.textDim,
          ),
        ),
      ),
    );
  }
}

/// Miniature LMMS oscilloscope + CPU usage bar for the top transport bar.
class LmmsOscilloscope extends StatelessWidget {
  final bool isPlaying;
  final int phase;
  final Color accent;
  final int activeNotes;

  const LmmsOscilloscope({
    super.key,
    required this.isPlaying,
    required this.phase,
    required this.accent,
    this.activeNotes = 0,
  });

  @override
  Widget build(BuildContext context) {
    final cpuRatio = isPlaying
        ? (0.14 + math.min(0.65, activeNotes * 0.02)).clamp(0.08, 0.85)
        : 0.06;
    return Container(
      width: 92,
      height: 32,
      padding: const EdgeInsets.all(3),
      decoration: lmmsBevelDecoration(color: DawColors.lcdBg, recessed: true),
      child: Row(
        children: [
          Expanded(
            child: CustomPaint(
              size: const Size(double.infinity, double.infinity),
              painter: _OscPainter(
                isPlaying: isPlaying,
                phase: phase,
                color: accent,
              ),
            ),
          ),
          const SizedBox(width: 4),
          // Vertical CPU load indicator bar
          Container(
            width: 6,
            height: double.infinity,
            decoration: BoxDecoration(
              color: DawColors.bg,
              borderRadius: BorderRadius.circular(1.5),
            ),
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: cpuRatio,
              widthFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: cpuRatio > 0.7 ? DawColors.lmmsRed : accent,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OscPainter extends CustomPainter {
  final bool isPlaying;
  final int phase;
  final Color color;

  const _OscPainter({
    required this.isPlaying,
    required this.phase,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    // Center hairline
    canvas.drawLine(
      Offset(0, midY),
      Offset(size.width, midY),
      Paint()..color = DawColors.borderSoft,
    );
    final path = Path();
    final amp = isPlaying ? size.height * 0.36 : 0.5;
    final p = phase * 0.55;
    for (var x = 0.0; x <= size.width; x += 2) {
      final t = x / math.max(1.0, size.width);
      final y = isPlaying
          ? midY +
                math.sin(t * math.pi * 4 + p) * amp * 0.7 +
                math.sin(t * math.pi * 9 - p * 1.4) * amp * 0.3
          : midY;
      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _OscPainter old) =>
      old.isPlaying != isPlaying || old.phase != phase || old.color != color;
}

/// Segmented stereo LED peak meter for LMMS FX-Mixer strips.
class LmmsMeter extends StatelessWidget {
  final double level; // 0..1
  final double width;
  final double height;

  const LmmsMeter({
    super.key,
    required this.level,
    this.width = 12,
    this.height = 96,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(1.5),
      decoration: lmmsBevelDecoration(
        color: DawColors.lcdBg,
        recessed: true,
        radius: 2,
      ),
      child: CustomPaint(
        painter: _LmmsMeterPainter(level: level.clamp(0.0, 1.0)),
      ),
    );
  }
}

class _LmmsMeterPainter extends CustomPainter {
  final double level;

  const _LmmsMeterPainter({required this.level});

  @override
  void paint(Canvas canvas, Size size) {
    const segments = 14;
    const gap = 1.5;
    final segH = (size.height - gap * (segments - 1)) / segments;
    final activeCount = (level * segments).round();

    for (var i = 0; i < segments; i++) {
      final y = size.height - (i + 1) * segH - i * gap;
      final on = i < activeCount;
      final Color base = i >= 12
          ? DawColors.lmmsRed
          : (i >= 9 ? DawColors.lmmsAmber : DawColors.lmmsGreen);
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, segH),
        Paint()..color = on ? base : base.withValues(alpha: 0.12),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LmmsMeterPainter old) => old.level != level;
}

/// Classic LMMS sub-window titlebar frame for docked workspace panels.
class LmmsWindowFrame extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool active;
  final Color accent;
  final VoidCallback? onFocus;
  final VoidCallback? onClose;
  final List<Widget> actions;
  final Widget child;

  const LmmsWindowFrame({
    super.key,
    required this.title,
    required this.icon,
    required this.active,
    required this.accent,
    required this.child,
    this.onFocus,
    this.onClose,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: (_) => onFocus?.call(),
      child: Container(
        decoration: BoxDecoration(
          color: DawColors.surface,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: active ? accent.withValues(alpha: 0.7) : DawColors.border,
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: DawColors.surfaceAlt,
                border: Border(
                  bottom: BorderSide(
                    color: active ? accent.withValues(alpha: 0.4) : DawColors.borderDark,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active ? accent : DawColors.textFaint,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(icon, size: 13, color: active ? accent : DawColors.textDim),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DawFonts.mono(
                        size: 10,
                        weight: FontWeight.w700,
                        color: active ? DawColors.text : DawColors.textDim,
                      ),
                    ),
                  ),
                  ...actions,
                  if (onClose != null)
                    GestureDetector(
                      onTap: onClose,
                      child: const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: Icon(Icons.close, size: 13, color: DawColors.textFaint),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}
