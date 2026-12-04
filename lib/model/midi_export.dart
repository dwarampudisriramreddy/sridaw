import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'drum_map.dart';
import 'project.dart';

/// Standard MIDI File (SMF Format 1) encoder for a [Project].
class MidiExporter {
  static const int ticksPerQuarterNote = 480;

  /// Encode [project] into a Format 1 Standard MIDI File (.mid).
  ///
  /// Track 0 carries tempo, time signature, and song name meta events; each
  /// audible track in [project.tracks] becomes an `MTrk` chunk with its GM
  /// program, volume/pan CCs, and note events.
  static Uint8List encode(Project project) {
    final hasSolo = project.tracks.any((t) => t.solo);
    final activeTracks = <Track>[
      for (final track in project.tracks)
        if (!track.mute && (!hasSolo || track.solo)) track,
    ];

    final out = BytesBuilder(copy: false);
    final numTracks = 1 + activeTracks.length;

    // Header chunk: MThd, length=6, format=1, numTracks, division=480 PPQ.
    out.add(ascii.encode('MThd'));
    _writeUint32BE(out, 6);
    _writeUint16BE(out, 1);
    _writeUint16BE(out, numTracks);
    _writeUint16BE(out, ticksPerQuarterNote);

    // Track 0: tempo & time signature meta track.
    out.add(_encodeTempoTrack(project));

    // Track 1..N: note & controller tracks.
    final ticksPerStep = math.max(
      1,
      ticksPerQuarterNote ~/ math.max(1, project.stepsPerBeat),
    );
    for (final track in activeTracks) {
      out.add(_encodeNoteTrack(track, ticksPerStep));
    }

    return out.toBytes();
  }

  static Uint8List _encodeTempoTrack(Project project) {
    final body = BytesBuilder(copy: false);

    // Sequence / track name
    _writeMetaText(body, 0x03, project.name);

    // Time signature: nn = beatsPerBar, dd = 2 (quarter note = 2^2), cc = 24, bb = 8
    _writeVlq(body, 0);
    body.addByte(0xFF);
    body.addByte(0x58);
    body.addByte(0x04);
    body.addByte(project.beatsPerBar.clamp(1, 32));
    body.addByte(0x02);
    body.addByte(24);
    body.addByte(8);

    // Tempo: microseconds per quarter note
    final usPerQuarter = (60000000 / project.bpm.clamp(20, 300)).round();
    _writeVlq(body, 0);
    body.addByte(0xFF);
    body.addByte(0x51);
    body.addByte(0x03);
    body.addByte((usPerQuarter >> 16) & 0xFF);
    body.addByte((usPerQuarter >> 8) & 0xFF);
    body.addByte(usPerQuarter & 0xFF);

    // End of track
    _writeEndOfTrack(body, 0);

    return _wrapTrackChunk(body.toBytes());
  }

  static Uint8List _encodeNoteTrack(Track track, int ticksPerStep) {
    final body = BytesBuilder(copy: false);
    final ch = (isDrumTrack(track) ? drumMidiChannel : track.channel).clamp(
      0,
      15,
    );

    _writeMetaText(body, 0x03, track.name);

    // GM Program Change
    _writeVlq(body, 0);
    body.addByte(0xC0 | ch);
    body.addByte(track.instrument.clamp(0, 127));

    // Channel Volume (CC 7)
    _writeVlq(body, 0);
    body.addByte(0xB0 | ch);
    body.addByte(7);
    body.addByte(track.volume.clamp(0, 127));

    // Channel Pan (CC 10)
    _writeVlq(body, 0);
    body.addByte(0xB0 | ch);
    body.addByte(10);
    body.addByte((track.pan + 64).clamp(0, 127));

    // Collect note on/off events and sort by tick (note-off before note-on).
    final events = <_MidiEvent>[];
    for (final n in track.notes) {
      final startTick = math.max(0, n.start * ticksPerStep);
      final endTick = math.max(startTick + 1, n.end * ticksPerStep);
      final pitch = n.pitch.clamp(0, 127);
      final vel = n.vel.clamp(1, 127);
      events.add(_MidiEvent(startTick, 1, 0x90 | ch, pitch, vel));
      events.add(_MidiEvent(endTick, 0, 0x80 | ch, pitch, 0));
    }
    events.sort((a, b) {
      final tCmp = a.tick.compareTo(b.tick);
      if (tCmp != 0) return tCmp;
      final oCmp = a.order.compareTo(b.order);
      if (oCmp != 0) return oCmp;
      return a.data1.compareTo(b.data1);
    });

    var prevTick = 0;
    for (final ev in events) {
      final delta = ev.tick - prevTick;
      prevTick = ev.tick;
      _writeVlq(body, delta);
      body.addByte(ev.status);
      body.addByte(ev.data1);
      body.addByte(ev.data2);
    }

    _writeEndOfTrack(body, 0);
    return _wrapTrackChunk(body.toBytes());
  }

  static Uint8List _wrapTrackChunk(Uint8List trackBody) {
    final chunk = BytesBuilder(copy: false);
    chunk.add(ascii.encode('MTrk'));
    _writeUint32BE(chunk, trackBody.length);
    chunk.add(trackBody);
    return chunk.toBytes();
  }

  static void _writeMetaText(BytesBuilder out, int metaType, String text) {
    final bytes = utf8.encode(text);
    _writeVlq(out, 0);
    out.addByte(0xFF);
    out.addByte(metaType);
    _writeVlq(out, bytes.length);
    out.add(bytes);
  }

  static void _writeEndOfTrack(BytesBuilder out, int delta) {
    _writeVlq(out, delta);
    out.addByte(0xFF);
    out.addByte(0x2F);
    out.addByte(0x00);
  }

  static void _writeUint32BE(BytesBuilder out, int value) {
    out.addByte((value >> 24) & 0xFF);
    out.addByte((value >> 16) & 0xFF);
    out.addByte((value >> 8) & 0xFF);
    out.addByte(value & 0xFF);
  }

  static void _writeUint16BE(BytesBuilder out, int value) {
    out.addByte((value >> 8) & 0xFF);
    out.addByte(value & 0xFF);
  }

  static void _writeVlq(BytesBuilder out, int value) {
    var v = value < 0 ? 0 : value;
    final bytes = <int>[v & 0x7F];
    v >>= 7;
    while (v > 0) {
      bytes.add((v & 0x7F) | 0x80);
      v >>= 7;
    }
    for (var i = bytes.length - 1; i >= 0; i--) {
      out.addByte(bytes[i]);
    }
  }
}

class _MidiEvent {
  final int tick;
  final int order;
  final int status;
  final int data1;
  final int data2;

  const _MidiEvent(this.tick, this.order, this.status, this.data1, this.data2);
}
