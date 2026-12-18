import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sridaw/main.dart';

void main() {
  testWidgets('Ctrl+0 opens the lyrics tab with live classification', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit0);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit0);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.byKey(const Key('lyrics-field')), findsOneWidget);
    expect(find.byKey(const Key('lyrics-line-0')), findsOneWidget);
    expect(find.text('DECLARATIVE'), findsWidgets);
    expect(find.text('YES/NO QUESTION'), findsOneWidget);
  });
}
