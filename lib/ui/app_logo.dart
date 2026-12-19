import 'package:flutter/material.dart';

import 'daw_theme.dart';

/// Abstract piano-roll mark used for app branding: four ascending note blocks
/// on a dark grid, cut by a playhead. Mirrors `assets/logo/sridaw_logo.svg`,
/// which is the source for the platform launcher icons.
class AppLogo extends StatelessWidget {
  final double size;
  final Color? accent;

  const AppLogo({super.key, this.size = 18, this.accent});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _AppLogoPainter(accent: accent)),
    );
  }
}

class _AppLogoPainter extends CustomPainter {
  final Color? accent;

  const _AppLogoPainter({this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 512, size.height / 512);

    canvas.drawRRect(
      RRect.fromLTRBR(
        0,
        0,
        512,
        512,
        const Radius.circular(112),
      ),
      Paint()..color = DawColors.lcdBg,
    );

    final grid = Paint()
      ..color = DawColors.surfaceHi
      ..strokeWidth = 6;
    for (final y in [176.0, 272.0, 368.0]) {
      canvas.drawLine(Offset(70, y), Offset(442, y), grid);
    }
    for (final x in [176.0, 272.0, 368.0]) {
      canvas.drawLine(Offset(x, 92), Offset(x, 432), grid);
    }

    final notes = [
      (72.0, 320.0, DawColors.noteEdge),
      (152.0, 256.0, DawColors.noteBody),
      (232.0, 192.0, DawColors.lmmsGreen),
      (312.0, 128.0, DawColors.lmmsCyan),
    ];
    final outline = Paint()
      ..color = DawColors.bg
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    for (final (x, y, color) in notes) {
      final rect = RRect.fromLTRBR(
        x,
        y,
        x + 112,
        y + 72,
        const Radius.circular(14),
      );
      canvas.drawRRect(rect, outline);
      canvas.drawRRect(rect, Paint()..color = color);
      canvas.drawLine(
        Offset(x + 22, y + 13),
        Offset(x + 90, y + 13),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.3)
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
    }

    final head = Paint()
      ..color = accent ?? DawColors.text
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(288, 100), Offset(288, 416), head);
    canvas.drawCircle(Offset(288, 96), 11, Paint()..color = accent ?? Colors.white);
  }

  @override
  bool shouldRepaint(covariant _AppLogoPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
