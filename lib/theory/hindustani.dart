/// Hindusthani theory logic derived from Nagendra Bose, *The Melodic Types of
/// Hindusthani Music*, as transcribed in `docs/nagendra bose part 1-5.md`.
///
/// Three pieces of the book fit a 12-tone piano roll faithfully:
///
/// * the **tala cycles** (Part 5, pp. 682-696): a cycle is a list of Padas
///   (bars) of 2 to 4 Matras (time-units) each, accented by Sam (super-strong),
///   Tali (strong) and Khali/Phank (weak);
/// * the **styles** (`Riti`, Part 5): Alapa (unmeasured), Dhrupad (six Padas,
///   grave), Kheyal/Tarana (four Padas, free), Tappa/Thumri (two Padas, light);
/// * the **ornaments** (`Alankara`, Part 5, pp. 712-716): Meed, Gamak, Ash,
///   Gitkari, Bhushika and the Svaravarta turn.
///
/// Melody generators work on whatever pair of project key + scale is chosen,
/// so they apply the book's *structural* rules to any of the primary, secondary
/// or chromatic scales in `music_theory.dart`. Pure Dart, no Flutter imports.
library;

import 'dart:math' as math;

import '../model/project.dart';
import '../music_theory.dart' as mt;

// ---------------------------------------------------------------------------
// Tala cycles
// ---------------------------------------------------------------------------

/// Accent strengths used by the book: Sam > Tali > Khali > (no accent).
const int accentSam = 3;
const int accentTali = 2;
const int accentKhali = 1;

/// One rhythmic cycle (Avarta).
///
/// [padas] holds the number of Matras in each Pada (bar). [group] is the book's
/// A/B/C/D classification by Pada count (2/3/4/6). Accents follow the book's
/// rules: Sam on the first Pada; Tali on the 3rd Pada of B and C and on the
/// 3rd, 4th and 6th of D; Khali takes the rest.
class Tala {
  final String name;
  final String group;
  final List<int> padas;
  final List<String> aliases;
  final String styles;

  const Tala(
    this.name,
    this.group,
    this.padas, {
    this.aliases = const [],
    this.styles = '',
  });

  /// Total length of the cycle in Matras.
  int get totalMatras => padas.fold(0, (a, b) => a + b);

  /// Matra offset at which each Pada begins.
  List<int> get padaStarts {
    final out = <int>[];
    var pos = 0;
    for (final p in padas) {
      out.add(pos);
      pos += p;
    }
    return out;
  }

  /// Accent strength (Sam/Tali/Khali) on the first Matra of each Pada.
  List<int> get padaAccents {
    final n = padas.length;
    switch (group) {
      case 'D':
        // Tali on the 3rd, 4th and 6th Padas; Khali elsewhere.
        return [
          for (var i = 0; i < n; i++)
            i == 0
                ? accentSam
                : (i == 2 || i == 3 || i == 5 ? accentTali : accentKhali),
        ];
      case 'B':
      case 'C':
        // Sam, then alternate Khali / Tali; Tali lands on the 3rd Pada.
        return [
          for (var i = 0; i < n; i++)
            i == 0 ? accentSam : (i.isEven ? accentTali : accentKhali),
        ];
      case 'A':
      default:
        // Two Padas: Sam then Khali.
        return [
          for (var i = 0; i < n; i++)
            i == 0 ? accentSam : (i.isEven ? accentTali : accentKhali),
        ];
    }
  }

  /// Accent at [matra] (0-based, wrapped into the cycle); 0 means no accent.
  int accentAt(int matra) {
    final m = ((matra % totalMatras) + totalMatras) % totalMatras;
    final starts = padaStarts;
    final accents = padaAccents;
    for (var i = 0; i < starts.length; i++) {
      if (m == starts[i]) return accents[i];
    }
    return 0;
  }

  String get summary => '${padas.join('+')} = $totalMatras matras';
}

