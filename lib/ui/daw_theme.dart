import 'package:flutter/widgets.dart';
import 'package:google_fonts/google_fonts.dart';

/// Classic LMMS dark slate & emerald green palette for the app chrome and
/// editors. All views pull their surfaces, bevels and accents from here so the
/// whole workspace stays coherent across themes.
abstract final class DawColors {
  // Deep recessed LMMS workspace & window chrome
  static const Color bg = Color(0xFF111417);
  static const Color bgTop = Color(0xFF161A1E);
  static const Color surface = Color(0xFF22272D);
  static const Color surfaceAlt = Color(0xFF2A3038);
  static const Color surfaceHi = Color(0xFF333B45);
  static const Color border = Color(0xFF3D4652);
  static const Color borderDark = Color(0xFF121519);
  static const Color borderSoft = Color(0xFF2C333D);

  static const Color text = Color(0xFFE8ECEF);
  static const Color textDim = Color(0xFFA7B0BA);
  static const Color textFaint = Color(0xFF6B7480);

  // LMMS signature LEDs & indicators
  static const Color lmmsGreen = Color(0xFF10D868);
  static const Color lmmsGreenSoft = Color(0xFF0A8F44);
  static const Color lmmsAmber = Color(0xFFE5A93B);
  static const Color lmmsRed = Color(0xFFE05263);
  static const Color lmmsCyan = Color(0xFF42C4E8);

  static const Color playhead = Color(0xFF10D868);
  static const Color record = Color(0xFFE05263);
  static const Color ok = Color(0xFF10D868);
  static const Color warn = Color(0xFFE5A93B);
  static const Color error = Color(0xFFE05263);

  // Piano roll surface (LMMS dark slate roll)
  static const Color rollBg = Color(0xFF13171B);
  static const Color rollBgTop = Color(0xFF161B20);
  static const Color rowWhite = Color(0xFF1B2027);
  static const Color rowBlack = Color(0xFF14181E);
  static const Color rowScale = Color(0xFF1E2825);
  static const Color barLine = Color(0xFF47525F);
  static const Color beatLine = Color(0xFF2E3640);
  static const Color stepLine = Color(0xFF20252C);
  static const Color rowLine = Color(0xFF222830);
  static const Color octaveLine = Color(0xFF3D4754);
  static const Color keyShadow = Color(0x44000000);

  // Piano keys
  static const Color keyWhite = Color(0xFFDDE2E7);
  static const Color keyBlack = Color(0xFF1A1E24);
  static const Color keyWhiteEdge = Color(0xFF7B8590);
  static const Color keyLabel = Color(0xFF48515C);

  // Notes (classic LMMS emerald green blocks)
  static const Color noteBody = Color(0xFF10B95A);
  static const Color noteEdge = Color(0xFF076B33);

  // Mixer / chrome
  static const Color panelBg = Color(0xFF22272D);
  static const Color lcdBg = Color(0xFF0C0F12);
  static const Color textMuted = Color(0xFF7D8794);
}

/// Gradients used across the chrome.
abstract final class DawGradients {
  static const LinearGradient appBackground = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [DawColors.bgTop, DawColors.bg],
  );

  static LinearGradient accent(Color a, [Color? b]) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [a, b ?? a],
      );

  static LinearGradient glass = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      DawColors.surface.withValues(alpha: 0.85),
      DawColors.surfaceAlt.withValues(alpha: 0.72),
    ],
  );
}

/// Typography. Space Grotesk for display, Inter for UI, JetBrains Mono for
/// values (numbers, commands, positions).
abstract final class DawFonts {
  static TextStyle display({
    double size = 15,
    FontWeight weight = FontWeight.w700,
    Color color = DawColors.text,
    double spacing = 0.2,
    double height = 1.1,
  }) =>
      GoogleFonts.spaceGrotesk(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        height: height,
      );

  static TextStyle body({
    double size = 12,
    FontWeight weight = FontWeight.w500,
    Color color = DawColors.textDim,
    double spacing = 0.1,
    double height = 1.2,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        height: height,
      );

  static TextStyle mono({
    double size = 12,
    FontWeight weight = FontWeight.w600,
    Color color = DawColors.textDim,
    double spacing = 0,
  }) =>
      GoogleFonts.jetBrainsMono(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
      );

  // Mixer / UI specific
  static TextStyle get ui => body(size: 13, weight: FontWeight.w500);
  static TextStyle get uiSmall => body(size: 10, weight: FontWeight.w400);
  static TextStyle get uiBold => body(size: 11, weight: FontWeight.w700);
  static TextStyle get mono10 => mono(size: 10, weight: FontWeight.w500);
  static TextStyle get mono9 => mono(size: 9, weight: FontWeight.w500);
  static TextStyle get mono12 => mono(size: 12, weight: FontWeight.w600);
}

/// A selectable accent pair (primary + secondary). `:pal <name>` and the
/// palette button cycle through these.
class DawAccent {
  final String name;
  final Color accent;
  final Color accent2;

  const DawAccent(this.name, this.accent, this.accent2);
}

/// Fixed layout metrics for the chrome. Kept in one place so the roll can be
/// sized to exactly the remaining space.
abstract final class DawLayout {
  static const double toolbarH = 60;
  static const double tabsH = 46;
  static const double statusH = 28;
  static const double accessoryH = 54;
  static const double chromeH = toolbarH + tabsH + statusH + accessoryH;

  static const double pad = 12;
  static const double radius = 12;
}

abstract final class DawTheme {
  static const List<DawAccent> accents = [
    DawAccent('lmms', Color(0xFF10D868), Color(0xFF42EB8C)),
    DawAccent('mono', Color(0xFFE8E8EC), Color(0xFFB0B0B6)),
    DawAccent('slate', Color(0xFFA9B4C0), Color(0xFF8A97A6)),
    DawAccent('sand', Color(0xFFC9BFA8), Color(0xFFA89C86)),
    DawAccent('moss', Color(0xFFAFC0A9), Color(0xFF8FA089)),
    DawAccent('rose', Color(0xFFC9A8AE), Color(0xFFA8868C)),
  ];

  static DawAccent byName(String name) =>
      accents.firstWhere((a) => a.name == name, orElse: () => accents.first);
}
