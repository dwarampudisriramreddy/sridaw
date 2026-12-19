import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:sridaw/core/app_log.dart';
import 'package:sridaw/input/daw_input.dart';
import 'package:sridaw/input/keyboard_controller.dart';
import 'package:sridaw/main.dart';
import 'package:sridaw/model/gm_instruments.dart';
import 'package:sridaw/model/project.dart';
import 'package:sridaw/model/project_io.dart';
import 'package:sridaw/model/project_store.dart';
import 'package:sridaw/render/arrangement_view.dart';
import 'package:sridaw/render/automation_view.dart';
import 'package:sridaw/render/browser_view.dart';
import 'package:sridaw/render/piano_roll_view.dart';
import 'package:sridaw/render/roll_layout.dart';
import 'package:sridaw/render/track_rail.dart';
import 'package:sridaw/ui/daw_theme.dart';

class _MemoryProjectStore extends ProjectStore {
  final Map<String, Project> projects = {};
  final Map<String, Uint8List> exports = {};

  @override
  Future<Directory> projectsDirectory() async =>
      Directory('/memory/sridaw/projects');

  @override
  Future<Directory> exportsDirectory() async =>
      Directory('/memory/sridaw/exports');

  @override
  Future<String> exportBytes(
    String name,
    String extension,
    Uint8List bytes,
  ) async {
    final fileName = ProjectStore.exportFileNameFor(name, extension);
    exports[fileName] = bytes;
    return '/memory/sridaw/exports/$fileName';
  }

  @override
  Future<String> save(Project project, {String? name}) async {
    final projectName = ProjectStore.projectNameFor(
      name == null || name.trim().isEmpty ? project.name : name,
    );
    project.name = projectName;
    projects[projectName] = ProjectIO.fromJson(ProjectIO.toJson(project));
    return '/memory/sridaw/projects/${ProjectStore.fileNameFor(projectName)}';
  }

  @override
  Future<Project> load(String name) async {
    final projectName = ProjectStore.projectNameFor(name);
    final saved = projects[projectName];
    if (saved == null) {
      throw ProjectStoreException('no saved project named "$projectName"');
    }
    return ProjectIO.fromJson(ProjectIO.toJson(saved));
  }

  @override
  Future<List<SavedProject>> list() async => projects.keys
      .map(
        (name) => SavedProject(
          name: name,
          path: '/memory/sridaw/projects/${ProjectStore.fileNameFor(name)}',
          modified: DateTime(2026),
        ),
      )
      .toList();
}

