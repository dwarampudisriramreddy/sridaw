import 'package:flutter_test/flutter_test.dart';
import 'package:sridaw/theory/lyrics_intonation.dart';

void main() {
  test('dump', () {
    for (final text in ['beautiful morning', 'little table', 'teacher running', 'singing forever']) {
      final plan = analyzeLyrics(text);
      final labels = <String>[];
      for (final line in plan.lines) {
        for (var i = 0; i < line.syllables.length; i++) {
          final s = line.syllables[i];
          final cont = i + 1 < line.syllables.length &&
              line.syllables[i + 1].wordIndex == s.wordIndex;
          labels.add(cont ? '${s.text}-' : s.text);
        }
      }
      // ignore: avoid_print
      print('$text -> ${labels.join(' | ')}');
    }
  });
}
