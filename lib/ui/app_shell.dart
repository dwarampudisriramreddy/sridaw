import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart'
    show DragStartBehavior, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'icons.dart';

import '../core/app_log.dart';
import '../core/audio_engine.dart';
import '../input/daw_input.dart';
import '../input/keymap.dart';
import '../input/keyboard_controller.dart';
import '../model/gm_instruments.dart';
import '../model/drum_map.dart';
import '../model/midi_export.dart';
import '../model/music21_parse.dart';
import '../model/project.dart';
import '../model/project_store.dart';
import '../model/wav_export.dart';
import '../music_theory.dart' as theory;
import '../render/arrangement_view.dart';
import '../render/automation_view.dart';
import '../render/beat_bassline_view.dart';
import '../render/browser_view.dart';
import '../render/code_view.dart';
import '../render/debug_view.dart';
import '../render/instrument_picker.dart';
import '../render/lmms_sidebar.dart';
import '../render/lyrics_view.dart';
import '../render/lyric_note_editor.dart';
import '../render/lmms_widgets.dart';
import '../render/mixer_view.dart';
import '../render/piano_roll_view.dart';
import '../render/raga_guide_panel.dart';
import '../render/project_picker.dart';
import '../render/roll_layout.dart';
import '../render/scale_picker.dart';
import '../theory/hindustani.dart' as hin;
import '../theory/lyrics_intonation.dart' show LyricSyllablePart;
import '../theory/raga_data.dart';
import '../theory/raga_phrases.dart';
import '../theory/pattern_library.dart';
import '../theory/theory_commands.dart' as tc;
import 'app_logo.dart';
import 'daw_theme.dart';
import 'focus_manager.dart' as focus_mgr;

/// Tabs the user can reach.
const List<ViewMode> _navViews = [
  ViewMode.roll,
  ViewMode.arrangement,
  ViewMode.beatBassline,
  ViewMode.mixer,
  ViewMode.sample,
  ViewMode.automation,
  ViewMode.lyrics,
  ViewMode.code,
  ViewMode.help,
  ViewMode.debug,
];

/// The whole application surface. Owns the project, the grid pointer, the
/// render scene, playback state and the audio engine handle, then routes every
/// input source into [_handleAction].
class AppShell extends StatefulWidget {
  final ProjectStore? projectStore;

  const AppShell({super.key, this.projectStore});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  Project _project = Project.demo();
  final GridPointer _pointer = GridPointer(pitch: 60, col: 0);
  final DawAudioEngine _audio = DawAudioEngine();
  late final ProjectStore _projectStore = widget.projectStore ?? ProjectStore();

  ViewMode _view = ViewMode.roll;
  DawAccent _accent = DawTheme.accents.first;

  // LMMS workspace state: collapsible asset browser sidebar and optional
  // multi-window docked layout on wide desktop screens.
  bool _sidebarOpen = false;
  bool _lmmsWorkspaceInitialized = false;
  bool _multiWindow = false;
  final Set<ViewMode> _dockedPanels = {
    ViewMode.arrangement,
    ViewMode.beatBassline,
    ViewMode.roll,
  };
  double _masterVolume = 0.85;

  // Arrangement (timeline) state. Lives here so the central key handler can
  // edit clips the same way it edits notes in the piano roll.
  late final List<ArrangementTrack> _arrangeTracks = _buildArrangement();
  int _arrangeCursorTrack = 0;
  int _arrangeCursorStep = 0;
  bool _arrangeSelecting = false;
  int? _arrangeAnchorTrack;
  int? _arrangeAnchorStep;

  // Clip currently being edited in the piano roll (set by `p` in the
  // arrangement; cleared by `p` back in the roll).
  int _clipOpenTrack = -1;

  // Instrument browser state (ViewMode.sample).
  final List<String> _browserCategories = [...gmFamiliesShort, drumFamily];
  int _browserCategory = 0;
  int _browserIndex = 0;

  List<GmInstrument> get _browserEntries => allInstruments
      .where((e) => e.family == _browserCategories[_browserCategory])
      .toList();

  // Automation state (ViewMode.automation).
  final List<AutomationLane> _autoLanes = [
    AutomationLane(name: 'Volume', color: const Color(0xFF8FB0C0)),
    AutomationLane(name: 'Pan', color: const Color(0xFFC0A98F)),
    AutomationLane(name: 'Cutoff', color: const Color(0xFFAFC0A9)),
    AutomationLane(name: 'Reverb', color: const Color(0xFFC9A8AE)),
  ];
  int _autoLaneIndex = 0;
  int _autoStep = 0;
  int _autoValue = 100;

  List<ArrangementTrack> _buildArrangement() {
    final tracks = [
      ArrangementTrack(name: 'Track 1', color: const Color(0xFF4A90D9)),
      ArrangementTrack(name: 'Track 2', color: const Color(0xFFE67E22)),
      ArrangementTrack(name: 'Track 3', color: const Color(0xFF27AE60)),
      ArrangementTrack(name: 'Track 4', color: const Color(0xFFE74C3C)),
      ArrangementTrack(name: 'Track 5', color: const Color(0xFF8E44AD)),
      ArrangementTrack(name: 'Track 6', color: const Color(0xFF16A085)),
      ArrangementTrack(name: 'Track 7', color: const Color(0xFFD35400)),
      ArrangementTrack(name: 'Track 8', color: const Color(0xFF2C3E50)),
    ];
    return tracks;
  }

  int _viewLowPitch = 48;
  int _viewCol = 0;

  // Size of the piano-roll surface, recomputed from the window and keyboard
  // insets so the roll exactly fills the space between the chrome bars.
  int _canvasW = 320;
  int _canvasH = 200;

  int _revision = 0;
  bool _blinkOn = true;
  bool _ghostOn = true;
  bool _crtOn = false;

  // Sticky modifiers for the on-screen extra-keys row (Termux style).
  bool _stickyShift = false;
  bool _stickyCtrl = false;
  bool _stickyAlt = false;
  bool _stickySpace = false;

  // Keyboard focus manager for vim-like navigation across all views.
  final focus_mgr.FocusManager _focusManager = focus_mgr.FocusManager();

  // CTRL note-grab: tap Ctrl to grab the note under the cursor, move it with
  // h/j/k/l, tap CTRL again to release.
  final List<Note> _grabNotes = [];
  bool _ctrlDown = false;
  bool _ctrlUsed = false;
  bool _spaceDown = false;
  bool _spaceUsed = false;
  bool _grabUndoPushed = false;

  bool get _grabActive => _grabNotes.isNotEmpty;

  bool _showScale = true;
  bool _scaleKeysOnly = false;
  bool _playing = false;
  int _playCol = 0;
  Timer? _playTimer;

  /// Cold-start retries: on phones the audio device (and the SoundFont
  /// extraction behind it) is often not ready on the first attempt, so keep
  /// trying quietly instead of leaving the app permanently silent.
  int _audioAttempts = 0;
  Timer? _audioRetryTimer;

  String _status = '';
  bool _statusError = false;
  String _commandBuffer = '';
  String _showCmd = '';
  Timer? _showCmdTimer;

  final List<List<Note>> _undo = [];
  final List<List<Note>> _redo = [];
  List<Note> _yank = [];
  int _noteLen = 2;

  /// Last progression parsed by `:prog` / `:strum` — `:bass` reuses it when
  /// it is called without its own progression.
  List<tc.ChordSpec> _lastChords = [];

  /// Last cycle chosen with `:tala`; the Hindusthani generators fall back to it
  /// when no tala is named on the command line.
  hin.Tala? _activeTala;

  /// Raga currently selected in the key/scale picker, used to tint its
  /// Amsa/Varjita/Nyasa rows in the roll.
  Raga? _activeRaga;

  /// Audition timers for raga phrase previews; cancelled when a new phrase is
  /// previewed, inserted, or the shell is disposed.
  final List<Timer> _ragaPreviewTimers = [];

  final TextEditingController _lyricsController = TextEditingController(
    text: 'Morning light is on the water\nCan you hear me call your name?',
  );

  ({int pitch, int col})? _boxAnchor;
  bool _boxSelecting = false;
  bool _chordPending = false;
  VoidCallback? _lastAction;

  // Manual tap counting for the roll: single = move, double = add/select,
  // triple (on a note) = arm chord mode. A plain GestureDetector double-tap
  // would delay every single tap by the double-tap timeout.
  Timer? _rollTapTimer;
  int _rollTapCount = 0;
  Offset? _lastRollTapPos;

  // Finger drag of a selected note, and edge scrolling of the roll view.
  bool _dragging = false;
  ({int pitch, int col})? _dragCell;
  List<(Note, int, int)> _dragBase = [];
  String _scrollAxis = '';
  Offset? _panStartLocal;
  ({int low, int col})? _scrollStart;
  DateTime? _pausedAt;

