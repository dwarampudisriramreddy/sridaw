import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sridaw/model/project.dart';
import 'package:sridaw/render/raga_guide_panel.dart';
import 'package:sridaw/theory/raga_data.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('guide selects by mode and previews/inserts a phrase', (
    tester,
  ) async {
    final previews = <List<Note>>[];
    final inserts = <(List<Note>, String)>[];
    Raga? active;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: RagaGuidePanel(
            initialKeyRoot: 0,
            stepsPerBeat: 4,
            accent: const Color(0xFF8FB0C0),
            onPreview: previews.add,
            onInsert: (notes, label) => inserts.add((notes, label)),
            onActiveChanged: (raga) => active = raga,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1. Kedara'), findsOneWidget);
    expect(active?.name, 'Kedara');

    await tester.tap(find.byKey(const Key('raga-key-D')));
    await tester.pumpAndSettle();

    final preview = find.byKey(const Key('raga-preview-0'));
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.tap(preview);
    await tester.pump();
    expect(previews, isNotEmpty);
    expect(previews.last.first.pitch, 62);

    final insert = find.byKey(const Key('raga-insert-0'));
    await tester.ensureVisible(insert);
    await tester.pumpAndSettle();
    await tester.tap(insert);
    await tester.pump();
    expect(inserts, isNotEmpty);
    expect(inserts.last.$1, isNotEmpty);
    expect(inserts.last.$2, contains('Kedara'));

    await tester.tap(find.byKey(const Key('raga-mode-2')));
    await tester.pumpAndSettle();
    expect(active?.mode, 2);
    expect(active?.isPrimary, isTrue);

    await tester.tap(find.byKey(const Key('raga-mode-other')));
    await tester.pumpAndSettle();
    final other = secondaryAndChromaticRagas.first;
    expect(active?.name, other.name);
    await tester.tap(find.byKey(Key('raga-item-${other.number}')));
    await tester.pumpAndSettle();
    expect(active?.name, other.name);
  });
}