void main() {
  // Keep the tests hermetic: no network font fetching (which schedules timers
  // that outlive the widget tree).
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('pixel shell builds and the pointer moves with h/l', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    expect(rollFinder, findsOneWidget);

    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    expect(painter().scene.pointer.col, 0);
    expect(painter().scene.mode.label, 'NORMAL');

    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(painter().scene.pointer.col, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    expect(painter().scene.pointer.pitch, 59);

    // 'i' enters DRAW mode.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(painter().scene.mode.label, 'DRAW');

    // Escape returns to NORMAL.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(painter().scene.mode.label, 'NORMAL');

    // Vim counts and the live showcmd: `8` then `l`.
    await tester.sendKeyEvent(LogicalKeyboardKey.digit8);
    await tester.pump();
    expect(painter().scene.showCmd, '8');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(painter().scene.showCmd, '8l');
  });

  testWidgets('SCALE button switches the roll to scale-only rows', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    PianoRollPainter painter() =>
        tester
                .widget<CustomPaint>(
                  find.byWidgetPredicate(
                    (w) => w is CustomPaint && w.painter is PianoRollPainter,
                  ),
                )
                .painter!
            as PianoRollPainter;

    expect(painter().scene.layout.scaleOnly, isFalse);
    await tester.tap(find.byKey(const Key('scale-mode-chip')));
    await tester.pump();
    expect(painter().scene.layout.scaleOnly, isTrue);
    await tester.tap(find.byKey(const Key('scale-mode-chip')));
    await tester.pump();
    expect(painter().scene.layout.scaleOnly, isFalse);
  });

  testWidgets('track rail selects, adds, mutes, and solos tracks', (
    tester,
  ) async {
    final project = Project.demo();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TrackRail(
              project: project,
              activeTrack: project.activeTrack,
              accent: DawTheme.accents.first.accent,
              onTrackTap: (i) => setState(() => project.activeTrack = i),
              onMuteTap: (i) => setState(
                () => project.tracks[i].mute = !project.tracks[i].mute,
              ),
              onSoloTap: (i) => setState(
                () => project.tracks[i].solo = !project.tracks[i].solo,
              ),
              onAddTrack: () => setState(() {
                project.tracks.add(
                  Track(name: 'Track ${project.tracks.length + 1}'),
                );
                project.activeTrack = project.tracks.length - 1;
              }),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('track-tile-0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-track')));
    await tester.pump();
    expect(project.tracks, hasLength(2));
    expect(project.activeTrack, 1);
    expect(find.byKey(const Key('track-tile-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('track-tile-0')));
    await tester.pump();
    expect(project.activeTrack, 0);

    await tester.tap(find.byKey(const Key('track-mute-0')));
    await tester.pump();
    expect(project.tracks[0].mute, isTrue);
    await tester.tap(find.byKey(const Key('track-solo-0')));
    await tester.pump();
    expect(project.tracks[0].solo, isTrue);
  });

  testWidgets('draw seeds a note and h/j/k/l extends it', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    // Step to an empty pitch and enter DRAW; a 1-step note is seeded.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();

    int len() => project.track.notes
        .firstWhere((n) => n.pitch == 61 && n.start == 0)
        .len;
    expect(len(), 1);

    // Each horizontal move extends the same note by one cell.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(len(), 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(len(), 3);
  });

  testWidgets('CTRL on an empty cell starts a rectangle box select', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    // Move off the home row first; the grid starts empty.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(painter().scene.mode.label, 'NORMAL');
    expect(painter().scene.boxAnchor, isNotNull);

    // Extend the box, then CTRL grabs whatever it covered.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(painter().scene.pointer.col, 1);
    expect(painter().scene.boxAnchor!.col, 0);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('CTRL box select deletes every note in the box with d or x', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    Future<void> ctrlTap() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    project.track.notes.addAll([
      Note(pitch: 60, start: 0, len: 1, vel: 100),
      Note(pitch: 61, start: 0, len: 1, vel: 100),
    ]);

    // Move above the notes, start a box, then pull it back down over both.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    await ctrlTap();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();

    expect(project.selection, hasLength(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    expect(project.track.notes, isEmpty);
    expect(painter().scene.boxAnchor, isNull);

    project.track.notes.addAll([
      Note(pitch: 60, start: 0, len: 1, vel: 100),
      Note(pitch: 61, start: 0, len: 1, vel: 100),
    ]);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    await ctrlTap();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();

    expect(project.selection, hasLength(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await tester.pump();
    expect(project.track.notes, isEmpty);
    expect(painter().scene.boxAnchor, isNull);
  });

  const charKeys = <String, LogicalKeyboardKey>{
    ' ': LogicalKeyboardKey.space,
    'a': LogicalKeyboardKey.keyA,
    'b': LogicalKeyboardKey.keyB,
    'c': LogicalKeyboardKey.keyC,
    'd': LogicalKeyboardKey.keyD,
    'e': LogicalKeyboardKey.keyE,
    'f': LogicalKeyboardKey.keyF,
    'g': LogicalKeyboardKey.keyG,
    'h': LogicalKeyboardKey.keyH,
    'i': LogicalKeyboardKey.keyI,
    'j': LogicalKeyboardKey.keyJ,
    'k': LogicalKeyboardKey.keyK,
    'l': LogicalKeyboardKey.keyL,
    'm': LogicalKeyboardKey.keyM,
    'n': LogicalKeyboardKey.keyN,
    'o': LogicalKeyboardKey.keyO,
    'p': LogicalKeyboardKey.keyP,
    'q': LogicalKeyboardKey.keyQ,
    'r': LogicalKeyboardKey.keyR,
    's': LogicalKeyboardKey.keyS,
    't': LogicalKeyboardKey.keyT,
    'u': LogicalKeyboardKey.keyU,
    'v': LogicalKeyboardKey.keyV,
    'w': LogicalKeyboardKey.keyW,
    'x': LogicalKeyboardKey.keyX,
    'y': LogicalKeyboardKey.keyY,
    'z': LogicalKeyboardKey.keyZ,
    '-': LogicalKeyboardKey.minus,
    '_': LogicalKeyboardKey.minus,
    ',': LogicalKeyboardKey.comma,
    '.': LogicalKeyboardKey.period,
    '=': LogicalKeyboardKey.equal,
    '0': LogicalKeyboardKey.digit0,
    '1': LogicalKeyboardKey.digit1,
    '2': LogicalKeyboardKey.digit2,
    '3': LogicalKeyboardKey.digit3,
    '4': LogicalKeyboardKey.digit4,
    '5': LogicalKeyboardKey.digit5,
    '6': LogicalKeyboardKey.digit6,
    '7': LogicalKeyboardKey.digit7,
    '8': LogicalKeyboardKey.digit8,
    '9': LogicalKeyboardKey.digit9,
  };

  Future<void> runCommand(WidgetTester tester, String body) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.semicolon, character: ':');
    await tester.pump();
    for (final ch in body.split('')) {
      final key = charKeys[ch];
      if (key == null) continue;
      await tester.sendKeyDownEvent(key, character: ch);
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();
  }

  Future<void> goToArrangement(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit3);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit3);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
  }

  testWidgets('arrangement i creates a clip and d deletes it', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    await goToArrangement(tester);

    expect(find.byType(ArrangementView), findsOneWidget);
    final tracks = tester
        .widget<ArrangementView>(find.byType(ArrangementView))
        .tracks;

    // Move to an empty track (index 3).
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyJ);
      await tester.pump();
    }
    expect(tracks[3].clips, isEmpty);

    // `i` inserts a clip at the cursor.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyI, character: 'i');
    await tester.pump();
    expect(tracks[3].clips, hasLength(1));

    // `d` deletes the clip under the cursor when nothing is selected.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD, character: 'd');
    await tester.pump();
    expect(tracks[3].clips, isEmpty);
  });

  testWidgets('arrangement CTRL box-selects clips and d deletes them', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    await goToArrangement(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyI, character: 'i');
    await tester.pump();

    final tracks = tester
        .widget<ArrangementView>(find.byType(ArrangementView))
        .tracks;
    final before = tracks[0].clips.length;

    // CTRL tap starts a box selection anchored at track 0 / step 0.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    // Extend the box so it covers the first clip, then end the selection.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(tracks[0].clips.where((c) => c.selected), isNotEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD, character: 'd');
    await tester.pump();
    expect(tracks[0].clips.length, lessThan(before));
  });

  testWidgets('arrangement i makes a 1-step clip and o toggles its roll', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    await goToArrangement(tester);

    final tracks = tester
        .widget<ArrangementView>(find.byType(ArrangementView))
        .tracks;

    // Move to an empty track (index 3).
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyJ);
      await tester.pump();
    }
    expect(tracks[3].clips, isEmpty);

    // `i` inserts a clip sized to the target track's notes.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyI, character: 'i');
    await tester.pump();
    expect(tracks[3].clips, hasLength(1));
    expect(tracks[3].clips.first.length, greaterThanOrEqualTo(1));

    // `o` opens the clip in the piano roll.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyO, character: 'o');
    await tester.pump();
    expect(find.byType(ArrangementView), findsNothing);

    // `o` again returns to the arrangement.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyO, character: 'o');
    await tester.pump();
    expect(find.byType(ArrangementView), findsOneWidget);
  });

  testWidgets('the :scale command sets the project key', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(tester, 'scale d minor');
    expect(painter().scene.project.scaleRoot, 2);
    expect(painter().scene.project.scaleName, 'Natural Minor');

    // Tapping the chip changes root, scale, and row mode in one place.
    await tester.tap(find.byKey(const Key('scale-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('KEY & SCALE'), findsOneWidget);
    await tester.tap(find.byKey(const Key('scale-root-C')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('scale-mode-1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('scale-keys-toggle')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('scale-done')));
    await tester.pump();

    expect(painter().scene.project.scaleRoot, 0);
    expect(painter().scene.project.scaleName, 'Major');
    expect(painter().scene.layout.scaleOnly, isTrue);
  });

  testWidgets('scale keys mode shows only scale rows and moves by degree', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(tester, 'scale c major');
    await runCommand(tester, 'scale keys on');

    final layout = painter().scene.layout;
    expect(layout.scaleOnly, isTrue);
    expect(layout.visiblePitches, isNotEmpty);
    expect(
      layout.visiblePitches.every(
        (p) => const {0, 2, 4, 5, 7, 9, 11}.contains(((p % 12) + 12) % 12),
      ),
      isTrue,
    );
    // C#4 is chromatic and therefore has no row in C major.
    expect(layout.isPitchVisible(61), isFalse);
    expect(painter().scene.pointer.pitch, 60);

    // k/j step to the next scale degree, not the next semitone.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(painter().scene.pointer.pitch, 62);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    expect(painter().scene.pointer.pitch, 60);

    await runCommand(tester, 'scale keys off');
    expect(painter().scene.layout.scaleOnly, isFalse);
    expect(painter().scene.layout.isPitchVisible(61), isTrue);
  });

  testWidgets('the :chord command harmonises the note under the cursor', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    // The chord is built at the cursor (C4, col 0) on the empty grid.
    await runCommand(tester, 'chord major');
    final notes = painter().scene.project.track.notes;
    expect(notes.where((n) => n.pitch == 64 && n.start == 0), hasLength(1));
    expect(notes.where((n) => n.pitch == 67 && n.start == 0), hasLength(1));
  });

  testWidgets('theory commands lay down progressions, bass and beats', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(tester, 'prog pop');
    var notes = painter().scene.project.track.notes;
    for (final start in [16, 32, 48]) {
      expect(
        notes.where((n) => n.start == start),
        isNotEmpty,
        reason: 'bar at step $start',
      );
    }

    await runCommand(tester, 'bass');
    notes = painter().scene.project.track.notes;
    expect(notes.where((n) => n.pitch < 48), isNotEmpty);

    await runCommand(tester, 'beat b001');
    notes = painter().scene.project.track.notes;
    expect(notes.where((n) => n.pitch == 36), isNotEmpty);
    expect(painter().scene.project.totalBars, greaterThanOrEqualTo(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('s enters strum mode and creates strummed chords', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(painter().scene.mode.label, 'COMMAND');

    for (final ch in 'i v iv d-du-udu'.split('')) {
      await tester.sendKeyDownEvent(
        ch == ' ' ? LogicalKeyboardKey.space : charKeys[ch]!,
        character: ch,
      );
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    final notes = painter().scene.project.track.notes;
    for (final bar in [0, 16, 32]) {
      expect(
        notes.where((n) => n.start == bar),
        isNotEmpty,
        reason: 'downstroke in bar at $bar',
      );
      expect(
        notes.where((n) => n.start == bar + 2),
        isEmpty,
        reason: 'rest in bar at $bar',
      );
      expect(
        notes.where((n) => n.start == bar + 6),
        isNotEmpty,
        reason: 'upstroke in bar at $bar',
      );
    }
    expect(painter().scene.mode.label, 'NORMAL');
  });

  testWidgets('strum command handles a spaced progression and mixed pattern', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(tester, 'strum i vi v d-dxu-du');

    final notes = painter().scene.project.track.notes;
    expect(notes, isNotEmpty);
    for (final bar in [0, 16, 32]) {
      expect(
        notes.where((n) => n.start == bar),
        isNotEmpty,
        reason: 'downstroke in bar at $bar',
      );
      expect(
        notes.where((n) => n.start == bar + 2),
        isEmpty,
        reason: 'rest in bar at $bar',
      );
    }
  });

  testWidgets('strum command flags configure the generated hits', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(
      tester,
      'strum i up=3 uvel=70 dvel=110 gate=.5 mute=2 grid=16 d---u---x',
    );

    final notes = painter().scene.project.track.notes;
    final down = notes.where((n) => n.start == 0);
    expect(down, hasLength(3));
    expect(down.every((n) => n.vel == 110 && n.len == 4), isTrue);

    final up = notes.where((n) => n.start == 7);
    expect(up, hasLength(3));
    expect(up.every((n) => n.vel == 70 && n.len == 4), isTrue);

    final muted = notes.where((n) => n.start == 14);
    expect(muted, hasLength(3));
    expect(muted.every((n) => n.vel == 60 && n.len == 2), isTrue);
  });

  testWidgets('strum grid flag after the pattern applies to each bar', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(tester, 'strum i,v d-d-d-d grid=8');

    final notes = painter().scene.project.track.notes;
    for (final bar in [0, 16]) {
      final starts =
          notes
              .where((n) => n.start >= bar && n.start < bar + 16)
              .map((n) => n.start - bar)
              .toSet()
              .toList()
            ..sort();
      expect(starts, [0, 4, 8, 12], reason: 'bar at $bar');
      for (final start in starts) {
        expect(notes.where((n) => n.start == bar + start), hasLength(3));
      }
    }
  });

  testWidgets('strum triplet grid command uses triplet slots', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(tester, 'strum i d-d grid=triplet');

    final notes = painter().scene.project.track.notes;
    final starts = notes.map((n) => n.start).toSet().toList()..sort();
    expect(starts, [0, 11]);
  });

  testWidgets('ctrl+a selects every note and x cuts them', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    // The demo project starts empty, so lay a chord down first.
    await runCommand(tester, 'chord major');
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(project.selection.length, project.track.notes.length);

    // A single note under the cursor is cut into the yank buffer.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    final note = project.noteAt(60, 0)!;
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await tester.pump();
    expect(project.track.notes.contains(note), isFalse);
    expect(project.selection, isEmpty);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(project.noteAt(60, 1), isNotNull);
  });

  testWidgets('ctrl+a then d deletes the selection', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    await runCommand(tester, 'chord major');
    await tester.pump();
    expect(project.track.notes, isNotEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(project.selection.length, project.track.notes.length);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    expect(project.track.notes, isEmpty);
    expect(project.selection, isEmpty);
  });

  testWidgets('ctrl+z undoes and ctrl+y redoes', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    await runCommand(tester, 'chord major');
    await tester.pump();
    final count = project.track.notes.length;
    expect(count, greaterThan(0));

    Future<void> ctrlKey(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.sendKeyDownEvent(key);
      await tester.pump();
      await tester.sendKeyUpEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    await ctrlKey(LogicalKeyboardKey.keyZ);
    expect(project.track.notes.length, lessThan(count));

    await ctrlKey(LogicalKeyboardKey.keyY);
    expect(project.track.notes, hasLength(count));
  });

  testWidgets('CTRL tap then a selects all notes', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    await runCommand(tester, 'chord major');
    await tester.pump();
    expect(project.track.notes, isNotEmpty);

    // CTRL as a separate tap, then `a` as IME text (Gboard-style).
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    tester.testTextInput.enterText('a');
    await tester.pump();

    expect(project.selection.length, project.track.notes.length);

    // A following Ctrl-tap + z still reaches undo.
    final beforeUndo = project.track.notes.length;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    tester.testTextInput.enterText('z');
    await tester.pump();
    expect(project.track.notes.length, lessThan(beforeUndo));
  });

  testWidgets('v b n m skip one bar / one octave', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    final bar = painter().scene.project.stepsPerBar;

    // Start one bar in so the leftward motion has room.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    final scene = painter().scene;
    final startCol = scene.pointer.col;
    final startPitch = scene.pointer.pitch;

    // v b n m mirror h j k l: bar left, octave down, octave up, bar right.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.pump();
    expect(painter().scene.pointer.col, startCol - bar);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(painter().scene.pointer.col, startCol);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pump();
    expect(painter().scene.pointer.pitch, startPitch + 12);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pump();
    expect(painter().scene.pointer.pitch, startPitch);
  });

  testWidgets('sticky CTRL + a selects all and + d deletes', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    await runCommand(tester, 'chord major');
    await tester.pump();

    await tester.longPress(find.text('CTRL').last);
    await tester.pump();
    tester.testTextInput.enterText('a');
    await tester.pump();
    expect(project.selection.length, project.track.notes.length);

    await tester.longPress(find.text('CTRL').last);
    await tester.pump();
    tester.testTextInput.enterText('d');
    await tester.pump();
    expect(project.track.notes, isEmpty);
    expect(project.selection, isEmpty);
  });

  testWidgets('d on an empty cell toggles erase mode', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    // Land on empty space, then arm erase mode.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    expect(painter().scene.mode.label, 'ERASE');

    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    expect(painter().scene.mode.label, 'NORMAL');
  });

  testWidgets('c then m builds a minor chord on the note', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    // Arm chord mode with 'c', then choose minor with 'm'.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC, character: 'c');
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyM, character: 'm');
    await tester.pump();

    final notes = painter().scene.project.track.notes;
    expect(notes.where((n) => n.pitch == 63 && n.start == 0), hasLength(1));
    expect(notes.where((n) => n.pitch == 67 && n.start == 0), hasLength(1));
  });

  testWidgets('i on a selection cycles the note value (4 -> 8 steps)', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    // The demo song no longer writes notes for you: put a 1/4 note on the
    // home cell so there is something for CTRL to grab.
    painter().scene.project.track.notes.add(
      Note(pitch: 60, start: 0, len: 4, vel: 100),
    );

    // CTRL-tap grabs the note under the cursor (C4, len 4 = 1/4 note).
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyI, character: 'i');
    await tester.pump();

    expect(painter().scene.project.noteAt(60, 0)!.len, 8);
  });

  testWidgets('] lengthens the note under the cursor', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    // The grid starts empty: drop the note this test lengthens.
    painter().scene.project.track.notes.add(
      Note(pitch: 60, start: 0, len: 4, vel: 100),
    );
    final before = painter().scene.project.noteAt(60, 0)!.len;
    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.bracketRight,
      character: ']',
    );
    await tester.pump();
    final after = painter().scene.project.noteAt(60, 0)!.len;
    expect(after, before + 1);
  });

  testWidgets('the roll fills the space between the chrome bars', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollRoot = find.byKey(const Key('piano-roll-root'));
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    final scene =
        (tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter)
            .scene;

    // The roll workspace (canvas + sliders) fills the entire space between the chrome bars.
    final rootSize = tester.getSize(rollRoot);
    expect(rootSize.width, 400);
    expect(rootSize.height, 800 - DawLayout.chromeH);
    expect(find.byKey(const Key('roll-h-slider')), findsOneWidget);
    expect(find.byKey(const Key('roll-v-slider')), findsOneWidget);
    expect(scene.layout.width, 400 - 16);
    expect(scene.layout.height, 800 - DawLayout.chromeH.toInt() - 16);
    expect(scene.layout.rows, greaterThan(0));
    expect(scene.layout.cols, greaterThan(0));
  });

  testWidgets('accessory strip and command line render without error', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    // ':' enters command mode; type a character then run it.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.semicolon, character: ':');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyH, character: 'h');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('instrument browser: j moves and i loads onto the track', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    // Ctrl+5 switches to the instrument browser (SAMPLE view).
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit5);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit5);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.byType(BrowserView), findsOneWidget);
    BrowserView browser() =>
        tester.widget<BrowserView>(find.byType(BrowserView));

    expect(browser().entries, hasLength(8));
    expect(browser().selectedIndex, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    expect(browser().selectedIndex, 1);

    final program = browser().entries[1].program;
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(browser().activeProgram, program);

    // The Drums category sits after the 16 melodic families.
    final categories = browser().categories;
    expect(categories.last, drumFamily);
    browser().onCategoryTap!(categories.length - 1);
    await tester.pump();
    expect(browser().entries, hasLength(8));
    expect(browser().entries.every((e) => e.drum), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(browser().activeDrum, isTrue);
    expect(browser().activeProgram, 24);
  });

  testWidgets('automation: i writes a breakpoint, d removes it', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    // Ctrl+6 switches to the automation view.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit6);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit6);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.byType(AutomationView), findsOneWidget);
    AutomationView auto() =>
        tester.widget<AutomationView>(find.byType(AutomationView));

    final lane = auto().laneIndex;
    final step = auto().cursorStep;
    final value = auto().cursorValue;

    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    final pts = auto().lanes[lane].points;
    expect(pts, hasLength(1));
    expect(pts.first.step, step);
    expect(pts.first.value, value);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    expect(auto().lanes[lane].points, isEmpty);
  });

  testWidgets('bar length: :bar sets exact bars and shift+digit starts entry', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(tester, 'bar 1.5');
    expect(painter().scene.project.totalBars, 1.5);
    expect(painter().scene.project.totalSteps, 24);

    // Shift+2 starts `bar 2` in the command line; Enter applies it.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(painter().scene.mode.label, 'COMMAND');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(painter().scene.project.totalBars, 2);
    expect(painter().scene.project.totalSteps, 32);
  });

  testWidgets(
    'space toggles play/pause; quick re-press while stopped restarts from bar 1',
    (tester) async {
      await tester.pumpWidget(const VimDawApp());
      await tester.pump();

      final rollFinder = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is PianoRollPainter,
      );
      PianoRollPainter painter() =>
          tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

      expect(painter().scene.playCol, 0);
      expect(painter().scene.isPlaying, false);

      // Single space starts playback.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(painter().scene.isPlaying, true);

      // One step elapses (stepMs = 60000/120/4 = 125ms).
      await tester.pump(const Duration(milliseconds: 130));
      expect(painter().scene.playCol, 1);

      // Space pauses, keeping the position.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(painter().scene.isPlaying, false);
      expect(painter().scene.playCol, 1);

      // A quick re-press while stopped restarts from bar 1 (step 0).
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(painter().scene.isPlaying, true);
      expect(painter().scene.playCol, 0);

      // Playback advances again.
      await tester.pump(const Duration(milliseconds: 130));
      expect(painter().scene.playCol, 1);

      // Pause so no periodic timer is left pending.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(painter().scene.isPlaying, false);
      expect(painter().scene.playCol, 1);
    },
  );

  testWidgets('Space + l moves left without toggling playback', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    // Move right twice with `l`.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(painter().scene.pointer.col, 2);

    // Hold Space and press `l` -> moves left without starting playback.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(painter().scene.pointer.col, 1);
    expect(painter().scene.isPlaying, false);
  });

  testWidgets('colon enters the command line even without a character', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.semicolon);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.semicolon);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();

    expect(painter().scene.mode.label, 'COMMAND');
  });

  testWidgets('IME buffer forwards appended characters without clearing', (
    tester,
  ) async {
    final received = <String>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: AlwaysOnKeyboard(
          onKey: (_) => false,
          onText: received.add,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isTrue);

    tester.testTextInput.enterText('j');
    await tester.pump();
    tester.testTextInput.enterText('jk');
    await tester.pump();
    tester.testTextInput.enterText('jk:');
    await tester.pump();
    expect(received, ['j', 'k', ':']);

    // Deleting from the IME must not replay the remaining text.
    tester.testTextInput.enterText('jk');
    await tester.pump();
    expect(received, ['j', 'k', ':']);

    // A platform replacement is forwarded as fresh input.
    tester.testTextInput.enterText('x');
    await tester.pump();
    expect(received, ['j', 'k', ':', 'x']);
  });

  testWidgets('soft keyboard text runs commands on submit', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    tester.testTextInput.enterText(':bpm 140');
    await tester.pump();
    expect(painter().scene.mode.label, 'COMMAND');

    await tester.testTextInput.receiveAction(TextInputAction.newline);
    await tester.pump();
    expect(project.bpm, 140);
    expect(painter().scene.mode.label, 'NORMAL');
    expect(tester.testTextInput.hasAnyClients, isTrue);

    tester.testTextInput.enterText(':strum i,vi,v d-dxu-du');
    await tester.pump();
    expect(painter().scene.mode.label, 'COMMAND');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(project.track.notes, isNotEmpty);
  });

  testWidgets('ctrl+d deletes the selected notes', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    final origin = tester.getTopLeft(rollFinder);
    final l = painter().scene.layout;
    Offset cell(int pitch, int col) =>
        origin +
        Offset(
          l.xForCol(col) + RollLayout.cellW / 2,
          l.yForPitch(pitch) + RollLayout.cellH / 2,
        );

    final first = await tester.startGesture(cell(60, 0));
    await first.up();
    await tester.pump(const Duration(milliseconds: 40));
    final second = await tester.startGesture(cell(60, 0));
    await second.up();
    await tester.pump(const Duration(milliseconds: 450));
    expect(painter().scene.project.track.notes, hasLength(1));
    expect(painter().scene.project.selection, isNotEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(painter().scene.project.track.notes, isEmpty);
  });

  testWidgets('h/j/k/l move the selected note', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    final origin = tester.getTopLeft(rollFinder);
    final l = painter().scene.layout;
    Offset cell(int pitch, int col) =>
        origin +
        Offset(
          l.xForCol(col) + RollLayout.cellW / 2,
          l.yForPitch(pitch) + RollLayout.cellH / 2,
        );

    Future<void> doubleTap(Offset p) async {
      final first = await tester.startGesture(p);
      await first.up();
      await tester.pump(const Duration(milliseconds: 40));
      final second = await tester.startGesture(p);
      await second.up();
      await tester.pump(const Duration(milliseconds: 450));
    }

    await doubleTap(cell(60, 2));
    final note = painter().scene.project.noteAt(60, 2);
    expect(note, isNotNull);
    expect(painter().scene.project.selection, contains(note));

    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(note!.start, 3);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(note.pitch, 61);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    expect(note.start, 2);
    expect(note.pitch, 60);
  });

  testWidgets(
    'roll touch: double-tap adds/selects, long-press selects for lyrics',
    (tester) async {
      await tester.pumpWidget(const VimDawApp());
      await tester.pump();

      final rollFinder = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is PianoRollPainter,
      );
      PianoRollPainter painter() =>
          tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

      final origin = tester.getTopLeft(rollFinder);
      final l = painter().scene.layout;
      Offset cell(int pitch, int col) =>
          origin +
          Offset(
            l.xForCol(col) + RollLayout.cellW / 2,
            l.yForPitch(pitch) + RollLayout.cellH / 2,
          );

      Future<void> doubleTap(Offset p) async {
        final first = await tester.startGesture(p);
        await first.up();
        await tester.pump(const Duration(milliseconds: 40));
        final second = await tester.startGesture(p);
        await second.up();
        // Let the triple-tap window expire so the next tap starts fresh.
        await tester.pump(const Duration(milliseconds: 450));
      }

      // Double-tap an empty cell creates a note.
      await doubleTap(cell(61, 0));
      final added = painter().scene.project.noteAt(61, 0);
      expect(added, isNotNull);

      // Double-tap the note selects it.
      await doubleTap(cell(61, 0));
      expect(painter().scene.project.selection, contains(added));

      // A normal tap on empty space clears the selection.
      await tester.tapAt(cell(61, 3));
      await tester.pump();
      expect(painter().scene.project.selection, isEmpty);

      // Long-press selects the note and shows the lyric action.
      final press = await tester.startGesture(cell(61, 0));
      await tester.pump(const Duration(milliseconds: 700));
      await press.up();
      await tester.pump();
      expect(painter().scene.project.noteAt(61, 0), isNotNull);
      expect(painter().scene.project.selection, contains(added));
      expect(find.byKey(const Key('lyric-selection-button')), findsOneWidget);
    },
  );

  testWidgets('selected notes show COPY CUT PASTE DEL actions', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final origin = tester.getTopLeft(rollFinder);
    final l = painter().scene.layout;
    Offset cell(int pitch, int col) =>
        origin +
        Offset(
          l.xForCol(col) + RollLayout.cellW / 2,
          l.yForPitch(pitch) + RollLayout.cellH / 2,
        );

    // Create a note, then long-press to select it.
    await tester.tapAt(cell(61, 0));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(cell(61, 0));
    await tester.pump(const Duration(milliseconds: 300));
    final press = await tester.startGesture(cell(61, 0));
    await tester.pump(const Duration(milliseconds: 700));
    await press.up();
    await tester.pump();

    expect(find.byKey(const Key('selection-yank-button')), findsOneWidget);
    expect(find.byKey(const Key('selection-cut-button')), findsOneWidget);
    expect(find.byKey(const Key('selection-paste-button')), findsOneWidget);
    expect(find.byKey(const Key('selection-delete-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('selection-cut-button')));
    await tester.pump();
    expect(painter().scene.project.selection, isEmpty);
    expect(painter().scene.project.noteAt(61, 0), isNull);
  });

  testWidgets('roll touch: a double-tap-selected note can be dragged', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    final origin = tester.getTopLeft(rollFinder);
    final l = painter().scene.layout;
    Offset cell(int pitch, int col) =>
        origin +
        Offset(
          l.xForCol(col) + RollLayout.cellW / 2,
          l.yForPitch(pitch) + RollLayout.cellH / 2,
        );

    // The grid starts empty: drop the note this test drags.
    final project = painter().scene.project;
    project.track.notes.add(Note(pitch: 60, start: 0, len: 4, vel: 100));
    final note = painter().scene.project.noteAt(60, 0)!;
    final beforePitch = note.pitch;
    final beforeStart = note.start;

    Future<void> doubleTap(Offset p) async {
      final first = await tester.startGesture(p);
      await first.up();
      await tester.pump(const Duration(milliseconds: 40));
      final second = await tester.startGesture(p);
      await second.up();
      // Let the triple-tap window expire so the next tap starts fresh.
      await tester.pump(const Duration(milliseconds: 450));
    }

    // Dragging an unselected note must not move it.
    expect(painter().scene.project.selection.contains(note), isFalse);
    final idle = await tester.startGesture(cell(60, 0));
    await idle.moveBy(Offset(2.0 * RollLayout.cellW, -2.0 * RollLayout.cellH));
    await idle.up();
    await tester.pump();
    expect(note.pitch, beforePitch);
    expect(note.start, beforeStart);

    await doubleTap(cell(60, 0));
    expect(painter().scene.project.selection, contains(note));

    // Drag up and to the right: the selected note follows the finger.
    final drag = await tester.startGesture(cell(60, 0));
    await tester.pump();
    await drag.moveBy(Offset(2.0 * RollLayout.cellW, -2.0 * RollLayout.cellH));
    await tester.pump();
    await drag.up();
    await tester.pump();

    expect(note.pitch, greaterThan(beforePitch));
    expect(note.start, greaterThan(beforeStart));
    expect(painter().scene.project.selection, contains(note));
  });

  testWidgets('roll touch: triple-tap arms chord mode', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    final origin = tester.getTopLeft(rollFinder);
    final l = painter().scene.layout;
    Offset cell(int pitch, int col) =>
        origin +
        Offset(
          l.xForCol(col) + RollLayout.cellW / 2,
          l.yForPitch(pitch) + RollLayout.cellH / 2,
        );

    for (var i = 0; i < 3; i++) {
      final tap = await tester.startGesture(cell(60, 0));
      await tap.up();
      await tester.pump(const Duration(milliseconds: 40));
    }

    // Chord mode is armed; "m" builds a C minor chord on the selection.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(painter().scene.project.noteAt(63, 0), isNotNull);
    expect(painter().scene.project.noteAt(67, 0), isNotNull);
  });

  testWidgets('roll touch: dragging the edges scrolls the view', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    final origin = tester.getTopLeft(rollFinder);
    final initial = painter().scene.layout;
    final low = initial.viewLowPitch;
    final col = initial.viewCol;

    // Drag the keyboard gutter down: scroll towards higher pitches.
    final vertical = await tester.startGesture(
      origin +
          Offset(20, RollLayout.rulerH.toDouble() + 4.0 * RollLayout.cellH),
    );
    await vertical.moveBy(Offset(0, 2.0 * RollLayout.cellH));
    await vertical.up();
    await tester.pump();
    expect(painter().scene.layout.viewLowPitch, low + 2);

    // Drag the ruler left: scroll forward in time.
    final horizontal = await tester.startGesture(
      origin + Offset(RollLayout.keyW.toDouble() + 4.0 * RollLayout.cellW, 5),
    );
    await horizontal.moveBy(Offset(-2.0 * RollLayout.cellW, 0));
    await horizontal.up();
    await tester.pump();
    expect(painter().scene.layout.viewCol, col + 2);
  });

  testWidgets('arrange touch: tap selects, double-tap opens the roll', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final seedFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    final seedProject =
        (tester.widget<CustomPaint>(seedFinder).painter! as PianoRollPainter)
            .scene
            .project;
    seedProject.tracks[0].notes.add(
      Note(pitch: 60, start: 0, len: 4, vel: 100),
    );

    // Ctrl+3 switches to the arrangement view.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit3);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit3);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.byType(ArrangementView), findsOneWidget);
    ArrangementView arrange() =>
        tester.widget<ArrangementView>(find.byType(ArrangementView));
    final origin = tester.getTopLeft(find.byType(ArrangementView));

    // Tap the second track header (180px header, 40px toolbar, 32px ruler,
    // 80px per track).
    await tester.tapAt(origin + const Offset(90, 40 + 32 + 80 + 40));
    await tester.pump(const Duration(milliseconds: 400));
    expect(arrange().cursorTrack, 1);
    // Tap the first clip on track 1 and check it becomes selected.
    final clipPos = origin + const Offset(180 + 60, 40 + 32 + 40);
    await tester.tapAt(clipPos);
    await tester.pump();
    expect(arrange().cursorTrack, 0);
    expect(arrange().tracks[0].clips.first.selected, isTrue);

    // Wait past the double-tap window so the next two taps form a double-tap.
    await tester.pump(const Duration(milliseconds: 350));

    // Double-tap the clip opens its piano roll.
    final first = await tester.startGesture(clipPos);
    await first.up();
    await tester.pump(const Duration(milliseconds: 40));
    final second = await tester.startGesture(clipPos);
    await second.up();
    await tester.pump(const Duration(milliseconds: 40));

    expect(find.byType(ArrangementView), findsNothing);
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    expect(rollFinder, findsOneWidget);
    final scene =
        (tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter)
            .scene;
    expect(scene.project.activeTrack, 0);
    expect(scene.pointer.col, 0);
  });

  testWidgets(
    'arrange track 1 instrument selector sets instrument for the whole track',
    (tester) async {
      await tester.pumpWidget(const VimDawApp());
      await tester.pump();

      // Add notes across Track 1 before switching to Arrange.
      final rollFinder = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is PianoRollPainter,
      );
      final project =
          (tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter)
              .scene
              .project;
      project.tracks[0].notes.addAll([
        Note(pitch: 60, start: 0, len: 4, vel: 100),
        Note(pitch: 64, start: 16, len: 4, vel: 100),
      ]);

      await goToArrangement(tester);
      expect(find.byType(ArrangementView), findsOneWidget);
      ArrangementView arrange() =>
          tester.widget<ArrangementView>(find.byType(ArrangementView));

      // Track 1 header shows its instrument selector chip.
      final track1Inst = find.byKey(const Key('arrange-track-inst-0'));
      expect(track1Inst, findsOneWidget);
      expect(
        find.descendant(
          of: track1Inst,
          matching: find.text('Acoustic Grand Piano'),
        ),
        findsOneWidget,
      );

      // Tap Track 1's instrument selector and pick Lead 1 (square).
      await tester.tap(track1Inst);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('INSTRUMENT'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'square');
      await tester.pump();
      await tester.tap(find.byKey(const Key('inst-80')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(project.tracks[0].instrument, 80);
      expect(project.tracks[0].type, TrackType.synth);
      expect(project.tracks[0].channel, 0);
      expect(arrange().tracks[0].instrument, 80);
      expect(arrange().tracks[0].isDrum, isFalse);
      expect(
        find.descendant(of: track1Inst, matching: find.text('Lead 1 (square)')),
        findsOneWidget,
      );

      // Play schedules all notes on Track 1 with the chosen instrument.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(find.text('PLAYING · 2 note(s)'), findsOneWidget);

      // Switching Track 1 to a drum kit while playing updates Track 1 across the track.
      await tester.tap(track1Inst);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byKey(const Key('inst-kit-25')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(project.tracks[0].type, TrackType.drum);
      expect(project.tracks[0].channel, 9);
      expect(project.tracks[0].instrument, 25);
      expect(arrange().tracks[0].isDrum, isTrue);
      expect(
        find.descendant(of: track1Inst, matching: find.text('808 / 909 Kit')),
        findsOneWidget,
      );

      // Selecting an instrument on Track 2 creates and updates Track 2 independently.
      final track2Inst = find.byKey(const Key('arrange-track-inst-1'));
      await tester.tap(track2Inst);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.enterText(find.byType(TextField), 'Acoustic Bass');
      await tester.pump();
      await tester.tap(find.byKey(const Key('inst-32')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(project.tracks.length, greaterThanOrEqualTo(2));
      expect(project.tracks[1].instrument, 32);
      expect(project.tracks[1].channel, 1);
      expect(project.tracks[0].instrument, 25);

      // Pause so no periodic timer is left pending.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
    },
  );

  testWidgets('drums tab is gone but drum tracks still work', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    expect(find.text('DRUMS'), findsNothing);
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await runCommand(tester, 'drum on');
    expect(painter().scene.project.track.type, TrackType.drum);
    expect(painter().scene.project.track.channel, 9);

    await runCommand(tester, 'drum off');
    expect(painter().scene.project.track.channel, isNot(9));
  });

  testWidgets('toolbar instrument chip opens a picker and loads a sound', (
    tester,
  ) async {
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
    expect(find.text('INSTRUMENT'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'square');
    await tester.pump();
    final row = find.byKey(const Key('inst-80'));
    expect(row, findsOneWidget);

    await tester.tap(row);
    await tester.pump();
    // Let the dialog close and the preview blip expire.
    await tester.pump(const Duration(milliseconds: 250));

    expect(project.track.instrument, 80);
    expect(find.text('INSTRUMENT'), findsNothing);
    expect(find.text('Lead 1 (square)'), findsWidgets);
    expect(find.text('inst Lead 1 (square) (program 81)'), findsOneWidget);
  });

  testWidgets('instrument picker loads an 808/909 drum kit into the roll', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;
    expect(painter().scene.layout.gutterW, RollLayout.keyW);

    await tester.tap(find.byKey(const Key('instrument-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    final row = find.byKey(const Key('inst-kit-25'));
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(project.track.type, TrackType.drum);
    expect(project.track.channel, 9);
    expect(project.track.instrument, 25);
    expect(painter().scene.layout.gutterW, RollLayout.drumGutterW);
    expect(find.text('808 / 909 Kit'), findsWidgets);

    // A melodic choice leaves drum mode and loads the new sound.
    await runCommand(tester, 'inst square');
    expect(project.track.type, TrackType.synth);
    expect(project.track.channel, project.activeTrack);
    expect(project.track.instrument, 80);
    expect(painter().scene.layout.gutterW, RollLayout.keyW);
  });

  testWidgets('play schedules the project notes into the engine', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();
    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;
    final project = painter().scene.project;

    // An empty grid: the transport says so instead of playing silence
    // while pretending something is running.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('PLAYING · no notes yet'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    project.track.notes
      ..add(Note(pitch: 60, start: 0, len: 4, vel: 100))
      ..add(Note(pitch: 64, start: 4, len: 4, vel: 100));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('PLAYING · 2 note(s)'), findsOneWidget);

    // Pause so no periodic timer is left pending.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('PAUSED'), findsOneWidget);
  });

  testWidgets('project autosaves under sridaw storage before close', (
    tester,
  ) async {
    final store = _MemoryProjectStore();
    await tester.pumpWidget(VimDawApp(projectStore: store));
    await tester.pump();

    await runCommand(tester, 'bpm 123');
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(store.projects, isNotEmpty);
    expect(store.projects.values.last.bpm, 123);
  });

  testWidgets('project storage saves and reopens notes for editing', (
    tester,
  ) async {
    final store = _MemoryProjectStore();
    await tester.pumpWidget(VimDawApp(projectStore: store));
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();

    await runCommand(tester, 'w first');
    await tester.pump();
    expect(store.projects.keys, contains('first'));

    await runCommand(tester, 'bpm 144');
    await tester.pump();
    await runCommand(tester, 'w first');
    await tester.pump();
    expect(painter().scene.project.bpm, 144);

    await runCommand(tester, 'bpm 90');
    await tester.pump();
    expect(painter().scene.project.bpm, 90);

    await runCommand(tester, 'e first');
    await tester.pump();

    expect(painter().scene.project.name, 'first');
    expect(painter().scene.project.bpm, 144);
    expect(
      painter().scene.project.track.notes.where(
        (note) => note.pitch == 61 && note.start == 0 && note.len == 2,
      ),
      isNotEmpty,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(painter().scene.pointer.col, 1);

    await tester.tap(find.byKey(const Key('project-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('project-picker')), findsOneWidget);
    expect(find.byKey(const Key('project-open-first')), findsOneWidget);

    await tester.tap(find.byKey(const Key('project-open-first')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('project-picker')), findsNothing);
    expect(painter().scene.pointer.col, 0);

    await tester.tap(find.byKey(const Key('project-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(
      find.byKey(const Key('project-name-field')),
      'second',
    );
    await tester.tap(find.byKey(const Key('project-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(store.projects.keys, contains('second'));
    expect(painter().scene.project.name, 'second');

    // Export MIDI and WAV from the ProjectPicker dialog.
    await tester.tap(find.byKey(const Key('project-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('project-export-midi')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(store.exports.keys, contains('second.mid'));
    expect(
      String.fromCharCodes(store.exports['second.mid']!.sublist(0, 4)),
      'MThd',
    );

    await tester.tap(find.byKey(const Key('project-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('project-export-wav')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(store.exports.keys, contains('second.wav'));
    expect(
      String.fromCharCodes(store.exports['second.wav']!.sublist(0, 4)),
      'RIFF',
    );

    // Export via :export midi / :export wav commands.
    await runCommand(tester, 'export midi cmd_song');
    await tester.pump();
    expect(store.exports.keys, contains('cmd_song.mid'));

    await runCommand(tester, 'export wav cmd_song');
    await tester.pump();
    expect(store.exports.keys, contains('cmd_song.wav'));
  });

  testWidgets('debug tab shows logs and can clear them', (tester) async {
    AppLog.instance.clear();
    AppLog.instance.error('TEST', 'boom');

    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit8);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit8);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.byKey(const Key('debug-console')), findsOneWidget);
    expect(find.textContaining('boom'), findsOneWidget);

    await tester.tap(find.byKey(const Key('debug-clear')));
    await tester.pump();
    expect(find.textContaining('boom'), findsNothing);
    AppLog.instance.clear();
  });

  testWidgets('help view documents the touch gestures', (tester) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit7);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit7);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(find.text('TOUCH'), findsOneWidget);
    expect(find.textContaining('double-tap'), findsWidgets);
    expect(find.textContaining('long-press'), findsWidgets);
  });

  testWidgets('LMMS sidebar, Beat+Bassline, FX-Mixer and split workspace work', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    // Toggle LMMS left asset sidebar
    await tester.tap(find.byKey(const Key('sidebar-toggle')));
    await tester.pump();
    expect(find.byKey(const Key('lmms-sidebar')), findsOneWidget);

    // Open Beat+Bassline editor via B+B tab and toggle step 0 on Track 1
    await tester.tap(find.text('B+B'));
    await tester.pump();
    expect(find.byKey(const Key('beat-bassline-root')), findsOneWidget);

    // Open FX-Mixer via MIXER tab and verify FX CHAIN rack is visible at 800x600
    await tester.tap(find.text('MIXER'));
    await tester.pump();
    expect(find.byKey(const Key('mixer-root')), findsOneWidget);
    expect(find.text('FX CHAIN'), findsOneWidget);

    // Toggle LMMS multi-window split mode (shows Song Editor, B+B, Piano Roll)
    await tester.tap(find.byKey(const Key('split-toggle')));
    await tester.pump();
    expect(find.text('SONG-EDITOR'), findsNWidgets(2));
    expect(find.text('BEAT+BASSLINE EDITOR'), findsOneWidget);
  });

  testWidgets('piano roll horizontal and vertical sliders scroll the view', (
    tester,
  ) async {
    await tester.pumpWidget(const VimDawApp());
    await tester.pump();

    final rollFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PianoRollPainter,
    );
    PianoRollPainter painter() =>
        tester.widget<CustomPaint>(rollFinder).painter! as PianoRollPainter;

    final hSlider = find.byKey(const Key('roll-h-slider'));
    final vSlider = find.byKey(const Key('roll-v-slider'));
    expect(hSlider, findsOneWidget);
    expect(vSlider, findsOneWidget);

    final initialLow = painter().scene.layout.viewLowPitch;
    final initialCol = painter().scene.layout.viewCol;
    expect(initialCol, 0);

    // Tap near the top of the vertical slider to scroll up to high pitches.
    final vRect = tester.getRect(vSlider);
    await tester.tapAt(Offset(vRect.center.dx, vRect.top + 8));
    await tester.pump();
    final highLow = painter().scene.layout.viewLowPitch;
    expect(highLow, greaterThan(initialLow));

    // Drag the vertical thumb downward to scroll back toward lower pitches.
    final vDrag = await tester.startGesture(
      Offset(vRect.center.dx, vRect.top + 8),
    );
    await vDrag.moveBy(Offset(0, vRect.height * 0.55));
    await vDrag.up();
    await tester.pump();
    expect(painter().scene.layout.viewLowPitch, lessThan(highLow));

    // Tap near the right end of the horizontal slider to scroll forward in time.
    final hRect = tester.getRect(hSlider);
    await tester.tapAt(Offset(hRect.right - 8, hRect.center.dy));
    await tester.pump();
    final farCol = painter().scene.layout.viewCol;
    expect(farCol, greaterThan(initialCol));

    // Drag the horizontal thumb left to scroll back toward bar 1.
    final hDrag = await tester.startGesture(
      Offset(hRect.right - 8, hRect.center.dy),
    );
    await hDrag.moveBy(Offset(-hRect.width * 0.6, 0));
    await hDrag.up();
    await tester.pump();
    expect(painter().scene.layout.viewCol, lessThan(farCol));
  });
}
