import '../music_theory.dart' as theory;
import 'project.dart';

String projectToMusic21(Project project, {bool allTracks = false}) {
  final tracks = allTracks ? project.tracks : [project.track];
  final b = StringBuffer();
  b.writeln('from music21 import instrument, key, meter, note, stream, tempo');
  b.writeln();
  b.writeln('# sridaw piano-roll export');
  b.writeln('# project: ${_pyString(project.name)}');
  b.writeln(
    '# key: ${_keyName(project.scaleRoot)} ${project.scaleName}  |  bpm: ${project.bpm}  |  meter: ${project.beatsPerBar}/4  |  steps/beat: ${project.stepsPerBeat}',
  );
  b.writeln('# tracks: ${allTracks ? 'all' : 'active only'}');
  b.writeln();
  b.writeln('score = stream.Score()');
  b.writeln();
  b.writeln('def add_note(part, offset, name, quarter_length, velocity=100):');
  b.writeln("    n = note.Note(name, quarterLength=quarter_length)");
  b.writeln('    n.volume.velocity = max(1, min(127, velocity))');
  b.writeln('    part.insert(offset, n)');
  b.writeln('    return n');
  b.writeln();

  for (var i = 0; i < tracks.length; i++) {
    final track = tracks[i];
    final trackIndex = allTracks ? i : project.activeTrack;
    final part = 'part_${trackIndex + 1}';
    b.writeln('# Track ${trackIndex + 1}: ${_pyString(track.name)}');
    b.writeln(
      "$part = stream.Part(id=${_q('track_${trackIndex + 1}')}, partName=${_q(track.name)})",
    );
    b.writeln(
      '$part.insert(0, instrument.instrumentFromMidiProgram(${track.instrument.clamp(0, 127)}))',
    );
    b.writeln('$part.insert(0, tempo.MetronomeMark(number=${project.bpm}))');
    b.writeln(
      "$part.insert(0, meter.TimeSignature('${project.beatsPerBar}/4'))",
    );
    b.writeln(
      "$part.insert(0, key.Key(${_q(_keyName(project.scaleRoot))}, ${_q(_scaleMode(project.scaleName))}))",
    );
    final notes = [...track.notes]
      ..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        if (byStart != 0) return byStart;
        return a.pitch.compareTo(b.pitch);
      });
    if (notes.isEmpty) {
      b.writeln('# (no notes on this track)');
    } else {
      for (final n in notes) {
        b.writeln(
          'add_note($part, ${_qLen(n.start, project.stepsPerBeat)}, '
          "${_q(_pitchName(n.pitch))}, "
          '${_qLen(n.len, project.stepsPerBeat)}, ${n.vel.clamp(1, 127)})'
          '  # step=${n.start} len=${n.len}',
        );
      }
    }
    b.writeln('score.append($part)');
    b.writeln();
  }

  b.writeln('# score.show()');
  b.writeln("# score.write('midi', fp='sridaw.mid')");
  return b.toString();
}

String _pitchName(int midiPitch) {
  final p = midiPitch.clamp(0, 127);
  final octave = p ~/ 12 - 1;
  final name = theory.noteNames[((p % 12) + 12) % 12];
  return '$name$octave';
}

String _keyName(int root) => theory.noteNames[((root % 12) + 12) % 12];

String _qLen(int steps, int stepsPerBeat) {
  final value = steps / (stepsPerBeat <= 0 ? 4 : stepsPerBeat);
  if (value == value.roundToDouble()) return value.toInt().toString();
  final common = <double, String>{
    0.25: '0.25',
    0.5: '0.5',
    0.75: '0.75',
    1.5: '1.5',
    2.5: '2.5',
    3.5: '3.5',
    1 / 3: '1/3',
    2 / 3: '2/3',
  };
  for (final entry in common.entries) {
    if ((value - entry.key).abs() < 0.0001) return entry.value;
  }
  var text = value.toStringAsFixed(4);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  return text.replaceFirst(RegExp(r'\.$'), '');
}

String _scaleMode(String scaleName) {
  final lower = scaleName.toLowerCase();
  if (lower.contains('minor')) return 'minor';
  if (lower.contains('dorian')) return 'dorian';
  if (lower.contains('phrygian')) return 'phrygian';
  if (lower.contains('lydian')) return 'lydian';
  if (lower.contains('mixolydian')) return 'mixolydian';
  if (lower.contains('locrian')) return 'locrian';
  return 'major';
}

String _q(String value) => "'${_pyString(value)}'";

String _pyString(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll("'", "\\'")
    .replaceAll('\n', '\\n')
    .replaceAll('\r', '\\r');
