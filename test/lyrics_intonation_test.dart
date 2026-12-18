import 'package:flutter_test/flutter_test.dart';
import 'package:sridaw/model/project.dart';
import 'package:sridaw/theory/lyrics_intonation.dart';

void main() {
  test('classifies question, focus, and contour', () {
    final plan = analyzeLyrics('Can you hear me call your name?');
    expect(plan.lines, hasLength(1));
    final p = plan.lines.single.profile;
    expect(p.sentence, SentenceFunction.yesNoQuestion);
    expect(p.contour, PitchContour.rising);
    expect(p.intention, ConversationalIntention.request);
    expect(p.focusWord.toLowerCase(), 'name');
    expect(p.tobi, isNotEmpty);
    expect(plan.notes, isNotEmpty);
  });

  test('detects contrastive focus and falling statement', () {
    final plan = analyzeLyrics('I did not take your coat.');
    final p = plan.lines.single.profile;
    expect(p.sentence, SentenceFunction.declarative);
    expect(p.contour, PitchContour.falling);
    expect(p.information, InformationStructure.contrastiveFocus);
    expect(p.focusWord.toLowerCase(), 'take');
  });

  test('musical mode is wider or equal to natural for same line', () {
    final natural = analyzeLyrics(
      'Morning light is on the water',
      mode: LyricsRenderMode.natural,
    );
    final musical = analyzeLyrics(
      'Morning light is on the water',
      mode: LyricsRenderMode.musical,
    );
    int range(List<Note> notes) {
      final pitches = notes.map((n) => n.pitch).toList();
      pitches.sort();
      return pitches.last - pitches.first;
    }

    expect(musical.notes.length, natural.notes.length);
    expect(range(musical.notes), greaterThanOrEqualTo(range(natural.notes)));
  });

  test('splits words into syllables and annotates notes with hyphens', () {
    final plan = analyzeLyrics('beautiful morning');
    final labels = [
      for (final line in plan.lines)
        for (var i = 0; i < line.syllables.length; i++)
          i + 1 < line.syllables.length &&
                  line.syllables[i + 1].wordIndex == line.syllables[i].wordIndex
              ? '${line.syllables[i].text}-'
              : line.syllables[i].text,
    ];
    expect(labels, ['beau-', 'ti-', 'ful', 'mor-', 'ning']);

    final annotated = plan.annotatedNotes;
    expect(annotated.map((n) => n.lyric), ['beau', 'ti', 'ful', 'mor', 'ning']);
    expect(annotated.map((n) => n.lyricContinues), [true, true, false, true, false]);
  });

  test('parses manual hyphen syllables for note assignment', () {
    final parts = parseLyricSyllables('beau-ti-ful morning', divideWords: false);
    expect(parts.map((p) => p.text), ['beau', 'ti', 'ful', 'morning']);
    expect(parts.map((p) => p.continues), [true, true, false, false]);
  });
}
