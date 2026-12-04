import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// A user-imported audio sample (`.ogg`, `.wav`, `.flac`, `.aiff`, `.mp3`)
/// available to assign as a sampler instrument on any track.
class SampleEntry {
  final String name;
  final String path;
  final String pack;
  final String extension;

  const SampleEntry({
    required this.name,
    required this.path,
    required this.pack,
    required this.extension,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'path': path,
    'pack': pack,
    'extension': extension,
  };

  factory SampleEntry.fromJson(Map<String, dynamic> json) {
    final filePath = json['path'] as String? ?? '';
    final ext = (json['extension'] as String?)?.toLowerCase() ??
        SampleLibrary.extensionOf(filePath);
    return SampleEntry(
      name: json['name'] as String? ?? p.basenameWithoutExtension(filePath),
      path: filePath,
      pack: json['pack'] as String? ?? SampleLibrary.defaultPackName,
      extension: ext,
    );
  }
}

/// Persistent catalog of imported `.ogg` / `.wav` samples and sample packs
/// (such as KSHMR Vol 5).
class SampleLibrary {
  static const String defaultPackName = 'Custom Samples';
  static const Set<String> supportedExtensions = {
    'ogg',
    'wav',
    'flac',
    'aiff',
    'aif',
    'mp3',
  };

  /// File extensions offered directly in the file picker (`ogg` first).
  static const List<String> pickerExtensions = [
    'ogg',
    'wav',
    'flac',
    'aiff',
    'aif',
    'mp3',
  ];

  final Directory? _rootOverride;
  Directory? _cachedRoot;
  final List<SampleEntry> _entries = [];
  bool _loaded = false;

  SampleLibrary({Directory? root}) : _rootOverride = root;

  List<SampleEntry> get entries => List.unmodifiable(_entries);

  List<String> get packs {
    final seen = <String>{};
    final out = <String>[];
    for (final e in _entries) {
      if (seen.add(e.pack)) out.add(e.pack);
    }
    return out;
  }

  static String extensionOf(String path) =>
      p.extension(path).replaceFirst(RegExp(r'^\.+'), '').toLowerCase();

  static bool isSupportedAudioFile(String path) =>
      supportedExtensions.contains(extensionOf(path));

  Future<Directory?> _libraryDirectory() async {
    if (_cachedRoot != null) return _cachedRoot;
    try {
      final Directory dir;
      if (_rootOverride != null) {
        dir = _rootOverride;
      } else {
        final docs = await getApplicationDocumentsDirectory();
        dir = Directory(p.join(docs.path, 'sridaw'));
      }
      await dir.create(recursive: true);
      _cachedRoot = dir;
      return dir;
    } on Object {
      return null;
    }
  }

  Future<File?> _indexFile() async {
    final dir = await _libraryDirectory();
    if (dir == null) return null;
    return File(p.join(dir.path, 'samples.json'));
  }

  Future<List<SampleEntry>> load() async {
    if (_loaded) return entries;
    _loaded = true;
    try {
      final file = await _indexFile();
      if (file == null || !await file.exists()) return entries;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return entries;
      _entries.clear();
      final seen = <String>{};
      for (final item in decoded) {
        if (item is! Map) continue;
        final entry = SampleEntry.fromJson(item.cast<String, dynamic>());
        if (entry.path.isNotEmpty && seen.add(entry.path)) {
          _entries.add(entry);
        }
      }
    } on Object {
      // Ignore corrupt/unavailable storage; keep in-memory catalog functional.
    }
    return entries;
  }

  Future<void> _save() async {
    try {
      final file = await _indexFile();
      if (file == null) return;
      await file.writeAsString(
        jsonEncode(_entries.map((e) => e.toJson()).toList()),
        flush: true,
      );
    } on Object {
      // Ignore storage errors (e.g. headless test environments).
    }
  }

