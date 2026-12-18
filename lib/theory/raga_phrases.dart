import 'dart:math' as math;

import '../model/project.dart';
import 'raga_data.dart';

/// One note parsed out of a Tana phrase.
///
/// [pc] is the pitch class relative to Sa = C (the book spells every phrase
/// with Sa as C). [cents] keeps a nonatone microtone offset for display; the
/// piano roll is 12-TET so auditioning rounds to the nearest key.
class PhraseNote {
  final String label;
  final int pc;
  final int octave;
  final int cents;
  final bool optional;
  final bool bracketed;

  const PhraseNote({
    required this.label,
    required this.pc,
    required this.octave,
    this.cents = 0,
    this.optional = false,
    this.bracketed = false,
  });

  int pitchFor(int keyRoot, {int baseOctave = 0}) =>
      (60 + keyRoot + pc + 12 * (octave + baseOctave)).clamp(0, 127).toInt();
}

class ParsedPhrase {
  final List<PhraseNote> notes;
  final bool uncertain;

  const ParsedPhrase(this.notes, {this.uncertain = false});

  bool get isEmpty => notes.isEmpty;
}

/// Parses the book's "Western" phrase spelling, e.g.
/// `G (A G) E E♭ D [C¹]` or `D F♯⁺(G) A⁺ G`.
///
/// Parentheses mark alternatives, square brackets mark omitted/touch notes,
/// superscript ¹ raises an octave, subscript ₁ lowers it, and `+`/`↓` are
/// nonatone (cents) marks. Unknown tokens set [uncertain] instead of guessing.
ParsedPhrase parseWesternPhrase(String source) {
  final notes = <PhraseNote>[];
  var uncertain = false;
  final token = StringBuffer();
  final stack = <bool>[]; // true = optional ( ), false = bracketed [ ]

  bool isOptional() => stack.isNotEmpty && stack.last;
  bool isBracketed() => stack.isNotEmpty && !stack.last;

  void attachCents(String raw) {
    if (notes.isEmpty) return;
    final match = RegExp(r'([+\-−↑↓⁺⁻]?)\s*(\d*)').firstMatch(raw);
    if (match == null) return;
    final sign = switch (match.group(1)) {
      '-' || '−' || '↓' => -1,
      _ => 1,
    };
    final count = int.tryParse(match.group(2) ?? '') ?? 1;
    final previous = notes.removeLast();
    notes.add(
      PhraseNote(
        label: previous.label,
        pc: previous.pc,
        octave: previous.octave,
        cents: previous.cents + sign * 22 * math.max(1, count),
        optional: previous.optional,
        bracketed: previous.bracketed,
      ),
    );
  }

  void flush() {
    if (token.isEmpty) return;
    final raw = token.toString();
    token.clear();
    final note = _parseWesternToken(
      raw,
      optional: isOptional(),
      bracketed: isBracketed(),
    );
    if (note == null) {
      uncertain = true;
      return;
    }
    notes.add(note);
  }

  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    if (c == '(' || c == '[') {
      final close = c == '(' ? ')' : ']';
      final end = source.indexOf(close, i + 1);
      if (end > i) {
        final inner = source.substring(i + 1, end).trim();
        if (RegExp(r'^[+\-−↑↓⁺⁻]?\d+$').hasMatch(inner)) {
          flush();
          attachCents(inner);
          i = end;
          continue;
        }
        if (inner == '?') {
          uncertain = true;
          i = end;
          continue;
        }
      }
      flush();
      stack.add(c == '(');
      continue;
    }
    if (c == ')' || c == ']') {
      flush();
      if (stack.isNotEmpty) stack.removeLast();
      continue;
    }
    if (RegExp(r'[\s,;/|—–\n\t]').hasMatch(c)) {
      flush();
      continue;
    }
    token.write(c);
  }
  flush();

  if (notes.isEmpty) uncertain = true;
  return ParsedPhrase(notes, uncertain: uncertain);
}

const Map<String, int> _swaraPc = {
  'Sa': 0,
  'Rǒ': 1,
  'Ră': 2,
  'Ra': 2,
  'Go': 3,
  'Ga': 4,
  'Ma': 5,
  'Mâ': 5,
  'Mi': 6,
  'Pa': 7,
  'Pă': 7,
  'Do': 8,
  'Dâ': 9,
  'Da': 9,
  'No': 10,
  'Nă': 10,
  'Na': 11,
  'Si': 1,
  'Pi': 8,
  'Mo': 9,
  'Po': 9,
};

/// Fallback for entries whose Western column is missing. It is intentionally
/// conservative: unknown swaras are skipped and the result is marked uncertain.
ParsedPhrase parseSwaraPhrase(String source) {
  final notes = <PhraseNote>[];
  var uncertain = false;
  final stack = <bool>[];
  final tokens = RegExp(r'[\(\)\[\]]|[^\s,;/|—–\(\)\[\]]+').allMatches(source);

  bool isOptional() => stack.isNotEmpty && stack.last;
  bool isBracketed() => stack.isNotEmpty && !stack.last;

  for (final match in tokens) {
    final raw = match.group(0)!;
    if (raw == '(') {
      stack.add(true);
      continue;
    }
    if (raw == '[') {
      stack.add(false);
      continue;
    }
    if (raw == ')' || raw == ']') {
      if (stack.isNotEmpty) stack.removeLast();
      continue;
    }
    var text = raw.trim();
    if (text.isEmpty || text == '…' || text == '...' || text == '?') {
      uncertain = true;
      continue;
    }
    text = text.replaceFirst(RegExp(r'^\(\d+\)$'), '');
    if (text.isEmpty) continue;
    final octave = (text.contains('¹') ? 1 : 0) - (text.contains('₁') ? 1 : 0);
    final name = text
        .replaceAll(RegExp(r'[¹²³₁₂₃]'), '')
        .replaceAll(RegExp(r'[.,;:]+$'), '');
    final pc = _swaraPc[name];
    if (pc == null) {
      uncertain = true;
      continue;
    }
    notes.add(
      PhraseNote(
        label: raw,
        pc: pc,
        octave: octave,
        optional: isOptional(),
        bracketed: isBracketed(),
      ),
    );
  }
  if (notes.isEmpty) uncertain = true;
  return ParsedPhrase(notes, uncertain: uncertain);
}

