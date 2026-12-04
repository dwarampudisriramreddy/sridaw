import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'package:ffi/ffi.dart'; // Needed for String conversion

typedef _InitJuceEngineC = ffi.Bool Function();
typedef _InitJuceEngineDart = bool Function();

typedef _ShutdownJuceEngineC = ffi.Void Function();
typedef _ShutdownJuceEngineDart = void Function();

typedef _SetEngineVolumeC = ffi.Void Function(ffi.Float volume);
typedef _SetEngineVolumeDart = void Function(double volume);

typedef _GetEngineVolumeC = ffi.Float Function();
typedef _GetEngineVolumeDart = double Function();

typedef _SetTrackVolumeC = ffi.Void Function(ffi.Int32 index, ffi.Float volume);
typedef _SetTrackVolumeDart = void Function(int index, double volume);

typedef _SetTrackMuteC = ffi.Void Function(ffi.Int32 index, ffi.Bool mute);
typedef _SetTrackMuteDart = void Function(int index, bool mute);

typedef _SetTrackSoloC = ffi.Void Function(ffi.Int32 index, ffi.Bool solo);
typedef _SetTrackSoloDart = void Function(int index, bool solo);

typedef _IsSoundFontLoadedC = ffi.Bool Function();
typedef _IsSoundFontLoadedDart = bool Function();

typedef _GetSoundFontPathC = ffi.Pointer<Utf8> Function();
typedef _GetSoundFontPathDart = ffi.Pointer<Utf8> Function();

typedef _SetTrackInstrumentC = ffi.Void Function(ffi.Int32 index, ffi.Int32 program);
typedef _SetTrackInstrumentDart = void Function(int index, int program);

typedef _GetTrackPeakLevelC = ffi.Float Function(ffi.Int32 index);
typedef _GetTrackPeakLevelDart = double Function(int index);

typedef _LoadTrackPluginC = ffi.Bool Function(
    ffi.Int32 trackIndex, ffi.Pointer<Utf8> path);
typedef _LoadTrackPluginDart = bool Function(
    int trackIndex, ffi.Pointer<Utf8> path);

typedef _PlayDemoC = ffi.Void Function(ffi.Bool play);
typedef _PlayDemoDart = void Function(bool play);

typedef _LoadMidiFileC = ffi.Bool Function(ffi.Pointer<Utf8> path);
typedef _LoadMidiFileDart = bool Function(ffi.Pointer<Utf8> path);

typedef _LoadSoundFontC = ffi.Bool Function(ffi.Pointer<Utf8> path);
typedef _LoadSoundFontDart = bool Function(ffi.Pointer<Utf8> path);

typedef _ClearMidiSequenceC = ffi.Void Function();
typedef _ClearMidiSequenceDart = void Function();

typedef _AddMidiNoteC = ffi.Void Function(ffi.Int32 channel, ffi.Int32 noteNumber, ffi.Double startSeconds, ffi.Double durationSeconds, ffi.Float velocity);
typedef _AddMidiNoteDart = void Function(int channel, int noteNumber, double startSeconds, double durationSeconds, double velocity);

typedef _PlayPreviewNoteC = ffi.Void Function(ffi.Int32 channel, ffi.Int32 noteNumber, ffi.Float velocity);
typedef _PlayPreviewNoteDart = void Function(int channel, int noteNumber, double velocity);

typedef _SetLoopDurationC = ffi.Void Function(ffi.Double loopSeconds);
typedef _SetLoopDurationDart = void Function(double loopSeconds);

typedef _GetPlayheadTimeC = ffi.Double Function();
typedef _GetPlayheadTimeDart = double Function();

typedef _SetPlayheadTimeC = ffi.Void Function(ffi.Double seconds);
typedef _SetPlayheadTimeDart = void Function(double seconds);

typedef _AllSoundsOffC = ffi.Void Function();
typedef _AllSoundsOffDart = void Function();

typedef _RenderWavC = ffi.Bool Function(
    ffi.Pointer<Utf8> path, ffi.Double durationSeconds, ffi.Int32 sampleRate);
typedef _RenderWavDart = bool Function(
    ffi.Pointer<Utf8> path, double durationSeconds, int sampleRate);

class AudioEngineBridge {
  late final ffi.DynamicLibrary _lib;
  
  late final _InitJuceEngineDart _initEngine;
  late final _ShutdownJuceEngineDart _shutdownEngine;
  late final _SetEngineVolumeDart _setVolume;
  late final _GetEngineVolumeDart _getVolume;
  
