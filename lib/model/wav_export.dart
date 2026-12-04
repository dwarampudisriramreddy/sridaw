import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'drum_map.dart';
import 'project.dart';

/// Pure-Dart 16-bit PCM stereo RIFF/WAVE offline renderer for a [Project].
///
/// Used as a portable fallback whenever the native FluidSynth offline renderer
/// is unavailable (e.g. headless builds, web, or when no SoundFont is loaded).
class WavExporter {
  static const int defaultSampleRate = 44100;

  /// Render [project] into a standard 16-bit PCM stereo `.wav` file in memory.
  static Uint8List encode(
    Project project, {
    int sampleRate = defaultSampleRate,
    double masterVolume = 0.85,
  }) {
    final sr = math.max(8000, sampleRate);
    final secPerStep =
        60.0 / project.bpm.clamp(20, 300) / math.max(1, project.stepsPerBeat);
    final songSec = math.max(0.1, project.totalSteps * secPerStep);
    const tailSec = 0.5;
    final totalSamples = ((songSec + tailSec) * sr).round();

    final left = Float64List(totalSamples);
    final right = Float64List(totalSamples);

    final hasSolo = project.tracks.any((t) => t.solo);
    for (final track in project.tracks) {
      if (track.mute || (hasSolo && !track.solo)) continue;
      final trackGain = (track.volume.clamp(0, 127) / 127.0) * 0.35;
      if (trackGain <= 0.0) continue;

      final panNorm = (track.pan.clamp(-64, 63) / 64.0).clamp(-1.0, 1.0);
      final angle = (panNorm + 1.0) * (math.pi / 4.0);
      final gainL = trackGain * math.cos(angle);
      final gainR = trackGain * math.sin(angle);
      final drum = isDrumTrack(track);

      for (final note in track.notes) {
        final vel = note.vel.clamp(1, 127) / 127.0;
        final startSample = math.max(0, (note.start * secPerStep * sr).round());
        if (startSample >= totalSamples) continue;

        if (drum) {
          _renderDrumHit(
            left,
            right,
            sr,
            startSample,
            note.pitch,
            vel * gainL,
            vel * gainR,
          );
        } else {
          final durSamples = math.max(1, (note.len * secPerStep * sr).round());
          _renderMelodicNote(
            left,
            right,
            sr,
            startSample,
            durSamples,
            note.pitch,
            track.instrument,
            vel * gainL,
            vel * gainR,
          );
        }
      }
    }

    final master = masterVolume.clamp(0.0, 1.0);
    final dataBytes = totalSamples * 4;
    final out = Uint8List(44 + dataBytes);
    final bd = ByteData.sublistView(out);

    // RIFF header
    out.setRange(0, 4, ascii.encode('RIFF'));
    bd.setUint32(4, 36 + dataBytes, Endian.little);
    out.setRange(8, 12, ascii.encode('WAVE'));

    // fmt subchunk
    out.setRange(12, 16, ascii.encode('fmt '));
    bd.setUint32(16, 16, Endian.little); // PCM subchunk size
    bd.setUint16(20, 1, Endian.little); // AudioFormat = 1 (PCM)
    bd.setUint16(22, 2, Endian.little); // NumChannels = 2 (stereo)
    bd.setUint32(24, sr, Endian.little); // SampleRate
    bd.setUint32(28, sr * 4, Endian.little); // ByteRate = SampleRate * 2 * 2
    bd.setUint16(32, 4, Endian.little); // BlockAlign = 4
    bd.setUint16(34, 16, Endian.little); // BitsPerSample = 16

    // data subchunk
    out.setRange(36, 40, ascii.encode('data'));
    bd.setUint32(40, dataBytes, Endian.little);

    var offset = 44;
    for (var i = 0; i < totalSamples; i++) {
      final sL = _softClip(left[i] * master);
      final sR = _softClip(right[i] * master);
      bd.setInt16(offset, (sL * 32767.0).round().clamp(-32768, 32767), Endian.little);
      bd.setInt16(offset + 2, (sR * 32767.0).round().clamp(-32768, 32767), Endian.little);
      offset += 4;
    }

    return out;
  }

  static double _softClip(double x) {
    if (x >= 1.0) return 1.0 - math.exp(-x + 1.0) * 0.24;
    if (x <= -1.0) return -1.0 + math.exp(x + 1.0) * 0.24;
    return x;
  }