  Timer? _blinkTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!mounted) return;
      setState(() {
        _blinkOn = !_blinkOn;
        _revision++;
      });
    });
    _initAudio();
    unawaited(_prepareProjectStorage());
  }

  Future<void> _prepareProjectStorage() async {
    try {
      await _projectStore.projectsDirectory();
    } on Object {
      // Storage is retried on the first save/open command.
    }
  }

  Future<void> _initAudio() async {
    await _audio.init();
    if (!mounted) return;
    _audioAttempts++;
    final healthy = _audio.soundFontLoaded;
    final willRetry = !healthy && _audioAttempts < 6;
    if (willRetry) {
      _audioRetryTimer?.cancel();
      _audioRetryTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) _initAudio();
      });
    }
    setState(() {
      // Only touch the status line while it still carries an audio message,
      // so retries never clobber whatever the user is doing.
      if (_status.isEmpty || _status.startsWith('audio')) {
        _status = healthy
            ? _audio.describe()
            : '${_audio.describe()}${willRetry ? ' · retrying' : ''}';
        _statusError = !healthy;
      }
      _revision++;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_autosaveBeforeClose());
    }
  }

  Future<void> _autosaveBeforeClose() async {
    try {
      await _projectStore.save(_project);
    } on Object {
      // Best-effort autosave; explicit saves surface errors in the status bar.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_autosaveBeforeClose());
    _blinkTimer?.cancel();
    _playTimer?.cancel();
    _showCmdTimer?.cancel();
    _lyricsController.dispose();
    _rollTapTimer?.cancel();
    _audioRetryTimer?.cancel();
    for (final timer in _ragaPreviewTimers) {
      timer.cancel();
    }
    _audio.shutdown();
    super.dispose();
  }

  RollLayout get _layout => RollLayout(
    viewLowPitch: _viewLowPitch,
    viewCol: _viewCol,
    width: _canvasW,
    height: _canvasH,
    gutterW: isDrumTrack(_project.track)
        ? RollLayout.drumGutterW
        : RollLayout.keyW,
    scalePitches: _scaleKeysActive
        ? theory.scalePitches(_project.scaleRoot, _project.scaleName)
        : null,
  );

  /// Scale-only rows apply to melodic tracks; drums always keep their pads.
  bool get _scaleKeysActive => _scaleKeysOnly && !isDrumTrack(_project.track);

  List<int> get _scaleRowPitches =>
      theory.scalePitches(_project.scaleRoot, _project.scaleName);

  int _scaleIndexFor(List<int> pitches, int pitch) {
    var best = 0;
    for (var i = 1; i < pitches.length; i++) {
      if ((pitches[i] - pitch).abs() < (pitches[best] - pitch).abs()) {
        best = i;
      }
    }
    return best;
  }

  /// Move [pitch] by [steps] rows. In scale-only mode a step is a scale
  /// degree; octave moves (multiples of 12) stay semitone octaves.
  int _stepPitch(int pitch, int steps) {
    if (!_scaleKeysActive || steps == 0 || steps % 12 == 0) {
      return (pitch + steps).clamp(0, 127);
    }
    final pitches = _scaleRowPitches;
    if (pitches.isEmpty) return pitch.clamp(0, 127);
    final index = _scaleIndexFor(pitches, pitch);
    return pitches[(index + steps).clamp(0, pitches.length - 1)];
  }

  int _snapPitch(int pitch) {
    if (!_scaleKeysActive) return pitch.clamp(0, 127);
    final pitches = _scaleRowPitches;
    if (pitches.isEmpty) return pitch.clamp(0, 127);
    return pitches[_scaleIndexFor(pitches, pitch)];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final insets = MediaQuery.viewInsetsOf(context);
    final safe = MediaQuery.paddingOf(context);
    final availW = math.max(1.0, size.width - safe.left - safe.right);
    final availH = math.max(1.0, size.height - safe.top - insets.bottom);
    _canvasW = availW.floor();
    _canvasH = math.max(
      RollLayout.rulerH + RollLayout.cellH * 4,
      availH.floor(),
    );
    if (!_lmmsWorkspaceInitialized) {
      _lmmsWorkspaceInitialized = true;
      if (availW >= 1100) {
        _sidebarOpen = true;
        _multiWindow = true;
      }
    }
  }

  // --------------------------------------------------------------- input
  static bool _isModifierKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.shift ||
      key == LogicalKeyboardKey.shiftLeft ||
      key == LogicalKeyboardKey.shiftRight ||
      key == LogicalKeyboardKey.control ||
      key == LogicalKeyboardKey.controlLeft ||
      key == LogicalKeyboardKey.controlRight ||
      key == LogicalKeyboardKey.alt ||
      key == LogicalKeyboardKey.altLeft ||
      key == LogicalKeyboardKey.altRight ||
      key == LogicalKeyboardKey.meta ||
      key == LogicalKeyboardKey.metaLeft ||
      key == LogicalKeyboardKey.metaRight ||
      key == LogicalKeyboardKey.capsLock;

  /// True for a held hardware CTRL, or the sticky on-screen CTRL modifier.
  bool get _ctrlActive =>
      _ctrlDown || _stickyCtrl || HardwareKeyboard.instance.isControlPressed;

  /// Hardware keys the OS must own. Returning true from [_onKey] would swallow
  /// them, so the phone shows the volume UI without changing the media stream.
  static bool _isSystemKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.audioVolumeUp ||
      key == LogicalKeyboardKey.audioVolumeDown ||
      key == LogicalKeyboardKey.audioVolumeMute;

  bool _onKey(KeyEvent event) {
    final key = event.logicalKey;
    if (_isSystemKey(key)) return false;
    final isCtrl =
        key == LogicalKeyboardKey.control ||
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight;

    if (isCtrl && _pointer.mode != InputMode.command) {
      // Treat CTRL as a tap (grab/release) unless it is used as a modifier.
      if (event is KeyDownEvent) {
        _ctrlDown = true;
        _ctrlUsed = false;
      } else if (event is KeyUpEvent) {
        if (_ctrlDown && !_ctrlUsed) {
          if (_view == ViewMode.arrangement) {
            _arrangeToggleSelect();
          } else {
            _toggleGrab();
          }
        }
        _ctrlDown = false;
      }
      return true;
    }
    if (_ctrlDown) _ctrlUsed = true;

    if (key == LogicalKeyboardKey.space &&
        _pointer.mode != InputMode.command &&
        !_chordPending &&
        !_ctrlActive) {
      if (event is KeyDownEvent) {
        _spaceDown = true;
        _spaceUsed = false;
      } else if (event is KeyUpEvent) {
        if (_spaceDown && !_spaceUsed) {
          _handleAction(DawAction.playPause);
        }
        _spaceDown = false;
        _spaceUsed = false;
      }
      return true;
    }

    if (event is KeyUpEvent) return true;
    if (event is! KeyDownEvent) return true;

    if (_spaceDown && !_isModifierKey(key)) {
      _spaceUsed = true;
      final spaceAction = Keymap.resolveSpace(
        key,
        shift: HardwareKeyboard.instance.isShiftPressed,
      );
      if (spaceAction != null) {
        _setShowCmd('SPC+${_keyLabel(event)}');
        _handleAction(spaceAction);
        return true;
      }
    }

    if (_chordPending) {
      if (key == LogicalKeyboardKey.escape) {
        setState(() {
          _chordPending = false;
          _status = '';
          _revision++;
        });
        return true;
      }
      if (_isModifierKey(key)) return true;
      final shape =
          Keymap.chordShapeFor(key, HardwareKeyboard.instance.isShiftPressed) ??
          Keymap.chordShapeForChar(event.character ?? '');
      if (shape == null) {
        // Unknown key: stay armed so the next tap can still pick a quality.
        setState(() {
          _status = 'chord: M maj · m min · a aug · d dim · s 7 · t maj7';
          _revision++;
        });
        return true;
      }
      _chordPending = false;
      _applyChordKey(shape);
      return true;
    }

    if (_pointer.mode == InputMode.command) {
      if (key == LogicalKeyboardKey.escape) {
        _setMode(InputMode.normal, message: '');
      } else if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        _runCommand(_commandBuffer);
      } else if (key == LogicalKeyboardKey.backspace) {
        setState(() {
          if (_commandBuffer.isNotEmpty) {
            _commandBuffer = _commandBuffer.substring(
              0,
              _commandBuffer.length - 1,
            );
          }
        });
      } else {
        final ch = event.character;
        if (ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 32) {
          setState(() => _commandBuffer += ch);
        }
      }
      return true;
    }

    // CTRL commands must work even when Android does not report the modifier
    // through HardwareKeyboard (common with external/soft keyboards).
    if (_ctrlActive) {
      final ctrlAction = Keymap.resolveCtrl(key);
      if (ctrlAction != null) {
        _clearSticky();
        _handleAction(ctrlAction);
        return true;
      }
    }

    // A CTRL tap grabs notes / starts a box. Treat a following `a` or `z` as
    // the Ctrl modifier even when Android reports CTRL and the letter as
    // separate taps instead of a chord (common with soft keyboards).
    if (_grabActive || _boxSelecting) {
      if (key == LogicalKeyboardKey.keyA) {
        _handleAction(DawAction.selectAll);
        return true;
      }
      if (key == LogicalKeyboardKey.keyZ) {
        _handleAction(DawAction.undo);
        return true;
      }
    }

    // Let OS shortcuts (alt+f4, ...) through.
    if (HardwareKeyboard.instance.isAltPressed) return false;

    // Shift+digit starts a bar-length entry in the command line, so `Shift+1`
    // then `.5` + Enter sets 1.5 bars (and `Shift+2` + Enter sets 2).
    final barDigit = Keymap.shiftDigit(event);
    if (barDigit != null) {
      setState(() {
        _pointer.mode = InputMode.command;
        _pointer.clearCount();
        _pointer.clearPending();
        _chordPending = false;
        _commandBuffer = 'bar $barDigit';
        _status = 'bar length · type a value, Enter applies · Esc cancels';
        _statusError = false;
        _revision++;
      });
      return true;
    }

    final digit = Keymap.countDigit(event);
    if (digit != null) {
      _typeDigit(digit);
      return true;
    }

    final action = Keymap.resolve(_pointer.mode, event);
    final disp = _displayFor(action, _keyLabel(event));
    if (action != null) {
      _setShowCmd(disp);
      _handleAction(action);
    } else {
      _setShowCmd(disp);
    }
    return true;
  }

  /// Characters from the soft keyboard / IME. Routed through the *same*
  /// single-character keymap the hardware path uses, so `h j k l`, `w b`,
  /// counts, etc. work identically on touch devices.
  void _onText(String text) {
    if (text.isEmpty) return;
    AppLog.instance.debug('TEXT', 'mode=${_pointer.mode.label} text="$text"');
    if (_pointer.mode == InputMode.command) {
      final lineBreak = text.indexOf(RegExp(r'[\r\n]'));
      if (lineBreak >= 0) {
        final before = text.substring(0, lineBreak);
        if (before.isNotEmpty) _commandBuffer += before;
        _runCommand(_commandBuffer);
        return;
      }
      setState(() => _commandBuffer += text);
      return;
    }
    if (text.length > 1) {
      for (final ch in text.split('')) {
        if (ch.isNotEmpty) _onText(ch);
      }
      return;
    }
    if (_ctrlActive) {
      final ctrlAction = Keymap.resolveCtrlChar(text);
      if (ctrlAction != null) {
        _clearSticky();
        _ctrlDown = false;
        _ctrlUsed = true;
        _handleAction(ctrlAction);
        return;
      }
      if (_stickyCtrl) _clearSticky();
    }
    // CTRL tap → grab/box, then `a` / `z` from the soft keyboard means
    // Ctrl+A / Ctrl+Z.
    if (_grabActive || _boxSelecting) {
      if (text == 'a' || text == 'A') {
        _handleAction(DawAction.selectAll);
        return;
      }
      if (text == 'z' || text == 'Z') {
        _handleAction(DawAction.undo);
        return;
      }
    }
    if (_stickySpace || _spaceDown) {
      _stickySpace = false;
      _spaceUsed = true;
      final spaceAction = Keymap.resolveSpaceChar(text);
      if (spaceAction != null) {
        _setShowCmd('SPC+$text');
        _handleAction(spaceAction);
        return;
      }
    }
    if (text == ' ') {
      _handleAction(DawAction.playPause);
      return;
    }
    if (_chordPending) {
      final shape = Keymap.chordShapeForChar(text);
      if (shape == null) return; // ignore stray text; stay in chord mode
      _chordPending = false;
      _applyChordKey(shape);
      return;
    }
    final digit = int.tryParse(text);
    if (digit != null) {
      _typeDigit(digit);
      return;
    }
    final action = Keymap.resolveChar(text);
    _setShowCmd(_displayFor(action, text));
    if (action != null) _handleAction(action);
  }

  void _onTextSubmit() {
    AppLog.instance.debug('TEXT', 'submitted mode=${_pointer.mode.label}');
    if (_pointer.mode == InputMode.command) {
      _runCommand(_commandBuffer);
    } else if (!_chordPending) {
      _handleAction(DawAction.playPause);
    }
  }

  void _typeDigit(int digit) {
    setState(() {
      if (digit == 0 && _pointer.count.isEmpty) {
        _pointer.col =
            (_pointer.col ~/ _project.stepsPerBar) * _project.stepsPerBar;
      } else if (_pointer.count.length < 4) {
        _pointer.count += '$digit';
      }
      _revision++;
    });
    _setShowCmd(_pointer.count);
  }

  /// Vim-style showcmd: the partial command as it is being typed.
  String _displayFor(DawAction? action, String label) {
    final prefix = _pointer.count;
    if (_pointer.pending == 'g' && action == DawAction.gotoPrefix) {
      return 'gg';
    }
    return '$prefix$label';
  }

  void _setShowCmd(String value) {
    _showCmdTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _showCmd = value;
      _revision++;
    });
    _showCmdTimer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() {
        _showCmd = '';
        _revision++;
      });
    });
  }

  String _keyLabel(KeyEvent event) {
    final ch = event.character;
    if (ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 32) return ch;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) return 'ESC';
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return 'CR';
    }
    if (key == LogicalKeyboardKey.space) return 'SPC';
    if (key == LogicalKeyboardKey.backspace) return 'BS';
    if (key == LogicalKeyboardKey.tab) return 'TAB';
    if (key == LogicalKeyboardKey.arrowLeft) return '\u2190';
    if (key == LogicalKeyboardKey.arrowRight) return '\u2192';
    if (key == LogicalKeyboardKey.arrowUp) return '\u2191';
    if (key == LogicalKeyboardKey.arrowDown) return '\u2193';
    final label = key.keyLabel;
    return label.isEmpty ? (key.debugName ?? '?') : label;
  }

  void _handleAction(DawAction action) {
    if (_view == ViewMode.arrangement && _handleArrangementAction(action)) {
      return;
    }
    if (_view == ViewMode.sample && _handleBrowserAction(action)) {
      return;
    }
    if (_view == ViewMode.automation && _handleAutomationAction(action)) {
      return;
    }
    switch (action) {
      case DawAction.moveLeft:
        _move(0, -1);
      case DawAction.moveRight:
        _move(0, 1);
      case DawAction.moveUp:
        _move(1, 0);
      case DawAction.moveDown:
        _move(-1, 0);
      case DawAction.moveBeatLeft:
        _move(0, -_project.stepsPerBeat);
      case DawAction.moveBeatRight:
        _move(0, _project.stepsPerBeat);
      case DawAction.moveBarLeft:
        _move(0, -_project.stepsPerBar);
      case DawAction.moveBarRight:
        _move(0, _project.stepsPerBar);
      case DawAction.moveOctaveUp:
        _move(12, 0);
      case DawAction.moveOctaveDown:
        _move(-12, 0);
      case DawAction.nextNote:
        _jumpNote(1);
      case DawAction.prevNote:
        _jumpNote(-1);
      case DawAction.barStart:
        _teleport(
          _pointer.pitch,
          (_pointer.col ~/ _project.stepsPerBar) * _project.stepsPerBar,
        );
      case DawAction.barEnd:
        _teleport(
          _pointer.pitch,
          (_pointer.col ~/ _project.stepsPerBar) * _project.stepsPerBar +
              _project.stepsPerBar -
              1,
        );
      case DawAction.lowestPitch:
      case DawAction.gotoPrefix:
        if (_pointer.pending == 'g') {
          _pointer.clearPending();
          _gotoExtreme(false);
        } else {
          setState(() {
            _pointer.pending = 'g';
            _status = 'g';
            _statusError = false;
          });
        }
      case DawAction.gotoLastLine:
      case DawAction.highestPitch:
        _gotoExtreme(true);
      case DawAction.drawToggle:
        if (_grabNotes.isNotEmpty || _project.selection.isNotEmpty) {
          // On a selection `i` cycles the note length through the note values.
          _cycleLength();
        } else if (_pointer.mode == InputMode.draw) {
          _setMode(InputMode.normal, message: '');
        } else {
          // Seed a one-step note so the first h/j/k/l extends it from here.
          _pushUndo();
          _setMode(InputMode.draw, message: 'DRAW');
          setState(() {
            _addNote(_pointer.pitch, _pointer.col, len: 1);
            _revision++;
          });
        }
      case DawAction.eraseToggle:
        _setMode(
          _pointer.mode == InputMode.erase ? InputMode.normal : InputMode.erase,
          message: _pointer.mode == InputMode.erase ? '' : 'ERASE',
        );
      case DawAction.replacePitch:
        _replaceUnderCursor();
      case DawAction.deleteSelection:
        _deleteSelection();
      case DawAction.yankSelection:
        _yankSelection();
      case DawAction.pasteAfter:
        _paste(before: false);
      case DawAction.pasteBefore:
        _paste(before: true);
      case DawAction.cutSelection:
        _cutSelection();
      case DawAction.undo:
        _undoAction();
      case DawAction.redo:
        _redoAction();
      case DawAction.repeatLast:
        _lastAction?.call();
      case DawAction.enterCommand:
        _setMode(InputMode.command, message: '');
        _commandBuffer = '';
      case DawAction.strumPrefix:
        setState(() {
          _pointer.mode = InputMode.command;
          _pointer.clearCount();
          _pointer.clearPending();
          _chordPending = false;
          _commandBuffer = 'strum ';
          _status = '';
          _statusError = false;
          _revision++;
        });
      case DawAction.selectAll:
        _selectAllNotes();
      case DawAction.openClip:
        if (_clipOpenTrack >= 0) {
          // We opened this roll from a clip — `o` goes back to arrange.
          setState(() {
            _clipOpenTrack = -1;
            _view = ViewMode.arrangement;
            _focusManager.setActiveView(ViewMode.arrangement);
            _status = 'back to arrange';
            _statusError = false;
            _revision++;
          });
        } else {
          setState(() {
            _status = 'no clip open · open one from the arrangement';
            _statusError = true;
            _revision++;
          });
        }
      case DawAction.chordPrefix:
        setState(() {
          _chordPending = true;
          _status = 'chord: M maj · m min · a aug · d dim · s 7 · t maj7';
          _statusError = false;
          _revision++;
        });
      case DawAction.focusNext:
        _focusManager.focusNext();
      case DawAction.focusPrev:
        _focusManager.focusPrevious();
      case DawAction.focusFirst:
        _focusManager.focusFirst();
      case DawAction.focusLast:
        _focusManager.focusLast();
      case DawAction.moveFocusUp:
        _focusManager.moveFocusUp();
      case DawAction.moveFocusDown:
        _focusManager.moveFocusDown();
      case DawAction.moveFocusLeft:
        _focusManager.moveFocusLeft();
      case DawAction.moveFocusRight:
        _focusManager.moveFocusRight();
      case DawAction.lengthUp:
        _changeLength(1);
      case DawAction.lengthDown:
        _changeLength(-1);
      case DawAction.cancel:
        _cancel();
      case DawAction.quantize:
        _quantize();
      case DawAction.transposeUp:
        _transpose(1);
      case DawAction.transposeDown:
        _transpose(-1);
      case DawAction.octaveTransposeUp:
        _transpose(12);
      case DawAction.octaveTransposeDown:
        _transpose(-12);
      case DawAction.cyclePalette:
        _cyclePalette();
      case DawAction.toggleGhost:
        setState(() {
          _ghostOn = !_ghostOn;
          _status = 'ghost notes ${_ghostOn ? 'on' : 'off'}';
          _statusError = false;
          _revision++;
        });
      case DawAction.toggleCrt:
        setState(() {
          _crtOn = !_crtOn;
          _revision++;
        });
      case DawAction.toggleFollow:
        _status = 'follow toggled';
        _touch();
      case DawAction.toggleMetronome:
        _status = 'metronome toggled';
        _touch();
      case DawAction.toggleHelp:
        _setView(_view == ViewMode.help ? ViewMode.roll : ViewMode.help);
      case DawAction.playPause:
        _togglePlay();
      case DawAction.stop:
        _stop();
      case DawAction.record:
        _status = 'recording (M3)';
        _touch();
      case DawAction.viewRoll:
        _setView(ViewMode.roll);

      case DawAction.viewBeatBassline:
        _setView(ViewMode.beatBassline);
      case DawAction.viewArrangement:
        _setView(ViewMode.arrangement);
      case DawAction.viewMixer:
        _setView(ViewMode.mixer);
      case DawAction.viewSample:
        _setView(ViewMode.sample);
      case DawAction.viewAutomation:
        _setView(ViewMode.automation);
      case DawAction.viewLyrics:
        _setView(ViewMode.lyrics);
      case DawAction.viewCode:
        _setView(ViewMode.code);
      case DawAction.viewHelp:
        _setView(ViewMode.help);
      case DawAction.viewDebug:
        _setView(ViewMode.debug);
    }
  }

  // -------------------------------------------------------------- pointer
  void _touch() {
    setState(() {
      _statusError = false;
      _revision++;
    });
  }

  void _setMode(InputMode mode, {String? message}) {
    setState(() {
      _grabNotes.clear();
      _boxSelecting = false;
      _grabUndoPushed = false;
      _pointer.mode = mode;
      _pointer.clearCount();
      _pointer.clearPending();
      _chordPending = false;
      if (message != null) {
        _status = message;
        _statusError = false;
      }
      _revision++;
    });
  }

  void _setView(ViewMode view) {
    setState(() {
      _view = view;
      _focusManager.setActiveView(view);
      _status = 'view: ${view.label}';
      _statusError = false;
      _revision++;
    });
  }

  // ------------------------------------------------------------ arrangement
  /// Arrangement-view equivalents of the piano-roll editing verbs, routed from
  /// the one central key handler. Returns true when the action was consumed.
  bool _handleArrangementAction(DawAction action) {
    switch (action) {
      case DawAction.moveLeft:
        _arrangeMove(0, -1);
        return true;
      case DawAction.moveRight:
        _arrangeMove(0, 1);
        return true;
      case DawAction.moveUp:
        _arrangeMove(-1, 0);
        return true;
      case DawAction.moveDown:
        _arrangeMove(1, 0);
        return true;
      case DawAction.moveBeatLeft:
        _arrangeMove(0, -_project.beatsPerBar);
        return true;
      case DawAction.moveBeatRight:
        _arrangeMove(0, _project.beatsPerBar);
        return true;
      case DawAction.barStart:
        _arrangeMove(0, -(_arrangeCursorStep % _project.stepsPerBar));
        return true;
      case DawAction.barEnd:
        _arrangeMove(
          0,
          _project.stepsPerBar -
              1 -
              (_arrangeCursorStep % _project.stepsPerBar),
        );
        return true;
      case DawAction.highestPitch:
        _arrangeMove(-_arrangeCursorTrack, 0);
        return true;
      case DawAction.lowestPitch:
        _arrangeMove(_arrangeTracks.length - 1 - _arrangeCursorTrack, 0);
        return true;
      case DawAction.drawToggle:
        _arrangeInsert();
        return true;
      case DawAction.openClip:
        _arrangeOpenClip();
        return true;
      case DawAction.deleteSelection:
        _arrangeDelete();
        return true;
      case DawAction.cancel:
        _arrangeCancel();
        return true;
      default:
        return false;
    }
  }

  void _arrangeMove(int dTrack, int dStep) {
    final count = _pointer.countValue;
    _pointer.clearCount();
    setState(() {
      _arrangeCursorTrack = (_arrangeCursorTrack + dTrack * count).clamp(
        0,
        _arrangeTracks.length - 1,
      );
      _arrangeCursorStep = (_arrangeCursorStep + dStep * count).clamp(
        0,
        _project.totalSteps - 1,
      );
      if (_arrangeCursorTrack < _project.tracks.length) {
        _project.activeTrack = _arrangeCursorTrack;
      }
      if (_arrangeSelecting) _arrangeUpdateSelection();
      _status =
          'arrange · track ${_arrangeCursorTrack + 1} · '
          'bar ${_arrangeCursorStep ~/ _project.stepsPerBar + 1}';
      _statusError = false;
      _revision++;
    });
  }

  /// `i` — insert a clip at the cursor. One step long, like seeding a note in
  /// the piano roll; a count (`4i`) or the `]`/`[` resize keys set the length.
  void _arrangeInsert() {
    setState(() {
      final count = _pointer.countValue;
      _pointer.clearCount();
      final track = _arrangeTracks[_arrangeCursorTrack];
      final exists = track.clips.any(
        (c) =>
            _arrangeCursorStep >= c.start &&
            _arrangeCursorStep < c.start + c.length,
      );
      if (exists) {
        _status = 'clip already here';
        _statusError = true;
      } else {
        final clip = ArrangementClip(
          name: 'Clip ${track.clips.length + 1}',
          trackIndex: _arrangeCursorTrack,
          start: _arrangeCursorStep,
          length: count,
          color: track.color,
        );
        clip.selected = true;
        track.clips.add(clip);
        _status =
            'inserted $count-step clip · bar '
            '${_arrangeCursorStep ~/ _project.stepsPerBar + 1} · p edit';
        _statusError = false;
      }
      _revision++;
    });
  }

  /// `p` — open the clip under the cursor in the piano roll. Editing switches
  /// to that track's notes on the existing roll; `p` there returns here.
  void _arrangeOpenClip() {
    final track = _arrangeTracks[_arrangeCursorTrack];
    final clip = track.clips.where(
      (c) =>
          _arrangeCursorStep >= c.start &&
          _arrangeCursorStep < c.start + c.length,
    );
    if (clip.isEmpty) {
      setState(() {
        _status = 'no clip here · i to insert';
        _statusError = true;
        _revision++;
      });
      return;
    }
    final target = clip.first;
    _openClipInRoll(target);
  }

  /// Touch: tap a track header / empty timeline cell / clip to move the
  /// cursor there (a second tap on a header opens the track's roll).
  void _arrangeTapTrack(int trackIndex) {
    final idx = trackIndex.clamp(0, _arrangeTracks.length - 1);
    setState(() {
      _arrangeCursorTrack = idx;
      _ensureProjectTrack(idx);
      _project.activeTrack = idx;
      _arrangeSelecting = false;
      _arrangeAnchorTrack = null;
      _arrangeAnchorStep = null;
      _status = 'track ${idx + 1} · i insert · p open';
      _statusError = false;
      _revision++;
    });
  }

  void _arrangeTapTimeline(int trackIndex, int step) {
    final idx = trackIndex.clamp(0, _arrangeTracks.length - 1);
    setState(() {
      _arrangeCursorTrack = idx;
      _ensureProjectTrack(idx);
      _project.activeTrack = idx;
      _arrangeCursorStep = step.clamp(0, _project.totalSteps - 1);
      _arrangeSelecting = false;
      _arrangeAnchorTrack = null;
      _arrangeAnchorStep = null;
      _status =
          'bar ${_arrangeCursorStep ~/ _project.stepsPerBar + 1} · '
          'track ${_arrangeCursorTrack + 1}';
      _statusError = false;
      _revision++;
    });
  }

  void _arrangeTapClip(int trackIndex, ArrangementClip clip) {
    final idx = trackIndex.clamp(0, _arrangeTracks.length - 1);
    setState(() {
      _arrangeCursorTrack = idx;
      _ensureProjectTrack(idx);
      _project.activeTrack = idx;
      _arrangeCursorStep = clip.start.clamp(0, _project.totalSteps - 1);
      _arrangeSelecting = false;
      _arrangeAnchorTrack = null;
      _arrangeAnchorStep = null;
      for (final t in _arrangeTracks) {
        for (final c in t.clips) {
          c.selected = identical(c, clip);
        }
      }
      clip.selected = true;
      _status = '${clip.name} selected · p open · d delete';
      _statusError = false;
      _revision++;
    });
  }

  /// Double-tap on a header: edit that track straight in the roll.
  void _arrangeOpenTrack(int trackIndex) {
    final idx = trackIndex.clamp(0, _arrangeTracks.length - 1);
    setState(() {
      _arrangeCursorTrack = idx;
      _clipOpenTrack = idx;
      _ensureProjectTrack(idx);
      _project.activeTrack = idx;
      _pointer.col = 0;
      _pointer.pitch = 60;
      _pointer.mode = InputMode.normal;
      _grabNotes.clear();
      _project.selection.clear();
      _status = 'editing ${_project.track.name} · p to return to arrange';
      _statusError = false;
      _view = ViewMode.roll;
      _focusManager.setActiveView(ViewMode.roll);
      _revision++;
    });
  }

  /// Open a clip's range in the piano roll; `p` there returns to arrange.
  void _openClipInRoll(ArrangementClip target) {
    final idx = target.trackIndex.clamp(0, _arrangeTracks.length - 1);
    setState(() {
      _clipOpenTrack = idx;
      _ensureProjectTrack(idx);
      _project.activeTrack = idx;
      _pointer.col = target.start;
      _pointer.pitch = 60;
      _pointer.mode = InputMode.normal;
      _grabNotes.clear();
      _project.selection.clear();
      _status = 'editing ${target.name} · p to return to arrange';
      _statusError = false;
      _view = ViewMode.roll;
      _focusManager.setActiveView(ViewMode.roll);
      _revision++;
    });
    _ensureVisible();
  }

  /// CTRL tap — start / finish a rectangle clip selection (like the roll box).
  void _arrangeToggleSelect() {
    setState(() {
      if (_arrangeSelecting) {
        _arrangeSelecting = false;
        _arrangeAnchorTrack = null;
        _arrangeAnchorStep = null;
        final n = _arrangeTracks
            .expand((t) => t.clips.where((c) => c.selected))
            .length;
        _status = n == 0
            ? 'box selected nothing'
            : 'selected $n clip(s) · d delete';
        _statusError = n == 0;
      } else {
        _arrangeSelecting = true;
        _arrangeAnchorTrack = _arrangeCursorTrack;
        _arrangeAnchorStep = _arrangeCursorStep;
        _arrangeUpdateSelection();
        _status = 'box select · h/j/k/l · CTRL end';
        _statusError = false;
      }
      _revision++;
    });
  }

  void _arrangeUpdateSelection() {
    final aT = _arrangeAnchorTrack ?? _arrangeCursorTrack;
    final aS = _arrangeAnchorStep ?? _arrangeCursorStep;
    final loT = math.min(aT, _arrangeCursorTrack);
    final hiT = math.max(aT, _arrangeCursorTrack);
    final loS = math.min(aS, _arrangeCursorStep);
    final hiS = math.max(aS, _arrangeCursorStep);
    for (var ti = 0; ti < _arrangeTracks.length; ti++) {
      for (final clip in _arrangeTracks[ti].clips) {
        final clipEnd = clip.start + clip.length - 1;
        clip.selected =
            ti >= loT && ti <= hiT && clip.start <= hiS && clipEnd >= loS;
      }
    }
  }

  /// `d` — delete the selected clips, or the clip under the cursor.
  void _arrangeDelete() {
    setState(() {
      var removed = 0;
      for (final track in _arrangeTracks) {
        final before = track.clips.length;
        track.clips.removeWhere((c) => c.selected);
        removed += before - track.clips.length;
      }
      if (removed == 0) {
        final track = _arrangeTracks[_arrangeCursorTrack];
        final under = track.clips.where(
          (c) =>
              _arrangeCursorStep >= c.start &&
              _arrangeCursorStep < c.start + c.length,
        );
        if (under.isNotEmpty) {
          track.clips.remove(under.first);
          removed = 1;
        }
      }
      _arrangeSelecting = false;
      _arrangeAnchorTrack = null;
      _arrangeAnchorStep = null;
      _status = removed == 0 ? 'nothing to delete' : 'deleted $removed clip(s)';
      _statusError = removed == 0;
      _revision++;
    });
  }

  void _arrangeCancel() {
    setState(() {
      for (final track in _arrangeTracks) {
        for (final clip in track.clips) {
          clip.selected = false;
        }
      }
      _arrangeSelecting = false;
      _arrangeAnchorTrack = null;
      _arrangeAnchorStep = null;
      _status = '';
      _statusError = false;
      _revision++;
    });
  }

  // ------------------------------------------------------- instrument browser
  bool _handleBrowserAction(DawAction action) {
    switch (action) {
      case DawAction.moveDown:
        _browserMoveEntry(1);
        return true;
      case DawAction.moveUp:
        _browserMoveEntry(-1);
        return true;
      case DawAction.moveRight:
      case DawAction.moveBeatRight:
        _browserMoveCategory(1);
        return true;
      case DawAction.moveLeft:
      case DawAction.moveBeatLeft:
        _browserMoveCategory(-1);
        return true;
      case DawAction.drawToggle:
        _browserLoad();
        return true;
      default:
        return false;
    }
  }

  void _browserMoveEntry(int delta) {
    final count = _pointer.countValue;
    _pointer.clearCount();
    setState(() {
      final entries = _browserEntries;
      if (entries.isEmpty) return;
      _browserIndex = (_browserIndex + delta * count).clamp(
        0,
        entries.length - 1,
      );
      _revision++;
    });
  }

  void _browserMoveCategory(int delta) {
    _pointer.clearCount();
    setState(() {
      _browserCategory = (_browserCategory + delta).clamp(
        0,
        _browserCategories.length - 1,
      );
      _browserIndex = 0;
      _revision++;
    });
  }

  void _browserLoad() {
    final entries = _browserEntries;
    if (entries.isEmpty) return;
    _applyInstrument(entries[_browserIndex]);
  }

  bool _handleAutomationAction(DawAction action) {
    switch (action) {
      case DawAction.moveLeft:
        _autoMoveStep(-1);
        return true;
      case DawAction.moveRight:
        _autoMoveStep(1);
        return true;
      case DawAction.moveBeatLeft:
        _autoMoveStep(-(_project.stepsPerBar ~/ _project.beatsPerBar));
        return true;
      case DawAction.moveBeatRight:
        _autoMoveStep(_project.stepsPerBar ~/ _project.beatsPerBar);
        return true;
      case DawAction.moveUp:
        _autoMoveValue(1);
        return true;
      case DawAction.moveDown:
        _autoMoveValue(-1);
        return true;
      case DawAction.lengthUp:
        _autoSelectLane(1);
        return true;
      case DawAction.lengthDown:
        _autoSelectLane(-1);
        return true;
      case DawAction.drawToggle:
        _autoPut();
        return true;
      case DawAction.deleteSelection:
        _autoRemove();
        return true;
      default:
        return false;
    }
  }

  void _autoMoveStep(int delta) {
    final count = _pointer.countValue;
    _pointer.clearCount();
    setState(() {
      _autoStep = (_autoStep + delta * count).clamp(0, _project.totalSteps - 1);
      _revision++;
    });
  }

  void _autoMoveValue(int delta) {
    final count = _pointer.countValue;
    _pointer.clearCount();
    setState(() {
      _autoValue = (_autoValue + delta * count).clamp(0, 127);
      _revision++;
    });
  }

  void _autoSelectLane(int delta) {
    _pointer.clearCount();
    setState(() {
      _autoLaneIndex = (_autoLaneIndex + delta).clamp(0, _autoLanes.length - 1);
      _revision++;
    });
  }

  void _autoPut() {
    setState(() {
      _autoLanes[_autoLaneIndex].put(_autoStep, _autoValue);
      _status =
          '${_autoLanes[_autoLaneIndex].name} = $_autoValue @ step $_autoStep';
      _statusError = false;
      _revision++;
    });
  }

  void _autoRemove() {
    setState(() {
      _autoLanes[_autoLaneIndex].removeNear(_autoStep);
      _status = 'removed point near step $_autoStep';
      _statusError = false;
      _revision++;
    });
  }

  void _move(int dPitch, int dCol) {
    final count = _pointer.countValue;
    _pointer.clearCount();
    if (_grabActive) {
      _moveGrab(dPitch, dCol, count);
      return;
    }
    final nPitch = _stepPitch(_pointer.pitch, dPitch * count);
    final nCol = (_pointer.col + dCol * count).clamp(
      0,
      _project.totalSteps - 1,
    );
    if (_pointer.mode == InputMode.draw) {
      _pushUndo();
      _paintLine(_pointer.pitch, _pointer.col, nPitch, nCol);
    } else if (_pointer.mode == InputMode.erase) {
      _pushUndo();
      _eraseLine(_pointer.pitch, _pointer.col, nPitch, nCol);
    } else if (_project.selection.isNotEmpty &&
        _pointer.mode != InputMode.draw &&
        _pointer.mode != InputMode.erase) {
      _moveSelectedNotes(dPitch * count, dCol * count);
    } else if (_pointer.mode == InputMode.replace && dPitch != 0) {
      _dragPitch(dPitch * count);
    }
    setState(() {
      _pointer.pitch = nPitch;
      _pointer.col = nCol;
      if (_boxSelecting) _updateSelection();
      _revision++;
    });
    _audio.previewNote(nPitch, velocity: 90, channel: _previewChannel);
    _ensureVisible();
  }

  /// Move the selected notes by whole rows/steps. The pointer follows, so a
  /// selection can be nudged with h/j/k/l just like the cursor.
  void _moveSelectedNotes(int dPitch, int dCol) {
    if (dPitch == 0 && dCol == 0) return;
    _pushUndo();
    for (final note in _project.selection) {
      note.pitch = _stepPitch(note.pitch, dPitch).clamp(0, 127).toInt();
      note.start = (note.start + dCol).clamp(
        0,
        math.max(0, _project.totalSteps - note.len),
      );
    }
    _status =
        'moved ${_project.selection.length} selected note(s) '
        '· ${dPitch > 0 ? '+${dPitch}' : dPitch} row(s), '
        '${dCol > 0 ? '+${dCol}' : dCol} step(s)';
    _statusError = false;
  }

  /// Move every CTRL-grabbed note; the pointer rides along so the grab sticks.
  void _moveGrab(int dPitch, int dCol, int count) {
    final dp = dPitch * count;
    final dc = dCol * count;
    if (!_grabUndoPushed) {
      _pushUndo();
      _grabUndoPushed = true;
    }
    setState(() {
      for (final n in _grabNotes) {
        n.pitch = _stepPitch(n.pitch, dp);
        n.start = (n.start + dc).clamp(0, _project.totalSteps - n.len);
      }
      _pointer.pitch = _stepPitch(_pointer.pitch, dp);
      _pointer.col = (_pointer.col + dc).clamp(0, _project.totalSteps - 1);
      _status = 'move ${_grabNotes.length} note(s) · CTRL to release';
      _statusError = false;
      _revision++;
    });
    _ensureVisible();
  }

  /// CTRL cycle: empty space starts a rectangle box, a second tap grabs the
  /// boxed notes so h/j/k/l move them, a third tap releases.
  void _toggleGrab() {
    if (_pointer.mode == InputMode.command) return;
    if (_grabActive || _boxSelecting) {
      setState(() {
        if (_boxSelecting) {
          // Box drawn — grab the boxed notes and switch to moving.
          _boxSelecting = false;
          _grabNotes
            ..clear()
            ..addAll(_project.selection);
          _grabUndoPushed = false;
          _status = _grabNotes.isEmpty
              ? 'box selected nothing'
              : 'grabbed ${_grabNotes.length} note(s) · h/j/k/l move · CTRL release';
          _statusError = _grabNotes.isEmpty;
        } else {
          // Moving — release grab but KEEP selection for further edits (chord, delete, etc.)
          _grabNotes.clear();
          _grabUndoPushed = false;
          // _project.selection.clear();  // keep selection
          _pointer.mode = InputMode.normal;
          _boxAnchor = null;
          _status = 'released · selection kept';
          _statusError = false;
          _revision++;
        }
        _revision++;
      });
      return;
    }
    final under = _project.noteAt(_pointer.pitch, _pointer.col);
    if (_project.selection.isNotEmpty || under != null) {
      final picked = _project.selection.isNotEmpty
          ? _project.selection.toList()
          : [under!];
      setState(() {
        _grabNotes
          ..clear()
          ..addAll(picked);
        _grabUndoPushed = false;
        _project.selection
          ..clear()
          ..addAll(picked);
        _status =
            'grabbed ${picked.length} note(s) · h/j/k/l move · CTRL release';
        _statusError = false;
        _revision++;
      });
      return;
    }
    // Empty cell with nothing selected: start drawing a rectangle box.
    setState(() {
      _pointer.mode = InputMode.normal;
      _boxAnchor = (pitch: _pointer.pitch, col: _pointer.col);
      _boxSelecting = true;
      _updateSelection();
      _status = 'box select · h/j/k/l · CTRL grab';
      _statusError = false;
      _revision++;
    });
  }

  void _teleport(int pitch, int col) {
    setState(() {
      _pointer.pitch = _snapPitch(pitch);
      _pointer.col = col.clamp(0, _project.totalSteps - 1);
      if (_boxSelecting) _updateSelection();
      if (_pointer.mode == InputMode.draw) {
        _pushUndo();
        _addNote(_pointer.pitch, _pointer.col);
      } else if (_pointer.mode == InputMode.erase) {
        _pushUndo();
        _eraseAt(_pointer.pitch, _pointer.col);
      }
      _revision++;
    });
    final drums = isDrumTrack(_project.track);
    _audio.previewNote(
      _pointer.pitch,
      velocity: 90,
      channel: drums ? drumMidiChannel : _previewChannel,
    );
    _ensureVisible();
  }

  void _ensureVisible() {
    final l = _layout;
    final low = l.revealLowPitch(_viewLowPitch, _pointer.pitch);
    if (_pointer.col > _viewCol + l.cols - 1) {
      _viewCol = _pointer.col - l.cols + 1;
    }
    if (_pointer.col < _viewCol) _viewCol = _pointer.col;
    if (low != _viewLowPitch) {
      setState(() => _viewLowPitch = low);
    }
  }

  void _jumpNote(int dir) {
    final notes = _project.track.notes.toList()
      ..sort(
        (a, b) => a.start == b.start
            ? a.pitch.compareTo(b.pitch)
            : a.start.compareTo(b.start),
      );
    if (notes.isEmpty) return;
    ({int pitch, int start})? target;
    if (dir > 0) {
      for (final n in notes) {
        if (n.start > _pointer.col ||
            (n.start == _pointer.col && n.pitch > _pointer.pitch)) {
          target = (pitch: n.pitch, start: n.start);
          break;
        }
      }
      target ??= (pitch: notes.first.pitch, start: notes.first.start);
    } else {
      for (final n in notes.reversed) {
        if (n.start < _pointer.col ||
            (n.start == _pointer.col && n.pitch < _pointer.pitch)) {
          target = (pitch: n.pitch, start: n.start);
          break;
        }
      }
      target ??= (pitch: notes.last.pitch, start: notes.last.start);
    }
    _teleport(target.pitch, target.start);
  }

  void _gotoExtreme(bool highest) {
    final notes = _project.track.notes;
    if (notes.isEmpty) return;
    var p = notes.first.pitch;
    for (final n in notes) {
      p = highest ? math.max(p, n.pitch) : math.min(p, n.pitch);
    }
    _teleport(p, _pointer.col);
  }

  // -------------------------------------------------------------- editing
  List<Note> _snapshot() => _project.track.notes.map((n) => n.copy()).toList();

  void _pushUndo() {
    _undo.add(_snapshot());
    _redo.clear();
    if (_undo.length > 100) _undo.removeAt(0);
  }

  void _paintLine(int p0, int c0, int p1, int c1) {
    final steps = math.max((p1 - p0).abs(), (c1 - c0).abs());
    if (steps == 0) {
      _addNote(p1, c1);
      return;
    }
    for (var i = 0; i <= steps; i++) {
      final p = (p0 + ((p1 - p0) * i / steps).round());
      final c = (c0 + ((c1 - c0) * i / steps).round());
      _addNote(p, c, len: 1);
    }
  }

  void _eraseLine(int p0, int c0, int p1, int c1) {
    final steps = math.max((p1 - p0).abs(), (c1 - c0).abs());
    if (steps == 0) {
      _eraseAt(p1, c1);
      return;
    }
    for (var i = 0; i <= steps; i++) {
      final p = (p0 + ((p1 - p0) * i / steps).round());
      final c = (c0 + ((c1 - c0) * i / steps).round());
      _eraseAt(p, c);
    }
  }

  void _addNote(int pitch, int col, {int? len}) {
    if (col < 0 || col >= _project.totalSteps) return;
    // Already covered by a note: nothing to do.
    if (_project.noteAt(pitch, col) != null) return;
    // Continue an adjacent note on the same pitch instead of splitting it.
    final left = _project.noteAt(pitch, col - 1);
    if (left != null && left.start + left.len == col) {
      left.len += 1;
      return;
    }
    final right = _project.noteAt(pitch, col + 1);
    if (right != null && right.start == col + 1) {
      right.start = col;
      right.len += 1;
      return;
    }
    _project.track.notes.add(
      Note(pitch: pitch, start: col, len: len ?? _noteLen, vel: 100),
    );
  }

  void _eraseAt(int pitch, int col) {
    _project.track.notes.removeWhere(
      (n) => n.pitch == pitch && n.contains(col),
    );
    _project.selection.removeWhere((n) => n.pitch == pitch && n.contains(col));
  }

  void _dragPitch(int delta) {
    final n = _project.noteAt(_pointer.pitch, _pointer.col);
    if (n == null) return;
    _pushUndo();
    n.pitch = _stepPitch(n.pitch, delta);
  }

  void _replaceUnderCursor() {
    _setMode(InputMode.replace, message: 'REPLACE: move up/down to drag pitch');
  }

  void _updateSelection() {
    _project.selection.clear();
    final anchor = _boxAnchor;
    if (anchor == null) return;
    final p0 = math.min(anchor.pitch, _pointer.pitch);
    final p1 = math.max(anchor.pitch, _pointer.pitch);
    final c0 = math.min(anchor.col, _pointer.col);
    final c1 = math.max(anchor.col, _pointer.col);
    for (final n in _project.track.notes) {
      final inPitch = n.pitch >= p0 && n.pitch <= p1;
      final inTime = n.end > c0 && n.start <= c1;
      if (inPitch && inTime) {
        _project.selection.add(n);
      }
    }
  }

  /// Triple-tap on a note (or `c`) arms chord mode: the next quality key
  /// stacks a chord on the selection / note under the cursor.
  void _enterChordMode() {
    setState(() {
      _chordPending = true;
      _pointer.mode = InputMode.normal;
      _pointer.clearCount();
      _pointer.clearPending();
      _status = 'chord: M maj · m min · a aug · d dim · s 7 · t maj7';
      _statusError = false;
      _revision++;
    });
  }

  void _deleteSelection() {
    if (_project.selection.isEmpty &&
        _project.noteAt(_pointer.pitch, _pointer.col) == null) {
      // Nothing to delete: `d` on an empty cell arms Erase (tap again to leave).
      final arm = _pointer.mode != InputMode.erase;
      _setMode(
        arm ? InputMode.erase : InputMode.normal,
        message: arm ? 'ERASE' : '',
      );
      return;
    }
    _pushUndo();
    setState(() {
      if (_project.selection.isNotEmpty) {
        final count = _project.selection.length;
        _project.track.notes.removeWhere(_project.selection.contains);
        _status = 'deleted $count note(s)';
        _project.selection.clear();
      } else {
        _eraseAt(_pointer.pitch, _pointer.col);
        _status = 'deleted note';
      }
      _boxAnchor = null;
      _boxSelecting = false;
      _grabNotes.clear();
      _grabUndoPushed = false;
      _statusError = false;
      _revision++;
    });
  }

  /// `Ctrl+a` — select every note on the active track.
  void _selectAllNotes() {
    setState(() {
      _project.selection
        ..clear()
        ..addAll(_project.track.notes);
      _boxAnchor = null;
      _boxSelecting = false;
      _grabNotes.clear();
      _status = 'selected ${_project.selection.length} note(s) · x cut';
      _statusError = false;
      _revision++;
    });
  }

  void _yankSelection() {
    final src = _project.selection.isNotEmpty
        ? _project.selection.toList()
        : (_project.noteAt(_pointer.pitch, _pointer.col) is Note
              ? [_project.noteAt(_pointer.pitch, _pointer.col)!]
              : <Note>[]);
    setState(() {
      _yank = src.map((n) => n.copy()).toList();
      _status = 'yanked ${_yank.length} note(s)';
      _statusError = false;
      _revision++;
    });
  }

  void _cutSelection() {
    _pushUndo();
    final src = _project.selection.isNotEmpty
        ? _project.selection.toList()
        : (_project.noteAt(_pointer.pitch, _pointer.col) is Note
              ? [_project.noteAt(_pointer.pitch, _pointer.col)!]
              : <Note>[]);
    setState(() {
      _yank = src.map((n) => n.copy()).toList();
      if (_project.selection.isNotEmpty) {
        _project.track.notes.removeWhere((n) => _project.selection.contains(n));
        _project.selection.clear();
      } else if (src.isNotEmpty) {
        _project.track.notes.remove(src.first);
      }
      _boxAnchor = null;
      _boxSelecting = false;
      _grabNotes.clear();
      _grabUndoPushed = false;
      _status = 'cut ${_yank.length} note(s)';
      _statusError = false;
      _revision++;
    });
  }

  void _paste({required bool before}) {
    if (_yank.isEmpty) return;
    _pushUndo();
    setState(() {
      final baseCol = _yank.map((n) => n.start).reduce(math.min);
      final basePitch = _yank.map((n) => n.pitch).reduce(math.min);
      final deltaCol = _pointer.col - baseCol + (before ? -1 : 0);
      final deltaPitch = _pointer.pitch - basePitch;
      final degreeDelta = _scaleKeysActive
          ? _scaleIndexFor(_scaleRowPitches, _pointer.pitch) -
                _scaleIndexFor(_scaleRowPitches, basePitch)
          : 0;
      for (final n in _yank) {
        final copy = n.copy()
          ..start = (n.start + deltaCol).clamp(0, _project.totalSteps - 1)
          ..pitch = _scaleKeysActive
              ? _stepPitch(n.pitch, degreeDelta)
              : (n.pitch + deltaPitch).clamp(0, 127);
        _project.track.notes.add(copy);
      }
      _status = 'pasted ${_yank.length} note(s)';
      _statusError = false;
      _revision++;
    });
  }

  void _transpose(int delta) {
    _pushUndo();
    setState(() {
      final targets = _project.selection.isNotEmpty
          ? _project.selection.toList()
          : _project.track.notes.toList();
      for (final n in targets) {
        n.pitch = _stepPitch(n.pitch, delta);
      }
      _status = 'transpose ${delta > 0 ? '+' : ''}$delta';
      _statusError = false;
      _revision++;
    });
  }

  void _quantize() {
    _pushUndo();
    setState(() {
      final div = _project.stepsPerBeat;
      for (final n in _project.track.notes) {
        n.start = (n.start / div).round() * div;
      }
      _status = 'quantized to 1/4 beat';
      _statusError = false;
      _revision++;
    });
  }

  void _undoAction() {
    if (_undo.isEmpty) {
      _status = 'already at oldest change';
      _statusError = true;
      _touch();
      return;
    }
    _redo.add(_snapshot());
    final prev = _undo.removeLast();
    setState(() {
      _grabNotes.clear();
      _boxSelecting = false;
      _grabUndoPushed = false;
      _project.track.notes
        ..clear()
        ..addAll(prev.map((n) => n.copy()));
      _project.selection.clear();
      _status = 'undo';
      _statusError = false;
      _revision++;
    });
  }

  void _redoAction() {
    if (_redo.isEmpty) {
      _status = 'already at newest change';
      _statusError = true;
      _touch();
      return;
    }
    _undo.add(_snapshot());
    final next = _redo.removeLast();
    setState(() {
      _grabNotes.clear();
      _boxSelecting = false;
      _grabUndoPushed = false;
      _project.track.notes
        ..clear()
        ..addAll(next.map((n) => n.copy()));
      _project.selection.clear();
      _status = 'redo';
      _statusError = false;
      _revision++;
    });
  }

  // ------------------------------------------------------------ transport
  void _togglePlay() {
    if (_playing) {
      _pause();
    } else {
      // A quick re-press while paused restarts from bar 1 (like a double
      // tap on the transport); a later press just resumes where it stopped.
      if (_pausedAt != null &&
          DateTime.now().difference(_pausedAt!) <
              const Duration(milliseconds: 900)) {
        _playCol = 0;
      }
      _play();
    }
  }

  /// Seconds one piano-roll step lasts at the project tempo.
  double get _secPerStep => 60.0 / _project.bpm / _project.stepsPerBeat;

  /// Channel a note preview plays on: GM channel 10 for a drum track,
  /// otherwise the active track's own channel.
  int get _previewChannel => isDrumTrack(_project.track)
      ? drumMidiChannel
      : _project.track.channel;

  void _play() {
    _playTimer?.cancel();
    _pausedAt = null;
    final scheduled = _scheduleSequence();
    final stepMs = (_secPerStep * 1000).round();
    _playTimer = Timer.periodic(Duration(milliseconds: math.max(10, stepMs)), (
      _,
    ) {
      if (!mounted) return;
      setState(() {
        _playCol = (_playCol + 1) % _project.totalSteps;
        _revision++;
      });
    });
    setState(() {
      _playing = true;
      // Spell out what went into the engine: "no notes yet" is the honest
      // answer for a silent start, and it is visible without a debugger.
      _status = scheduled == 0
          ? 'PLAYING · no notes yet'
          : 'PLAYING · $scheduled note(s)';
      _statusError = false;
      _revision++;
    });
  }

  /// Push every track's notes into the engine as one looping sequence and
  /// start it at the visual playhead. The transport used to move the playhead
  /// without ever scheduling a note, so playback (drums included) was silent.
  /// Returns how many notes were scheduled.
  int _pushSequenceToEngine() {
    final step = _secPerStep;
    var scheduled = 0;
    _audio.clearMidiSequence();
    final hasSolo = _project.tracks.any((t) => t.solo);
    for (final track in _project.tracks) {
      if (track.mute || (hasSolo && !track.solo)) continue;
      _audio.setTrackInstrument(track.channel, track.instrument);
      for (final n in track.notes) {
        _audio.addMidiNote(
          n.pitch,
          start: n.start * step,
          duration: n.len * step,
          velocity: n.vel / 127.0,
          channel: track.channel,
        );
        scheduled++;
      }
    }
    _audio.setLoopDuration(_project.totalSteps * step);
    return scheduled;
  }

  int _scheduleSequence() {
    // Restarting while notes ring would leave them held forever: the old
    // sequence (and its note-offs) is about to disappear.
    _audio.allSoundsOff();
    final scheduled = _pushSequenceToEngine();
    _audio.setPlayheadTime(_playCol * _secPerStep);
    _audio.playDemo(true);
    return scheduled;
  }

  void _pause() {
    _playTimer?.cancel();
    _pausedAt = DateTime.now();
    _audio.playDemo(false);
    setState(() {
      _playing = false;
      _status = 'PAUSED';
      _statusError = false;
      _revision++;
    });
  }

  void _stop() {
    _playTimer?.cancel();
    _audio.playDemo(false);
    _audio.setPlayheadTime(0);
    setState(() {
      _playing = false;
      _playCol = 0;
      _status = 'STOPPED';
      _statusError = false;
      _revision++;
    });
  }

  // -------------------------------------------------------- project files
  Future<void> _openProjectPicker() async {
    final result = await showDialog<ProjectPickerResult>(
      context: context,
      barrierColor: const Color(0x99000000),
      builder: (context) => ProjectPicker(
        store: _projectStore,
        currentName: _project.name,
        accent: _accent.accent,
      ),
    );
    if (!mounted || result == null) return;
    switch (result.action) {
      case ProjectPickerAction.save:
        await _saveProject(result.name);
      case ProjectPickerAction.open:
        await _openProject(result.name);
      case ProjectPickerAction.exportMidi:
        await _exportMidi(name: result.name, promptSaveDialog: true);
      case ProjectPickerAction.exportWav:
        await _exportWav(name: result.name, promptSaveDialog: true);
    }
  }

  Future<void> _exportMidi({
    String? name,
    bool promptSaveDialog = false,
  }) async {
    final requested = name == null || name.trim().isEmpty
        ? _project.name
        : name.trim();
    try {
      final bytes = MidiExporter.encode(_project);
      await _writeExportedBytes(
        requested,
        'mid',
        'audio/midi',
        'MIDI',
        bytes,
        promptSaveDialog: promptSaveDialog,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'E: midi export failed: $error';
        _statusError = true;
        _revision++;
      });
    }
  }

  Future<void> _exportWav({String? name, bool promptSaveDialog = false}) async {
    final requested = name == null || name.trim().isEmpty
        ? _project.name
        : name.trim();
    try {
      final bytes = await _renderWavBytes();
      await _writeExportedBytes(
        requested,
        'wav',
        'audio/wav',
        'WAV',
        bytes,
        promptSaveDialog: promptSaveDialog,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'E: wav export failed: $error';
        _statusError = true;
        _revision++;
      });
    }
  }

  Future<Uint8List> _renderWavBytes() async {
    if (_audio.available && _audio.soundFontLoaded) {
      if (!_playing) {
        _pushSequenceToEngine();
      }
      final durationSeconds = math.max(0.1, _project.totalSteps * _secPerStep);
      final dir = await _projectStore.exportsDirectory();
      final tmpFile = File(
        '${dir.path}/.render_tmp_${DateTime.now().microsecondsSinceEpoch}.wav',
      );
      final ok = _audio.renderWav(
        tmpFile.path,
        durationSeconds: durationSeconds,
      );
      if (ok && await tmpFile.exists()) {
        try {
          final bytes = await tmpFile.readAsBytes();
          if (bytes.length > 44) return bytes;
        } finally {
          if (await tmpFile.exists()) await tmpFile.delete();
        }
      }
    }
    return WavExporter.encode(_project, masterVolume: _masterVolume);
  }

  Future<void> _writeExportedBytes(
    String requestedName,
    String extension,
    String mimeType,
    String label,
    Uint8List bytes, {
    required bool promptSaveDialog,
  }) async {
    if (promptSaveDialog) {
      final fileName = ProjectStore.exportFileNameFor(requestedName, extension);
      try {
        final uri = await FilePicker.saveFile(
          dialogTitle: 'Export $label',
          fileName: fileName,
          bytes: bytes,
          mimeType: mimeType,
          type: FileType.custom,
          allowedExtensions: [extension],
        );
        if (!mounted) return;
        if (uri == null) {
          setState(() {
            _status = 'export cancelled';
            _statusError = false;
            _revision++;
          });
          return;
        }
        final target = uri.path.isNotEmpty ? uri.path : uri.toString();
        setState(() {
          _status = 'exported $label · $target';
          _statusError = false;
          _revision++;
        });
        return;
      } on Object {
        // Native save dialog unavailable (tests/headless); fall back to store.
      }
    }

    final path = await _projectStore.exportBytes(
      requestedName,
      extension,
      bytes,
    );
    if (!mounted) return;
    setState(() {
      _status = 'exported $label · $path';
      _statusError = false;
      _revision++;
    });
  }

  Future<void> _saveProject(String? name) async {
    try {
      final path = await _projectStore.save(_project, name: name);
      if (!mounted) return;
      setState(() {
        _status = 'saved ${_project.name} · $path';
        _statusError = false;
        _revision++;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'E: save failed: $error';
        _statusError = true;
        _revision++;
      });
    }
  }

  Future<void> _openProject(String name) async {
    try {
      final project = await _projectStore.load(name);
      if (!mounted) return;
      _loadProject(project);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'E: $error';
        _statusError = true;
        _revision++;
      });
    }
  }

  void _loadProject(Project project) {
    if (project.tracks.isEmpty) {
      project.tracks.add(Track(name: 'Track 1'));
    }
    if (project.activeTrack < 0 ||
        project.activeTrack >= project.tracks.length) {
      project.activeTrack = 0;
    }
    for (var i = 0; i < project.tracks.length; i++) {
      final track = project.tracks[i];
      if (track.type != TrackType.drum) track.channel = _trackChannel(i);
    }

    _playTimer?.cancel();
    _rollTapTimer?.cancel();
    _audio.allSoundsOff();
    _audio.clearMidiSequence();
    _audio.playDemo(false);
    _audio.setPlayheadTime(0);
    for (final track in project.tracks) {
      _audio.setTrackInstrument(track.channel, track.instrument);
    }

    setState(() {
      _project = project;
      for (var i = 0; i < project.tracks.length; i++) {
        _syncArrangeTrackFromProject(i);
      }
      _playing = false;
      _playCol = 0;
      _pausedAt = null;
      _view = ViewMode.roll;
      _viewCol = 0;
      _clipOpenTrack = -1;
      _arrangeCursorTrack = 0;
      _arrangeCursorStep = 0;
      _arrangeSelecting = false;
      _arrangeAnchorTrack = null;
      _arrangeAnchorStep = null;
      _pointer
        ..col = 0
        ..mode = InputMode.normal;
      _pointer.pitch = _snapPitch(
        project.track.notes.isEmpty ? 60 : project.track.notes.first.pitch,
      );
      _viewLowPitch = _layout.shiftLowPitch(48, 0);
      _viewLowPitch = _layout.revealLowPitch(_viewLowPitch, _pointer.pitch);
      _project.selection.clear();
      _undo.clear();
      _redo.clear();
      _yank = [];
      _lastChords = [];
      _grabNotes.clear();
      _grabUndoPushed = false;
      _boxAnchor = null;
      _boxSelecting = false;
      _chordPending = false;
      _dragBase.clear();
      _dragging = false;
      _scrollAxis = '';
      _rollTapCount = 0;
      _lastRollTapPos = null;
      _showCmd = '';
      _status = 'opened ${project.name} · ${project.tracks.length} track(s)';
      _statusError = false;
      _revision++;
    });
  }

  Future<void> _listProjects() async {
    try {
      final projects = await _projectStore.list();
      if (!mounted) return;
      setState(() {
        if (projects.isEmpty) {
          _status = 'no saved projects · :w <name> saves one';
          _statusError = false;
        } else {
          final names = projects
              .take(6)
              .map((project) => project.name)
              .join(', ');
          final more = projects.length > 6 ? ' …' : '';
          _status = 'projects (${projects.length}): $names$more · :e <name>';
          _statusError = false;
        }
        _revision++;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'E: $error';
        _statusError = true;
        _revision++;
      });
    }
  }

  Future<void> _showStorage() async {
    try {
      final directory = await _projectStore.projectsDirectory();
      if (!mounted) return;
      setState(() {
        _status = 'projects folder: ${directory.path}';
        _statusError = false;
        _revision++;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'E: storage unavailable: $error';
        _statusError = true;
        _revision++;
      });
    }
  }

  // ------------------------------------------------------------- commands
  void _runCommand(String raw) {
    final input = raw.trim();
    AppLog.instance.debug('CMD', '> $input');
    setState(() {
      _commandBuffer = '';
      _pointer.mode = InputMode.normal;
    });
    if (input.isEmpty) {
      _touch();
      return;
    }
    final parts = input.split(RegExp(r'\s+'));
    final cmd = parts.first;
    final args = parts.skip(1).toList();
    // Rectangle select: `:ctrl+1.1-E4,1.2-C4` (bar.beat-note pairs).
    if (cmd.startsWith('ctrl+')) {
      _selectBox(cmd.substring(5));
      setState(() => _revision++);
      return;
    }
    switch (cmd) {
      case 'q':
      case 'q!':
        _status = "can't quit Flutter app; close the window";
      case 'w':
      case 'write':
        unawaited(_saveProject(args.isEmpty ? null : args.join(' ')));
      case 'e':
      case 'edit':
      case 'open':
        if (args.isEmpty) {
          unawaited(_openProjectPicker());
        } else {
          unawaited(_openProject(args.join(' ')));
        }
      case 'ls':
      case 'files':
      case 'projects':
        unawaited(_listProjects());
      case 'storage':
        unawaited(_showStorage());
      case 'export':
        if (args.isEmpty) {
          unawaited(_openProjectPicker());
        } else {
          final fmt = args.first.toLowerCase();
          final exportName = args.skip(1).join(' ');
          if (fmt == 'midi' || fmt == 'mid') {
            unawaited(_exportMidi(name: exportName));
          } else if (fmt == 'wav') {
            unawaited(_exportWav(name: exportName));
          } else {
            _status = 'E: usage: :export midi|wav [name]';
            _statusError = true;
          }
        }
      case 'midi':
        unawaited(_exportMidi(name: args.join(' ')));
      case 'wav':
        unawaited(_exportWav(name: args.join(' ')));
      case 'pal':
      case 'theme':
        final name = args.isEmpty ? '' : args.first;
        _accent = DawTheme.byName(name);
        _status = 'theme: ${_accent.name}';
        _statusError = false;
      case 'crt':
        _crtOn = args.isNotEmpty && args.first == 'on';
        _status = 'crt ${_crtOn ? 'on' : 'off'}';
        _statusError = false;
      case 'ghost':
        _ghostOn = args.isEmpty || args.first != 'off';
        _status = 'ghost ${_ghostOn ? 'on' : 'off'}';
        _statusError = false;
      case 'scale':
        _setScale(args);
      case 'raga':
        _cmdRaga(args);
      case 'chord':
        _makeChord(args);
      case 'prog':
      case 'progression':
        _cmdProgression(args);
      case 'strum':
        _cmdStrum(args);
      case 'bass':
        _cmdBass(args);
      case 'beat':
        _cmdBeat(args);
      case 'drum':
        _cmdDrumTrack(args);
      case 'tala':
        _cmdTala(args);
      case 'theka':
        _cmdTheka(args);
      case 'accent':
        _cmdAccent(args);
      case 'alapa':
      case 'dhrupad':
      case 'kheyal':
      case 'tarana':
      case 'tappa':
      case 'thumri':
        _cmdStyle(cmd, args);
      case 'meed':
        _applyOrnament(hin.Ornament.meed, args);
      case 'gamak':
        _applyOrnament(hin.Ornament.gamak, args);
      case 'ash':
        _applyOrnament(hin.Ornament.ash, args);
      case 'gitkari':
        _applyOrnament(hin.Ornament.gitkari, args);
      case 'bhushika':
        _applyOrnament(hin.Ornament.bhushika, args);
      case 'turn':
      case 'svaravarta':
        _applyOrnament(hin.Ornament.turn, args);
      case 'inst':
      case 'instrument':
      case 'patch':
        _cmdInstrument(args);
      case 'bpm':
        final v = int.tryParse(args.isEmpty ? '' : args.first);
        if (v != null) {
          _project.bpm = v.clamp(20, 300);
          _status = 'bpm ${_project.bpm}';
          _statusError = false;
        } else {
          _status = 'E: bpm expects a number';
          _statusError = true;
        }
      case 'len':
        final v = int.tryParse(args.isEmpty ? '' : args.first);
        if (v != null) {
          _noteLen = v.clamp(1, 64);
          _status = 'len $_noteLen';
          _statusError = false;
        } else {
          _status = 'E: len expects a number';
          _statusError = true;
        }
      case 'bar':
      case 'bars':
        if (args.isEmpty) {
          _status =
              'bars ${_barLabel(_project.totalBars)} · ${_project.totalSteps} steps';
          _statusError = false;
        } else {
          final v = double.tryParse(args.first.replaceAll(',', '.'));
          if (v == null) {
            _status = 'E: bar expects a number (2 or 1.5)';
            _statusError = true;
          } else {
            _setBarLength(v);
          }
        }
      case 'bb':
      case 'beatbassline':
        _setView(ViewMode.beatBassline);
      case 'sidebar':
        setState(() {
          _sidebarOpen = args.isEmpty ? !_sidebarOpen : args.first == 'on';
          _status = 'sidebar ${_sidebarOpen ? 'on' : 'off'}';
          _statusError = false;
        });
      case 'split':
      case 'workspace':
        setState(() {
          _multiWindow = args.isEmpty ? !_multiWindow : args.first == 'on';
          _status = 'lmms multi-window ${_multiWindow ? 'on' : 'off'}';
          _statusError = false;
        });
      case 'view':
        final name = args.isEmpty ? '' : args.first;
        final match = _navViews
            .where(
              (v) =>
                  v.name.toLowerCase() == name.toLowerCase() ||
                  v.label.toLowerCase() == name.toLowerCase(),
            )
            .toList();
        if (match.isEmpty) {
          _status = 'E: unknown view: $name';
          _statusError = true;
        } else {
          _setView(match.first);
        }
      case 'lyrics':
        _setView(ViewMode.lyrics);
      case 'code':
      case 'music21':
        _setView(ViewMode.code);
      case 'help':
        _view = ViewMode.help;
        _status = 'help';
        _statusError = false;
      case 'play':
        _play();
      case 'stop':
        _stop();
      case 'pause':
        _pause();
      case 'version':
        _status = 'vimdaw 0.0.1 (M1/M2)';
        _statusError = false;
      default:
        _status = "E: unknown command: '$cmd'";
        _statusError = true;
    }
    setState(() => _revision++);
  }

  /// `:ctrl+1.1-E4,1.2-C4` — select every note whose start lies inside the
  /// rectangle between two `barnumber.beat-note` corners, then grab the
  /// selection so it can be nudged with h/j/k/l until CTRL is pressed again.
  void _selectBox(String payload) {
    final corners = payload.split(',');
    final a = corners.isNotEmpty ? _parseCorner(corners[0]) : null;
    final b = corners.length > 1 ? _parseCorner(corners[1]) : null;
    if (corners.length != 2 || a == null || b == null) {
      _status = 'E: usage :ctrl+1.1-E4,1.2-C4';
      _statusError = true;
      return;
    }
    final loCol = math.min(a.col, b.col);
    final hiCol = math.max(a.col, b.col);
    final loP = math.min(a.pitch, b.pitch);
    final hiP = math.max(a.pitch, b.pitch);
    setState(() {
      _project.selection
        ..clear()
        ..addAll(
          _project.track.notes.where(
            (n) =>
                n.start >= loCol &&
                n.start <= hiCol &&
                n.pitch >= loP &&
                n.pitch <= hiP,
          ),
        );
      _grabNotes
        ..clear()
        ..addAll(_project.selection);
      _grabUndoPushed = false;
      _pointer.pitch = _snapPitch(loP);
      _pointer.col = loCol.clamp(0, _project.totalSteps - 1);
      _status = _grabNotes.isEmpty
          ? 'box selected nothing'
          : 'box: grabbed ${_grabNotes.length} note(s) · CTRL release';
      _statusError = _grabNotes.isEmpty;
      _revision++;
    });
    if (_grabNotes.isNotEmpty) _ensureVisible();
  }

  /// Parse a `1.1-E4` corner (bar.beat + note name) into a `(col, pitch)`.
  ({int col, int pitch})? _parseCorner(String raw) {
    final m = RegExp(r'^\s*(\d+)\.(\d+)-([A-Ga-g])(#|b)?(-?\d+)\s*$')
        .firstMatch(raw);
    if (m == null) return null;
    final bar = int.parse(m.group(1)!);
    final beat = int.parse(m.group(2)!);
    const base = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
    var p = base[m.group(3)!.toUpperCase()]!;
    if (m.group(4) == '#') p += 1;
    if (m.group(4) == 'b') p -= 1;
    final pitch = (int.parse(m.group(5)!) + 1) * 12 + p;
    final col =
        (bar - 1) * _project.stepsPerBar + (beat - 1) * _project.stepsPerBeat;
    return (col: col, pitch: pitch);
  }

  /// `:scale` with no args reports the key; `:scale on|off` toggles the row
  /// highlight; `:scale keys on|off` shows only scale rows; `:scale root
  /// [name]` sets the project key signature.
  void _setScale(List<String> args) {
    if (args.isEmpty) {
      _status =
          'scale: ${theory.noteNames[_project.scaleRoot]} ${_project.scaleName}'
          ' · ${_scaleKeysOnly ? 'scale keys' : 'chromatic'}';
      _statusError = false;
      return;
    }
    if (args.first == 'on' || args.first == 'off') {
      final on = args.first == 'on';
      setState(() {
        _showScale = on;
        _status = 'scale overlay ${on ? 'on' : 'off'}';
        _statusError = false;
        _revision++;
      });
      return;
    }
    if (args.first == 'keys' || args.first == 'mode') {
      final next = args.length > 1 ? args[1] : '';
      if (next != 'on' && next != 'off' && next.isNotEmpty) {
        _status = 'E: usage :scale keys on|off';
        _statusError = true;
        return;
      }
      final on = next.isEmpty ? !_scaleKeysOnly : next == 'on';
      _applyScale(
        _project.scaleRoot,
        _project.scaleName,
        keysOnly: on,
        message:
            'scale keys ${on ? 'on · only scale rows' : 'off · chromatic rows'}',
      );
      return;
    }
    final root = _rootPc(args.first);
    if (root == null) {
      // `:scale minor` changes the mode and keeps the root.
      final mode = _scaleByName(args.join(' '));
      if (mode.isEmpty) {
        _status =
            'E: unknown root or scale "${args.first}"'
            ' (try :scale D Minor)';
        _statusError = true;
        return;
      }
      _applyScale(
        _project.scaleRoot,
        mode,
        message:
            'scale: ${theory.noteNames[_project.scaleRoot]} $mode'
            '${_scaleKeysOnly ? ' · scale keys' : ''}',
      );
      return;
    }
    final wanted = args.skip(1).join(' ');
    String name = _project.scaleName;
    if (wanted.isNotEmpty) {
      final match = _scaleByName(wanted);
      if (match.isEmpty) {
        _status = 'E: unknown scale "$wanted"';
        _statusError = true;
        return;
      }
      name = match;
    }
    _applyScale(
      root,
      name,
      message:
          'scale: ${theory.noteNames[root]} $name'
          '${_scaleKeysOnly ? ' · scale keys' : ''}',
    );
  }

  /// Apply a key/scale change, optionally switching the roll to scale rows.
  void _applyScale(int root, String name, {bool? keysOnly, String? message}) {
    setState(() {
      _project.scaleRoot = root;
      _project.scaleName = name;
      if (keysOnly != null) _scaleKeysOnly = keysOnly;
      if (_scaleKeysActive) {
        _pointer.pitch = _snapPitch(_pointer.pitch);
        _viewLowPitch = _layout.shiftLowPitch(_viewLowPitch, 0);
      }
      _status =
          message ??
          'scale: ${theory.noteNames[root]} $name'
              '${_scaleKeysOnly ? ' · scale keys' : ''}';
      _statusError = false;
      _revision++;
    });
    _ensureVisible();
  }

  /// Ableton-style scale mode: hide every chromatic row and leave one row per
  /// scale step. The keyboard gutter keeps showing Western + Sargam + degree
  /// labels for the surviving rows.
  void _toggleScaleMode() {
    final on = !_scaleKeysOnly;
    _applyScale(
      _project.scaleRoot,
      _project.scaleName,
      keysOnly: on,
      message:
          'scale mode ${on ? 'on · only scale rows' : 'off · chromatic rows'}',
    );
  }

  /// `:chord [type]` harmonises the selection (or the note under the cursor)
  /// into a chord — `Major` by default — and selects the added tones.
  void _makeChord(List<String> args) {
    final wanted = args.isEmpty ? 'Major' : args.join(' ');
    final shape = theory.namedChordShapes.keys.firstWhere(
      (k) => k.toLowerCase() == wanted.toLowerCase(),
      orElse: () => '',
    );
    if (shape.isEmpty) {
      _status = 'E: chord "<${theory.namedChordShapes.keys.join('|')}>"';
      _statusError = true;
      return;
    }
    _chordFor(shape);
  }

  void _applyChordKey(String? shape) {
    if (shape == null) {
      setState(() {
        _status = 'E: chord key? M m a d s t';
        _statusError = true;
        _revision++;
      });
      return;
    }
    _chordFor(shape);
  }

  /// Build [shape] on every selected note (or the note under the cursor,
  /// or a new root at the cursor) and select the tones that were added.
  void _chordFor(String shape) {
    final under = _project.noteAt(_pointer.pitch, _pointer.col);
    final roots = _project.selection.isNotEmpty
        ? _project.selection.toList()
        : (under != null ? [under] : <Note>[]);
    if (roots.isEmpty) {
      // Create a root note at the cursor so chord can be built on empty cells.
      _pushUndo();
      final root = Note(
        pitch: _pointer.pitch,
        start: _pointer.col,
        len: _noteLen,
        vel: 100,
      );
      _project.track.notes.add(root);
      roots.add(root);
    }
    final offsets = theory.namedChordShapes[shape]!;
    _pushUndo();
    final created = <Note>[];
    for (final n in roots) {
      for (final off in offsets.skip(1)) {
        final p = n.pitch + off;
        if (p < 0 || p > 127) continue;
        if (_project.noteAt(p, n.start) != null) continue;
        final note = Note(pitch: p, start: n.start, len: n.len, vel: n.vel);
        _project.track.notes.add(note);
        created.add(note);
      }
    }
    setState(() {
      _project.selection.addAll(created);
      _status = 'chord $shape · +${created.length} note(s)';
      _statusError = created.isEmpty;
      _revision++;
    });
    _audio.previewNote(
      roots.first.pitch,
      velocity: 100,
      channel: _project.track.channel,
    );
  }

  // -------------------------------------------------------- theory commands
  List<tc.ChordSpec> _parseChords(String spec) => tc.parseProgression(
    spec,
    keyRoot: _project.scaleRoot,
    scaleName: _project.scaleName,
  );

  String _barLabel(double bars) {
    final rounded = (bars * 100).round() / 100;
    if (rounded == rounded.roundToDouble()) return rounded.toInt().toString();
    return rounded.toString();
  }

  /// Resize the song to [bars] bars (fractions allowed, e.g. 1.5). The step
  /// count is rounded to the nearest 16th; notes are left intact so lengthening
  /// the song again brings back anything beyond the new end.
  void _setBarLength(double bars) {
    if (!bars.isFinite || bars <= 0) {
      setState(() {
        _status = 'E: bar expects a positive number';
        _statusError = true;
        _revision++;
      });
      return;
    }
    final wanted = bars.clamp(0.25, 256.0).toDouble();
    final newSteps = (wanted * _project.stepsPerBar).round();
    setState(() {
      _project.totalBars = wanted;
      _pointer.col = _pointer.col.clamp(0, newSteps - 1);
      if (_playCol >= newSteps) _playCol = 0;
      _arrangeCursorStep = _arrangeCursorStep.clamp(0, newSteps - 1);
      _autoStep = _autoStep.clamp(0, newSteps - 1);
      _status = 'bars ${_barLabel(_project.totalBars)} · $newSteps steps';
      _statusError = false;
      _revision++;
    });
    if (_playing) _scheduleSequence();
    _ensureVisible();
  }

  /// Grow the project so generated notes actually fall inside the grid.
  void _extendBars(Iterable<Note> notes) {
    var end = 0;
    for (final n in notes) {
      end = math.max(end, n.end);
    }
    final bars = (end / _project.stepsPerBar).ceil();
    if (bars > _project.totalBars) _project.totalBars = bars.toDouble();
  }

  void _addGenerated(List<Note> notes, String status) {
    if (notes.isEmpty) {
      _status = 'E: nothing to place';
      _statusError = true;
      return;
    }
    _extendBars(notes);
    _pushUndo();
    _project.track.notes.addAll(notes);
    _project.selection.clear();
    _status = status;
    _statusError = false;
  }

  /// `:prog pop` / `:prog I V vi IV` — one chord per bar from the cursor.
  void _cmdProgression(List<String> args) {
    final spec = args.isEmpty ? 'pop' : args.join(' ');
    try {
      final chords = _parseChords(spec);
      _lastChords = chords;
      _addGenerated(
        tc.progressionNotes(
          chords,
          startCol: _pointer.col,
          barLen: _project.stepsPerBar,
        ),
        'prog $spec · ${chords.length} chord(s)',
      );
    } on tc.TheoryError catch (e) {
      _status = 'E: ${e.message}';
      _statusError = true;
    }
  }

  /// The last token of a `:strum` command when it can only be a strum
  /// pattern (`d-uu-u`, `x`, …) rather than a chord (`D`, `iv`).
  bool _isStrumPattern(String token) {
    if (token.isEmpty) return false;
    for (final ch in token.split('')) {
      if (!'dDuUxX-._'.contains(ch)) return false;
    }
    if (token.length == 1) return 'dux'.contains(token);
    return true;
  }

  /// `:strum i v iv d-uu-u` — strummed chords, one bar each. A pattern after
  /// `|` may contain spaces (`:strum i v iv | d - u u - u`).
  void _cmdStrum(List<String> args) {
    var tokens = [...args];
    if (tokens.isEmpty) {
      _status = 'E: usage :strum i v iv d-uu-u';
      _statusError = true;
      return;
    }
    String? pattern;
    final joined = tokens.join(' ');
    if (joined.contains('|')) {
      final parts = joined.split('|');
      tokens = parts[0]
          .trim()
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty)
          .toList();
      final tail = parts.length > 1 ? parts[1].trim().replaceAll(' ', '') : '';
      if (tail.isNotEmpty) pattern = tail;
    }

    var upVoices = 2;
    int? upVelocity;
    int? downVelocity;
    var mutedLength = 1;
    var gate = 1.0;
    double? subdivision;
    final flags = <String>[];
    for (final token in [...tokens]) {
      final eq = token.indexOf('=');
      if (eq <= 0) continue;
      final key = token.substring(0, eq);
      final value = token.substring(eq + 1);
      String? error;
      switch (key) {
        case 'up':
          final n = int.tryParse(value);
          if (n == null || n < 1) {
            error = 'up needs a positive voice count';
          } else {
            upVoices = n;
          }
        case 'uvel':
          final n = int.tryParse(value);
          if (n == null || n < 1 || n > 127) {
            error = 'uvel needs 1..127';
          } else {
            upVelocity = n;
          }
        case 'dvel':
          final n = int.tryParse(value);
          if (n == null || n < 1 || n > 127) {
            error = 'dvel needs 1..127';
          } else {
            downVelocity = n;
          }
        case 'mute':
          final n = int.tryParse(value);
          if (n == null || n < 1) {
            error = 'mute needs a positive length';
          } else {
            mutedLength = n;
          }
        case 'gate':
          final n = double.tryParse(value);
          if (n == null || n <= 0) {
            error = 'gate needs a positive number';
          } else {
            gate = n;
          }
        case 'grid':
          final beats = _project.beatsPerBar;
          switch (value) {
            case '4':
              subdivision = beats.toDouble();
            case '8':
              subdivision = (beats * 2).toDouble();
            case '16':
              subdivision = (beats * 4).toDouble();
            case 't':
            case 'triplet':
              subdivision = (beats * 3).toDouble();
            default:
              error = 'grid needs 4, 8, 16 or triplet';
          }
        default:
          continue;
      }
      tokens.remove(token);
      if (error != null) {
        _status = 'E: $error';
        _statusError = true;
        return;
      }
      flags.add(token);
    }

    if (pattern == null && tokens.length > 1 && _isStrumPattern(tokens.last)) {
      pattern = tokens.removeLast();
    }
    pattern ??= 'd';

    try {
      final chords = _parseChords(tokens.join(' '));
      _lastChords = chords;
      _addGenerated(
        tc.strumProgression(
          chords,
          startCol: _pointer.col,
          barLen: _project.stepsPerBar,
          pattern: pattern,
          upVoices: upVoices,
          upVelocity: upVelocity,
          downVelocity: downVelocity,
          mutedLength: mutedLength,
          gate: gate,
          stepsPerBeat: _project.stepsPerBeat,
          subdivision: subdivision,
        ),
        'strum ${tokens.join(' ')} | $pattern'
        '${flags.isEmpty ? '' : ' · ${flags.join(' ')}'}',
      );
    } on tc.TheoryError catch (e) {
      _status = 'E: ${e.message}';
      _statusError = true;
    }
  }

  /// `:bass` (reuses the last progression) / `:bass I V | walk`.
  void _cmdBass(List<String> args) {
    final walking = args.contains('walk');
    final spec = args.where((a) => a != 'walk').join(' ');
    try {
      final chords = spec.isEmpty
          ? (_lastChords.isNotEmpty ? _lastChords : _parseChords('I V vi IV'))
          : _parseChords(spec);
      _lastChords = chords;
      _addGenerated(
        tc.bassNotes(
          chords,
          startCol: _pointer.col,
          barLen: _project.stepsPerBar,
          stepsPerBeat: _project.stepsPerBeat,
          walking: walking,
        ),
        'bass · ${chords.length} bar(s)${walking ? ' · walking' : ''}',
      );
    } on tc.TheoryError catch (e) {
      _status = 'E: ${e.message}';
      _statusError = true;
    }
  }

  /// `:beat b001` — drop a rhythm-library pattern at the cursor.
  void _cmdBeat(List<String> args) {
    final query = args.isEmpty ? 'b001' : args.join(' ');
    final pattern = tc.findPattern('b', query);
    if (pattern == null) {
      _status = 'E: unknown beat pattern: $query';
      _statusError = true;
      return;
    }
    _addGenerated(
      tc.patternNotes(
        pattern,
        startCol: _pointer.col,
        keyRoot: _project.scaleRoot,
      ),
      'beat ${pattern.id} · ${pattern.title}',
    );
  }

  /// `:drum on|off|toggle` — the active track's roll shows GM drum names
  /// (KICK, SNARE, …) instead of note names; any other argument loads a
  /// rhythm pattern, so `:drum b001` works like `:beat b001`.
  void _cmdDrumTrack(List<String> args) {
    final arg = args.isEmpty ? 'toggle' : args.first.toLowerCase();
    if (arg != 'on' && arg != 'off' && arg != 'toggle') {
      _cmdBeat(args);
      return;
    }
    final wasDrum = isDrumTrack(_project.track);
    final on =
        arg == 'on' ||
        (arg == 'toggle' && _project.track.type != TrackType.drum);
    _project.track.type = on ? TrackType.drum : TrackType.synth;
    if (on) {
      if (!wasDrum) _project.track.instrument = 0;
      _project.track.channel = drumMidiChannel;
      _audio.setTrackInstrument(drumMidiChannel, _project.track.instrument);
    } else {
      _project.track.channel = _project.activeTrack;
      _audio.setTrackInstrument(
        _project.track.channel,
        _project.track.instrument,
      );
    }
    _syncArrangeTrackFromProject(_project.activeTrack);
    if (_playing) _scheduleSequence();
    _status = on
        ? 'drum track · the roll keys read KICK SNARE …'
        : 'melodic track · GM program names';
    _statusError = false;
  }

  // ------------------------------------------------------- Hindusthani theory
  /// Pull an optional tala name (possibly two words) and a trailing cycle
  /// count off the argument list; `:theka teebra 3` or `:kheyal ektala`.
  ({hin.Tala tala, int cycles}) _parseTalaArgs(
    List<String> args, {
    String fallback = 'Tritala',
  }) {
    final tokens = [...args];
    var cycles = 1;
    if (tokens.isNotEmpty) {
      final n = int.tryParse(tokens.last);
      if (n != null) {
        cycles = n.clamp(1, 64);
        tokens.removeLast();
      }
    }
    var tala = tokens.isEmpty ? null : hin.findTala(tokens.join(' '));
    tala ??= _activeTala;
    tala ??= hin.findTala(fallback);
    tala ??= hin.defaultTala;
    return (tala: tala, cycles: cycles);
  }

  /// `:tala [name|none]` — choose the active cycle. `:tala` alone reports it.
  void _cmdTala(List<String> args) {
    if (args.isEmpty) {
      final t = _activeTala;
      _status = t == null
          ? 'tala: none · options: ${hin.talaNames}'
          : 'tala: ${t.name} · ${t.summary}';
      _statusError = false;
      return;
    }
    final first = args.first.toLowerCase();
    if (first == 'none' || first == 'off') {
      setState(() {
        _activeTala = null;
        _status = 'tala: cleared';
        _statusError = false;
        _revision++;
      });
      return;
    }
    final tala = hin.findTala(args.join(' '));
    if (tala == null) {
      _status = 'E: unknown tala "${args.join(' ')}" · ${hin.talaNames}';
      _statusError = true;
      return;
    }
    setState(() {
      _activeTala = tala;
      _status = 'tala ${tala.name} · ${tala.summary}';
      _statusError = false;
      _revision++;
    });
  }

  /// Switch the active track to the GM drum kit so a Theka can sound.
  void _makeTrackDrum() {
    final track = _project.track;
    if (isDrumTrack(track)) return;
    track.type = TrackType.drum;
    track.instrument = 0;
    track.channel = drumMidiChannel;
    _audio.setTrackInstrument(drumMidiChannel, track.instrument);
    _syncArrangeTrackFromProject(_project.activeTrack);
  }

  /// `:theka [tala] [cycles]` — one stroke per Pada: Sam=KICK, Tali=SNARE,
  /// Khali=CLOSED HAT, placed from the cursor on the active (drum) track.
  void _cmdTheka(List<String> args) {
    final p = _parseTalaArgs(args);
    final notes = hin.thekaNotes(
      p.tala,
      startCol: _pointer.col,
      stepsPerMatra: _project.stepsPerBeat,
      repeats: p.cycles,
    );
    _makeTrackDrum();
    _addGenerated(
      notes,
      'theka ${p.tala.name} x${p.cycles} · '
      'KICK=Sam SNARE=Tali HAT=Khali · ${notes.length} stroke(s)',
    );
    if (_playing) _scheduleSequence();
  }

  /// `:accent [tala]` — re-velocity the selection (or the whole track) from the
  /// tala grid: Sam/Tali louder, Khali softer.
  void _cmdAccent(List<String> args) {
    final p = _parseTalaArgs(args);
    final source = _project.selection.isNotEmpty
        ? _project.selection.toList()
        : _project.track.notes.toList();
    if (source.isEmpty) {
      _status = 'E: accent needs notes to re-velocity';
      _statusError = true;
      return;
    }
    final origin = source.map((n) => n.start).reduce(math.min);
    _pushUndo();
    final count = hin.applyTalaAccentsInPlace(
      source,
      p.tala,
      originCol: origin,
      stepsPerMatra: _project.stepsPerBeat,
    );
    setState(() {
      _status = 'accent ${p.tala.name} · $count note(s)';
      _statusError = false;
      _revision++;
    });
  }

  /// `:alapa|:dhrupad|:kheyal|:tarana|:tappa|:thumri` — the Riti generators
  /// from Part 5, built on the project's current key and scale.
  void _cmdStyle(String style, List<String> args) {
    final keyRoot = _project.scaleRoot;
    final scaleName = _project.scaleName;
    final step = _project.stepsPerBeat;
    final bar = _project.stepsPerBar;
    switch (style) {
      case 'alapa':
        final bars = (int.tryParse(args.isEmpty ? '' : args.first) ?? 2).clamp(
          1,
          64,
        );
        _addGenerated(
          hin.alapaNotes(
            keyRoot: keyRoot,
            scaleName: scaleName,
            startCol: _pointer.col,
            stepsPerBar: bar,
            stepsPerBeat: step,
            bars: bars,
          ),
          'alapa · $scaleName · $bars bar(s)',
        );
      case 'tappa':
        final bars = (int.tryParse(args.isEmpty ? '' : args.first) ?? 2).clamp(
          1,
          64,
        );
        _addGenerated(
          hin.tappaNotes(
            keyRoot: keyRoot,
            scaleName: scaleName,
            startCol: _pointer.col,
            stepsPerBar: bar,
            stepsPerBeat: step,
            bars: bars,
          ),
          'tappa · $scaleName · $bars bar(s)',
        );
      case 'dhrupad':
        final p = _parseTalaArgs(args, fallback: 'Chautala');
        _addGenerated(
          hin.dhrupadNotes(
            tala: p.tala,
            keyRoot: keyRoot,
            scaleName: scaleName,
            startCol: _pointer.col,
            stepsPerMatra: step,
            cycles: p.cycles,
          ),
          'dhrupad ${p.tala.name} x${p.cycles} · $scaleName',
        );
      case 'kheyal':
        final p = _parseTalaArgs(args);
        _addGenerated(
          hin.kheyalNotes(
            tala: p.tala,
            keyRoot: keyRoot,
            scaleName: scaleName,
            startCol: _pointer.col,
            stepsPerMatra: step,
            cycles: p.cycles,
          ),
          'kheyal ${p.tala.name} x${p.cycles} · $scaleName',
        );
      case 'tarana':
        final p = _parseTalaArgs(args);
        _addGenerated(
          hin.taranaNotes(
            tala: p.tala,
            keyRoot: keyRoot,
            scaleName: scaleName,
            startCol: _pointer.col,
            stepsPerMatra: step,
            cycles: p.cycles,
          ),
          'tarana ${p.tala.name} x${p.cycles} · $scaleName',
        );
      case 'thumri':
        final p = _parseTalaArgs(args, fallback: 'Dadra');
        _addGenerated(
          hin.thumriNotes(
            tala: p.tala,
            keyRoot: keyRoot,
            scaleName: scaleName,
            startCol: _pointer.col,
            stepsPerMatra: step,
            cycles: p.cycles,
          ),
          'thumri ${p.tala.name} x${p.cycles} · $scaleName',
        );
    }
  }

  /// `:meed|:gamak|:ash|:gitkari|:bhushika|:turn [up|down] [inv]` — decorate
  /// the selection (or the note under the cursor). Each original note is
  /// replaced by the ornament's notes and the new notes become the selection.
  void _applyOrnament(hin.Ornament kind, List<String> args) {
    final under = _project.noteAt(_pointer.pitch, _pointer.col);
    final targets = _project.selection.isNotEmpty
        ? _project.selection.toList()
        : (under != null ? [under] : <Note>[]);
    if (targets.isEmpty) {
      _status = 'E: ${kind.name} needs a note under the cursor or a selection';
      _statusError = true;
      return;
    }
    final lowered = args.map((a) => a.toLowerCase()).toList();
    final fromBelow =
        !lowered.contains('up') &&
        !lowered.contains('above') &&
        !lowered.contains('high');
    final inverted =
        lowered.contains('inv') ||
        lowered.contains('inverted') ||
        lowered.contains('flip');
    _pushUndo();
    final created = <Note>[];
    for (final n in targets) {
      _project.track.notes.remove(n);
      created.addAll(
        hin.ornamentNote(
          n,
          kind: kind,
          keyRoot: _project.scaleRoot,
          scaleName: _project.scaleName,
          fromBelow: fromBelow,
          inverted: inverted,
          stepsPerBeat: _project.stepsPerBeat,
        ),
      );
    }
    _extendBars(created);
    _project.track.notes.addAll(created);
    setState(() {
      _project.selection
        ..clear()
        ..addAll(created);
      _status = '${kind.name} · ${targets.length} note(s) → ${created.length}';
      _statusError = false;
      _revision++;
    });
  }

  /// `:instrument piano` / `:inst 118` — name or program number lookup.
  void _cmdInstrument(List<String> args) {
    final q = args.join(' ').trim();
    final drum = isDrumTrack(_project.track);
    if (q.isEmpty) {
      _status = drum
          ? 'inst ${gmDrumKitName(_project.track.instrument)} (drum kit)'
          : 'inst ${gmProgramName(_project.track.instrument)} '
                '(program ${_project.track.instrument + 1})';
      _statusError = false;
      return;
    }
    GmInstrument? hit;
    final num = int.tryParse(q);
    if (num != null) {
      final program = num >= 1 && num <= 128 ? num - 1 : num;
      if (program >= 0 && program < 128) {
        hit = gmInstruments[program];
      }
    }
    if (hit == null) {
      final lower = q.toLowerCase();
      for (final e in [...gmDrumKits, ...gmInstruments]) {
        if (e.name.toLowerCase() == lower) {
          hit = e;
          break;
        }
      }
      if (hit == null) {
        for (final e in [...gmDrumKits, ...gmInstruments]) {
          if (e.name.toLowerCase().contains(lower)) {
            hit = e;
            break;
          }
        }
      }
    }
    if (hit == null) {
      _status = 'E: unknown instrument "$q"';
      _statusError = true;
      return;
    }
    _applyInstrument(hit);
  }

  /// Load [hit] onto [trackIndex] (or the active track): remember it, push the
  /// program to the engine channel the track plays on, and let the user hear it.
  void _applyInstrument(GmInstrument hit, {int? trackIndex}) {
    final idx = (trackIndex ?? _project.activeTrack).clamp(
      0,
      math.max(_project.tracks.length, _arrangeTracks.length) - 1,
    );
    final target = _ensureProjectTrack(idx);
    final wasDrum = isDrumTrack(target);
    setState(() {
      if (hit.drum) {
        target.type = TrackType.drum;
        target.channel = drumMidiChannel;
        target.instrument = hit.program;
        _audio.setTrackInstrument(drumMidiChannel, hit.program);
        _status = '${hit.name} · drum kit · roll names read horizontally';
      } else {
        if (wasDrum) {
          target.type = TrackType.synth;
          target.channel = _trackChannel(idx);
        }
        target.instrument = hit.program;
        _audio.setTrackInstrument(target.channel, hit.program);
        _status = 'inst ${hit.name} (program ${hit.program + 1})';
      }
      _syncArrangeTrackFromProject(idx);
      _statusError = false;
      _revision++;
    });
    _audio.previewNote(
      _pointer.pitch,
      velocity: 100,
      channel: hit.drum ? drumMidiChannel : target.channel,
    );
    if (_playing) _scheduleSequence();
  }

  /// Open the instrument picker for a specific track in the arrangement view.
  void _openTrackInstrumentPicker(int trackIndex) {
    final idx = trackIndex.clamp(0, _arrangeTracks.length - 1);
    setState(() {
      _arrangeCursorTrack = idx;
      _ensureProjectTrack(idx);
      _project.activeTrack = idx;
      _revision++;
    });
    _openInstrumentPickerForTrack(idx);
  }

  /// Toolbar chip -> tap-to-load General MIDI picker.
  void _openInstrumentPicker() =>
      _openInstrumentPickerForTrack(_project.activeTrack);

  void _openInstrumentPickerForTrack(int trackIndex) {
    final track = _ensureProjectTrack(trackIndex);
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(18),
        child: InstrumentPicker(
          activeProgram: track.instrument,
          activeDrum: isDrumTrack(track),
          accent: _accent.accent,
          onSelected: (hit) {
            Navigator.of(ctx).pop();
            _applyInstrument(hit, trackIndex: trackIndex);
          },
        ),
      ),
    );
  }

  void _previewRagaNotes(List<Note> notes) {
    for (final timer in _ragaPreviewTimers) {
      timer.cancel();
    }
    _ragaPreviewTimers.clear();
    if (notes.isEmpty) return;
    final msPerStep =
        60000.0 / _project.bpm / math.max(1, _project.stepsPerBeat);
    for (final note in notes) {
      final delay = (note.start * msPerStep).round().clamp(0, 60000);
      _ragaPreviewTimers.add(
        Timer(Duration(milliseconds: delay), () {
          _audio.previewNote(
            note.pitch,
            velocity: note.vel.clamp(1, 127),
            channel: _previewChannel,
          );
        }),
      );
    }
  }

  void _insertRagaNotes(List<Note> notes, String label) {
    _insertPhraseNotes(notes, 'raga $label');
  }

  void _insertLyricsNotes(List<Note> notes, String label) {
    _insertPhraseNotes(notes, 'lyrics · $label');
  }

  List<Note> _notesInTimeOrder(Iterable<Note> notes) {
    final ordered = notes.toList()
      ..sort(
        (a, b) => a.start == b.start
            ? a.pitch.compareTo(b.pitch)
            : a.start.compareTo(b.start),
      );
    return ordered;
  }

  String _lyricTextFor(List<Note> notes) {
    final buffer = StringBuffer();
    for (final note in notes) {
      final lyric = note.lyric;
      if (lyric == null || lyric.isEmpty) continue;
      if (buffer.isNotEmpty) buffer.write(' ');
      buffer.write(note.lyricContinues ? '$lyric-' : lyric);
    }
    return buffer.toString();
  }

  /// Long-press in the roll selects notes; this button opens the syllable
  /// editor for the current selection.
  Future<void> _openLyricNoteEditor() async {
    final selected = _notesInTimeOrder(_project.selection);
    if (selected.isEmpty) {
      setState(() {
        _status = 'E: long-press a note to select it first';
        _statusError = true;
        _revision++;
      });
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(18),
        child: LyricNoteEditor(
          noteCount: selected.length,
          initialText: _lyricTextFor(selected),
          accent: _accent.accent,
          onApply: (parts) => _applyLyricParts(selected, parts),
        ),
      ),
    );
  }

  void _applyLyricParts(List<Note> notes, List<LyricSyllablePart> parts) {
    final ordered = _notesInTimeOrder(notes);
    if (ordered.isEmpty) return;
    _pushUndo();
    setState(() {
      final placed = math.min(parts.length, ordered.length);
      for (var i = 0; i < ordered.length; i++) {
        final note = ordered[i];
        if (i < parts.length) {
          note.lyric = parts[i].text;
          note.lyricContinues = parts[i].continues;
        } else {
          note.lyric = null;
          note.lyricContinues = false;
        }
      }
      if (parts.isEmpty) {
        _status = 'lyrics cleared · ${ordered.length} note(s)';
        _statusError = false;
      } else {
        _status =
            'lyrics · $placed syllable(s) → $placed of ${ordered.length} note(s)';
        _statusError = parts.length > ordered.length;
      }
      _revision++;
    });
  }

  /// Applies edits from the Code tab back onto the piano-roll notes. Only
  /// tracks declared in the script (or referenced by add_note calls) are
  /// replaced, so untouched tracks and their settings survive.
  void _applyCodeNotes(Music21ParseResult result, bool allTracks) {
    var changed = false;
    final indices = <int>{...result.definedTracks, ...result.notesByTrack.keys};
    for (final index in indices) {
      if (index < 0 || index >= _project.tracks.length) continue;
      final next = result.notesForTrack(index).map((n) => n.copy()).toList();
      if (!_sameNotes(_project.tracks[index].notes, next)) {
        _project.tracks[index].notes = next;
        changed = true;
      }
    }
    if (!changed) return;
    var maxEnd = 0;
    for (final track in _project.tracks) {
      for (final note in track.notes) {
        if (note.end > maxEnd) maxEnd = note.end;
      }
    }
    if (maxEnd > _project.totalSteps) {
      _project.totalBars = (maxEnd / _project.stepsPerBar).ceilToDouble();
    }
    setState(() {
      _status =
          'code (${allTracks ? 'all' : 'active'}) → ${result.noteCount} note(s)';
      _statusError = false;
      _revision++;
    });
  }

  bool _sameNotes(List<Note> a, List<Note> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.pitch != y.pitch ||
          x.start != y.start ||
          x.len != y.len ||
          x.vel != y.vel) {
        return false;
      }
    }
    return true;
  }

  void _insertPhraseNotes(List<Note> notes, String label) {
    if (notes.isEmpty) return;
    for (final timer in _ragaPreviewTimers) {
      timer.cancel();
    }
    _ragaPreviewTimers.clear();
    final offset = _pointer.col;
    final shifted = [
      for (final note in notes)
        Note(
          pitch: note.pitch,
          start: note.start + offset,
          len: note.len,
          vel: note.vel,
          lyric: note.lyric,
          lyricContinues: note.lyricContinues,
        ),
    ];
    setState(() {
      _addGenerated(shifted, '$label · ${notes.length} note(s)');
      _revision++;
    });
  }

  /// `:raga` opens the guide; `:raga <name|number>` selects a raga so its
  /// Amsa/Varjita/Nyasa rows are tinted without opening the dialog; `:raga off`
  /// clears the tint.
  void _cmdRaga(List<String> args) {
    if (args.isEmpty) {
      _openRagaGuide();
      return;
    }
    final query = args.join(' ');
    if (query == 'off' || query == 'none' || query == 'clear') {
      setState(() {
        _activeRaga = null;
        _status = 'raga guide off';
        _statusError = false;
        _revision++;
      });
      return;
    }
    final matches = searchRagas(query);
    if (matches.isEmpty) {
      setState(() {
        _status = 'E: no raga "$query"';
        _statusError = true;
        _revision++;
      });
      return;
    }
    final raga = matches.first;
    setState(() {
      _activeRaga = raga;
      _status = 'raga ${raga.number} ${raga.name} · ${cleanField(raga.amsas)}';
      _statusError = false;
      _revision++;
    });
  }

  void _openRagaGuide() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(18),
        child: RagaGuidePanel(
          initialKeyRoot: _project.scaleRoot,
          stepsPerBeat: _project.stepsPerBeat,
          accent: _accent.accent,
          onPreview: _previewRagaNotes,
          onInsert: (notes, label) {
            _insertRagaNotes(notes, label);
            Navigator.of(ctx).pop();
          },
          onActiveChanged: (raga) {
            if (!mounted) return;
            setState(() {
              _activeRaga = raga;
              _revision++;
            });
          },
        ),
      ),
    );
  }

  void _openScalePicker() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(18),
        child: ScalePicker(
          activeRoot: _project.scaleRoot,
          activeScale: _project.scaleName,
          keysOnly: _scaleKeysOnly,
          activeRagaNumber: _activeRaga?.number,
          accent: _accent.accent,
          onChanged: (root, scale, keysOnly) {
            _applyScale(root, scale, keysOnly: keysOnly);
          },
          onRagaChanged: (raga) {
            setState(() {
              _activeRaga = raga;
              if (raga != null) {
                _status =
                    'raga ${raga.number} ${raga.name} · '
                    '${theory.noteNames[_project.scaleRoot]} '
                    '${_project.scaleName}';
                _statusError = false;
              }
              _revision++;
            });
          },
        ),
      ),
    );
  }

  /// Notes a resize acts on: the grab, else the selection, else the note under
  /// the cursor.
  List<Note> _resizeTargets() => _grabNotes.isNotEmpty
      ? _grabNotes
      : _project.selection.isNotEmpty
      ? _project.selection.toList()
      : [
          if (_project.noteAt(_pointer.pitch, _pointer.col) != null)
            _project.noteAt(_pointer.pitch, _pointer.col)!,
        ];

  /// Grow/shrink the grabbed set, the selection, or the note under the cursor.
  void _changeLength(int delta) {
    final targets = _resizeTargets();
    if (targets.isEmpty) {
      setState(() {
        _status = 'E: no note to resize';
        _statusError = true;
        _revision++;
      });
      return;
    }
    _pushUndo();
    setState(() {
      for (final n in targets) {
        n.len = (n.len + delta).clamp(1, _project.totalSteps - n.start);
      }
      _status =
          '${delta > 0 ? 'longer' : 'shorter'} · ${targets.length} note(s)';
      _statusError = false;
      _revision++;
    });
    _ensureVisible();
  }

  /// Standard note values (`1/32`…`1`) as lengths in steps for the current
  /// grid. Finer values than the grid can represent collapse to one step and
  /// are de-duplicated.
  List<int> _lengthCycle() {
    final whole = _project.stepsPerBar;
    final out = <int>[];
    for (final denom in const [32, 16, 8, 4, 2, 1]) {
      final v = math.max(1, (whole / denom).round());
      if (!out.contains(v)) out.add(v);
    }
    return out;
  }

  String _lengthLabel(int len) {
    final whole = _project.stepsPerBar;
    if (len >= whole) return '1';
    final denom = (whole / len).round();
    return '1/$denom';
  }

  /// `i` on a selection: advance every note to the next standard note value.
  void _cycleLength() {
    final targets = _resizeTargets();
    if (targets.isEmpty) {
      setState(() {
        _status = 'E: no note to resize';
        _statusError = true;
        _revision++;
      });
      return;
    }
    final cycle = _lengthCycle();
    final current = targets.first.len;
    final next = cycle.firstWhere(
      (v) => v > current,
      orElse: () => cycle.first,
    );
    _pushUndo();
    setState(() {
      for (final n in targets) {
        n.len = next.clamp(1, _project.totalSteps - n.start);
      }
      _status = 'len ${_lengthLabel(next)} · ${targets.length} note(s)';
      _statusError = false;
      _revision++;
    });
    _ensureVisible();
  }

  /// Fuzzy scale lookup: exact name first, then substring (`Minor` -> Natural
  /// Minor, `Pentatonic` -> Major Pentatonic).
  String _scaleByName(String wanted) {
    final w = wanted.toLowerCase();
    for (final k in theory.scales.keys) {
      if (k.toLowerCase() == w) return k;
    }
    for (final k in theory.scales.keys) {
      if (k.toLowerCase().contains(w)) return k;
    }
    return '';
  }

  /// Parse a note name (`C`, `C#`, `Db`, `A`) to a pitch-class 0..11.
  int? _rootPc(String s) {
    final m = RegExp(r'^([A-Ga-g])(#|b)?$').firstMatch(s.trim());
    if (m == null) return null;
    const base = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
    var p = base[m.group(1)!.toUpperCase()]!;
    if (m.group(2) == '#') p += 1;
    if (m.group(2) == 'b') p -= 1;
    return (p % 12 + 12) % 12;
  }

  void _cyclePalette() {
    final list = DawTheme.accents;
    final i = list.indexWhere((a) => a.name == _accent.name);
    _accent = list[(i + 1) % list.length];
    setState(() {
      _status = 'theme: ${_accent.name}';
      _statusError = false;
      _revision++;
    });
  }

  void _cancel() {
    setState(() {
      _pointer.mode = InputMode.normal;
      _pointer.clearCount();
      _pointer.clearPending();
      _grabNotes.clear();
      _boxSelecting = false;
      _grabUndoPushed = false;
      _project.selection.clear();
      _boxAnchor = null;
      _chordPending = false;
      _commandBuffer = '';
      _status = '';
      _statusError = false;
      _revision++;
    });
  }

  // -------------------------------------------------------------- gestures
  /// Tap counting for the roll: one tap moves the cursor immediately, a
  /// second tap within 400ms adds/selects a note, a third arms chord mode.
  /// Manual timers keep single taps instant (a GestureDetector double-tap
  /// would delay every tap by the double-tap timeout).
  void _onRollTapUp(Offset local) {
    final pos = local;
    if (_rollTapCount > 0 &&
        (_lastRollTapPos == null || (_lastRollTapPos! - pos).distance > 36)) {
      _rollTapCount = 0;
    }
    _rollTapTimer?.cancel();
    _rollTapCount++;
    _lastRollTapPos = pos;

    if (_rollTapCount >= 3) {
      _rollTapCount = 0;
      _lastRollTapPos = null;
      _onTripleTapAt(local);
      return;
    }
    if (_rollTapCount == 1) {
      _onSingleTapAt(local);
    } else {
      _onDoubleTapAt(local);
    }
    _rollTapTimer = Timer(const Duration(milliseconds: 400), () {
      _rollTapCount = 0;
      _lastRollTapPos = null;
    });
  }

  ({int pitch, int col})? _cellAt(Offset local) {
    final l = _layout;
    final x = local.dx.floor();
    final y = local.dy.floor();
    if (!l.inGrid(x, y)) return null;
    return (
      pitch: l.pitchForY(y).clamp(0, 127),
      col: l.colForX(x).clamp(0, _project.totalSteps - 1),
    );
  }

  void _onSingleTapAt(Offset local) {
    final cell = _cellAt(local);
    if (cell == null) return;
    if (_project.selection.isNotEmpty ||
        _boxAnchor != null ||
        _grabNotes.isNotEmpty) {
      setState(() {
        _project.selection.clear();
        _boxAnchor = null;
        _boxSelecting = false;
        _grabNotes.clear();
        _grabUndoPushed = false;
        _revision++;
      });
    }
    // Move cursor only; drawing now happens on double tap.
    setState(() {
      _pointer.pitch = cell.pitch.clamp(0, 127);
      _pointer.col = cell.col.clamp(0, _project.totalSteps - 1);
      _revision++;
    });
    final drums = isDrumTrack(_project.track);
    _audio.previewNote(
      _pointer.pitch,
      velocity: 90,
      channel: drums ? drumMidiChannel : _previewChannel,
    );
    _ensureVisible();
  }

  void _onDoubleTapAt(Offset local) {
    final cell = _cellAt(local);
    if (cell == null) return;
    if (_pointer.mode == InputMode.draw || _pointer.mode == InputMode.erase) {
      // Draw/erase on double tap
      _teleport(cell.pitch, cell.col);
      return;
    }
    final existing = _project.noteAt(cell.pitch, cell.col);
    setState(() {
      _project.selection.clear();
      if (existing != null) {
        _project.selection.add(existing);
        _status = 'selected note';
      } else {
        _pushUndo();
        _addNote(cell.pitch, cell.col);
        final added = _project.noteAt(cell.pitch, cell.col);
        if (added != null) _project.selection.add(added);
        _status = 'note added';
      }
      _pointer.pitch = cell.pitch;
      _pointer.col = cell.col;
      _boxAnchor = null;
      _boxSelecting = false;
      _statusError = false;
      _revision++;
    });
    _audio.previewNote(
      cell.pitch,
      velocity: 90,
      channel: _project.track.channel,
    );
    _ensureVisible();
  }

  void _onTripleTapAt(Offset local) {
    final cell = _cellAt(local);
    if (cell == null) return;
    final onNote = _project.noteAt(cell.pitch, cell.col) != null;
    if (!onNote && _project.selection.isEmpty) {
      _onSingleTapAt(local);
      return;
    }
    _enterChordMode();
  }

  /// Long-press selects note(s) so lyrics can be assigned. On drum tracks it
  /// keeps the old quick-delete gesture.
  void _onLongPressAt(Offset local) {
    final cell = _cellAt(local);
    if (cell == null) return;
    final note = _project.noteAt(cell.pitch, cell.col);
    if (note == null) return;
    if (isDrumTrack(_project.track)) {
      _pushUndo();
      setState(() {
        _project.track.notes.remove(note);
        _project.selection.remove(note);
        _grabNotes.remove(note);
        _status = 'long-press · deleted hit';
        _statusError = false;
        _revision++;
      });
      return;
    }
    setState(() {
      _pointer.pitch = cell.pitch;
      _pointer.col = cell.col;
      if (_project.selection.contains(note)) {
        // Keep existing selection; button remains available.
      } else if (_project.selection.isEmpty) {
        _project.selection.add(note);
      } else {
        // Add to selection so multiple notes can receive syllables in order.
        _project.selection.add(note);
      }
      final count = _project.selection.length;
      _status = count == 1
          ? 'note selected · tap Lyric to add syllables'
          : '$count notes selected · tap Lyric to add syllables';
      _statusError = false;
      _revision++;
    });
    _ensureVisible();
  }

  void _handleAccessory(String action) {
    switch (action) {
      case 'shift':
        _toggleSticky(shift: true);
      case 'ctrl':
        _toggleGrab();
      case 'alt':
        _toggleSticky(alt: true);
      case 'esc':
        _clearSticky();
        _cancel();
      case 'tab':
        _clearSticky();
        final i = _navViews.indexOf(_view);
        _setView(_navViews[(i + 1) % _navViews.length]);
      case 'home':
        _clearSticky();
        _handleAction(DawAction.barStart);
      case 'end':
        _clearSticky();
        _handleAction(DawAction.barEnd);
      case 'play':
        _clearSticky();
        _handleAction(DawAction.playPause);
      case 'left':
        _virtualMove(dx: -1);
      case 'right':
        _virtualMove(dx: 1);
      case 'up':
        _virtualMove(dy: 1);
      case 'down':
        _virtualMove(dy: -1);
      case 'command':
        _clearSticky();
        _handleAction(DawAction.enterCommand);
      case 'palette':
        _clearSticky();
        _cyclePalette();
    }
  }

  void _toggleSticky({
    bool shift = false,
    bool ctrl = false,
    bool alt = false,
    bool space = false,
  }) {
    setState(() {
      if (shift) _stickyShift = !_stickyShift;
      if (ctrl) _stickyCtrl = !_stickyCtrl;
      if (alt) _stickyAlt = !_stickyAlt;
      if (space) _stickySpace = !_stickySpace;
      _showCmd = shift
          ? (_stickyShift ? 'SHIFT' : '')
          : ctrl
          ? (_stickyCtrl ? 'CTRL' : '')
          : alt
          ? (_stickyAlt ? 'ALT' : '')
          : (_stickySpace ? 'SPACE' : '');
      _revision++;
    });
    _showCmdTimer?.cancel();
    _showCmdTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() {
        _showCmd = '';
        _revision++;
      });
    });
  }

  void _clearSticky() {
    if (!_stickyShift && !_stickyCtrl && !_stickyAlt && !_stickySpace) return;
    setState(() {
      _stickyShift = false;
      _stickyCtrl = false;
      _stickyAlt = false;
      _stickySpace = false;
      _revision++;
    });
  }

  /// Arrow buttons honour the sticky modifiers:
  ///   shift + horizontal -> beat,  ctrl + horizontal -> bar
  ///   shift + vertical   -> octave pointer, ctrl + vertical -> octave transpose
  void _virtualMove({int dx = 0, int dy = 0}) {
    final shift = _stickyShift;
    _clearSticky();
    if (dy != 0) {
      _move(shift ? (dy > 0 ? 12 : -12) : dy, 0);
    } else {
      _move(0, shift ? dx * _project.stepsPerBeat : dx);
    }
  }

  /// A finger drag starts one of three jobs: scrolling from the gutter /
  /// ruler edge, moving a selected note, or painting (DRAW/ERASE) as before.
  void _onPanStartAt(Offset local) {
    _panStartLocal = local;
    final x = local.dx.floor();
    final y = local.dy.floor();

    final inGutter = x < RollLayout.keyW && y >= RollLayout.rulerH;
    final inRuler = y < RollLayout.rulerH && x >= RollLayout.keyW;
    final inCorner = x < RollLayout.keyW && y < RollLayout.rulerH;
    if (inGutter || inRuler || inCorner) {
      _scrollAxis = inCorner ? 'both' : (inGutter ? 'pitch' : 'time');
      _scrollStart = (low: _viewLowPitch, col: _viewCol);
      _dragging = false;
      return;
    }
    _scrollAxis = '';

    final cell = _cellAt(local);
    if (cell == null) {
      _dragging = false;
      return;
    }
    final under = _project.noteAt(cell.pitch, cell.col);
    if (under == null || !_project.selection.contains(under)) {
      _dragging = false;
      return;
    }
    _pushUndo();
    _dragging = true;
    _dragCell = cell;
    _dragBase = [for (final n in _project.selection) (n, n.pitch, n.start)];
    setState(() {
      _status = 'moving ${_dragBase.length} note(s)';
      _statusError = false;
      _revision++;
    });
  }

  void _onPanAt(Offset local) {
    if (_scrollAxis.isNotEmpty &&
        _scrollStart != null &&
        _panStartLocal != null) {
      final dx = local.dx - _panStartLocal!.dx;
      final dy = local.dy - _panStartLocal!.dy;
      setState(() {
        if (_scrollAxis != 'time') {
          // Dragging the gutter down walks towards the higher keys.
          final rows = (dy / RollLayout.cellH).round();
          _viewLowPitch = _layout.shiftLowPitch(_scrollStart!.low, rows);
        }
        if (_scrollAxis != 'pitch') {
          final cols = (dx / RollLayout.cellW).round();
          _viewCol = (_scrollStart!.col - cols).clamp(
            0,
            math.max(0, _project.totalSteps - 1),
          );
        }
        _revision++;
      });
      return;
    }
    if (_dragging) {
      final cell = _cellAt(local);
      if (cell == null || _dragCell == null) return;
      final dPitch = cell.pitch - _dragCell!.pitch;
      final dCol = cell.col - _dragCell!.col;
      if (dPitch == 0 && dCol == 0) return;
      final dScale = _scaleKeysActive
          ? _scaleIndexFor(_scaleRowPitches, cell.pitch) -
                _scaleIndexFor(_scaleRowPitches, _dragCell!.pitch)
          : 0;
      setState(() {
        for (final (n, p0, s0) in _dragBase) {
          n.pitch = _scaleKeysActive
              ? _stepPitch(p0, dScale)
              : (p0 + dPitch).clamp(0, 127);
          n.start = (s0 + dCol).clamp(0, _project.totalSteps - n.len);
        }
        _pointer.pitch = cell.pitch;
        _pointer.col = (_dragCell!.col + dCol).clamp(
          0,
          _project.totalSteps - 1,
        );
        _revision++;
      });
      return;
    }

    final cell = _cellAt(local);
    if (cell == null) return;
    if (_pointer.mode == InputMode.draw) {
      _pushUndo();
      _paintLine(_pointer.pitch, _pointer.col, cell.pitch, cell.col);
      setState(() {
        _pointer.pitch = cell.pitch;
        _pointer.col = cell.col;
        _revision++;
      });
    } else if (_pointer.mode == InputMode.erase) {
      _pushUndo();
      _eraseLine(_pointer.pitch, _pointer.col, cell.pitch, cell.col);
      setState(() {
        _pointer.pitch = cell.pitch;
        _pointer.col = cell.col;
        _revision++;
      });
    } else {
      _teleport(cell.pitch, cell.col);
    }
  }

  void _onPanEndAt(Offset local) {
    if (_dragging) {
      final moved = _dragBase.length;
      setState(() {
        _status = 'moved $moved note(s)';
        _statusError = false;
        _revision++;
      });
    }
    _dragging = false;
    _dragCell = null;
    _dragBase = [];
    _scrollAxis = '';
    _panStartLocal = null;
    _scrollStart = null;
  }

  /// Mouse wheel / trackpad: vertical scrolls the pitch view, horizontal
  /// scrolls in time.
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta;
    final rows = (delta.dy / RollLayout.cellH).round();
    final cols = (delta.dx / RollLayout.cellW).round();
    setState(() {
      if (rows != 0) {
        // Wheel down walks the view towards the lower keys.
        _viewLowPitch = _layout.shiftLowPitch(_viewLowPitch, -rows);
      }
      if (cols != 0) {
        _viewCol = (_viewCol + cols).clamp(
          0,
          math.max(0, _project.totalSteps - 1),
        );
      }
      _revision++;
    });
  }

  // ---------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    _syncArrangeClipsFromProject();
    final insets = MediaQuery.viewInsetsOf(context);
    final safe = MediaQuery.paddingOf(context);
    return focus_mgr.FocusManagerScope(
      manager: _focusManager,
      child: AlwaysOnKeyboard(
        onKey: _onKey,
        onText: _onText,
        onSubmit: _onTextSubmit,
        child: Material(
          type: MaterialType.transparency,
          child: ColoredBox(
            color: DawColors.bg,
            child: Padding(
              // Keep the whole UI inside the safe area and lift it above the soft
              // keyboard, so the extra-keys row sits on the keyboard's top edge.
              padding: EdgeInsets.only(
                top: math.max(0.0, safe.top),
                bottom: math.max(0.0, insets.bottom),
                left: math.max(0.0, safe.left),
                right: math.max(0.0, safe.right),
              ),
              child: Column(
                children: [
                  _buildToolbar(),
                  _buildTabs(),
                  Expanded(child: _buildWorkspace()),
                  _buildStatusBar(),
                  _buildAccessory(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspace() {
    final mainView =
        _multiWindow && _isDockableView(_view) && _clipOpenTrack < 0
        ? _buildMultiWindowWorkspace()
        : _buildSingleView(_view);

    if (!_sidebarOpen) return mainView;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LmmsSidebar(
          projectStore: _projectStore,
          accent: _accent.accent,
          activeProgram: _project.track.instrument,
          activeDrum: isDrumTrack(_project.track),
          onLoadInstrument: _loadInstrumentFromSidebar,
          onApplyPattern: _applySidebarPattern,
          onOpenProject: (name) => unawaited(_openProject(name)),
          onClose: () => setState(() => _sidebarOpen = false),
        ),
        Expanded(child: mainView),
      ],
    );
  }

  bool _isDockableView(ViewMode v) =>
      v == ViewMode.roll ||
      v == ViewMode.arrangement ||
      v == ViewMode.beatBassline ||
      v == ViewMode.mixer;

  Widget _buildMultiWindowWorkspace() {
    final panels = _dockedPanels.isEmpty ? {_view} : _dockedPanels;
    final left = <Widget>[
      if (panels.contains(ViewMode.arrangement))
        Expanded(
          child: _wrapLmmsWindow(
            ViewMode.arrangement,
            'SONG-EDITOR',
            Icons.view_timeline_rounded,
            _buildSingleView(ViewMode.arrangement),
          ),
        ),
      if (panels.contains(ViewMode.beatBassline)) ...[
        if (panels.contains(ViewMode.arrangement)) const SizedBox(height: 6),
        Expanded(
          child: _wrapLmmsWindow(
            ViewMode.beatBassline,
            'BEAT+BASSLINE EDITOR',
            Icons.grid_on_rounded,
            _buildSingleView(ViewMode.beatBassline),
          ),
        ),
      ],
    ];
    final right = <Widget>[
      if (panels.contains(ViewMode.roll))
        Expanded(
          flex: 3,
          child: _wrapLmmsWindow(
            ViewMode.roll,
            'PIANO-ROLL · ${_project.track.name}',
            Icons.piano_rounded,
            _buildSingleView(ViewMode.roll),
          ),
        ),
      if (panels.contains(ViewMode.mixer)) ...[
        if (panels.contains(ViewMode.roll)) const SizedBox(height: 6),
        Expanded(
          flex: 2,
          child: _wrapLmmsWindow(
            ViewMode.mixer,
            'FX-MIXER',
            Icons.tune_rounded,
            _buildSingleView(ViewMode.mixer),
          ),
        ),
      ],
    ];

    if (left.isEmpty && right.isEmpty) {
      return _buildSingleView(_view);
    }
    return Container(
      color: DawColors.bg,
      padding: const EdgeInsets.all(6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (left.isNotEmpty)
            Expanded(
              flex: right.isEmpty ? 1 : 5,
              child: Column(children: left),
            ),
          if (left.isNotEmpty && right.isNotEmpty) const SizedBox(width: 6),
          if (right.isNotEmpty)
            Expanded(
              flex: left.isEmpty ? 1 : 6,
              child: Column(children: right),
            ),
        ],
      ),
    );
  }

  Widget _wrapLmmsWindow(
    ViewMode mode,
    String title,
    IconData icon,
    Widget child,
  ) {
    return LmmsWindowFrame(
      title: title,
      icon: icon,
      active: _view == mode,
      accent: _accent.accent,
      onFocus: () {
        if (_view != mode) _setView(mode);
      },
      onClose: _dockedPanels.length > 1
          ? () => setState(() {
              _dockedPanels.remove(mode);
              if (_view == mode && _dockedPanels.isNotEmpty) {
                _view = _dockedPanels.first;
              }
            })
          : null,
      child: child,
    );
  }

  Widget _selectionActionButton({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    final color = enabled ? DawColors.text : DawColors.textFaint;
    return Material(
      key: key,
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: enabled ? onTap : null,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: lmmsBevelDecoration(
            color: enabled
                ? DawColors.surfaceHi
                : DawColors.surfaceAlt.withValues(alpha: 0.7),
            borderColor: enabled ? DawColors.border : DawColors.borderSoft,
            radius: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: enabled ? _accent.accent : color),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  label,
                  style: DawFonts.mono(
                    size: 8,
                    weight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _selectionActions() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _lyricSelectionButton(),
        const SizedBox(width: 5),
        _selectionActionButton(
          key: const Key('selection-yank-button'),
          icon: Icons.copy_rounded,
          label: 'COPY',
          onTap: _yankSelection,
        ),
        const SizedBox(width: 5),
        _selectionActionButton(
          key: const Key('selection-cut-button'),
          icon: Icons.content_cut_rounded,
          label: 'CUT',
          onTap: _cutSelection,
        ),
        const SizedBox(width: 5),
        _selectionActionButton(
          key: const Key('selection-paste-button'),
          icon: Icons.content_paste_rounded,
          label: 'PASTE',
          enabled: _yank.isNotEmpty,
          onTap: () => _paste(before: false),
        ),
        const SizedBox(width: 5),
        _selectionActionButton(
          key: const Key('selection-delete-button'),
          icon: Icons.delete_outline_rounded,
          label: 'DEL',
          onTap: _deleteSelection,
        ),
      ],
    );
  }

  Widget _rollTrackChip() {
    final index = _project.activeTrack;
    final track = _project.track;
    final label = 'T${index + 1} · ${track.name}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _selectionActionButton(
          key: const Key('roll-track-prev'),
          icon: Icons.chevron_left_rounded,
          label: '',
          enabled: _project.tracks.length > 1,
          onTap: () => _shiftTrack(-1),
        ),
        const SizedBox(width: 4),
        Container(
          constraints: const BoxConstraints(maxWidth: 150),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          alignment: Alignment.center,
          decoration: lmmsBevelDecoration(
            color: DawColors.surfaceAlt.withValues(alpha: 0.92),
            borderColor: _accent.accent,
            radius: 6,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DawFonts.mono(
              size: 9,
              weight: FontWeight.w700,
              color: _accent.accent,
            ),
          ),
        ),
        const SizedBox(width: 4),
        _selectionActionButton(
          key: const Key('roll-track-next'),
          icon: Icons.chevron_right_rounded,
          label: '',
          enabled: _project.tracks.length > 1,
          onTap: () => _shiftTrack(1),
        ),
      ],
    );
  }

  void _shiftTrack(int delta) {
    if (_project.tracks.isEmpty) return;
    final current = _project.activeTrack;
    final next = (current + delta) % _project.tracks.length;
    _syncArrangeTrackFromProject(next);
    _selectTrack(next);
  }

  Widget _lyricSelectionButton() {
    final count = _project.selection.length;
    return Material(
      key: const Key('lyric-selection-button'),
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: _openLyricNoteEditor,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: lmmsBevelDecoration(
            color: _accent.accent.withValues(alpha: 0.18),
            borderColor: _accent.accent,
            radius: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lyrics_rounded, size: 14, color: _accent.accent),
              const SizedBox(width: 5),
              Text(
                count == 1 ? 'LYRIC' : 'LYRIC ($count)',
                style: DawFonts.mono(
                  size: 9,
                  weight: FontWeight.w700,
                  color: _accent.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const double _rollSliderThickness = 16.0;

  Widget _buildPianoRollView(ViewMode view) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final sliderW = math.min(
          _rollSliderThickness,
          math.max(0.0, constraints.maxWidth - 1.0),
        );
        final sliderH = math.min(
          _rollSliderThickness,
          math.max(0.0, constraints.maxHeight - 1.0),
        );
        _canvasW = math.max(1, (constraints.maxWidth - sliderW).floor());
        _canvasH = math.max(1, (constraints.maxHeight - sliderH).floor());
        final layout = _layout;
        final scene = RollScene(
          project: _project,
          pointer: _pointer,
          layout: layout,
          view: view,
          mode: _pointer.mode,
          blinkOn: _blinkOn,
          playCol: _playCol,
          isPlaying: _playing,
          ghostOn: _ghostOn,
          showScale: _showScale,
          scaleName: _project.scaleName,
          scaleRoot: _project.scaleRoot,
          accent: _accent.accent,
          accent2: _accent.accent2,
          statusMessage: _status,
          showCmd: _showCmd,
          revision: _revision,
          boxAnchor: _boxAnchor,
          amsaPcs: pcsFromField(_activeRaga?.amsas),
          varjitaPcs: pcsFromField(_activeRaga?.varjita),
          nyasaPcs: pcsFromField(_activeRaga?.nyasa),
        );

        final totalCols = math.max(1, _project.totalSteps);
        final visibleCols = math.max(1, layout.cols);
        final maxCol = math.max(0, totalCols - visibleCols);

        final totalRows = layout.totalRows;
        final visibleRows = math.max(1, layout.rows);
        final maxLowIndex = layout.maxLowIndex;
        final currentLowIndex = layout.lowIndex.clamp(0, maxLowIndex);

        final topCapH = math.min(
          RollLayout.rulerH.toDouble(),
          math.max(0.0, constraints.maxHeight - sliderH),
        );
        final leftCapW = math.min(
          layout.gutterW.toDouble(),
          math.max(0.0, constraints.maxWidth - sliderW),
        );

        return Listener(
          key: const Key('piano-roll-root'),
          onPointerSignal: _onPointerSignal,
          child: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              dragStartBehavior: DragStartBehavior.down,
                              onTapUp: (d) => _onRollTapUp(d.localPosition),
                              onLongPressStart: (d) =>
                                  _onLongPressAt(d.localPosition),
                              onPanStart: (d) => _onPanStartAt(d.localPosition),
                              onPanUpdate: (d) => _onPanAt(d.localPosition),
                              onPanEnd: (d) => _onPanEndAt(d.localPosition),
                              child: SizedBox.expand(
                                child: CustomPaint(
                                  painter: PianoRollPainter(scene),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 8,
                            left: 8,
                            child: _rollTrackChip(),
                          ),
                          if (_project.selection.isNotEmpty)
                            Positioned(
                              bottom: 8,
                              right: 8,
                              child: _selectionActions(),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: sliderW,
                      child: Column(
                        children: [
                          Container(
                            height: topCapH,
                            decoration: const BoxDecoration(
                              color: DawColors.surfaceAlt,
                              border: Border(
                                left: BorderSide(color: DawColors.border),
                                bottom: BorderSide(color: DawColors.border),
                              ),
                            ),
                          ),
                          Expanded(
                            child: RollSlider(
                              key: const Key('roll-v-slider'),
                              axis: Axis.vertical,
                              inverted: true,
                              value: currentLowIndex,
                              maxValue: maxLowIndex,
                              visibleSpan: visibleRows,
                              totalSpan: totalRows,
                              accent: _accent.accent,
                              onChanged: (nextIndex) {
                                final nextPitch = layout.pitchAtRowIndex(
                                  nextIndex,
                                );
                                if (nextPitch == _viewLowPitch) return;
                                setState(() {
                                  _viewLowPitch = nextPitch;
                                  _revision++;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: sliderH,
                child: Row(
                  children: [
                    Container(
                      width: leftCapW,
                      decoration: const BoxDecoration(
                        color: DawColors.surface,
                        border: Border(
                          top: BorderSide(color: DawColors.border),
                          right: BorderSide(color: DawColors.border),
                        ),
                      ),
                    ),
                    Expanded(
                      child: RollSlider(
                        key: const Key('roll-h-slider'),
                        axis: Axis.horizontal,
                        value: _viewCol.clamp(0, maxCol),
                        maxValue: maxCol,
                        visibleSpan: visibleCols,
                        totalSpan: totalCols,
                        accent: _accent.accent,
                        onChanged: (nextCol) {
                          final clamped = nextCol.clamp(0, maxCol);
                          if (clamped == _viewCol) return;
                          setState(() {
                            _viewCol = clamped;
                            _revision++;
                          });
                        },
                      ),
                    ),
                    Container(
                      width: sliderW,
                      height: sliderH,
                      decoration: const BoxDecoration(
                        color: DawColors.surface,
                        border: Border(
                          top: BorderSide(color: DawColors.border),
                          left: BorderSide(color: DawColors.border),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSingleView(ViewMode view) {
    switch (view) {
      case ViewMode.roll:
        return _buildPianoRollView(view);
      case ViewMode.beatBassline:
        return BeatBasslineView(
          project: _project,
          layout: _layout,
          view: view,
          focusManager: _focusManager,
          accent: _accent,
          playCol: _playCol,
          isPlaying: _playing,
          onSelectTrack: _selectTrack,
          onOpenTrackInRoll: (i) {
            _selectTrack(i);
            _setView(ViewMode.roll);
          },
          onToggleMute: _toggleTrackMute,
          onToggleSolo: _toggleTrackSolo,
          onToggleStep: _toggleBeatBasslineStep,
          onTrackMixChanged: _updateTrackMixInts,
          onAddTrack: _addTrack,
          onAddDrumTrack: _addDrumTrack,
        );
      case ViewMode.mixer:
        return MixerView(
          project: _project,
          layout: _layout,
          view: view,
          focusManager: _focusManager,
          accent: _accent,
          isPlaying: _playing,
          playCol: _playCol,
          onChannelChanged: _onMixerChannelChanged,
          onMasterVolumeChanged: _setMasterVolume,
          onTrackSync: _syncTrackFromMixer,
        );
      case ViewMode.arrangement:
        return ArrangementView(
          project: _project,
          layout: _layout,
          view: view,
          focusManager: _focusManager,
          accent: _accent,
          tracks: _arrangeTracks,
          cursorTrack: _arrangeCursorTrack,
          cursorStep: _arrangeCursorStep,
          playCol: _playCol,
          selecting: _arrangeSelecting,
          anchorTrack: _arrangeAnchorTrack,
          anchorStep: _arrangeAnchorStep,
          revision: _revision,
          onAddTrack: _addTrack,
          onAddDrumTrack: _addDrumTrack,
          onTrackTap: _arrangeTapTrack,
          onTimelineTap: _arrangeTapTimeline,
          onClipTap: _arrangeTapClip,
          onClipOpen: (trackIndex, clip) => _openClipInRoll(clip),
          onTrackOpen: _arrangeOpenTrack,
          onTrackMute: _toggleTrackMute,
          onTrackSolo: _toggleTrackSolo,
          onTrackMixChanged: (index, vol, pan) => _updateTrackMixInts(
            index,
            (vol * 127).round().clamp(0, 127),
            (pan * 63).round().clamp(-64, 63),
          ),
          onTrackRename: _renameTrack,
          onTrackInstrumentTap: _openTrackInstrumentPicker,
        );
      case ViewMode.sample:
        return BrowserView(
          project: _project,
          layout: _layout,
          view: view,
          focusManager: _focusManager,
          accent: _accent,
          categories: _browserCategories,
          categoryIndex: _browserCategory,
          entries: _browserEntries,
          selectedIndex: _browserIndex,
          activeProgram: _project.track.instrument,
          activeDrum: isDrumTrack(_project.track),
          onCategoryTap: (i) => setState(() {
            _browserCategory = i;
            _browserIndex = 0;
            _revision++;
          }),
          onEntryTap: (i) => setState(() {
            _browserIndex = i;
            _revision++;
          }),
        );
      case ViewMode.automation:
        return AutomationView(
          project: _project,
          layout: _layout,
          view: view,
          focusManager: _focusManager,
          accent: _accent,
          lanes: _autoLanes,
          laneIndex: _autoLaneIndex,
          cursorStep: _autoStep,
          cursorValue: _autoValue,
          onLaneTap: (i) => setState(() {
            _autoLaneIndex = i;
            _revision++;
          }),
        );
      case ViewMode.lyrics:
        return LyricsView(
          project: _project,
          view: view,
          focusManager: _focusManager,
          accent: _accent,
          controller: _lyricsController,
          cursorStep: _pointer.col,
          onPreview: _previewRagaNotes,
          onInsert: _insertLyricsNotes,
        );
      case ViewMode.code:
        return CodeView(
          project: _project,
          view: view,
          focusManager: _focusManager,
          accent: _accent,
          onApplyNotes: _applyCodeNotes,
        );
      case ViewMode.help:
        return _buildHelpView();
      case ViewMode.debug:
        return const DebugView();
    }
  }

  void _onMixerChannelChanged(MixerChannel ch) {}

  void _setMasterVolume(double value) {
    final v = value.clamp(0.0, 1.0);
    setState(() {
      _masterVolume = v;
      _revision++;
    });
    _audio.setVolume(v);
  }

  void _syncTrackFromMixer(
    int index,
    int volume,
    int pan,
    bool mute,
    bool solo,
  ) {
    if (index < 0 || index >= _project.tracks.length) return;
    setState(() {
      final t = _project.tracks[index];
      t.volume = volume;
      t.pan = pan;
      t.mute = mute;
      t.solo = solo;
      if (index < _arrangeTracks.length) {
        _arrangeTracks[index]
          ..mute = mute
          ..solo = solo
          ..volume = volume / 127.0
          ..pan = pan / 64.0;
      }
      _revision++;
    });
  }

  void _updateTrackMixInts(int index, int volume, int pan) {
    if (index < 0 ||
        index >= _arrangeTracks.length && index >= _project.tracks.length)
      return;
    setState(() {
      final t = _ensureProjectTrack(index);
      t.volume = volume.clamp(0, 127);
      t.pan = pan.clamp(-64, 63);
      _syncArrangeTrackFromProject(index);
      _revision++;
    });
  }

  void _renameTrack(int index, String name) {
    if (index < 0 ||
        index >= _arrangeTracks.length && index >= _project.tracks.length)
      return;
    setState(() {
      _ensureProjectTrack(index).name = name;
      _syncArrangeTrackFromProject(index);
      _status = 'renamed track to $name';
      _statusError = false;
      _revision++;
    });
  }

  void _toggleBeatBasslineStep(int trackIndex, int pitch, int step) {
    if (trackIndex < 0 || trackIndex >= _project.tracks.length) return;
    final track = _project.tracks[trackIndex];
    final drum = isDrumTrack(track);
    final existing = track.notes
        .where(
          (n) => n.start <= step && n.end > step && (!drum || n.pitch == pitch),
        )
        .toList();
    setState(() {
      _project.activeTrack = trackIndex;
      if (existing.isNotEmpty) {
        for (final n in existing) {
          track.notes.remove(n);
        }
        _status = '${track.name} · cleared step ${step + 1}';
      } else {
        track.notes.add(Note(pitch: pitch, start: step, len: 1, vel: 100));
        _status = '${track.name} · added step ${step + 1}';
      }
      _statusError = false;
      _revision++;
    });
    if (existing.isEmpty) {
      _audio.previewNote(pitch, velocity: 100, channel: track.channel);
    }
    if (_playing) _scheduleSequence();
  }

  void _loadInstrumentFromSidebar(GmInstrument inst, {bool newTrack = false}) {
    if (newTrack) {
      _addTrack();
    }
    _applyInstrument(inst);
  }

  void _applySidebarPattern(LibPattern pattern) {
    final notes = tc.patternNotes(
      pattern,
      startCol: _pointer.col,
      keyRoot: _project.scaleRoot,
    );
    if (pattern.drums && !isDrumTrack(_project.track)) {
      _cmdDrumTrack(['on']);
    }
    setState(() {
      _addGenerated(notes, '${pattern.id} · ${pattern.title}');
      _revision++;
    });
    if (_playing) _scheduleSequence();
  }

  int _trackChannel(int index) => index >= drumMidiChannel ? index + 1 : index;

  Track _ensureProjectTrack(int index) {
    while (_project.tracks.length <= index) {
      final i = _project.tracks.length;
      final arr = i < _arrangeTracks.length ? _arrangeTracks[i] : null;
      final track = Track(
        name: arr?.name ?? 'Track ${i + 1}',
        type: (arr?.isDrum ?? false) ? TrackType.drum : TrackType.synth,
        colorIndex: i % 8,
        instrument: arr?.instrument ?? 0,
        channel: (arr?.isDrum ?? false) ? drumMidiChannel : _trackChannel(i),
        mute: arr?.mute ?? false,
        solo: arr?.solo ?? false,
        volume: arr != null ? (arr.volume * 127).round().clamp(0, 127) : 100,
        pan: arr != null ? (arr.pan * 63).round().clamp(-64, 63) : 0,
      );
      _project.tracks.add(track);
      _audio.setTrackInstrument(track.channel, track.instrument);
    }
    return _project.tracks[index];
  }

  static const String _rollClipSource = 'roll';

  void _syncArrangeClipsFromProject() {
    final bar = math.max(1, _project.stepsPerBar);
    for (var i = 0; i < _project.tracks.length; i++) {
      while (_arrangeTracks.length <= i) _syncArrangeTrackFromProject(i);
      final track = _project.tracks[i];
      final arrange = _arrangeTracks[i];
      final rollClips = arrange.clips
          .where((c) => c.sourcePatternId == _rollClipSource)
          .toList();
      if (track.notes.isEmpty) {
        arrange.clips.removeWhere((c) => c.sourcePatternId == _rollClipSource);
        continue;
      }
      var first = track.notes.first.start;
      var last = track.notes.first.end;
      for (final note in track.notes) {
        first = math.min(first, note.start);
        last = math.max(last, note.end);
      }
      final start = (first ~/ bar) * bar;
      final end = ((last + bar - 1) ~/ bar) * bar;
      if (rollClips.isEmpty) {
        arrange.clips.add(
          ArrangementClip(
            name: '${track.name} · roll',
            trackIndex: i,
            start: start,
            length: end - start,
            color: arrange.color,
            sourcePatternId: _rollClipSource,
          ),
        );
      } else {
        rollClips.first
          ..start = start
          ..length = end - start
          ..trackIndex = i
          ..name = '${track.name} · roll';
        for (final extra in rollClips.skip(1)) {
          arrange.clips.remove(extra);
        }
      }
    }
  }

  void _syncArrangeTrackFromProject(int index) {
    if (index < 0 || index >= _project.tracks.length) return;
    final track = _project.tracks[index];
    if (index >= _arrangeTracks.length) {
      _arrangeTracks.add(
        ArrangementTrack(
          name: track.name,
          color: isDrumTrack(track) ? DawColors.lmmsAmber : _accent.accent,
          instrument: track.instrument,
          isDrum: isDrumTrack(track),
        ),
      );
    }
    _arrangeTracks[index]
      ..name = track.name
      ..mute = track.mute
      ..solo = track.solo
      ..volume = track.volume / 127.0
      ..pan = track.pan / 64.0
      ..instrument = track.instrument
      ..isDrum = isDrumTrack(track);
  }

  void _selectTrack(int index) {
    if (index < 0 || index >= _project.tracks.length) return;
    setState(() {
      _project.activeTrack = index;
      _pointer.mode = InputMode.normal;
      _status =
          '${_project.track.name} · ${_project.track.notes.length} note(s)';
      _statusError = false;
      _revision++;
    });
  }

  void _addTrack() {
    final index = _project.tracks.length;
    final track = Track(
      name: 'Track ${index + 1}',
      colorIndex: index % 8,
      channel: _trackChannel(index),
      instrument: 0,
    );
    setState(() {
      _project.tracks.add(track);
      _project.activeTrack = index;
      _syncArrangeTrackFromProject(index);
      _pointer.mode = InputMode.normal;
      _status = 'added ${track.name}';
      _statusError = false;
      _revision++;
    });
    _audio.setTrackInstrument(track.channel, track.instrument);
  }

  void _addDrumTrack() {
    final index = _project.tracks.length;
    final track = Track(
      name: 'Drums ${index + 1}',
      type: TrackType.drum,
      colorIndex: index % 8,
      channel: drumMidiChannel,
      instrument: 25,
    );
    setState(() {
      _project.tracks.add(track);
      _project.activeTrack = index;
      _syncArrangeTrackFromProject(index);
      _pointer.mode = InputMode.normal;
      _status = 'added ${track.name} (808/909 Kit)';
      _statusError = false;
      _revision++;
    });
    _audio.setTrackInstrument(drumMidiChannel, 25);
  }

  void _toggleTrackMute(int index) {
    if (index < 0 ||
        index >= _arrangeTracks.length && index >= _project.tracks.length)
      return;
    setState(() {
      final track = _ensureProjectTrack(index);
      track.mute = !track.mute;
      _syncArrangeTrackFromProject(index);
      _status = '${track.name} ${track.mute ? 'muted' : 'unmuted'}';
      _revision++;
    });
    if (_playing) _scheduleSequence();
  }

  void _toggleTrackSolo(int index) {
    if (index < 0 ||
        index >= _arrangeTracks.length && index >= _project.tracks.length)
      return;
    setState(() {
      final track = _ensureProjectTrack(index);
      track.solo = !track.solo;
      _syncArrangeTrackFromProject(index);
      _status = '${track.name} ${track.solo ? 'soloed' : 'unsoloed'}';
      _revision++;
    });
    if (_playing) _scheduleSequence();
  }

  // ------------------------------------------------------------------ help
  Widget _buildHelpView() {
    const keyW = 232.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        _canvasW = constraints.maxWidth.floor();
        _canvasH = constraints.maxHeight.floor();
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _helpSection('TOUCH', [
                ('track rail', 'tap a track to edit it · + TRACK adds a track'),
                ('M / S on a track', 'mute or solo it during playback'),
                ('tap', 'move the cursor'),
                ('double-tap', 'empty cell adds a note · a note selects it'),
                (
                  'drag a selected note',
                  'move it (the rest of the selection follows)',
                ),
                ('long-press a note', 'select it for lyrics'),
                ('Lyric button', 'type words; syllables auto-fill selected notes'),
                ('triple-tap a note', 'arm chord mode, then pick a quality'),
                ('drag the gutter / ruler', 'scroll pitches / time'),
                ('mouse wheel / trackpad', 'scroll the roll'),
                (
                  'arrangement: tap / double-tap',
                  'select · open the clip in the roll',
                ),
                (
                  'project name',
                  'tap to save or open projects from app storage',
                ),
                (
                  'instrument chip',
                  'tap the chip, then a sound — drum kits are at the top',
                ),
                (
                  'drums: tap a cell',
                  'move the cursor · drag across to paint a run',
                ),
                ('drums: double-tap a cell', 'place or remove a hit'),
                ('drums: long-press a hit', 'erase it'),
                (
                  'drum track',
                  'names read horizontally in the roll; :drum on turns the track into a kit',
                ),
              ], keyW),
              _helpSection('POINTER', [
                ('h j k l', 'step left / down / up / right'),
                ('v b n m', 'bar left · oct down · oct up · bar right'),
                ('H L J K', 'beat · octave steps'),
                ('w / B', 'next / previous note'),
                ('gg / G', 'lowest / highest note'),
                ('8l etc.', 'a count repeats the motion'),
                ('0 / :barstart', 'bar start'),
                ('CTRL tap', 'grab/box · then a selects all'),
                ('CTRL hold', 'sticky CTRL for a / d / z / r / y / 1–8'),
                ('Esc', 'back to NORMAL, clears selection'),
              ], keyW),
              _helpSection('EDIT', [
                ('i', 'DRAW / cycle note value on a selection'),
                ('d', 'delete · on an empty cell: toggle ERASE'),
                ('x / X', 'cut selection (or the note under the cursor)'),
                ('COPY/CUT/PASTE', 'selection action buttons (visual)'),
                ('o', 'open the clip in the roll / return to arrange'),
                ('CTRL+a', 'select every note on the track'),
                ('CTRL+d', 'delete the selected notes'),
                ('Shift + 0–9', 'bar length · type 1.5, then Enter'),
                ('u / CTRL+z', 'undo'),
                ('CTRL+r / CTRL+y', 'redo'),
                ('[ / ]', 'shorten / lengthen note(s)'),
                ('+ / -', 'transpose a semitone · CTRL versions: octave'),
                ('r', 'REPLACE: drag the pitch up/down'),
              ], keyW),
              _helpSection('CHORDS + STRUM', [
                ('c then M m a d s t', 'major · minor · aug · dim · 7 · maj7'),
                ('triple-tap a note', 'the same chord mode, from touch'),
                ('s', 'command line prefilled with ":strum "'),
                ('d / D', 'downstroke — the full voicing (accent)'),
                ('u / U', 'upstroke — top voices (2 default)'),
                ('x / X', 'muted hit — short and quiet'),
                ('- . _', 'rest · pattern spans the whole bar'),
                ('strum flags', 'up dvel uvel mute gate · grid 4/8/16/triplet'),
              ], keyW),
              _helpSection('VIEWS', [
                ('CTRL+1', 'roll'),
                ('CTRL+0', 'lyrics + intonation'),
                ('CTRL+E', 'code + music21 export'),
                ('CTRL+3', 'arrangement'),
                ('CTRL+4', 'mixer'),
                ('CTRL+5', 'instrument browser'),
                ('CTRL+6', 'automation'),
                ('CTRL+7', 'help (this screen)'),
                ('CTRL+8', 'debug console (logs + errors)'),
                ('TAB / the tab bar', 'cycle views'),
                (
                  'SCALE button',
                  'Ableton-style scale mode: hide chromatic rows, one row per '
                      'scale step (same as :scale keys on/off)',
                ),
              ], keyW),
              _helpSection('CODE + MUSIC21', [
                ('CTRL+E / :code', 'open the generated music21 export tab'),
                (
                  'ACTIVE / ALL',
                  'export the active track or every track in the project',
                ),
                ('COPY', 'copy valid Python music21 code to the clipboard'),
              ], keyW),
              _helpSection('LYRICS + INTONATION', [
                (
                  'CTRL+0',
                  'open the Lyrics tab: one line is one intonational phrase',
                ),
                (
                  'classification',
                  'sentence function · contour · speech act · emotion · focus · '
                      'information · discourse · politeness · delivery · ToBI · '
                      'phonology',
                ),
                (
                  'NATURAL / MUSICAL',
                  'narrow speech-like contours or wider sung contours; both '
                      'follow lexical and nuclear stress',
                ),
                (
                  'PREVIEW / INSERT',
                  'audition the generated melody or place it at the roll cursor',
                ),
                (
                  'dictionary',
                  'built-in English stress lexicon, syllable rules and key/scale '
                      'mapping; no network NLP required',
                ),
              ], keyW),
              _helpSection('HINDUSTHANI · TALAS', [
                (
                  ':tala',
                  'report the active cycle · :tala <name> sets it · '
                      ':tala none clears',
                ),
                (
                  '15 cycles',
                  'Kaharba Dadra Thumri · Teebra Rupakda Soola · Addha '
                      'Jhamptala Ektala Deepchandi Tritala · Chautala Dhamar '
                      'Soola Doubled Purna Chautala',
                ),
                (
                  ':theka [tala] [n]',
                  'Theka on a drum track: one stroke per Pada (bar of the '
                      'cycle). Sam = KICK 36, Tali = SNARE 38, Khali = HAT 42. '
                      'n repeats whole cycles.',
                ),
                (
                  ':accent [tala]',
                  're-velocity the selection (or whole track) from the cycle '
                      'grid: Sam loudest, Tali strong, Khali soft',
                ),
                (
                  'accent rule',
                  'A: Sam/Khali · B+C: Sam/Khali/Tali · D (6 Padas): Tali on '
                      'the 3rd, 4th and 6th',
                ),
              ], keyW),
              _helpSection('HINDUSTHANI · STYLES', [
                (
                  ':alapa [bars]',
                  'slow, unmeasured Sarala Riti (free of Talas); arch contour '
                      'with sustained notes and rests',
                ),
                (
                  ':dhrupad [tala] [n]',
                  'grave six-Pada Udatta Riti, one long note per Pada '
                      '(default Chautala)',
                ),
                (
                  ':kheyal [tala] [n]',
                  'free four-Pada Mukta Riti with stepwise runs '
                      '(default Tritala)',
                ),
                (
                  ':tarana [tala] [n]',
                  'fast repeated-figure Tarana phrasing, one note per step',
                ),
                (
                  ':tappa [bars]',
                  'florid two-octave Lalita Riti runs bouncing up and down',
                ),
                (
                  ':thumri [tala] [n]',
                  'light two-Pada Lalita Riti melody with Svaravarta turns '
                      '(default Dadra)',
                ),
                (
                  'key + scale',
                  'all generators use the project key and scale; the seven modes '
                      'map to Ionian/Major through Locrian. Pick a mode, then a '
                      'raga from that mode to inspect its Lakshana and tint '
                      'Amsa, Nyasa and Varjita rows',
                ),
              ], keyW),
              _helpSection('HINDUSTHANI · RAGAS', [
                (
                  ':raga',
                  'open the Raga Guide: mode I–VII or SEC/CHROM → Sa → raga',
                ),
                (
                  ':raga <name|number>',
                  'select a raga directly and tint its Amsa (accent), Nyasa '
                      'and Varjita rows in the roll',
                ),
                (':raga off', 'clear the raga tint and the scale label'),
                (
                  'guide',
                  'Amsas, Varjita, Nyasa, Apanyasa, Vadi, Apavadi, time, '
                      'Lakshana, note tables and every Tana; PREVIEW auditions, '
                      'INSERT places it at the cursor',
                ),
                (
                  'phrase notation',
                  '( ) optional · [ ] customary/touch · ¹/₁ octave · ♯/♭ '
                      'semitone · +/− microtone',
                ),
                (
                  'Sargam keys',
                  'every melodic key shows Western + Sa Re Ga Ma Pa Dha Ni + '
                      'scale degree 1–7 (relative to the project root)',
                ),
                (
                  'Western mix',
                  'rows read Sargam + number + interval (Sa 1 P1, Ga 3 M3, '
                      'Pa 5 P5) for Amsas, Nyasa and phrase notes; book modes '
                      'I–VII are not church modes',
                ),
                (
                  'source',
                  '66 transcribed ragas (16–19 are absent from the book scan); '
                      'an OCR warning marks uncertain entries',
                ),
              ], keyW),
              _helpSection('HINDUSTHANI · ORNAMENTS', [
                (
                  ':turn / :svaravarta',
                  'the Svaravarta turn on S, G, M or N (e.g. S R Ni S); add '
                      'inv to invert, up to approach from above',
                ),
                (
                  ':meed',
                  'slow chromatic glide up into the note (European portamento)',
                ),
                (':gamak', 'abrupt leap onto the note with a vehement accent'),
                (
                  ':ash',
                  'a run of scale notes arriving on the note (European slide)',
                ),
                (
                  ':gitkari',
                  'an Ash sung two notes to a beat, first of each pair stressed',
                ),
                (
                  ':bhushika',
                  'a grace note a scale-step above (or below) the note',
                ),
                (
                  'target',
                  'decorates the selection, or the note under the cursor; each '
                      'original note is replaced and the new notes are selected',
                ),
                (
                  'up / down',
                  'append up (or above) to approach from above; default is '
                      'below the note',
                ),
              ], keyW),
              _helpSection('TRANSPORT + COMMANDS', [
                (
                  'Space / Enter',
                  'play — pushes the notes to the engine · again quickly: restart',
                ),
                ('.', 'stop'),
                (':', 'command line (Esc leaves it)'),
                (':bar 1.5', 'resize the song to 1.5 bars'),
                (
                  ':scale D Minor',
                  'set the project key · tap the key chip too',
                ),
                (
                  ':scale keys on|off',
                  'one row per scale step · hides chromatic keys',
                ),
                (':chord major', 'harmonise under the cursor'),
                (':prog pop', 'one chord per bar'),
                (':strum i v d-u up=3', 'strummed progression · flags'),
                (
                  ':bass / :bass I V | walk',
                  'bass line for the last progression',
                ),
                (':beat b001', 'rhythm-library pattern at the cursor'),
                (':drum on|off', 'drum track: roll keys read KICK SNARE …'),
                (
                  ':inst piano / :inst 808',
                  'load an instrument or drum kit by name or number',
                ),
                (':w [name]', 'save to app storage · tap the project name too'),
                (':e [name]', 'open a saved project · no name: picker'),
                (
                  ':export midi|wav [name]',
                  'export song as MIDI (.mid) or WAV (.wav)',
                ),
                (':ls', 'list saved projects'),
                (':storage', 'show the projects folder'),
                (':view roll / :help', 'switch view'),
              ], keyW),
            ],
          ),
        );
      },
    );
  }

  Widget _helpSection(String title, List<(String, String)> rows, double keyW) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: DawFonts.display(size: 12, spacing: 1.6)),
          const SizedBox(height: 8),
          for (final (keys, desc) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: keyW,
                    child: Text(
                      keys,
                      style: DawFonts.mono(size: 12, color: DawColors.textDim),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      desc,
                      style: DawFonts.body(
                        size: 12,
                        color: DawColors.textFaint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- toolbar
  Widget _buildToolbar() {
    final playBar = _playCol ~/ _project.stepsPerBar + 1;
    final playBeat =
        (_playCol % _project.stepsPerBar) ~/ _project.stepsPerBeat + 1;

    return Container(
      height: DawLayout.toolbarH,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: DawColors.surfaceAlt,
        border: Border(
          bottom: BorderSide(color: DawColors.borderDark, width: 1.5),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final showLcd = w >= 520;
          final showMasterKnob = w >= 660;
          final showScope = w >= 820;
          final showBrand = w >= 420;
          final showBpmLabel = w >= 460;

          return Row(
            children: [
              // Brand badge: piano-roll logo on wide chrome, LED dot when tight.
              if (showBrand)
                AppLogo(size: 18, accent: _accent.accent)
              else
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _accent.accent,
                    boxShadow: [
                      BoxShadow(
                        color: _accent.accent.withValues(alpha: 0.6),
                        blurRadius: 5,
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 6),
              if (showBrand)
                Text(
                  w < 460 ? 'LMMS' : 'LMMS·VIM',
                  style: DawFonts.display(size: 12, spacing: 1.8),
                ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Row(
                  children: [
                    Flexible(
                      child: GestureDetector(
                        key: const Key('project-chip'),
                        onTap: _openProjectPicker,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          decoration: lmmsBevelDecoration(
                            color: DawColors.lcdBg,
                            recessed: true,
                            radius: 4,
                          ),
                          child: Text(
                            '${_project.name} · ${_project.track.name}',
                            overflow: TextOverflow.ellipsis,
                            style: DawFonts.body(
                              size: 10.5,
                              color: DawColors.textDim,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(child: _instrumentChip()),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                flex: 4,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(flex: 2, child: _scaleModeChip()),
                      const SizedBox(width: 4),
                      Flexible(flex: 3, child: _scaleChip()),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (showLcd)
                LmmsLcdDisplay(
                  bpm: _project.bpm,
                  bar: _playing
                      ? playBar
                      : (_pointer.col ~/ _project.stepsPerBar + 1),
                  beat: _playing
                      ? playBeat
                      : ((_pointer.col % _project.stepsPerBar) ~/
                                _project.stepsPerBeat +
                            1),
                  accent: _accent.accent,
                  onBpmChanged: (next) {
                    setState(() {
                      _project.bpm = next;
                      _status = 'bpm ${_project.bpm}';
                      _statusError = false;
                      _revision++;
                    });
                    if (_playing) _scheduleSequence();
                  },
                )
              else
                Text(
                  showBpmLabel ? '${_project.bpm} BPM' : '${_project.bpm}',
                  style: DawFonts.mono(size: 10.5, color: _accent.accent),
                ),
              if (showMasterKnob) ...[
                const SizedBox(width: 8),
                LmmsKnob(
                  value: _masterVolume,
                  defaultValue: 0.85,
                  size: 28,
                  color: _accent.accent,
                  label: 'VOL',
                  onChanged: _setMasterVolume,
                ),
              ],
              if (showScope) ...[
                const SizedBox(width: 8),
                LmmsOscilloscope(
                  isPlaying: _playing,
                  phase: _playCol + _revision,
                  accent: _accent.accent,
                  activeNotes: _project.track.notes.length,
                ),
              ],
              const SizedBox(width: 8),
              _transportButton(AppIcons.stop, _stop),
              const SizedBox(width: 4),
              _transportButton(
                _playing ? AppIcons.pause : AppIcons.play,
                _togglePlay,
                active: _playing,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _transportButton(
    IconData icon,
    VoidCallback onTap, {
    bool active = false,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: lmmsBevelDecoration(
          color: active
              ? _accent.accent.withValues(alpha: 0.22)
              : DawColors.surface,
          borderColor: active ? _accent.accent : DawColors.border,
          radius: 4,
        ),
        child: Icon(
          icon,
          size: 18,
          color: active ? _accent.accent : DawColors.textDim,
        ),
      ),
    );
  }

  /// Toolbar toggle for Ableton-style scale-only rows.
  Widget _scaleModeChip() {
    final active = _scaleKeysActive;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 62;
        return Tooltip(
          message: 'Scale mode — hide chromatic rows',
          child: GestureDetector(
            key: const Key('scale-mode-chip'),
            onTap: _toggleScaleMode,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 4 : 7,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: active
                    ? _accent.accent.withValues(alpha: 0.18)
                    : DawColors.surfaceAlt,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: active ? _accent.accent : DawColors.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    active ? Icons.grid_on : Icons.grid_4x4,
                    size: 12,
                    color: active ? _accent.accent : DawColors.textDim,
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'SCALE',
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: DawFonts.mono(
                          size: 10,
                          color: active ? _accent.accent : DawColors.text,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Tap target for the loaded GM program: opens the instrument picker so a
  /// touch user can change sound without the command line or the browser.
  Widget _scaleChip() {
    final scaleMode = _scaleKeysActive;
    final raga = _activeRaga;
    final scaleLabel = raga?.name ?? _project.scaleName;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 60;
        return Tooltip(
          message: 'Key / scale',
          child: GestureDetector(
            key: const Key('scale-chip'),
            onTap: _openScalePicker,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 3 : 8,
                  vertical: compact ? 3 : 4,
                ),
                decoration: BoxDecoration(
                  color: DawColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: scaleMode ? _accent.accent : DawColors.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        compact
                            ? theory.noteNames[_project.scaleRoot]
                            : '${theory.noteNames[_project.scaleRoot]} '
                                  '$scaleLabel',
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: DawFonts.mono(size: 10, color: DawColors.text),
                      ),
                    ),
                    if (scaleMode && !compact) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: _accent.accent.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          'SCALE',
                          style: DawFonts.mono(
                            size: 7.5,
                            color: _accent.accent,
                          ),
                        ),
                      ),
                    ],
                    if (!compact) ...[
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.arrow_drop_down,
                        size: 16,
                        color: DawColors.textFaint,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _instrumentChip() {
    final drum = _project.track.channel == drumMidiChannel;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 64;
        return GestureDetector(
          key: const Key('instrument-chip'),
          onTap: _openInstrumentPicker,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 3 : 8,
              vertical: compact ? 3 : 4,
            ),
            decoration: BoxDecoration(
              color: DawColors.surfaceAlt,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: DawColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    compact
                        ? (drum ? 'KIT' : 'GM')
                        : (drum
                              ? gmDrumKitName(_project.track.instrument)
                              : gmProgramName(_project.track.instrument)),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: DawFonts.mono(size: 10, color: DawColors.text),
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 16,
                    color: DawColors.textFaint,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }



  // -------------------------------------------------------------- tab bar
  Widget _buildTabs() {
    return Container(
      height: DawLayout.tabsH,
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(bottom: BorderSide(color: DawColors.borderDark)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canSplit = constraints.maxWidth >= 680;
          return Row(
            children: [
              const SizedBox(width: 8),
              _chromePillButton(
                key: const Key('sidebar-toggle'),
                icon: Icons.view_sidebar_rounded,
                label: constraints.maxWidth >= 500 ? 'LIB' : null,
                active: _sidebarOpen,
                onTap: () => setState(() => _sidebarOpen = !_sidebarOpen),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  children: [
                    for (final v in _navViews) _viewTab(v, canSplit: canSplit),
                  ],
                ),
              ),
              if (canSplit) ...[
                _chromePillButton(
                  key: const Key('split-toggle'),
                  icon: Icons.dashboard_customize_rounded,
                  label: 'SPLIT',
                  active: _multiWindow,
                  onTap: () => setState(() {
                    _multiWindow = !_multiWindow;
                    if (_multiWindow && _isDockableView(_view)) {
                      _dockedPanels.add(_view);
                    }
                    _revision++;
                  }),
                ),
                const SizedBox(width: 10),
              ],
              _iconToggle(
                AppIcons.ghost,
                _ghostOn,
                () => _handleAction(DawAction.toggleGhost),
              ),
              const SizedBox(width: 12),
              _iconToggle(AppIcons.palette, false, _cyclePalette),
              const SizedBox(width: 12),
            ],
          );
        },
      ),
    );
  }

  Widget _chromePillButton({
    Key? key,
    required IconData icon,
    String? label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 28,
        padding: EdgeInsets.symmetric(horizontal: label != null ? 8 : 6),
        decoration: lmmsBevelDecoration(
          color: active
              ? _accent.accent.withValues(alpha: 0.18)
              : DawColors.surfaceAlt,
          borderColor: active ? _accent.accent : DawColors.border,
          radius: 4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? _accent.accent : DawColors.textDim,
            ),
            if (label != null) ...[
              const SizedBox(width: 4),
              Text(
                label,
                style: DawFonts.mono(
                  size: 9,
                  weight: FontWeight.w700,
                  color: active ? _accent.accent : DawColors.textDim,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _viewTab(ViewMode v, {bool canSplit = false}) {
    final active = _view == v;
    final docked = _multiWindow && _dockedPanels.contains(v);
    final dockable = canSplit && _multiWindow && _isDockableView(v);
    return GestureDetector(
      onTap: () {
        if (_multiWindow && _isDockableView(v)) {
          setState(() {
            _dockedPanels.add(v);
            _view = v;
            _focusManager.setActiveView(v);
            _status = 'view: ${v.label}';
            _statusError = false;
            _revision++;
          });
        } else {
          _setView(v);
        }
      },
      child: Container(
        alignment: Alignment.center,
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: lmmsBevelDecoration(
          color: active
              ? DawColors.lcdBg
              : (docked ? DawColors.surfaceHi : DawColors.surfaceAlt),
          recessed: active,
          borderColor: active
              ? _accent.accent
              : (docked
                    ? _accent.accent.withValues(alpha: 0.4)
                    : DawColors.border),
          radius: 4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (active || docked) ...[
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? _accent.accent
                      : _accent.accent.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              v.label,
              style: DawFonts.mono(
                size: 10,
                weight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? _accent.accent : DawColors.textDim,
              ),
            ),
            if (dockable) ...[
              const SizedBox(width: 5),
              GestureDetector(
                onTap: () => setState(() {
                  if (docked && _dockedPanels.length > 1) {
                    _dockedPanels.remove(v);
                    if (_view == v) _view = _dockedPanels.first;
                  } else {
                    _dockedPanels.add(v);
                  }
                  _revision++;
                }),
                child: Icon(
                  docked ? Icons.push_pin : Icons.push_pin_outlined,
                  size: 11,
                  color: docked ? _accent.accent : DawColors.textFaint,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _iconToggle(IconData icon, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Icon(
        icon,
        size: 17,
        color: active ? _accent.accent : DawColors.textFaint,
      ),
    );
  }

  // ------------------------------------------------------------- status bar
  Widget _buildStatusBar() {
    final err = _statusError;
    final msg = _status.isEmpty ? _defaultStatus : _status;
    final cmdMode = _pointer.mode == InputMode.command;
    return Container(
      height: DawLayout.statusH,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        color: DawColors.surfaceAlt,
        border: Border(top: BorderSide(color: DawColors.borderDark)),
      ),
      child: Row(
        children: [
          _modeBadge(),
          const SizedBox(width: 12),
          Expanded(
            child: cmdMode
                ? Row(
                    children: [
                      Text(
                        ':',
                        style: DawFonts.mono(
                          size: 13,
                          weight: FontWeight.w800,
                          color: _accent.accent,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _commandBuffer,
                        style: DawFonts.mono(size: 13, color: DawColors.text),
                      ),
                      if (_blinkOn)
                        Container(
                          width: 8,
                          height: 15,
                          margin: const EdgeInsets.only(left: 2),
                          color: _accent.accent,
                        ),
                    ],
                  )
                : Text(
                    msg,
                    overflow: TextOverflow.ellipsis,
                    style: DawFonts.body(
                      size: 12,
                      color: err ? DawColors.error : DawColors.textDim,
                    ),
                  ),
          ),
          if (!cmdMode && _showCmd.isNotEmpty) ...[
            const SizedBox(width: 10),
            Text(
              _showCmd,
              style: DawFonts.mono(
                size: 12,
                weight: FontWeight.w700,
                color: _accent.accent,
              ),
            ),
          ],
          const SizedBox(width: 12),
          Text(
            _positionString(),
            style: DawFonts.mono(size: 12, color: DawColors.textFaint),
          ),
        ],
      ),
    );
  }

  String get _defaultStatus =>
      'h j k l move · i draw · d erase · o arrange · : command';

  Widget _modeBadge() {
    final active = _pointer.mode != InputMode.normal;
    return Text(
      _pointer.mode.label,
      style: DawFonts.mono(
        size: 11,
        weight: FontWeight.w700,
        color: active ? DawColors.text : DawColors.textFaint,
      ),
    );
  }

  String _positionString() {
    final bar = _pointer.col ~/ _project.stepsPerBar + 1;
    final beat =
        (_pointer.col % _project.stepsPerBar) ~/ _project.stepsPerBeat + 1;
    final pc = ((_pointer.pitch % 12) + 12) % 12;
    const names = [
      'C',
      'C#',
      'D',
      'D#',
      'E',
      'F',
      'F#',
      'G',
      'G#',
      'A',
      'A#',
      'B',
    ];
    return '$bar.$beat  ${names[pc]}${(_pointer.pitch ~/ 12) - 1}';
  }

  // ------------------------------------------------------------ accessory
  Widget _buildAccessory() {
    return Container(
      height: DawLayout.accessoryH,
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(top: BorderSide(color: DawColors.borderDark)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        children: [
          _key('ESC', 'esc'),
          _key('TAB', 'tab'),
          _key(
            'CTRL',
            'ctrl',
            active: _grabActive || _stickyCtrl,
            onLongPress: () => _toggleSticky(ctrl: true),
          ),
          _key('ALT', 'alt', active: _stickyAlt),
          _key('SHIFT', 'shift', active: _stickyShift),
          _key(
            'SPC',
            'play',
            active: _stickySpace,
            onLongPress: () => _toggleSticky(space: true),
          ),
          _key('', 'left', icon: AppIcons.arrowLeft),
          _key('', 'up', icon: AppIcons.arrowUp),
          _key('', 'down', icon: AppIcons.arrowDown),
          _key('', 'right', icon: AppIcons.arrowRight),
          _key('', 'home', icon: AppIcons.home),
          _key('', 'end', icon: AppIcons.end),
          _key('', 'command', icon: AppIcons.command),
          _key('', 'palette', icon: AppIcons.palette),
        ],
      ),
    );
  }

  Widget _key(
    String label,
    String action, {
    bool active = false,
    IconData? icon,
    VoidCallback? onLongPress,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () => _handleAccessory(action),
        onLongPress: onLongPress,
        child: Container(
          alignment: Alignment.center,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 28),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: lmmsBevelDecoration(
            color: active
                ? _accent.accent.withValues(alpha: 0.2)
                : DawColors.surfaceAlt,
            borderColor: active ? _accent.accent : DawColors.border,
            radius: 5,
          ),
          child: icon != null
              ? Icon(
                  icon,
                  size: 16,
                  color: active ? _accent.accent : DawColors.textDim,
                )
              : Text(
                  label,
                  style: DawFonts.body(
                    size: 12,
                    weight: FontWeight.w600,
                    spacing: 0.5,
                    color: active ? _accent.accent : DawColors.textDim,
                  ),
                ),
        ),
      ),
    );
  }
}