  late final _SetTrackVolumeDart _setTrackVolume;
  late final _SetTrackMuteDart _setTrackMute;
  _SetTrackSoloDart? _setTrackSolo;
  late final _SetTrackInstrumentDart _setTrackInstrument;
  _IsSoundFontLoadedDart? _isSoundFontLoaded;
  _GetSoundFontPathDart? _getSoundFontPath;
  late final _GetTrackPeakLevelDart _getTrackPeakLevel;
  _LoadTrackPluginDart? _loadTrackPlugin;
  late final _PlayDemoDart _playDemo;
  late final _LoadMidiFileDart _loadMidiFile;
  late final _LoadSoundFontDart _loadSoundFont;
  
  late final _ClearMidiSequenceDart _clearMidiSequence;
  late final _AddMidiNoteDart _addMidiNote;
  late final _PlayPreviewNoteDart _playPreviewNote;
  late final _SetLoopDurationDart _setLoopDuration;
  late final _GetPlayheadTimeDart _getPlayheadTime;
  _SetPlayheadTimeDart? _setPlayheadTime;
  _AllSoundsOffDart? _allSoundsOff;
  _RenderWavDart? _renderWav;

  /// Resolve the native bridge library.
  ///
  /// On Android the APK already did `System.loadLibrary`, so the plain soname
  /// resolves to the loaded copy. On desktops `dlopen` does not search the
  /// working directory, so a freshly built library has to be named with a
  /// path — try the usual build outputs before giving up.
  static ffi.DynamicLibrary _openLibrary() {
    // Never start the native engine inside `flutter test`: the harness would
    // open an audio device and load a 32 MB SoundFont in the test process.
    if (Platform.executable.contains('flutter_tester')) {
      throw UnsupportedError('audio engine disabled under flutter test');
    }
    final candidates = <String>[
      if (Platform.isAndroid || Platform.isLinux) ...[
        'libsridaw_juce.so',
        './libsridaw_juce.so',
        'cpp/build/libsridaw_juce.so',
        'cppbuild/libsridaw_juce.so',
      ],
      if (Platform.isWindows) ...['sridaw_juce.dll', r'.\build\sridaw_juce.dll'],
      if (Platform.isMacOS || Platform.isIOS) ...[
        'libsridaw_juce.dylib',
        './libsridaw_juce.dylib',
      ],
    ];
    if (candidates.isEmpty) throw UnsupportedError('Unsupported platform');
    Object? lastError;
    for (final path in candidates) {
      try {
        return ffi.DynamicLibrary.open(path);
      } catch (e) {
        lastError ??= e;
      }
    }
    throw UnsupportedError(
        'audio engine library not found (tried ${candidates.join(', ')}): $lastError');
  }
  AudioEngineBridge() {
    _lib = _openLibrary();

    _initEngine = _lib.lookupFunction<_InitJuceEngineC, _InitJuceEngineDart>('initJuceEngine');
    _shutdownEngine = _lib.lookupFunction<_ShutdownJuceEngineC, _ShutdownJuceEngineDart>('shutdownJuceEngine');
    _setVolume = _lib.lookupFunction<_SetEngineVolumeC, _SetEngineVolumeDart>('setEngineVolume');
    _getVolume = _lib.lookupFunction<_GetEngineVolumeC, _GetEngineVolumeDart>('getEngineVolume');
    
    _setTrackVolume = _lib.lookupFunction<_SetTrackVolumeC, _SetTrackVolumeDart>('setTrackVolume');
    _setTrackMute = _lib.lookupFunction<_SetTrackMuteC, _SetTrackMuteDart>('setTrackMute');
    _setTrackInstrument = _lib.lookupFunction<_SetTrackInstrumentC, _SetTrackInstrumentDart>('setTrackInstrument');
    try {
      _setTrackSolo = _lib.lookupFunction<_SetTrackSoloC, _SetTrackSoloDart>('setTrackSolo');
    } catch (_) {
      _setTrackSolo = null;
    }
    try {
      _loadTrackPlugin = _lib.lookupFunction<_LoadTrackPluginC, _LoadTrackPluginDart>('loadTrackPlugin');
    } catch (_) {
      _loadTrackPlugin = null;
    }
    try {
      _isSoundFontLoaded = _lib.lookupFunction<_IsSoundFontLoadedC, _IsSoundFontLoadedDart>('isSoundFontLoaded');
    } catch (_) {
      _isSoundFontLoaded = null;
    }
    try {
      _getSoundFontPath = _lib.lookupFunction<_GetSoundFontPathC, _GetSoundFontPathDart>('getSoundFontPath');
    } catch (_) {
      _getSoundFontPath = null;
    }
    _getTrackPeakLevel = _lib.lookupFunction<_GetTrackPeakLevelC, _GetTrackPeakLevelDart>('getTrackPeakLevel');
    _playDemo = _lib.lookupFunction<_PlayDemoC, _PlayDemoDart>('playDemo');
    _loadMidiFile = _lib.lookupFunction<_LoadMidiFileC, _LoadMidiFileDart>('loadMidiFile');
    _loadSoundFont = _lib.lookupFunction<_LoadSoundFontC, _LoadSoundFontDart>('loadSoundFont');
    _clearMidiSequence = _lib.lookupFunction<_ClearMidiSequenceC, _ClearMidiSequenceDart>('clearMidiSequence');
    _addMidiNote = _lib.lookupFunction<_AddMidiNoteC, _AddMidiNoteDart>('addMidiNote');
    _playPreviewNote = _lib.lookupFunction<_PlayPreviewNoteC, _PlayPreviewNoteDart>('playPreviewNote');
    _setLoopDuration = _lib.lookupFunction<_SetLoopDurationC, _SetLoopDurationDart>('setLoopDuration');
    _getPlayheadTime = _lib.lookupFunction<_GetPlayheadTimeC, _GetPlayheadTimeDart>('getPlayheadTime');
    try {
      _setPlayheadTime = _lib.lookupFunction<_SetPlayheadTimeC, _SetPlayheadTimeDart>('setPlayheadTime');
    } catch (_) {
      _setPlayheadTime = null;
    }
    try {
      _allSoundsOff = _lib.lookupFunction<_AllSoundsOffC, _AllSoundsOffDart>('allSoundsOff');
    } catch (_) {
      _allSoundsOff = null;
    }
    try {
      _renderWav = _lib.lookupFunction<_RenderWavC, _RenderWavDart>('renderWav');
    } catch (_) {
      _renderWav = null;
    }
  }

