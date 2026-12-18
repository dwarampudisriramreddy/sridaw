import 'package:flutter_test/flutter_test.dart';
import 'package:sridaw/model/project.dart';
import 'package:sridaw/music_theory.dart' as mt;
import 'package:sridaw/theory/hindustani.dart' as hin;

void main() {
  group('talas', () {
    test('cycle lengths and Pada starts', () {
      final tritala = hin.findTala('tritala')!;
      expect(tritala.totalMatras, 16);
      expect(tritala.padaStarts, [0, 4, 8, 12]);

      final chautala = hin.findTala('chautala')!;
      expect(chautala.totalMatras, 12);
      expect(chautala.padaStarts, [0, 2, 4, 6, 8, 10]);
    });

    test('accents follow the group rules', () {
      // Group C: Sam, Khali, Tali, Khali.
      final tritala = hin.findTala('Tritala')!;
      expect(tritala.padaAccents, [3, 1, 2, 1]);
      // Group D: Tali on the 3rd, 4th and 6th Padas.
      final dhamar = hin.findTala('dhamar')!;
      expect(dhamar.padaAccents, [3, 1, 2, 2, 1, 2]);
      // Group B: Sam, Khali, Tali.
      final teebra = hin.findTala('teebra')!;
      expect(teebra.padaAccents, [3, 1, 2]);
      // Group A: Sam, Khali.
      final dadra = hin.findTala('dadra')!;
      expect(dadra.padaAccents, [3, 1]);
    });

    test('accentAt wraps around the cycle', () {
      final tritala = hin.findTala('tritala')!;
      expect(tritala.accentAt(0), 3);
      expect(tritala.accentAt(4), 1);
      expect(tritala.accentAt(8), 2);
      expect(tritala.accentAt(12), 1);
      expect(tritala.accentAt(16), 3);
      expect(tritala.accentAt(-1), 0);
      expect(tritala.accentAt(1), 0);
    });

    test('lookup handles aliases and two-word names', () {
      expect(hin.findTala('chakra')!.name, 'Jhamptala');
      expect(hin.findTala('soola doubled')!.name, 'Soola Doubled');
      expect(hin.findTala('nonsense'), isNull);
    });
  });

  group('theka', () {
    test('one stroke per Pada with KICK / SNARE / HAT', () {
      final notes = hin.thekaNotes(
        hin.findTala('tritala')!,
        startCol: 8,
        stepsPerMatra: 4,
      );
      expect(notes.map((n) => n.start).toList(), [8, 24, 40, 56]);
      expect(notes.map((n) => n.pitch).toList(), [36, 42, 38, 42]);
      expect(notes.map((n) => n.vel).toList(), [127, 72, 110, 72]);
    });

    test('repeats tile whole cycles', () {
      final notes = hin.thekaNotes(
        hin.findTala('kaharba')!,
        startCol: 0,
        stepsPerMatra: 4,
        repeats: 2,
      );
      // Kaharba is 2 Padas of 2 Matras -> 16 steps per cycle.
      expect(notes.map((n) => n.start).toList(), [0, 8, 16, 24]);
      expect(notes.map((n) => n.pitch).toList(), [36, 42, 36, 42]);
    });

    test('accents re-velocity from the cycle origin', () {
      final notes = [
        for (final start in [0, 16, 32, 48])
          Note(pitch: 60, start: start, len: 4, vel: 1),
      ];
      final out = hin.applyTalaAccents(
        notes,
        hin.findTala('tritala')!,
        originCol: 0,
        stepsPerMatra: 4,
      );
      // Matras 0, 4, 8, 12 of Tritala = Sam, Khali, Tali, Khali.
      expect(out.map((n) => n.vel).toList(), [127, 69, 106, 69]);
    });
  });

  group('scale helpers', () {
    test('pitchForDegree crosses octaves', () {
      final major = mt.scales['Major']!;
      expect(hin.pitchForDegree(0, 0, major), 60);
      expect(hin.pitchForDegree(6, 0, major), 71);
      expect(hin.pitchForDegree(7, 0, major), 72);
      expect(hin.pitchForDegree(-1, 0, major), 59);
    });

    test('next / previous scale steps stay in key', () {
      final major = mt.scales['Major']!;
      expect(hin.nextScalePitch(60, major, 0), 62);
      expect(hin.prevScalePitch(60, major, 0), 59);
    });
  });

  group('ornaments', () {
    Note base() => Note(pitch: 60, start: 4, len: 8, vel: 100);

    test('turn expands to four notes and keeps its span', () {
      final out = hin.turnNote(base(), keyRoot: 0, scaleName: 'Major');
      expect(out.map((n) => n.pitch).toList(), [60, 62, 59, 60]);
      expect(out.first.start, 4);
      expect(out.last.end, 12);
    });

    test('inverted turn swaps the neighbours', () {
      final out = hin.turnNote(
        base(),
        keyRoot: 0,
        scaleName: 'Major',
        inverted: true,
      );
      expect(out.map((n) => n.pitch).toList(), [60, 59, 62, 60]);
    });

    test('bhushika puts a grace note before the principal', () {
      final out = hin.bhushikaNote(base(), keyRoot: 0, scaleName: 'Major');
      expect(out.length, 2);
      expect(out.first.pitch, 62);
      expect(out.first.start, 4);
      expect(out.last.pitch, 60);
      expect(out.last.end, 12);
    });

    test('meed glides chromatically up to the note', () {
      final out = hin.ornamentNote(
        base(),
        kind: hin.Ornament.meed,
        keyRoot: 0,
        scaleName: 'Major',
      );
      expect(out.last.pitch, 60);
      expect(out.last.end, 12);
      expect(out.length, 5);
    });

    test('gamak leaps then accents the note', () {
      final out = hin.ornamentNote(
        base(),
        kind: hin.Ornament.gamak,
        keyRoot: 0,
        scaleName: 'Major',
      );
      expect(out.length, 2);
      expect(out.last.pitch, 60);
      expect(out.last.vel, 118);
    });

    test('ash and gitkari arrive on the principal note', () {
      for (final kind in [hin.Ornament.ash, hin.Ornament.gitkari]) {
        final out = hin.ornamentNote(
          base(),
          kind: kind,
          keyRoot: 0,
          scaleName: 'Major',
        );
        expect(out.last.pitch, 60, reason: '$kind');
        expect(out.last.end, 12, reason: '$kind');
      }
    });
  });

  group('styles', () {
    const scale = 'Primary 1';

    test('alapa fills the requested bars', () {
      final out = hin.alapaNotes(
        keyRoot: 0,
        scaleName: scale,
        startCol: 0,
        stepsPerBar: 16,
        stepsPerBeat: 4,
        bars: 1,
        seed: 3,
      );
      expect(out, isNotEmpty);
      expect(out.first.pitch, 60);
      for (final n in out) {
        expect(n.start, lessThan(16));
        expect(n.end, lessThanOrEqualTo(16));
        expect(n.pitch, inInclusiveRange(0, 127));
      }
    });

    test('dhrupad lays one grave note per Pada', () {
      final out = hin.dhrupadNotes(
        tala: hin.findTala('chautala')!,
        keyRoot: 0,
        scaleName: scale,
        startCol: 0,
        stepsPerMatra: 4,
        cycles: 1,
      );
      expect(out.length, 6);
      expect(out.first.pitch, 48);
      expect(out.last.pitch, 48);
    });

    test('kheyal, tarana, tappa and thumri stay in range', () {
      final tala = hin.findTala('tritala')!;
      final kheyal = hin.kheyalNotes(
        tala: tala,
        keyRoot: 0,
        scaleName: scale,
        startCol: 0,
        stepsPerMatra: 4,
      );
      final tarana = hin.taranaNotes(
        tala: tala,
        keyRoot: 0,
        scaleName: scale,
        startCol: 0,
        stepsPerMatra: 4,
      );
      final tappa = hin.tappaNotes(
        keyRoot: 0,
        scaleName: scale,
        startCol: 0,
        stepsPerBar: 16,
        stepsPerBeat: 4,
        bars: 1,
      );
      final thumri = hin.thumriNotes(
        tala: hin.findTala('dadra')!,
        keyRoot: 0,
        scaleName: scale,
        startCol: 0,
        stepsPerMatra: 4,
      );
      for (final out in [kheyal, tarana, tappa, thumri]) {
        expect(out, isNotEmpty);
        for (final n in out) {
          expect(n.pitch, inInclusiveRange(0, 127));
          expect(n.len, greaterThan(0));
        }
      }
    });
  });

  group('scale presets', () {
    const names = [
      'Primary 1',
      'Primary 2',
      'Primary 3',
      'Primary 4',
      'Primary 5',
      'Secondary 1',
      'Secondary 2',
      'Secondary 3',
      'Secondary 4',
      'Secondary 5',
      'Chromatic A1',
      'Chromatic A2',
      'Chromatic A3',
      'Chromatic A4',
      'Chromatic A5',
      'Chromatic B1',
      'Chromatic B2',
      'Chromatic B3',
      'Chromatic B4',
      'Chromatic B5',
    ];

    test('all twenty Sa-Pa-tonic scales are selectable', () {
      for (final name in names) {
        final degrees = mt.scales[name];
        expect(degrees, isNotNull, reason: name);
        expect(degrees!.length, 7, reason: name);
        expect(degrees.first, 0, reason: name);
        expect(degrees.last, lessThan(12), reason: name);
        for (var i = 1; i < degrees.length; i++) {
          expect(degrees[i], greaterThan(degrees[i - 1]), reason: name);
        }
      }
    });
  });
}
