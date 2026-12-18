import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sridaw/main.dart';

void main() {
  testWidgets('Ctrl+E opens the music21 code tab and can export all tracks', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyE);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.byKey(const Key('code-root')), findsOneWidget);
    expect(find.byKey(const Key('code-text')), findsOneWidget);
    expect(find.byKey(const Key('code-copy')), findsOneWidget);
    expect(find.byKey(const Key('code-reload')), findsOneWidget);

    var text = tester
        .widget<TextField>(find.byKey(const Key('code-text')))
        .controller!
        .text;
    expect(text, contains('from music21 import'));
    expect(text, contains('# tracks: active only'));

    await tester.tap(find.byKey(const Key('code-scope-all')));
    await tester.pump();
    text = tester
        .widget<TextField>(find.byKey(const Key('code-text')))
        .controller!
        .text;
    expect(text, contains('# tracks: all'));
  });

  testWidgets('code tab is editable and flags syntax errors', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    final field = find.byKey(const Key('code-text'));

    await tester.enterText(
      field,
      "from music21 import stream\n"
      "score = stream.Score()\n"
      "add_note(part_1, 0, 'H9', 1, 100)\n",
    );
    await tester.pump();
    expect(find.byKey(const Key('code-error')), findsOneWidget);
  });

  testWidgets('valid code edits update the piano roll', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    final field = find.byKey(const Key('code-text'));
    await tester.enterText(
      field,
      "from music21 import stream\n"
      "score = stream.Score()\n"
      "add_note(part_1, 1, 'C4', 2, 100)\n",
    );
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byKey(const Key('code-reload')));
    await tester.pump();
    final text = tester.widget<TextField>(field).controller!.text;
    expect(text, contains("add_note(part_1, 1, 'C4', 2, 100)"));
  });
}
