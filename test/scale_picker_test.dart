import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sridaw/main.dart';
import 'package:sridaw/render/piano_roll_view.dart';
import 'package:sridaw/render/scale_picker.dart';
import 'package:sridaw/theory/raga_data.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('mode lists its ragas and raga selection shows info', (
    tester,
  ) async {
    Raga? raga;
    (int, String, bool)? changed;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Center(
            child: ScalePicker(
              activeRoot: 0,
              activeScale: 'Major',
              keysOnly: false,
              activeRagaNumber: null,
              accent: const Color(0xFF8FB0C0),
              onChanged: (root, scale, keysOnly) =>
                  changed = (root, scale, keysOnly),
              onRagaChanged: (value) => raga = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('scale-raga-1')), findsOneWidget);
    expect(find.text('I / Ionian'), findsOneWidget);

    final dorian = find.byKey(const Key('scale-mode-2'));
    await tester.ensureVisible(dorian);
    await tester.pumpAndSettle();
    await tester.tap(dorian);
    await tester.pump();

    expect(changed?.$2, 'Dorian');
    expect(raga, isNull);
    expect(find.byKey(const Key('scale-raga-1')), findsNothing);

    final megha = find.byKey(const Key('scale-raga-14'));
    await tester.ensureVisible(megha);
    await tester.pumpAndSettle();
    await tester.tap(megha);
    await tester.pump();

    expect(raga?.name, 'Megha');
    expect(changed?.$2, 'Dorian');
    expect(find.byKey(const Key('scale-raga-info')), findsOneWidget);
    expect(find.text('14. Megha'), findsWidgets);

    final ionian = find.byKey(const Key('scale-mode-1'));
    await tester.ensureVisible(ionian);
    await tester.pumpAndSettle();
    await tester.tap(ionian);
    await tester.pump();

    expect(changed?.$2, 'Major');
    expect(raga, isNull);
  });

  testWidgets('the app applies a raga from key & scale', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await tester.tap(find.byKey(const Key('scale-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    final dorian = find.byKey(const Key('scale-mode-2'));
    await tester.ensureVisible(dorian);
    await tester.pumpAndSettle();
    await tester.tap(dorian);
    await tester.pump();

    final megha = find.byKey(const Key('scale-raga-14'));
    await tester.ensureVisible(megha);
    await tester.pumpAndSettle();
    await tester.tap(megha);
    await tester.pump();

    expect(painter().scene.project.scaleName, 'Dorian');
    expect(painter().scene.project.scaleRoot, 0);

    await tester.tap(find.byKey(const Key('scale-done')));
    await tester.pump();
    expect(find.text('C Megha'), findsOneWidget);
  });
}