  static void _renderMelodicNote(
    Float64List left,
    Float64List right,
    int sr,
    int startSample,
    int durSamples,
    int pitch,
    int program,
    double ampL,
    double ampR,
  ) {
    final freq = 440.0 * math.pow(2.0, (pitch.clamp(0, 127) - 69) / 12.0);
    final family = program.clamp(0, 127) ~/ 8;
    final attackSamples = math.max(1, ((family == 6 || family == 11) ? 0.06 : 0.008) * sr).round();
    final releaseSamples = math.max(1, ((family == 11 || family == 5) ? 0.25 : 0.08) * sr).round();
    final endSample = math.min(left.length, startSample + durSamples + releaseSamples);
    final twoPiF = 2.0 * math.pi * freq / sr;

    for (var i = startSample; i < endSample; i++) {
      final n = i - startSample;
      double env;
      if (n < attackSamples) {
        env = n / attackSamples;
      } else if (n < durSamples) {
        final decaySec = (n - attackSamples) / sr;
        // Plucked/piano families decay naturally; organs/pads sustain.
        final sustain = (family == 2 || family == 6 || family == 11)
            ? 0.85
            : math.exp(-decaySec * (family == 3 || family == 4 ? 3.2 : 1.4));
        env = 0.25 + 0.75 * sustain;
      } else {
        final relPos = (n - durSamples) / releaseSamples;
        env = math.max(0.0, 1.0 - relPos) * 0.75;
      }

      final phase = twoPiF * n;
      final wave = _programWave(family, phase);
      final sample = wave * env;
      left[i] += sample * ampL;
      right[i] += sample * ampR;
    }
  }

  static double _programWave(int family, double phase) {
    // 0: Piano, 1: Chromatic, 2: Organ, 3: Guitar, 4: Bass, 5/6: Strings/Ensemble,
    // 7/8/9: Brass/Reed/Pipe, 10: Synth Lead, 11: Synth Pad
    if (family == 10) {
      // Bright synth lead (saw + square blend)
      final norm = (phase / (2.0 * math.pi)) % 1.0;
      final saw = 2.0 * norm - 1.0;
      final sq = norm < 0.5 ? 1.0 : -1.0;
      return 0.55 * saw + 0.45 * sq;
    }
    if (family == 4) {
      // Bass: strong fundamental + 2nd harmonic
      return 0.75 * math.sin(phase) + 0.25 * math.sin(2.0 * phase);
    }
    if (family == 2) {
      // Organ: drawbar additive harmonics
      return 0.55 * math.sin(phase) +
          0.28 * math.sin(2.0 * phase) +
          0.17 * math.sin(3.0 * phase);
    }
    if (family == 5 || family == 6 || family == 11) {
      // Strings / pad: warm triangle-rich tone
      return 0.65 * math.sin(phase) +
          0.25 * math.sin(2.0 * phase) +
          0.10 * math.sin(3.0 * phase);
    }
    // Piano / guitar / general melodic
    return 0.70 * math.sin(phase) +
        0.22 * math.sin(2.0 * phase) +
        0.08 * math.sin(3.0 * phase);
  }

  static void _renderDrumHit(
    Float64List left,
    Float64List right,
    int sr,
    int startSample,
    int pitch,
    double ampL,
    double ampR,
  ) {
    final isKick = pitch == 35 || pitch == 36;
    final isHat = pitch == 42 || pitch == 44 || pitch == 46 || pitch >= 49;
    final durSec = isKick ? 0.22 : (pitch == 46 || pitch >= 49 ? 0.28 : 0.14);
    final len = math.min(left.length - startSample, math.max(1, (durSec * sr).round()));
    var rng = 0x1234567 + pitch * 7919;

    double phase = 0.0;
    for (var n = 0; n < len; n++) {
      final t = n / sr;
      rng = (rng * 1664525 + 1013904223) & 0x7FFFFFFF;
      final noise = (rng / 0x3FFFFFFF) - 1.0;

      double sample;
      if (isKick) {
        final f = 45.0 + 115.0 * math.exp(-t * 28.0);
        phase += 2.0 * math.pi * f / sr;
        sample = math.sin(phase) * math.exp(-t * 14.0);
      } else if (isHat) {
        final decay = (pitch == 42 || pitch == 44) ? 34.0 : 11.0;
        sample = noise * math.exp(-t * decay) * 0.7;
      } else {
        // Snare / clap / tom body + snappy noise
        final f = pitch == 38 || pitch == 39 || pitch == 40 ? 185.0 : 120.0;
        phase += 2.0 * math.pi * f / sr;
        final tone = math.sin(phase) * math.exp(-t * 20.0) * 0.55;
        final snap = noise * math.exp(-t * 22.0) * 0.65;
        sample = tone + snap;
      }

      final idx = startSample + n;
      left[idx] += sample * ampL;
      right[idx] += sample * ampR;
    }
  }
}
