import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sridaw/input/daw_input.dart';
import 'package:sridaw/model/project.dart';
import 'package:sridaw/render/lyrics_view.dart';
import 'package:sridaw/ui/daw_theme.dart';
import 'package:sridaw/ui/focus_manager.dart' as focus_mgr;

void main() {
  testWidgets('lyrics view classifies, previews, and inserts', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final controller = TextEditingController(
      text: 'Hold me now\nCan you hear me?',
    );
    addTearDown(controller.dispose);
    final manager = focus_mgr.FocusManager();
    final previews = <List<Note>>[];
    final inserts = <(List<Note>, String)>[];

    await tester.pumpWidget(
      focus_mgr.FocusManagerScope(
        manager: manager,
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: LyricsView(
              project: Project.demo(),
              view: ViewMode.lyrics,
              focusManager: manager,
              accent: DawTheme.accents.first,
              controller: controller,
              cursorStep: 0,
              onPreview: previews.add,
              onInsert: (notes, label) => inserts.add((notes, label)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('lyrics-field')), findsOneWidget);
    expect(find.byKey(const Key('lyrics-line-0')), findsOneWidget);
    expect(find.byKey(const Key('lyrics-line-1')), findsOneWidget);
    expect(find.text('YES/NO QUESTION'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lyrics-mode-natural')));
    await tester.pump();
    expect(find.text('NATURAL'), findsWidgets);

    await tester.tap(find.byKey(const Key('lyrics-preview')));
    await tester.pump();
    expect(previews, isNotEmpty);
    expect(previews.last, isNotEmpty);

    previews.clear();
    await tester.tap(find.byKey(const Key('lyrics-pitch-0-0')));
    await tester.pump();
    expect(previews, hasLength(1));
    expect(previews.single, hasLength(1));
    expect(previews.single.single.start, 0);

    await tester.tap(find.byKey(const Key('lyrics-insert')));
    await tester.pump();
    expect(inserts, isNotEmpty);
    expect(inserts.last.$2, contains('phrase'));
  });
}