  bool initialize() => _initEngine();
  void shutdown() => _shutdownEngine();
  
  void setVolume(double volume) => _setVolume(volume);
  double getVolume() => _getVolume();
  
  void setTrackVolume(int index, double volume) => _setTrackVolume(index, volume);
  void setTrackMute(int index, bool mute) => _setTrackMute(index, mute);
  void setTrackSolo(int index, bool solo) => _setTrackSolo?.call(index, solo);
  void setTrackInstrument(int index, int program) => _setTrackInstrument(index, program);
  double getTrackPeakLevel(int index) => _getTrackPeakLevel(index);

  /// Load a VST3/AU plugin onto [trackIndex]. Returns false when the engine is
  /// unavailable or the plugin is not supported.
  bool loadTrackPlugin(int trackIndex, String path) {
    final fn = _loadTrackPlugin;
    if (fn == null) return false;
    final pathPtr = path.toNativeUtf8();
    final result = fn(trackIndex, pathPtr);
    malloc.free(pathPtr);
    return result;
  }

  bool isSoundFontLoaded() => _isSoundFontLoaded?.call() ?? false;
  String? getSoundFontPath() {
    final fn = _getSoundFontPath;
    if (fn == null) return null;
    final ptr = fn();
    if (ptr.address == 0) return null;
    return ptr.toDartString();
  }
  
  void playDemo(bool play) => _playDemo(play);

  bool loadMidiFile(String path) {
    final pathPtr = path.toNativeUtf8();
    final result = _loadMidiFile(pathPtr);
    malloc.free(pathPtr);
    return result;
  }

  bool loadSoundFont(String path) {
    final pathPtr = path.toNativeUtf8();
    final result = _loadSoundFont(pathPtr);
    malloc.free(pathPtr);
    return result;
  }

  void clearMidiSequence() => _clearMidiSequence();
  
  void addMidiNote(int channel, int noteNumber, double startSeconds, double durationSeconds, double velocity) {
    _addMidiNote(channel, noteNumber, startSeconds, durationSeconds, velocity);
  }
  
  void playPreviewNote(int channel, int noteNumber, double velocity) {
    _playPreviewNote(channel, noteNumber, velocity);
  }
  
  void setLoopDuration(double loopSeconds) {
    _setLoopDuration(loopSeconds);
  }
  
  double getPlayheadTime() => _getPlayheadTime();

  void setPlayheadTime(double seconds) => _setPlayheadTime?.call(seconds);

  void allSoundsOff() => _allSoundsOff?.call();

  bool renderWav(String path, double durationSeconds, int sampleRate) {
    final fn = _renderWav;
    if (fn == null) return false;
    final pathPtr = path.toNativeUtf8();
    final result = fn(pathPtr, durationSeconds, sampleRate);
    malloc.free(pathPtr);
    return result;
  }
}
