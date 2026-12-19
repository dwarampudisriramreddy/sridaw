import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sridaw/main.dart';
import 'package:sridaw/render/piano_roll_view.dart';

void main() {
  testWidgets('probe', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;
    expect(project.track.instrument, 0);

    await tester.tap(find.byKey(const Key('instrument-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    print('after open: INSTRUMENT=${find.text('INSTRUMENT').evaluate().length}');

    await tester.enterText(find.byType(TextField), 'square');
    await tester.pump();
    final row = find.byKey(const Key('inst-80'));
    print('row=${row.evaluate().length}');

    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    print('instrument=${project.track.instrument}');
    print('lead text=${find.text('Lead 1 (square)').evaluate().length}');
    print('status=${find.text('inst Lead 1 (square) (program 81)').evaluate().length}');
  });
}