PhraseNote? _parseWesternToken(
  String raw, {
  required bool optional,
  required bool bracketed,
}) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final match = RegExp(r'^([A-Ga-g])([#♯b♭¹²³₁₂₃+\-−↑↓⁺⁻0-9]*)$').firstMatch(
    text,
  );
  if (match == null) return null;

  const base = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
  var pc = base[match.group(1)!.toUpperCase()]!;
  var octave = 0;
  var cents = 0;
  final rest = match.group(2)!;

  for (var i = 0; i < rest.length; i++) {
    final c = rest[i];
    if (c == '♯' || c == '#') {
      pc += 1;
    } else if (c == '♭' || c == 'b') {
      pc -= 1;
    } else if (c == '¹') {
      octave += 1;
    } else if (c == '₁') {
      octave -= 1;
    } else if (c == '⁺' || c == '+' || c == '↑') {
      cents += 22;
    } else if (c == '⁻' || c == '-' || c == '−' || c == '↓') {
      cents -= 22;
    } else if (c == '²' || c == '³' || c == '₂' || c == '₃') {
      // Footnote / nonatone count marker: keep the nearest 12-TET key.
    } else if (!RegExp(r'\d').hasMatch(c)) {
      return null;
    }
  }

  return PhraseNote(
    label: text,
    pc: ((pc % 12) + 12) % 12,
    octave: octave,
    cents: cents,
    optional: optional,
    bracketed: bracketed,
  );
}

/// Converts a phrase to notes from [startCol]. Parentheses are included by
/// default (they are alternative readings of the same phrase); square brackets
/// are omitted unless [includeBracketed] is true (they mark customary/touch
/// notes the book leaves out of the simple form).
List<Note> compilePhrase(
  RagaPhrase phrase, {
  required int keyRoot,
  required int startCol,
  required int stepsPerBeat,
  bool includeBracketed = false,
  bool includeOptional = true,
  int baseOctave = 0,
  int velocity = 100,
}) {
  final western = parseWesternPhrase(phrase.western);
  final swaras = parseSwaraPhrase(phrase.swaras);
  var parsed = western;
  if (western.notes.isEmpty) {
    parsed = swaras;
  } else if (swaras.notes.length == western.notes.length) {
    // The Western column drops some octave marks; the Hindustani column keeps
    // them. Pair the notes so Sa¹ stays an upper Sa while the Western spelling
    // supplies the reliable 12-TET pitch class.
    parsed = ParsedPhrase([
      for (var i = 0; i < western.notes.length; i++)
        PhraseNote(
          label: western.notes[i].label,
          pc: western.notes[i].pc,
          octave: western.notes[i].octave != 0
              ? western.notes[i].octave
              : swaras.notes[i].octave,
          cents: western.notes[i].cents != 0
              ? western.notes[i].cents
              : swaras.notes[i].cents,
          optional: western.notes[i].optional || swaras.notes[i].optional,
          bracketed: western.notes[i].bracketed || swaras.notes[i].bracketed,
        ),
    ], uncertain: western.uncertain || swaras.uncertain);
  }
  final selected = [
    for (final note in parsed.notes)
      if ((!note.optional && !note.bracketed) ||
          (note.optional && includeOptional) ||
          (note.bracketed && includeBracketed))
        note,
  ];
  if (selected.isEmpty) return const [];

  final notes = <Note>[];
  var col = startCol;
  for (var i = 0; i < selected.length; i++) {
    final note = selected[i];
    final last = i == selected.length - 1;
    final int length;
    if (last && phrase.role == PhraseRole.nyasaTana) {
      length = math.max(1, stepsPerBeat * 2);
    } else if (note.optional || note.bracketed) {
      length = math.max(1, stepsPerBeat ~/ 2);
    } else {
      length = math.max(1, stepsPerBeat);
    }
    final accent = i == 0 || last;
    notes.add(
      Note(
        pitch: note.pitchFor(keyRoot, baseOctave: baseOctave),
        start: col,
        len: length,
        vel: accent ? math.min(127, velocity + 12) : velocity,
      ),
    );
    col += length;
  }
  return notes;
}

/// Extracts the pitch classes named after "Western:" in a Lakshana field such
/// as `Sa and Pa — Western: C, G`. Used for the roll's Amsa/Nyasa highlights.
Set<int> pcsFromField(String? field) {
  if (field == null || field.trim().isEmpty) return const {};
  var text = field;
  final western = text.toLowerCase().lastIndexOf('western:');
  if (western >= 0) {
    text = text.substring(western + 'western:'.length);
  }
  final out = <int>{};
  final parsed = parseWesternPhrase(text);
  for (final note in parsed.notes) {
    out.add(note.pc);
  }
  if (out.isEmpty) {
    final fallback = parseSwaraPhrase(text);
    for (final note in fallback.notes) {
      out.add(note.pc);
    }
  }
  return out;
}
