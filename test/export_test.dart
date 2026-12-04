import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sridaw/model/drum_map.dart';
import 'package:sridaw/model/midi_export.dart';
import 'package:sridaw/model/project.dart';
import 'package:sridaw/model/project_store.dart';
import 'package:sridaw/model/wav_export.dart';

int _readUint32BE(Uint8List b, int off) =>
    (b[off] << 24) | (b[off + 1] << 16) | (b[off + 2] << 8) | b[off + 3];

int _readUint16BE(Uint8List b, int off) => (b[off] << 8) | b[off + 1];

bool _containsBytes(Uint8List haystack, List<int> needle) {
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}

void main() {
  group('MidiExporter', () {
    test('encodes Format 1 SMF header, tempo, program, and notes', () {
      final project = Project(name: 'Test Song', bpm: 120, beatsPerBar: 4);
      project.tracks[0]
        ..name = 'Lead'
        ..instrument = 80
        ..channel = 0
        ..notes.addAll([
          Note(pitch: 60, start: 0, len: 4, vel: 100),
          Note(pitch: 64, start: 4, len: 4, vel: 110),
        ]);
      project.tracks.add(
        Track(
          name: 'Drums',
          type: TrackType.drum,
          channel: drumMidiChannel,
          instrument: 25,
          notes: [Note(pitch: 36, start: 0, len: 1, vel: 120)],
        ),
      );
      project.tracks.add(
        Track(
          name: 'Muted',
          channel: 1,
          instrument: 32,
          mute: true,
          notes: [Note(pitch: 40, start: 0, len: 4, vel: 100)],
        ),
      );

      final bytes = MidiExporter.encode(project);

      // MThd header
      expect(ascii.decode(bytes.sublist(0, 4)), 'MThd');
      expect(_readUint32BE(bytes, 4), 6);
      expect(_readUint16BE(bytes, 8), 1); // Format 1
      expect(_readUint16BE(bytes, 10), 3); // Tempo track + 2 unmuted tracks
      expect(_readUint16BE(bytes, 12), MidiExporter.ticksPerQuarterNote);

      // Tempo meta event for 120 BPM = 500,000 us = 0x07A120
      expect(_containsBytes(bytes, [0xFF, 0x51, 0x03, 0x07, 0xA1, 0x20]), isTrue);

      // Lead track program change (0xC0, 80) and note on (0x90, 60, 100)
      expect(_containsBytes(bytes, [0xC0, 80]), isTrue);
      expect(_containsBytes(bytes, [0x90, 60, 100]), isTrue);

      // Drum track on channel 9: program change (0xC9, 25) and kick (0x99, 36, 120)
      expect(_containsBytes(bytes, [0xC9, 25]), isTrue);
      expect(_containsBytes(bytes, [0x99, 36, 120]), isTrue);

      // Muted track excluded
      expect(_containsBytes(bytes, [0xC1, 32]), isFalse);
      expect(_containsBytes(bytes, [0x91, 40, 100]), isFalse);
    });

    test('solo filters exported tracks to soloed ones', () {
      final project = Project(name: 'SoloTest');
      project.tracks[0]
        ..instrument = 10
        ..notes.add(Note(pitch: 60, start: 0, len: 2));
      project.tracks.add(
        Track(
          name: 'Soloed',
          channel: 1,
          instrument: 42,
          solo: true,
          notes: [Note(pitch: 67, start: 0, len: 2)],
        ),
      );

      final bytes = MidiExporter.encode(project);
      expect(_readUint16BE(bytes, 10), 2); // Tempo track + 1 soloed track
      expect(_containsBytes(bytes, [0xC1, 42]), isTrue);
      expect(_containsBytes(bytes, [0xC0, 10]), isFalse);
    });
  });

  group('WavExporter', () {
    test('encodes valid 16-bit stereo RIFF/WAVE with audible samples', () {
      final project = Project(name: 'WaveTest', bpm: 120, totalBars: 1);
      project.tracks[0]
        ..instrument = 0
        ..notes.add(Note(pitch: 60, start: 0, len: 4, vel: 110));
      project.tracks.add(
        Track(
          name: 'Drums',
          type: TrackType.drum,
          channel: drumMidiChannel,
          notes: [
            Note(pitch: 36, start: 0, len: 1, vel: 120),
            Note(pitch: 42, start: 2, len: 1, vel: 90),
          ],
        ),
      );

      final wav = WavExporter.encode(project, sampleRate: 22050);
      final bd = ByteData.sublistView(wav);

      expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
      expect(ascii.decode(wav.sublist(12, 16)), 'fmt ');
      expect(bd.getUint16(20, Endian.little), 1); // PCM
      expect(bd.getUint16(22, Endian.little), 2); // stereo
      expect(bd.getUint32(24, Endian.little), 22050); // sampleRate
      expect(bd.getUint16(34, Endian.little), 16); // bitsPerSample
      expect(ascii.decode(wav.sublist(36, 40)), 'data');

      final dataBytes = bd.getUint32(40, Endian.little);
      expect(wav.length, 44 + dataBytes);
      expect(bd.getUint32(4, Endian.little), 36 + dataBytes);

      var maxSample = 0;
      for (var off = 44; off < wav.length; off += 2) {
        final s = bd.getInt16(off, Endian.little).abs();
        if (s > maxSample) maxSample = s;
      }
      expect(maxSample, greaterThan(500));
    });

    test('produces silent PCM when all tracks are muted', () {
      final project = Project(name: 'MutedWave', totalBars: 1);
      project.tracks[0]
        ..mute = true
        ..notes.add(Note(pitch: 60, start: 0, len: 4));

      final wav = WavExporter.encode(project, sampleRate: 8000);
      final bd = ByteData.sublistView(wav);
      var maxSample = 0;
      for (var off = 44; off < wav.length; off += 2) {
        final s = bd.getInt16(off, Endian.little).abs();
        if (s > maxSample) maxSample = s;
      }
      expect(maxSample, 0);
    });
  });

  group('ProjectStore exports', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('sridaw-exports-');
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    test('writes sanitized MIDI and WAV files into exports directory', () async {
      final store = ProjectStore(root: root);
      final project = Project(name: 'My:Song', totalBars: 1);
      project.tracks[0].notes.add(Note(pitch: 60, start: 0, len: 4));

      final midiPath = await store.exportBytes(
        project.name,
        'mid',
        MidiExporter.encode(project),
      );
      final wavPath = await store.exportBytes(
        'My:Song.wav',
        'wav',
        WavExporter.encode(project, sampleRate: 8000),
      );

      expect(p.basename(midiPath), 'My_Song.mid');
      expect(p.basename(wavPath), 'My_Song.wav');
      expect(await File(midiPath).exists(), isTrue);
      expect(await File(wavPath).exists(), isTrue);
      expect((await File(midiPath).readAsBytes()).sublist(0, 4), ascii.encode('MThd'));
      expect((await File(wavPath).readAsBytes()).sublist(0, 4), ascii.encode('RIFF'));
    });
  });
}
