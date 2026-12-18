import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sridaw/input/daw_input.dart';
import 'package:sridaw/input/keymap.dart';

void main() {
  group('character keymap (soft keyboard path)', () {
    test('vim motions resolve to the same actions as hardware keys', () {
      expect(Keymap.resolveChar('h'), DawAction.moveLeft);
      expect(Keymap.resolveChar('j'), DawAction.moveDown);
      expect(Keymap.resolveChar('k'), DawAction.moveUp);
      expect(Keymap.resolveChar('l'), DawAction.moveRight);
      expect(Keymap.resolveChar('w'), DawAction.nextNote);
      expect(Keymap.resolveChar('B'), DawAction.prevNote);
    });

    test('v b n m mirror h j k l as bar/octave skips', () {
      expect(Keymap.resolveChar('v'), DawAction.moveBarLeft);
      expect(Keymap.resolveChar('b'), DawAction.moveOctaveDown);
      expect(Keymap.resolveChar('n'), DawAction.moveOctaveUp);
      expect(Keymap.resolveChar('m'), DawAction.moveBarRight);
    });

    test('o opens the clip; y/x/p/V are not char-bound (use selection buttons)', () {
      expect(Keymap.resolveChar('o'), DawAction.openClip);
      expect(Keymap.resolveChar('p'), isNull);
      expect(Keymap.resolveChar('P'), isNull);
      expect(Keymap.resolveChar('x'), isNull);
      expect(Keymap.resolveChar('y'), isNull);
      expect(Keymap.resolveChar('V'), isNull);
      expect(Keymap.resolveChar('G'), DawAction.gotoLastLine);
    });

    test('CTRL characters resolve to the same actions as hardware CTRL', () {
      expect(Keymap.resolveCtrlChar('a'), DawAction.selectAll);
      expect(Keymap.resolveCtrlChar('d'), DawAction.deleteSelection);
      expect(Keymap.resolveCtrlChar('z'), DawAction.undo);
      expect(Keymap.resolveCtrlChar('y'), DawAction.redo);
      expect(Keymap.resolveCtrlChar('r'), DawAction.redo);
      expect(Keymap.resolveCtrlChar('0'), DawAction.viewLyrics);
      expect(Keymap.resolveCtrlChar('2'), isNull);
      expect(Keymap.resolveCtrlChar('e'), DawAction.viewCode);
      expect(Keymap.resolveCtrlChar('4'), DawAction.viewMixer);
    });

    test('mode keys and command key resolve', () {
      expect(Keymap.resolveChar('i'), DawAction.drawToggle);
      expect(Keymap.resolveChar(':'), DawAction.enterCommand);
      expect(Keymap.resolveChar('u'), DawAction.undo);
      expect(Keymap.resolveChar('d'), DawAction.deleteSelection);
    });

    test('unbound characters return null', () {
      expect(Keymap.resolveChar('z'), isNull);
      expect(Keymap.resolveChar('#'), isNull);
    });

    test('Space + l resolves to moveLeft', () {
      expect(Keymap.resolveSpace(LogicalKeyboardKey.keyL), DawAction.moveLeft);
      expect(
        Keymap.resolveSpace(LogicalKeyboardKey.keyL, shift: true),
        DawAction.moveBeatLeft,
      );
      expect(Keymap.resolveSpaceChar('l'), DawAction.moveLeft);
      expect(Keymap.resolveSpaceChar('L'), DawAction.moveBeatLeft);
      expect(Keymap.resolveSpace(LogicalKeyboardKey.keyH), isNull);
    });
  });

  group('input mode labels', () {
    test('cover the spec modes', () {
      expect(InputMode.values.map((m) => m.label).toSet(), {
        'NORMAL',
        'INSERT',
        'DRAW',
        'ERASE',
        'COMMAND',
        'PIANO',
        'REPLACE',
      });
    });
  });
}