/// The named cycles from Part 5's table (pp. 687-688).
const List<Tala> allTalas = [
  Tala('Kaharba', 'A', [2, 2], aliases: ['karfa', 'kerba'], styles: 'Thumri'),
  Tala('Dadra', 'A', [3, 3], aliases: ['khemta'], styles: 'Thumri'),
  Tala('Thumri', 'A', [4, 4], styles: 'Thumri'),
  Tala(
    'Teebra',
    'B',
    [3, 2, 2],
    aliases: ['teora', 'rupaka', 'pasto', 'posta'],
    styles: 'Dhrupad',
  ),
  Tala('Rupakda', 'B', [3, 3, 2], aliases: ['sara'], styles: 'Dhrupad'),
  Tala(
    'Soola',
    'B',
    [4, 2, 4],
    aliases: ['soola-tala', 'surphaktal'],
    styles: 'Dhrupad',
  ),
  Tala('Addha', 'C', [2, 2, 2, 2], aliases: ['addha kawali'], styles: 'Kheyal'),
  Tala(
    'Jhamptala',
    'C',
    [3, 2, 3, 2],
    aliases: ['jhampta', 'chakra'],
    styles: 'Great Kheyal',
  ),
  Tala('Ektala', 'C', [3, 3, 3, 3], styles: 'Kheyal'),
  Tala(
    'Deepchandi',
    'C',
    [4, 3, 4, 3],
    aliases: ['jhumra', 'jat', 'teot'],
    styles: 'Great Kheyal',
  ),
  Tala(
    'Tritala',
    'C',
    [4, 4, 4, 4],
    aliases: ['kawali', 'tilwada', 'adatheka', 'panjabi'],
    styles: 'Little Kheyal',
  ),
  Tala(
    'Chautala',
    'D',
    [2, 2, 2, 2, 2, 2],
    aliases: ['ardha chautala'],
    styles: 'Dhrupad',
  ),
  Tala('Dhamar', 'D', [3, 2, 2, 3, 2, 2], aliases: ['hori'], styles: 'Dhrupad'),
  Tala(
    'Soola Doubled',
    'D',
    [4, 2, 4, 4, 2, 4],
    aliases: ['soola doubled'],
    styles: 'Dhrupad',
  ),
  Tala('Purna Chautala', 'D', [4, 4, 4, 4, 4, 4], styles: 'Dhrupad'),
];

/// The cycle most styles default to when none is given.
Tala get defaultTala => allTalas.firstWhere((t) => t.name == 'Tritala');

String get talaNames => allTalas.map((t) => t.name).join(', ');

