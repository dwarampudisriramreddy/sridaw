import 'package:flutter_test/flutter_test.dart';
import 'package:sridaw/music_theory.dart' as theory;
import 'package:sridaw/theory/raga_data.dart';
import 'package:sridaw/theory/raga_phrases.dart';

void main() {
  group('raga data', () {
    test('all 66 transcribed ragas load and 16-19 are absent', () {
      expect(allRagas.length, 66);
      expect(ragaByNumber(1)!.name, 'Kedara');
      expect(ragaByNumber(70)!.name, 'Paraja');
      for (var n = 16; n <= 19; n++) {
        expect(ragaByNumber(n), isNull);
      }
      expect(allRagas.every((r) => r.phrases.isNotEmpty), isTrue);
    });

    test('mode grouping separates primary from secondary/chromatic', () {
      final mode1 = primaryRagasForMode(1);
      expect(mode1, isNotEmpty);
      expect(mode1.every((r) => r.isPrimary && r.mode == 1), isTrue);
      final others = secondaryAndChromaticRagas;
      expect(others, isNotEmpty);
      expect(others.every((r) => !r.isPrimary), isTrue);
      expect(modeAmsaPairs[1], contains('Sa'));
    });

    test('search matches names and numbers', () {
      expect(searchRagas('kedara').map((r) => r.name), contains('Kedara'));
      expect(searchRagas('61').map((r) => r.number), contains(61));
    });

    test('every raga scale label maps to a known 12-TET scale', () {
      for (final raga in allRagas) {
        final name = ragaScaleName(raga.scale);
        expect(name, isNotNull, reason: '${raga.name}: ${raga.scale}');
        expect(
          theory.scales.containsKey(name),
          isTrue,
          reason: '${raga.name}: $name not in scales',
        );
      }
    });
  });

  group('phrase parsing', () {
    test('western tokens become pitch classes and flags', () {
      final p = parseWesternPhrase('G (A G) E E♭ D [C¹]');
      expect(p.notes.map((n) => n.pc), [7, 9, 7, 4, 3, 2, 0]);
      expect(p.notes[1].optional, isTrue);
      expect(p.notes[6].bracketed, isTrue);
      expect(p.notes[6].octave, 1);
    });

    test('swara fallback understands sub/superscript octaves', () {
      final p = parseSwaraPhrase('Sa [Da₁] Pa¹');
      expect(p.notes.map((n) => n.pc), [0, 9, 7]);
      expect(p.notes[1].octave, -1);
      expect(p.notes[2].octave, 1);
    });
  });

  group('phrase compilation', () {
    final kedara = ragaByNumber(1)!;

    test('western pitches at Sa keep the upper Sa from the swaras', () {
      final notes = compilePhrase(
        kedara.phrases[2],
        keyRoot: 0,
        startCol: 0,
        stepsPerBeat: 4,
      );
      expect(notes.map((n) => n.pitch), [67, 69, 72]);
      expect(notes.first.start, 0);
    });

    test('key root transposes and start column offsets notes', () {
      final notes = compilePhrase(
        kedara.phrases[2],
        keyRoot: 2,
        startCol: 8,
        stepsPerBeat: 4,
      );
      expect(notes.map((n) => n.pitch), [69, 71, 74]);
      expect(notes.first.start, 8);
    });

    test('nyasa tana holds the final note for two beats', () {
      final nyasa = kedara.phrases.firstWhere(
        (p) => p.role == PhraseRole.nyasaTana,
      );
      final notes = compilePhrase(
        nyasa,
        keyRoot: 0,
        startCol: 0,
        stepsPerBeat: 4,
      );
      expect(notes.last.len, 8);
    });
  });

  group('Sargam and Western intervals', () {
    test('relative degree names, numbers and intervals', () {
      expect(theory.sargamForPc(0, 0), 'Sa');
      expect(theory.sargamForPc(4, 0), 'Ga');
      expect(theory.intervalForPc(4, 0), 'M3');
      expect(theory.intervalForPc(7, 0), 'P5');
      expect(theory.degreeNumbers[4], '3');
      expect(theory.degreeNumbers.length, 12);
    });

    test('transposes from the given Sa', () {
      expect(theory.sargamForPc(6, 2), 'Ga');
      expect(theory.intervalForPc(9, 2), 'P5');
      expect(theory.sargamForPc(3, 2), 'Re\u266d');
    });
  });

  group('highlight fields', () {
    test('pcsFromField handles Hindustani and bracketed names', () {
      expect(pcsFromField('Sa and Pa.'), {0, 7});
      expect(pcsFromField('Sa [Da₁]'), {0, 9});
      expect(pcsFromField(''), isEmpty);
      expect(pcsFromField(null), isEmpty);
    });
  });
}