  /// Adds individual picked audio files (`.ogg`, `.wav`, etc.).
  ///
  /// When [copyFromCache] is true and a file lives inside a temporary/cache
  /// directory (such as `file_picker` cache on Android), it is copied into
  /// `<appDocs>/sridaw/samples/` so OS cache cleanup cannot break saved tracks.
  Future<List<SampleEntry>> addFiles(
    List<String> paths, {
    String packName = defaultPackName,
    bool copyFromCache = true,
  }) async {
    await load();
    final added = <SampleEntry>[];
    final seen = _entries.map((e) => e.path).toSet();

    Directory? samplesDir;
    if (copyFromCache) {
      final root = await _libraryDirectory();
      if (root != null) {
        samplesDir = Directory(p.join(root.path, 'samples'));
      }
    }

    for (final rawPath in paths) {
      if (rawPath.isEmpty || !isSupportedAudioFile(rawPath)) continue;
      var finalPath = rawPath;
      if (samplesDir != null && _looksLikeTempCache(rawPath)) {
        try {
          final src = File(rawPath);
          if (await src.exists()) {
            await samplesDir.create(recursive: true);
            final dest = _uniqueDestFile(samplesDir, p.basename(rawPath));
            await src.copy(dest.path);
            finalPath = dest.path;
          }
        } on Object {
          finalPath = rawPath;
        }
      }
      if (!seen.add(finalPath)) continue;
      final entry = SampleEntry(
        name: p.basenameWithoutExtension(finalPath),
        path: finalPath,
        pack: packName,
        extension: extensionOf(finalPath),
      );
      _entries.add(entry);
      added.add(entry);
    }

    if (added.isNotEmpty) {
      await _save();
    }
    return added;
  }

  /// Recursively scans [folderPath] (for example a downloaded `KSHMR Vol 5`
  /// sample pack directory) and adds every supported audio file, grouping items
  /// by pack and top-level subfolder so large libraries stay browsable.
  Future<List<SampleEntry>> addFolder(String folderPath) async {
    await load();
    final rootDir = Directory(folderPath);
    if (!await rootDir.exists()) return const [];

    final rootName = p.basename(p.normalize(folderPath));
    final packBase = rootName.isEmpty ? defaultPackName : rootName;
    final seen = _entries.map((e) => e.path).toSet();
    final discovered = <SampleEntry>[];

    await for (final entity in rootDir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      if (!isSupportedAudioFile(entity.path)) continue;
      if (!seen.add(entity.path)) continue;

      final relDir = p.relative(p.dirname(entity.path), from: folderPath);
      final pack = (relDir == '.' || relDir.isEmpty)
          ? packBase
          : '$packBase / ${p.split(relDir).first}';
      discovered.add(
        SampleEntry(
          name: p.basenameWithoutExtension(entity.path),
          path: entity.path,
          pack: pack,
          extension: extensionOf(entity.path),
        ),
      );
    }

    discovered.sort((a, b) {
      final byPack = a.pack.toLowerCase().compareTo(b.pack.toLowerCase());
      return byPack != 0
          ? byPack
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    if (discovered.isNotEmpty) {
      _entries.addAll(discovered);
      await _save();
    }
    return discovered;
  }

  /// Adds [entries] directly in memory (useful for tests or custom sources).
  void addEntriesInMemory(Iterable<SampleEntry> items) {
    final seen = _entries.map((e) => e.path).toSet();
    for (final item in items) {
      if (seen.add(item.path)) {
        _entries.add(item);
      }
    }
  }

  Future<void> removeSample(String path) async {
    await load();
    final before = _entries.length;
    _entries.removeWhere((e) => e.path == path);
    if (_entries.length != before) {
      await _save();
    }
  }

  static bool _looksLikeTempCache(String filePath) {
    final norm = filePath.replaceAll('\\', '/').toLowerCase();
    return norm.contains('/cache/') ||
        norm.contains('/file_picker/') ||
        norm.contains('/tmp/');
  }

  static File _uniqueDestFile(Directory dir, String fileName) {
    var candidate = File(p.join(dir.path, fileName));
    if (!candidate.existsSync()) return candidate;
    final stem = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    for (var i = 1; i < 1000; i++) {
      candidate = File(p.join(dir.path, '${stem}_$i$ext'));
      if (!candidate.existsSync()) return candidate;
    }
    return candidate;
  }
}