/// Case-insensitive lookup by name or alias, then by substring.
Tala? findTala(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return null;
  for (final t in allTalas) {
    if (t.name.toLowerCase() == q) return t;
  }
  for (final t in allTalas) {
    if (t.aliases.any((a) => a.toLowerCase() == q)) return t;
  }
  for (final t in allTalas) {
    if (t.name.toLowerCase().contains(q) ||
        t.aliases.any((a) => a.toLowerCase().contains(q))) {
      return t;
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// Drum mapping and theka
// ---------------------------------------------------------------------------

/// GM pitches that carry the three accent strengths: Sam on the kick, Tali on
/// the snare and Khali on a closed hi-hat. The book's consonants are Gh/Dh for
/// Sam, G/D for Tali and K/T/N for Khali; these pitches give them a kit voice.
const int drumSam = 36;
const int drumTali = 38;
const int drumKhali = 42;

int _pitchForAccent(int accent) => accent == accentSam
    ? drumSam
    : (accent == accentTali ? drumTali : drumKhali);

int _velForAccent(int accent, int base) {
  switch (accent) {
    case accentSam:
      return 127;
    case accentTali:
      return (base + 10).clamp(1, 127);
    case accentKhali:
      return (base * 0.72).round().clamp(1, 127);
    default:
      return base.clamp(1, 127);
  }
}

/// Lay the tala's Theka skeleton: one stroke per Pada start, at [startCol].
/// [stepsPerMatra] is the project's steps-per-beat (a Matra = one beat).
List<Note> thekaNotes(
  Tala tala, {
  required int startCol,
  required int stepsPerMatra,
  int repeats = 1,
  int vel = 100,
}) {
  final step = math.max(1, stepsPerMatra);
  final out = <Note>[];
  final starts = tala.padaStarts;
  final accents = tala.padaAccents;
  final cycleSteps = tala.totalMatras * step;
  for (var r = 0; r < math.max(1, repeats); r++) {
    final cycleStart = startCol + r * cycleSteps;
    for (var i = 0; i < starts.length; i++) {
      final a = accents[i];
      out.add(
        Note(
          pitch: _pitchForAccent(a),
          start: cycleStart + starts[i] * step,
          len: math.max(1, step ~/ 2),
          vel: _velForAccent(a, vel),
        ),
      );
    }
  }
  return out;
}

/// Re-velocity [notes] in place from the tala grid: Sam and Tali are boosted,
/// Khali softened, unaccented notes set to [baseVel]. Returns the note count.
int applyTalaAccentsInPlace(
  Iterable<Note> notes,
  Tala tala, {
  required int originCol,
  required int stepsPerMatra,
  int baseVel = 96,
}) {
  final step = math.max(1, stepsPerMatra);
  var count = 0;
  for (final n in notes) {
    final rel = n.start - originCol;
    if (rel < 0) continue;
    final matra = (rel / step).round();
    final a = tala.accentAt(matra);
    n.vel = (a == 0 ? baseVel : _velForAccent(a, baseVel)).clamp(1, 127);
    count++;
  }
  return count;
}

/// Pure copy of [applyTalaAccentsInPlace] for tests.
List<Note> applyTalaAccents(
  Iterable<Note> notes,
  Tala tala, {
  required int originCol,
  required int stepsPerMatra,
  int baseVel = 96,
}) {
  final copies = notes.map((n) => n.copy()).toList();
  applyTalaAccentsInPlace(
    copies,
    tala,
    originCol: originCol,
    stepsPerMatra: stepsPerMatra,
    baseVel: baseVel,
  );
  return copies;
}

// ---------------------------------------------------------------------------
// Scale helpers
// ---------------------------------------------------------------------------

List<int> _intervals(String scaleName) =>
    mt.scales[scaleName] ?? mt.scales['Major']!;

/// MIDI pitch for a (possibly negative/octave-crossing) scale degree.
int pitchForDegree(
  int degree,
  int keyRoot,
  List<int> intervals, {
  int baseOctave = 5,
}) {
  final len = intervals.length;
  final idx = ((degree % len) + len) % len;
  final oct = (degree - idx) ~/ len;
  return (baseOctave * 12 + keyRoot + intervals[idx] + 12 * oct).clamp(0, 127);
}

/// Smallest scale pitch strictly above [pitch].
int nextScalePitch(int pitch, List<int> intervals, int keyRoot) {
  for (var d = 1; d <= 12; d++) {
    final p = pitch + d;
    if (intervals.contains((((p - keyRoot) % 12) + 12) % 12)) return p;
  }
  return pitch + 1;
}

/// Largest scale pitch strictly below [pitch].
int prevScalePitch(int pitch, List<int> intervals, int keyRoot) {
  for (var d = 1; d <= 12; d++) {
    final p = pitch - d;
    if (intervals.contains((((p - keyRoot) % 12) + 12) % 12)) return p;
  }
  return pitch - 1;
}

bool _isTurnDegree(int degree, int scaleLength) {
  // The Svaravarta table allows S, G, M and N: scale degrees 1, 3, 4 and 7.
  final d = ((degree % scaleLength) + scaleLength) % scaleLength;
  return d == 0 || d == 2 || d == 3 || d == 6;
}

// ---------------------------------------------------------------------------
// Style generators
// ---------------------------------------------------------------------------

/// **Alapa** (Plain / Sarala Riti): unmeasured and free of Talas, so it is
/// generated as slow, sustained scale notes with rests in an arch contour.
List<Note> alapaNotes({
  required int keyRoot,
  required String scaleName,
  required int startCol,
  required int stepsPerBar,
  required int stepsPerBeat,
  int bars = 2,
  int seed = 1,
  int vel = 84,
}) {
  final intervals = _intervals(scaleName);
  final rng = math.Random(seed);
  final int total = math.max(1, bars) * math.max(1, stepsPerBar);
  final beat = math.max(1, stepsPerBeat);
  final durations = [beat * 2, beat * 3, beat * 4];
  final out = <Note>[];
  var col = 0;
  var degree = 0;
  while (col < total) {
    final remaining = total - col;
    var dur = durations[rng.nextInt(durations.length)];
    if (dur > remaining) dur = remaining;
    final t = col / total;
    final dir = t < 0.45 ? 1 : (t > 0.55 ? -1 : (rng.nextBool() ? 1 : -1));
    degree += dir * rng.nextInt(3);
    if (degree > intervals.length + 2) degree = intervals.length;
    if (degree < -2) degree = 0;
    out.add(
      Note(
        pitch: pitchForDegree(degree, keyRoot, intervals),
        start: startCol + col,
        len: math.max(1, dur),
        vel: vel,
      ),
    );
    col += dur;
    if (rng.nextInt(5) == 0 && col < total) {
      col += math.min(beat, total - col);
    }
  }
  if (out.isNotEmpty) {
    final tonic = pitchForDegree(0, keyRoot, intervals);
    out.first.pitch = tonic;
    out.last.pitch = tonic + (out.last.pitch > tonic ? 0 : 12);
  }
  return out;
}

/// **Dhrupad** (Grand / Udatta Riti): six-Pada cycles, one long grave note per
/// Pada, rising and falling across the cycle, accented by Sam/Tali/Khali.
List<Note> dhrupadNotes({
  required Tala tala,
  required int keyRoot,
  required String scaleName,
  required int startCol,
  required int stepsPerMatra,
  int cycles = 2,
  int vel = 100,
}) {
  final intervals = _intervals(scaleName);
  final step = math.max(1, stepsPerMatra);
  final starts = tala.padaStarts;
  final accents = tala.padaAccents;
  final cycleSteps = tala.totalMatras * step;
  final n = tala.padas.length;
  final out = <Note>[];
  for (var c = 0; c < math.max(1, cycles); c++) {
    final cycleStart = startCol + c * cycleSteps;
    for (var i = 0; i < n; i++) {
      final t = n <= 1 ? 0.0 : i / (n - 1);
      final shape = math.sin(t * math.pi);
      final degree = (shape * intervals.length).round();
      out.add(
        Note(
          pitch: pitchForDegree(degree, keyRoot, intervals, baseOctave: 4),
          start: cycleStart + starts[i] * step,
          len: math.max(1, tala.padas[i] * step),
          vel: _velForAccent(accents[i], vel),
        ),
      );
    }
  }
  return out;
}

/// **Kheyal / Tarana** (Free / Mukta Riti): four-Pada cycles with moving,
/// stepwise melodic runs; Tarana uses the fastest repeated-syllable phrasing.
List<Note> kheyalNotes({
  required Tala tala,
  required int keyRoot,
  required String scaleName,
  required int startCol,
  required int stepsPerMatra,
  int cycles = 2,
  int vel = 96,
}) {
  final intervals = _intervals(scaleName);
  final step = math.max(1, stepsPerMatra);
  final noteStep = math.max(1, step ~/ 2);
  final starts = tala.padaStarts;
  final accents = tala.padaAccents;
  final cycleSteps = tala.totalMatras * step;
  final out = <Note>[];
  for (var c = 0; c < math.max(1, cycles); c++) {
    final cycleStart = startCol + c * cycleSteps;
    for (var i = 0; i < tala.padas.length; i++) {
      final padaStart = cycleStart + starts[i] * step;
      final padaSteps = tala.padas[i] * step;
      var col = 0;
      var degree = (i % 3) * 2;
      final up = i.isEven;
      while (col < padaSteps) {
        final atPadaStart = col == 0;
        final a = atPadaStart ? accents[i] : 0;
        final len = math.min(noteStep, padaSteps - col);
        out.add(
          Note(
            pitch: pitchForDegree(degree, keyRoot, intervals),
            start: padaStart + col,
            len: math.max(1, len),
            vel: a == 0 ? (vel - 6).clamp(1, 127) : _velForAccent(a, vel),
          ),
        );
        if (up) {
          degree += 1;
          if (degree > intervals.length) degree = 0;
        } else {
          degree -= 1;
          if (degree < 0) degree = intervals.length - 1;
        }
        col += noteStep;
      }
    }
  }
  return out;
}

/// **Tarana** phrasing: fast, repeated "syllable" figures through the scale.
List<Note> taranaNotes({
  required Tala tala,
  required int keyRoot,
  required String scaleName,
  required int startCol,
  required int stepsPerMatra,
  int cycles = 2,
  int vel = 100,
}) {
  final intervals = _intervals(scaleName);
  final step = math.max(1, stepsPerMatra);
  final starts = tala.padaStarts;
  final accents = tala.padaAccents;
  final cycleSteps = tala.totalMatras * step;
  const figure = [0, 1, 2, 1];
  final out = <Note>[];
  var f = 0;
  for (var c = 0; c < math.max(1, cycles); c++) {
    final cycleStart = startCol + c * cycleSteps;
    for (var i = 0; i < tala.padas.length; i++) {
      final padaStart = cycleStart + starts[i] * step;
      final padaSteps = tala.padas[i] * step;
      var col = 0;
      while (col < padaSteps) {
        final deg = figure[f % figure.length] + (i.isEven ? 0 : 3);
        final a = col == 0 ? accents[i] : 0;
        final len = math.min(1, padaSteps - col);
        out.add(
          Note(
            pitch: pitchForDegree(deg, keyRoot, intervals),
            start: padaStart + col,
            len: math.max(1, len),
            vel: a == 0 ? (vel - 8).clamp(1, 127) : _velForAccent(a, vel),
          ),
        );
        f++;
        col += 1;
      }
    }
  }
  return out;
}

/// **Tappa** (Elegant / Lalita Riti): florid, continuous scale runs (Ash and
/// Gitkari) zig-zagging across two octaves.
List<Note> tappaNotes({
  required int keyRoot,
  required String scaleName,
  required int startCol,
  required int stepsPerBar,
  required int stepsPerBeat,
  int bars = 2,
  int vel = 104,
}) {
  final intervals = _intervals(scaleName);
  final int total = math.max(1, bars) * math.max(1, stepsPerBar);
  final noteStep = math.max(1, stepsPerBeat ~/ 2);
  final bar = math.max(1, stepsPerBar);
  final out = <Note>[];
  var col = 0;
  var degree = 0;
  var dir = 1;
  while (col < total) {
    final len = math.min(noteStep, total - col);
    final atBar = col % bar == 0;
    out.add(
      Note(
        pitch: pitchForDegree(degree, keyRoot, intervals),
        start: startCol + col,
        len: math.max(1, len),
        vel: atBar ? math.min(127, vel + 10) : vel,
      ),
    );
    degree += dir;
    if (degree >= intervals.length * 2 - 1) dir = -1;
    if (degree <= 0) dir = 1;
    col += noteStep;
  }
  return out;
}

/// **Thumri** (Elegant / Lalita Riti): a light two-Pada melody, one principal
/// note per Matra, with Svaravarta turns sprinkled on the notes that can take
/// them (S, G, M and N).
List<Note> thumriNotes({
  required Tala tala,
  required int keyRoot,
  required String scaleName,
  required int startCol,
  required int stepsPerMatra,
  int cycles = 2,
  int seed = 11,
  int vel = 92,
}) {
  final intervals = _intervals(scaleName);
  final step = math.max(1, stepsPerMatra);
  final starts = tala.padaStarts;
  final accents = tala.padaAccents;
  final cycleSteps = tala.totalMatras * step;
  final rng = math.Random(seed);
  final out = <Note>[];
  for (var c = 0; c < math.max(1, cycles); c++) {
    final cycleStart = startCol + c * cycleSteps;
    var degree = 0;
    for (var i = 0; i < tala.padas.length; i++) {
      final padaStart = cycleStart + starts[i] * step;
      for (var m = 0; m < tala.padas[i]; m++) {
        final at = padaStart + m * step;
        final a = m == 0 ? accents[i] : 0;
        final velHere = a == 0
            ? (vel - 6).clamp(1, 127)
            : _velForAccent(a, vel);
        final note = Note(
          pitch: pitchForDegree(degree, keyRoot, intervals),
          start: at,
          len: step,
          vel: velHere,
        );
        if (m.isOdd && _isTurnDegree(degree, intervals.length)) {
          out.addAll(
            turnNote(
              note,
              keyRoot: keyRoot,
              scaleName: scaleName,
              inverted: rng.nextBool(),
            ),
          );
        } else {
          out.add(note);
        }
        degree += rng.nextBool() ? 1 : -1;
        if (degree > intervals.length) degree = intervals.length;
        if (degree < 0) degree = 0;
      }
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Ornaments (Alankara)
// ---------------------------------------------------------------------------

/// The six embellishments described in Part 5. [turn] is the Svaravarta, the
/// only one of the six defined by an explicit table in the book.
enum Ornament { gamak, meed, ash, gitkari, bhushika, turn }

/// Replace [n] with the ornament that decorates it. The returned notes fill the
/// same time span as [n]. [fromBelow] approaches the note from below (default)
/// or above; [inverted] chooses the inverted Svaravarta turn.
List<Note> ornamentNote(
  Note n, {
  required Ornament kind,
  required int keyRoot,
  required String scaleName,
  bool fromBelow = true,
  bool inverted = false,
  int stepsPerBeat = 4,
}) {
  switch (kind) {
    case Ornament.turn:
      return turnNote(
        n,
        keyRoot: keyRoot,
        scaleName: scaleName,
        inverted: inverted,
      );
    case Ornament.bhushika:
      return bhushikaNote(
        n,
        keyRoot: keyRoot,
        scaleName: scaleName,
        above: !fromBelow,
      );
    case Ornament.gamak:
      return _gamak(n, keyRoot, scaleName, fromBelow);
    case Ornament.meed:
      return _meed(n, keyRoot, scaleName, fromBelow);
    case Ornament.ash:
      return _ash(n, keyRoot, scaleName, fromBelow);
    case Ornament.gitkari:
      return _gitkari(n, keyRoot, scaleName, fromBelow);
  }
}

/// **Svaravarta** (the European turn). From the book's table:
///
/// | note | turn (1) | turn (2), inverted |
/// |---|---|---|
/// | S | S R Ni S | S Ni R S |
/// | G | G M R G | G R M G |
/// | M | M P G M | M G P M |
/// | N | N S1 D N | N D S1 N |
///
/// Only S, G, M and N (degrees 1, 3, 4, 7) can take it. The four notes fill the
/// principal note's time.
List<Note> turnNote(
  Note n, {
  required int keyRoot,
  required String scaleName,
  bool inverted = false,
}) {
  final intervals = _intervals(scaleName);
  final up = nextScalePitch(n.pitch, intervals, keyRoot);
  final down = prevScalePitch(n.pitch, intervals, keyRoot);
  final seq = inverted
      ? [n.pitch, down, up, n.pitch]
      : [n.pitch, up, down, n.pitch];
  return _spread(n, seq);
}

/// **Bhushika** (the European appoggiatura / acciaccatura): a grace note a
/// scale-step above (or below) the principal note, taking about a quarter of
/// its time.
List<Note> bhushikaNote(
  Note n, {
  required int keyRoot,
  required String scaleName,
  bool above = true,
}) {
  final intervals = _intervals(scaleName);
  final grace = above
      ? nextScalePitch(n.pitch, intervals, keyRoot)
      : prevScalePitch(n.pitch, intervals, keyRoot);
  final graceLen = math.max(1, (n.len / 4).round());
  final mainLen = math.max(1, n.len - graceLen);
  return [
    Note(
      pitch: grace.clamp(0, 127),
      start: n.start,
      len: graceLen,
      vel: (n.vel * 0.8).round().clamp(1, 127),
    ),
    Note(pitch: n.pitch, start: n.start + graceLen, len: mainLen, vel: n.vel),
  ];
}

/// **Gamak**: an abrupt leap to the note with a vehement accent on it.
List<Note> _gamak(Note n, int keyRoot, String scaleName, bool fromBelow) {
  final intervals = _intervals(scaleName);
  final from = fromBelow
      ? prevScalePitch(n.pitch, intervals, keyRoot)
      : nextScalePitch(n.pitch, intervals, keyRoot);
  final half = math.max(1, n.len ~/ 2);
  final firstLen = math.max(1, n.len - half);
  return [
    Note(
      pitch: from.clamp(0, 127),
      start: n.start,
      len: firstLen,
      vel: (n.vel * 0.85).round().clamp(1, 127),
    ),
    Note(
      pitch: n.pitch,
      start: n.start + firstLen,
      len: half,
      vel: math.min(127, n.vel + 18),
    ),
  ];
}

/// **Meed**: a slow glide through the intermediate (chromatic) tones.
List<Note> _meed(Note n, int keyRoot, String scaleName, bool fromBelow) {
  final span = math.min(4, math.max(2, n.len));
  final seq = <int>[
    for (var i = span; i >= 0; i--) fromBelow ? n.pitch - i : n.pitch + i,
  ];
  return _spread(n, seq);
}

/// **Ash**: consecutive scale notes sung in one breath.
List<Note> _ash(Note n, int keyRoot, String scaleName, bool fromBelow) {
  final intervals = _intervals(scaleName);
  final run = <int>[n.pitch];
  var p = n.pitch;
  for (var i = 0; i < 5; i++) {
    p = fromBelow
        ? prevScalePitch(p, intervals, keyRoot)
        : nextScalePitch(p, intervals, keyRoot);
    run.add(p);
  }
  // Always reverse so the run arrives on the principal note.
  return _spread(n, run.reversed.toList());
}

/// **Gitkari**: an Ash sung two notes to a Matra, the first of each pair
/// stressed.
List<Note> _gitkari(Note n, int keyRoot, String scaleName, bool fromBelow) {
  final ash = _ash(n, keyRoot, scaleName, fromBelow);
  for (var i = 0; i < ash.length; i++) {
    ash[i].vel = i.isEven ? math.min(127, n.vel + 16) : math.max(1, n.vel - 14);
  }
  return ash;
}

/// Distribute the pitch [seq] across the time of [n], keeping the last pitch
/// (the principal note) as the accented arrival.
List<Note> _spread(Note n, List<int> seq) {
  final len = math.max(1, n.len);
  if (seq.length == 1) {
    return [
      Note(pitch: seq[0].clamp(0, 127), start: n.start, len: len, vel: n.vel),
    ];
  }
  final use = seq.length <= len ? seq.length : len;
  final trimmed = seq.length > use ? seq.sublist(seq.length - use) : seq;
  final base = len ~/ use;
  var extra = len - base * use;
  var col = n.start;
  final out = <Note>[];
  for (var i = 0; i < use; i++) {
    var l = base + (extra > 0 ? 1 : 0);
    if (extra > 0) extra--;
    final last = i == use - 1;
    out.add(
      Note(
        pitch: trimmed[i].clamp(0, 127),
        start: col,
        len: math.max(1, l),
        vel: last ? math.min(127, n.vel + 14) : n.vel,
      ),
    );
    col += l;
  }
  return out;
}
