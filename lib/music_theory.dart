/// Music-theory helpers: scales, triads, chord detection.
///
/// All functions are pure/Dart-only so they work identically on native and web.
library;

const List<String> noteNames = [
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

/// Sargam syllable for [pc] relative to [rootPc] (Sa). Uses Western accidentals
/// so the label reads in both systems (e.g. Re♭ = komal Re, Ma♯ = tivra Ma).
const List<String> sargamNames = [
  'Sa',
  'Re\u266d',
  'Re',
  'Ga\u266d',
  'Ga',
  'Ma',
  'Ma\u266f',
  'Pa',
  'Dha\u266d',
  'Dha',
  'Ni\u266d',
  'Ni',
];

String sargamForPc(int pc, int rootPc) {
  final rel = ((pc - rootPc) % 12 + 12) % 12;
  return sargamNames[rel];
}

/// Western interval name from Sa for a semitone distance (0..11).
const List<String> westernIntervals = [
  'P1',
  'm2',
  'M2',
  'm3',
  'M3',
  'P4',
  'TT',
  'P5',
  'm6',
  'M6',
  'm7',
  'M7',
];

String intervalForPc(int pc, int rootPc) {
  final rel = ((pc - rootPc) % 12 + 12) % 12;
  return westernIntervals[rel];
}


/// Sargam syllable for [pc] relative to [rootPc] (Sa). Uses Western accidentals
/// so the label reads in both systems (e.g. Re♭ = komal Re, Ma♯ = tivra Ma).

/// Generic scale-degree number for a chromatic step from Sa (1-based, with
/// flat/sharp for chromatic notes).
const List<String> degreeNumbers = [
  '1',
  'b2',
  '2',
  'b3',
  '3',
  '4',
  '#4',
  '5',
  'b6',
  '6',
  'b7',
  '7',
];

/// Western names for the seven diatonic modes, indexed 0 = Ionian.
const List<String> modeNames = [
  'Ionian',
  'Dorian',
  'Phrygian',
  'Lydian',
  'Mixolydian',
  'Aeolian',
  'Locrian',
];

/// The [scales] key for each mode, indexed 0 = Ionian.
const List<String> modeScaleNames = [
  'Major',
  'Dorian',
  'Phrygian',
  'Lydian',
  'Mixolydian',
  'Natural Minor',
  'Locrian',
];

const Map<String, List<int>> scales = {
  'Major': [0, 2, 4, 5, 7, 9, 11],
  'Natural Minor': [0, 2, 3, 5, 7, 8, 10],
  'Dorian': [0, 2, 3, 5, 7, 9, 10],
  'Phrygian': [0, 1, 3, 5, 7, 8, 10],
  'Lydian': [0, 2, 4, 6, 7, 9, 11],
  'Mixolydian': [0, 2, 4, 5, 7, 9, 10],
  'Locrian': [0, 1, 3, 5, 6, 8, 10],
  'Major Pentatonic': [0, 2, 4, 7, 9],
  'Minor Pentatonic': [0, 3, 5, 7, 10],
  // Nagendra Bose, "The Melodic Types of Hindusthani Music", Ch. V-VI:
  // the twenty Sa-Pa-tonic scales (Simple Group A/B and Chromatic A/B),
  // reduced to their nearest 12-tone equal-temperament degrees. The book's
  // comma-level (nonatone) distinctions cannot be kept on a MIDI grid, so
  // these are the modal shapes the scales collapse to (Sa = 0).
  'Primary 1': [0, 2, 4, 5, 7, 9, 11],
  'Primary 2': [0, 2, 4, 5, 7, 9, 10],
  'Primary 3': [0, 2, 3, 5, 7, 9, 10],
  'Primary 4': [0, 2, 3, 5, 7, 8, 10],
  'Primary 5': [0, 2, 3, 5, 7, 9, 10],
  'Secondary 1': [0, 2, 3, 5, 7, 9, 11],
  'Secondary 2': [0, 2, 3, 5, 7, 8, 11],
  'Secondary 3': [0, 2, 4, 5, 7, 8, 11],
  'Secondary 4': [0, 2, 4, 5, 7, 8, 10],
  'Secondary 5': [0, 1, 4, 5, 7, 8, 11],
  'Chromatic A1': [0, 3, 4, 5, 7, 9, 11],
  'Chromatic A2': [0, 3, 4, 5, 7, 9, 10],
  'Chromatic A3': [0, 3, 4, 5, 7, 8, 10],
  'Chromatic A4': [0, 3, 4, 5, 7, 8, 11],
  'Chromatic A5': [0, 3, 4, 5, 7, 10, 11],
  'Chromatic B1': [0, 2, 3, 4, 7, 9, 11],
  'Chromatic B2': [0, 2, 3, 4, 7, 9, 10],
  'Chromatic B3': [0, 2, 3, 4, 7, 8, 10],
  'Chromatic B4': [0, 2, 3, 4, 7, 8, 11],
  'Chromatic B5': [0, 2, 3, 4, 7, 8, 9],
};

/// Returns [rootOffset(0), thirdOffset, fifthOffset] in semitones from the
/// scale's root, for the diatonic triad built on scale-degree index `i` (0-based).
List<int> triadForDegree(List<int> intervals, int i) {
  final L = intervals.length;
  int wrapped(int idx) => intervals[idx % L] + 12 * (idx ~/ L);
  final root = wrapped(i);
  final third = wrapped(i + 2);
  final fifth = wrapped(i + 4);
  return [0, third - root, fifth - root];
}

/// Chord-quality lookup from (third, fifth) semitone offsets.
String qualityLabel(int third, int fifth) {
  if (third == 3 && fifth == 7) return 'min';
  if (third == 4 && fifth == 7) return 'maj';
  if (third == 3 && fifth == 6) return 'dim';
  if (third == 4 && fifth == 8) return 'aug';
  return '—';
}

/// Auto-detect a chord name from note pitch-classes sharing one column.
const Map<String, String> chordShapes = {
  '0,4,7': '',
  '0,3,7': 'm',
  '0,3,6': '°',
  '0,4,8': '+',
  '0,2,7': 'sus2',
  '0,5,7': 'sus4',
  '0,4,7,11': 'maj7',
  '0,3,7,10': 'm7',
  '0,4,7,10': '7',
  '0,3,6,9': '°7',
};

String? detectChord(List<int> pitchClasses) {
  if (pitchClasses.length < 2) return null;
  final abs = List<int>.from(pitchClasses)..sort();
  final root = abs.first;
  final pcs = abs.map((a) => ((a - root) % 12 + 12) % 12).toSet().toList()
    ..sort();
  final key = pcs.join(',');
  final suffix = chordShapes[key];
  final rootName = noteNames[((root % 12) + 12) % 12];
  return suffix != null ? '$rootName$suffix' : '$rootName?';
}

/// Compute the absolute (oct, n) pitches for a chord pad's triad.
List<({int oct, int n})> chordPitches(
  int rootNoteIndex,
  String scaleName,
  int degreeIndex,
) {
  final intervals = scales[scaleName] ?? scales['Major']!;
  final rootAbs = 5 * 12 + rootNoteIndex; // base octave 4 (C4 = MIDI 60)
  final out = <({int oct, int n})>[];
  for (final offset in triadForDegree(intervals, degreeIndex)) {
    final abs = rootAbs + offset;
    out.add((oct: abs ~/ 12, n: ((abs % 12) + 12) % 12));
  }
  return out;
}

/// Is a (oct, n) pitch inside the current scale (given root + scale name)?
bool isInScale(int oct, int n, int rootNoteIndex, String scaleName) {
  final intervals = scales[scaleName] ?? scales['Major']!;
  final rel = ((n - rootNoteIndex) % 12 + 12) % 12;
  return intervals.contains(rel);
}

/// Scale-degree number (1-based) for a pitch, or null if out of scale.
int? scaleDegree(int n, int rootNoteIndex, String scaleName) {
  final intervals = scales[scaleName] ?? scales['Major']!;
  final rel = ((n - rootNoteIndex) % 12 + 12) % 12;
  for (int i = 0; i < intervals.length; i++) {
    if (intervals[i] == rel) return i + 1;
  }
  return null;
}

/// Every MIDI pitch in `[low, high]` that belongs to the key, ascending.
/// Used by the roll's scale-only mode so one row equals one scale step.
List<int> scalePitches(
  int rootNoteIndex,
  String scaleName, {
  int low = 0,
  int high = 127,
}) {
  final intervals = (scales[scaleName] ?? scales['Major']!).toSet();
  return [
    for (var pitch = low; pitch <= high; pitch++)
      if (intervals.contains(((pitch - rootNoteIndex) % 12 + 12) % 12)) pitch,
  ];
}

String noteLabel(int oct, int n) => '${noteNames[((n % 12) + 12) % 12]}$oct';

const List<String> degreeFunctions = [
  'TONIC',
  'SUPERTONIC',
  'MEDIANT',
  'SUBDOMINANT',
  'DOMINANT',
  'SUBMEDIANT',
  'LEADING TONE',
];

String degreeFunctionLabel(int degreeIndex) {
  if (degreeIndex >= 0 && degreeIndex < degreeFunctions.length) {
    return degreeFunctions[degreeIndex];
  }
  return '';
}

// ---------------------------------------------------------------------------
// Helio-inspired harmonic-context helpers (display-only overlay logic).
// The key signature (root + scale) is the harmonic context for row
// highlighting, chord suggestions, and rescale. Nothing here claims Helio
// shows every label; it powers the optional theory overlay in the roll.
// ---------------------------------------------------------------------------

/// Fixed-do solfège syllables for a 7-note scale degree (0-based).
const List<String> solfege7 = ['Do', 'Re', 'Mi', 'Fa', 'Sol', 'La', 'Ti'];

/// Solfège label for a pitch, or null when out of scale / non-heptatonic.
String? solfegeFor(int n, int rootNoteIndex, String scaleName) {
  final deg = scaleDegree(n, rootNoteIndex, scaleName);
  if (deg == null) return null;
  final intervals = scales[scaleName] ?? scales['Major']!;
  if (intervals.length != 7) return null;
  return solfege7[(deg - 1) % 7];
}

/// Roman-numeral label with conventional case/quality for major-type scales.
/// Falls back to plain upper numerals for other scale lengths.
String romanFor(
  int degree1Based,
  List<int> intervals,
  int degreeIndexForQuality,
) {
  const upper7 = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII'];
  if (intervals.length != 7) return '$degree1Based';
  final offsets = triadForDegree(intervals, degreeIndexForQuality);
  final q = qualityLabel(offsets[1], offsets[2]);
  final base = upper7[(degree1Based - 1) % 7];
  switch (q) {
    case 'min':
      return base.toLowerCase();
    case 'dim':
      return '${base.toLowerCase()}°';
    case 'aug':
      return '$base+';
    default:
      return base;
  }
}

/// True when this pitch-class is the dominant (5th degree) of the key.
bool isDominantPc(int n, int rootNoteIndex, String scaleName) {
  final intervals = scales[scaleName] ?? scales['Major']!;
  if (intervals.length < 5) return false;
  final rel = ((n - rootNoteIndex) % 12 + 12) % 12;
  return rel == intervals[4];
}

/// True when this pitch-class is the tonic of the key.
bool isTonicPc(int n, int rootNoteIndex, String scaleName) {
  return (((n - rootNoteIndex) % 12) + 12) % 12 == 0;
}

/// Named chord shapes (semitone offsets from the tapped root) for the
/// double-tap chord tool. Independent of the key; the dialog reports
/// whether every tone sits in the current scale.
const Map<String, List<int>> namedChordShapes = {
  'Major': [0, 4, 7],
  'Minor': [0, 3, 7],
  '7': [0, 4, 7, 10],
  'maj7': [0, 4, 7, 11],
  'm7': [0, 3, 7, 10],
  'dim': [0, 3, 6],
  'dim7': [0, 3, 6, 9],
  'aug': [0, 4, 8],
  'sus2': [0, 2, 7],
  'sus4': [0, 5, 7],
  '6': [0, 4, 7, 9],
  'm6': [0, 3, 7, 9],
  'add9': [0, 4, 7, 14],
  '9': [0, 4, 7, 10, 14],
  'maj9': [0, 4, 7, 11, 14],
  'm9': [0, 3, 7, 10, 14],
};

/// Accepted aliases for [namedChordShapes] keys (case-insensitive).
const Map<String, String> chordShapeAliases = {
  'maj': 'Major',
  'min': 'Minor',
  'M7': 'maj7',
  'M9': 'maj9',
  'dom7': '7',
  '°': 'dim',
  '°7': 'dim7',
  '+': 'aug',
};

/// True when every offset of a named chord sits inside the current scale.
bool chordInScale(
  int rootPc,
  List<int> offsets,
  int keyRoot,
  String scaleName,
) {
  final intervals = scales[scaleName] ?? scales['Major']!;
  for (final off in offsets) {
    final pc = (rootPc + off) % 12;
    final rel = ((pc - keyRoot) % 12 + 12) % 12;
    if (!intervals.contains(rel)) return false;
  }
  return true;
}

/// Map a pitch to the nearest pitch-class inside [targetIntervals] relative
/// to [targetRoot]. Used by the quick-rescale function.
int nearestInScalePc(int pc, int targetRoot, List<int> targetIntervals) {
  int best = targetRoot;
  int bestDist = 99;
  for (final iv in targetIntervals) {
    final cand = (targetRoot + iv) % 12;
    int d = (pc - cand).abs();
    d = d > 6 ? 12 - d : d;
    if (d < bestDist) {
      bestDist = d;
      best = cand;
    }
  }
  return best;
}
