import 'package:flutter_test/flutter_test.dart';
import 'package:sridaw/model/music21_export.dart';
import 'package:sridaw/model/music21_parse.dart';
import 'package:sridaw/model/project.dart';

void main() {
  test('round-trips piano-roll notes through music21 text', () {
    final project = Project(name: 'Round Trip', bpm: 128);
    project.track.notes = [
      Note(pitch: 60, start: 0, len: 4, vel: 100),
      Note(pitch: 64, start: 4, len: 2, vel: 90),
      Note(pitch: 67, start: 8, len: 6, vel: 110),
    ];

    final code = projectToMusic21(project);
    final parsed = parseMusic21(
      code,
      stepsPerBeat: project.stepsPerBeat,
      trackCount: project.tracks.length,
    );

    expect(parsed.issues, isEmpty);
    expect(parsed.noteCount, 3);
    final notes = parsed.notesForTrack(0);
    expect(notes.map((n) => n.pitch), [60, 64, 67]);
    expect(notes.map((n) => n.start), [0, 4, 8]);
    expect(notes.map((n) => n.len), [4, 2, 6]);
    expect(notes.map((n) => n.vel), [100, 90, 110]);
  });

  test('supports fractional quarter lengths', () {
    const code = '''
from music21 import stream
score = stream.Score()
add_note(part_1, 1/3, 'C4', 1/3, 100)
''';
    final parsed = parseMusic21(code, stepsPerBeat: 3);
    expect(parsed.issues, isEmpty);
    final note = parsed.notesForTrack(0).single;
    expect(note.start, 1);
    expect(note.len, 1);
  });

  test('reports pitch, part and syntax errors', () {
    const code = '''
from music21 import stream
score = stream.Score()
add_note(part_1, 0, 'H9', 1, 100)
add_note(mystery, 0, 'C4', 1, 100)
add_note(part_1, 0, 'C4', 1, 100
''';
    final parsed = parseMusic21(code, trackCount: 1);
    expect(parsed.issues, isNotEmpty);
    expect(
      parsed.issues.map((issue) => issue.message).join(' '),
      allOf(contains('invalid pitch'), contains('unclosed')),
    );
  });

  test('clears a declared track when all notes are deleted', () {
    const code = '''
from music21 import stream
score = stream.Score()
part_1 = stream.Part(id='track_1', partName='Lead')
score.append(part_1)
''';
    final parsed = parseMusic21(code, trackCount: 1);
    expect(parsed.issues, isEmpty);
    expect(parsed.definedTracks, contains(0));
    expect(parsed.notesForTrack(0), isEmpty);
  });
}
