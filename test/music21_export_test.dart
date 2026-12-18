import 'package:flutter_test/flutter_test.dart';
import 'package:sridaw/model/music21_export.dart';
import 'package:sridaw/model/project.dart';

void main() {
  Project fixture() {
    return Project(
      name: "Sri's demo",
      bpm: 100,
      scaleRoot: 2,
      scaleName: 'Dorian',
      tracks: [
        Track(
          name: 'Lead',
          instrument: 1,
          notes: [
            Note(pitch: 60, start: 0, len: 4, vel: 110),
            Note(pitch: 67, start: 4, len: 2, vel: 50),
          ],
        ),
        Track(
          name: 'Bass',
          instrument: 32,
          notes: [Note(pitch: 48, start: 0, len: 8, vel: 90)],
        ),
      ],
    );
  }

  test('exports active track as valid-ish music21 Python', () {
    final code = projectToMusic21(fixture());
    expect(code, contains('from music21 import'));
    expect(code, contains('score = stream.Score()'));
    expect(code, contains('def add_note('));
    expect(code, contains("key.Key('D', 'dorian')"));
    expect(code, contains("add_note(part_1, 0, 'C4', 1, 110)"));
    expect(code, contains("add_note(part_1, 1, 'G4', 0.5, 50)"));
    expect(code, contains('# tracks: active only'));
    expect(code, isNot(contains("partName='Bass'")));
  });

  test('all-tracks export includes every part', () {
    final code = projectToMusic21(fixture(), allTracks: true);
    expect(code, contains('# tracks: all'));
    expect(code, contains("partName='Lead'"));
    expect(code, contains("partName='Bass'"));
    expect(code, contains("add_note(part_2, 0, 'C3', 2, 90)"));
    expect(code, contains('instrument.instrumentFromMidiProgram(32)'));
  });
}
