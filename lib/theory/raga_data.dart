import 'dart:convert';

import 'raga_data.g.dart';

/// The seven Lakshana roles a Vishishta Tana can play in a raga.
enum PhraseRole { nyasaTana, upantaTana, puraka, vishishta }

extension PhraseRoleLabel on PhraseRole {
  String get label => switch (this) {
    PhraseRole.nyasaTana => 'NYASA TANA',
    PhraseRole.upantaTana => 'UPANTA TANA',
    PhraseRole.puraka => 'PURAKA',
    PhraseRole.vishishta => 'PHRASE',
  };
}

PhraseRole _roleFrom(String? value) => switch (value) {
  'nyasaTana' => PhraseRole.nyasaTana,
  'upantaTana' => PhraseRole.upantaTana,
  'puraka' => PhraseRole.puraka,
  _ => PhraseRole.vishishta,
};

/// One Tana/cadence phrase as written in the treatise. [swaras] keeps the
/// original Hindustani string (with brackets and dashes); [western] is the
/// 12-tone spelling used for auditioning and insertion.
class RagaPhrase {
  final String label;
  final PhraseRole role;
  final String swaras;
  final String western;
  final bool uncertain;

  const RagaPhrase({
    required this.label,
    required this.role,
    required this.swaras,
    required this.western,
    this.uncertain = false,
  });

  factory RagaPhrase.fromJson(Map<String, dynamic> json) => RagaPhrase(
    label: json['label'] as String? ?? '',
    role: _roleFrom(json['role'] as String?),
    swaras: json['swaras'] as String? ?? '',
    western: json['western'] as String? ?? '',
    uncertain: json['uncertain'] as bool? ?? false,
  );
}

/// One raga entry from Chapter XV–XVII, with every Lakshana the book records
/// plus the original entry text so nothing transcribed is lost.
class Raga {
  final int number;
  final String name;
  final String pages;
  final String signature;
  final String? section;
  final String? scale;
  final int? mode;
  final String? amsas;
  final String? varjita;
  final String? nyasa;
  final String? apanyasa;
  final String? vadi;
  final String? apavadi;
  final String? time;
  final String? cadenceNorm;
  final Map<String, String> lakshana;
  final List<List<List<String>>> tables;
  final List<RagaPhrase> phrases;
  final String detail;
  final bool uncertain;

  const Raga({
    required this.number,
    required this.name,
    required this.pages,
    required this.signature,
    required this.section,
    required this.scale,
    required this.mode,
    required this.amsas,
    required this.varjita,
    required this.nyasa,
    required this.apanyasa,
    required this.vadi,
    required this.apavadi,
    required this.time,
    required this.cadenceNorm,
    required this.lakshana,
    required this.tables,
    required this.phrases,
    required this.detail,
    required this.uncertain,
  });

  factory Raga.fromJson(Map<String, dynamic> json) {
    final rawLakshana = json['lakshana'];
    final rawTables = json['tables'];
    final rawPhrases = json['phrases'];
    return Raga(
      number: (json['number'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      pages: json['pages'] as String? ?? '',
      signature: json['signature'] as String? ?? '',
      section: json['section'] as String?,
      scale: json['scale'] as String?,
      mode: (json['mode'] as num?)?.toInt(),
      amsas: json['amsas'] as String?,
      varjita: json['varjita'] as String?,
      nyasa: json['nyasa'] as String?,
      apanyasa: json['apanyasa'] as String?,
      vadi: json['vadi'] as String?,
      apavadi: json['apavadi'] as String?,
      time: json['time'] as String?,
      cadenceNorm: json['cadenceNorm'] as String?,
      lakshana: rawLakshana is Map<String, dynamic>
          ? rawLakshana.map((key, value) => MapEntry(key, '$value'))
          : const {},
      tables: rawTables is List
          ? [
              for (final table in rawTables)
                if (table is List)
                  [
                    for (final row in table)
                      if (row is List) row.map((cell) => '$cell').toList(),
                  ],
            ]
          : const [],
      phrases: rawPhrases is List
          ? [
              for (final phrase in rawPhrases)
                if (phrase is Map<String, dynamic>) RagaPhrase.fromJson(phrase),
            ]
          : const [],
      detail: json['detail'] as String? ?? '',
      uncertain: json['uncertain'] as bool? ?? false,
    );
  }

  bool get isPrimary => signature.startsWith('Prim.');
  bool get isSecondary => signature.startsWith('Sec.');
  bool get isChromatic => signature.startsWith('Chrom.');
  bool get isPrimaryOrSecondary => isPrimary || isSecondary;

  String get title => '$number. $name';

  String get confidence => uncertain ? 'SOURCE FLAGGED' : 'TRANSCRIBED';

  RagaPhrase? phraseFor(PhraseRole role) {
    for (final phrase in phrases) {
      if (phrase.role == role) return phrase;
    }
    return null;
  }
}

/// All 66 ragas transcribed from docs/nagendra bose part 3.md. Ragas 16–19
/// (Bilaskhani Todi, the two Hindolas and Hambira) are absent from the source.
final List<Raga> allRagas = _decodeRagas();

List<Raga> _decodeRagas() {
  final raw = jsonDecode(ragaJson) as List<dynamic>;
  return [
    for (final entry in raw)
      if (entry is Map<String, dynamic>) Raga.fromJson(entry),
  ];
}

Raga? ragaByNumber(int number) {
  for (final raga in allRagas) {
    if (raga.number == number) return raga;
  }
  return null;
}

Raga? ragaByName(String name) {
  final needle = name.trim().toLowerCase();
  if (needle.isEmpty) return null;
  for (final raga in allRagas) {
    if (raga.name.toLowerCase() == needle) return raga;
  }
  for (final raga in allRagas) {
    if (raga.name.toLowerCase().contains(needle)) return raga;
  }
  return null;
}

/// Search by name, number, signature or mode. An empty query returns all.
List<Raga> searchRagas(String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return allRagas;
  final number = int.tryParse(needle);
  return [
    for (final raga in allRagas)
      if (raga.name.toLowerCase().contains(needle) ||
          raga.signature.toLowerCase().contains(needle) ||
          (number != null && raga.number == number) ||
          (raga.mode != null && 'mode ${raga.mode}'.contains(needle)))
        raga,
  ];
}

List<Raga> primaryRagasForMode(int mode) => [
  for (final raga in allRagas)
    if (raga.isPrimary && raga.mode == mode) raga,
];

List<Raga> get secondaryAndChromaticRagas => [
  for (final raga in allRagas)
    if (!raga.isPrimary) raga,
];

const Map<int, String> modeAmsaPairs = {
  1: 'Sa · Pa',
  2: 'Ma · Ni',
  3: 'Ga · Da / Go · Do',
  4: 'Ra · Pa',
  5: 'Sa · Ma',
  6: 'Ga · Na / Go · No',
  7: 'Ra · Da / Rǒ · Do',
};

const List<String> modeRoman = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII'];

String modeLabel(int mode) => '${modeRoman[mode - 1]} · ${modeAmsaPairs[mode]}';

const Map<String, String> _romanNumber = {
  'I': '1',
  'II': '2',
  'III': '3',
  'IV': '4',
  'V': '5',
  'VI': '6',
  'VII': '7',
};

/// Maps the treatise's scale label (`Prim. I`, `Sec. II`, `Chrom. A, V`) to the
/// matching key in `music_theory.scales` (`Primary 1`, `Secondary 2`,
/// `Chromatic A5`). Returns null for labels the book does not use.
String? ragaScaleName(String? scale) {
  if (scale == null) return null;
  final match = RegExp(r'^(Prim|Sec|Chrom)\.\s*(?:([AB]),\s*)?([IVX]+)$')
      .firstMatch(scale.trim());
  if (match == null) return null;
  final family = switch (match.group(1)) {
    'Prim' => 'Primary',
    'Sec' => 'Secondary',
    _ => 'Chromatic',
  };
  final number = _romanNumber[match.group(3)];
  if (number == null) return null;
  final letter = match.group(2);
  return letter == null ? '$family $number' : '$family $letter$number';
}

/// Strips the trailing punctuation and leading article the source prose uses
/// around single-note fields, so "Pa." renders as "Pa".
String cleanField(String? value) {
  if (value == null) return '';
  return value
      .replaceAll(RegExp(r'^[:\-—–\s]+'), '')
      .replaceAll(RegExp(r'[.;,\s]+$'), '')
      .trim();
}
