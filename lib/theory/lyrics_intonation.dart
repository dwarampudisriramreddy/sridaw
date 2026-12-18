import 'dart:math' as math;

import '../model/project.dart';
import '../music_theory.dart' as theory;

enum LyricsRenderMode { natural, musical }

extension LyricsRenderModeLabel on LyricsRenderMode {
  String get label => switch (this) {
    LyricsRenderMode.natural => 'NATURAL',
    LyricsRenderMode.musical => 'MUSICAL',
  };
}

enum SentenceFunction {
  declarative,
  yesNoQuestion,
  whQuestion,
  tagQuestion,
  imperative,
  exclamation,
  vocative,
  fragment,
}

extension SentenceFunctionLabel on SentenceFunction {
  String get label => switch (this) {
    SentenceFunction.declarative => 'DECLARATIVE',
    SentenceFunction.yesNoQuestion => 'YES/NO QUESTION',
    SentenceFunction.whQuestion => 'WH-QUESTION',
    SentenceFunction.tagQuestion => 'TAG QUESTION',
    SentenceFunction.imperative => 'IMPERATIVE',
    SentenceFunction.exclamation => 'EXCLAMATION',
    SentenceFunction.vocative => 'VOCATIVE',
    SentenceFunction.fragment => 'FRAGMENT',
  };
}

enum PitchContour {
  falling,
  rising,
  fallRise,
  riseFall,
  level,
  highLevel,
  lowLevel,
  stepDown,
  stepUp,
  circumflex,
  wave,
  suspended,
}

extension PitchContourLabel on PitchContour {
  String get label => switch (this) {
    PitchContour.falling => 'FALLING',
    PitchContour.rising => 'RISING',
    PitchContour.fallRise => 'FALL-RISE',
    PitchContour.riseFall => 'RISE-FALL',
    PitchContour.level => 'LEVEL',
    PitchContour.highLevel => 'HIGH LEVEL',
    PitchContour.lowLevel => 'LOW LEVEL',
    PitchContour.stepDown => 'STEP DOWN',
    PitchContour.stepUp => 'STEP UP',
    PitchContour.circumflex => 'CIRCUMFLEX',
    PitchContour.wave => 'WAVE',
    PitchContour.suspended => 'SUSPENDED',
  };

  String get tobi => switch (this) {
    PitchContour.falling => 'H* L-L%',
    PitchContour.rising => 'L* H-H%',
    PitchContour.fallRise => 'H* L-H%',
    PitchContour.riseFall => 'L+H* L-L%',
    PitchContour.level => '!H* !H-L%',
    PitchContour.highLevel => 'H* H-H%',
    PitchContour.lowLevel => 'L* L-L%',
    PitchContour.stepDown => 'H* L* L-L%',
    PitchContour.stepUp => 'L* H* H-H%',
    PitchContour.circumflex => 'H* L+H* L-L%',
    PitchContour.wave => 'H* L* H* L-L%',
    PitchContour.suspended => '!H* L-H-',
  };
}

enum ConversationalIntention {
  statement,
  question,
  request,
  command,
  offer,
  invitation,
  suggestion,
  warning,
  apology,
  greeting,
  farewell,
  gratitude,
  complaint,
  reassurance,
  surprise,
  doubt,
  praise,
  criticism,
  instruction,
  narrative,
}

extension ConversationalIntentionLabel on ConversationalIntention {
  String get label => switch (this) {
    ConversationalIntention.statement => 'STATEMENT',
    ConversationalIntention.question => 'QUESTION',
    ConversationalIntention.request => 'REQUEST',
    ConversationalIntention.command => 'COMMAND',
    ConversationalIntention.offer => 'OFFER',
    ConversationalIntention.invitation => 'INVITATION',
    ConversationalIntention.suggestion => 'SUGGESTION',
    ConversationalIntention.warning => 'WARNING',
    ConversationalIntention.apology => 'APOLOGY',
    ConversationalIntention.greeting => 'GREETING',
    ConversationalIntention.farewell => 'FAREWELL',
    ConversationalIntention.gratitude => 'GRATITUDE',
    ConversationalIntention.complaint => 'COMPLAINT',
    ConversationalIntention.reassurance => 'REASSURANCE',
    ConversationalIntention.surprise => 'SURPRISE',
    ConversationalIntention.doubt => 'DOUBT',
    ConversationalIntention.praise => 'PRAISE',
    ConversationalIntention.criticism => 'CRITICISM',
    ConversationalIntention.instruction => 'INSTRUCTION',
    ConversationalIntention.narrative => 'NARRATIVE',
  };
}

enum Emotion {
  neutral,
  happy,
  sad,
  angry,
  afraid,
  surprised,
  tender,
  excited,
  tired,
  confident,
  uncertain,
  sarcastic,
  urgent,
}

extension EmotionLabel on Emotion {
  String get label => switch (this) {
    Emotion.neutral => 'NEUTRAL',
    Emotion.happy => 'HAPPY',
    Emotion.sad => 'SAD',
    Emotion.angry => 'ANGRY',
    Emotion.afraid => 'AFRAID',
    Emotion.surprised => 'SURPRISED',
    Emotion.tender => 'TENDER',
    Emotion.excited => 'EXCITED',
    Emotion.tired => 'TIRED',
    Emotion.confident => 'CONFIDENT',
    Emotion.uncertain => 'UNCERTAIN',
    Emotion.sarcastic => 'SARCASTIC',
    Emotion.urgent => 'URGENT',
  };
}

enum InformationStructure {
  broadFocus,
  narrowFocus,
  contrastiveFocus,
  given,
  newInfo,
  topicComment,
}

extension InformationStructureLabel on InformationStructure {
  String get label => switch (this) {
    InformationStructure.broadFocus => 'BROAD FOCUS',
    InformationStructure.narrowFocus => 'NARROW FOCUS',
    InformationStructure.contrastiveFocus => 'CONTRASTIVE FOCUS',
    InformationStructure.given => 'GIVEN',
    InformationStructure.newInfo => 'NEW INFO',
    InformationStructure.topicComment => 'TOPIC + COMMENT',
  };
}

enum DiscourseRole {
  opening,
  continuation,
  contrast,
  elaboration,
  aside,
  transition,
  closing,
}

extension DiscourseRoleLabel on DiscourseRole {
  String get label => switch (this) {
    DiscourseRole.opening => 'OPENING',
    DiscourseRole.continuation => 'CONTINUATION',
    DiscourseRole.contrast => 'CONTRAST',
    DiscourseRole.elaboration => 'ELABORATION',
    DiscourseRole.aside => 'ASIDE',
    DiscourseRole.transition => 'TRANSITION',
    DiscourseRole.closing => 'CLOSING',
  };
}

enum Politeness {
  neutral,
  polite,
  formal,
  casual,
  intimate,
  deferential,
  urgent,
}

extension PolitenessLabel on Politeness {
  String get label => switch (this) {
    Politeness.neutral => 'NEUTRAL',
    Politeness.polite => 'POLITE',
    Politeness.formal => 'FORMAL',
    Politeness.casual => 'CASUAL',
    Politeness.intimate => 'INTIMATE',
    Politeness.deferential => 'DEFERENTIAL',
    Politeness.urgent => 'URGENT',
  };
}

enum Delivery {
  neutral,
  soft,
  whispered,
  shouted,
  breathy,
  staccato,
  legato,
  tremulous,
  monotone,
}

extension DeliveryLabel on Delivery {
  String get label => switch (this) {
    Delivery.neutral => 'NEUTRAL',
    Delivery.soft => 'SOFT',
    Delivery.whispered => 'WHISPERED',
    Delivery.shouted => 'SHOUTED',
    Delivery.breathy => 'BREATHY',
    Delivery.staccato => 'STACCATO',
    Delivery.legato => 'LEGATO',
    Delivery.tremulous => 'TREMULOUS',
    Delivery.monotone => 'MONOTONE',
  };
}

enum RegionalVariation {
  neutral,
  british,
  american,
  irish,
  australian,
  indianEnglish,
  southernUS,
}

extension RegionalVariationLabel on RegionalVariation {
  String get label => switch (this) {
    RegionalVariation.neutral => 'NEUTRAL / NOT INFERRED',
    RegionalVariation.british => 'BRITISH',
    RegionalVariation.american => 'AMERICAN',
    RegionalVariation.irish => 'IRISH',
    RegionalVariation.australian => 'AUSTRALIAN',
    RegionalVariation.indianEnglish => 'INDIAN ENGLISH',
    RegionalVariation.southernUS => 'SOUTHERN US',
  };
}

class LyricSyllable {
  final String word;
  final String text;
  final int wordIndex;
  final int syllableIndex;
  final bool stressed;
  final bool focus;
  final bool functionWord;

  const LyricSyllable({
    required this.word,
    required this.text,
    required this.wordIndex,
    required this.syllableIndex,
    required this.stressed,
    required this.focus,
    required this.functionWord,
  });
}

/// One syllable typed for a note in the piano roll.
class LyricSyllablePart {
  final String text;
  final bool continues;

  const LyricSyllablePart(this.text, {this.continues = false});
}

/// Split a single word into syllables using the built-in English rules.
List<String> syllabifyWord(String word) {
  final cleaned = word.trim();
  if (cleaned.isEmpty) return const <String>[];
  final parts = _splitWord(cleaned, _syllableCount(cleaned));
  return [for (final part in parts) if (part.isNotEmpty) part];
}

/// Parse free text into syllable parts for assignment to notes. Words are
/// divided automatically unless [divideWords] is false; an explicit hyphen
/// (`beau-ti-ful`) always marks a syllable boundary.
List<LyricSyllablePart> parseLyricSyllables(
  String text, {
  bool divideWords = true,
}) {
  final input = text.trim();
  if (input.isEmpty) return const <LyricSyllablePart>[];
  final chunks = input.split(RegExp(r'\s+'));
  final out = <LyricSyllablePart>[];
  for (final chunk in chunks) {
    final cleaned = chunk
        .replaceAll(RegExp(r"^[^A-Za-z']+"), '')
        .replaceAll(RegExp(r"[^A-Za-z']+$"), '');
    if (cleaned.isEmpty) continue;
    if (cleaned.contains('-')) {
      final pieces = [
        for (final piece in cleaned.split('-'))
          if (piece.isNotEmpty) piece,
      ];
      for (var i = 0; i < pieces.length; i++) {
        out.add(
          LyricSyllablePart(pieces[i], continues: i < pieces.length - 1),
        );
      }
    } else if (divideWords) {
      final pieces = syllabifyWord(cleaned);
      for (var i = 0; i < pieces.length; i++) {
        out.add(
          LyricSyllablePart(pieces[i], continues: i < pieces.length - 1),
        );
      }
    } else {
      out.add(LyricSyllablePart(cleaned));
    }
  }
  return out;
}

class IntonationProfile {
  final SentenceFunction sentence;
  final PitchContour contour;
  final ConversationalIntention intention;
  final Emotion emotion;
  final InformationStructure information;
  final DiscourseRole discourse;
  final Politeness politeness;
  final Delivery delivery;
  final RegionalVariation region;
  final String phonology;
  final String focusWord;

  const IntonationProfile({
    required this.sentence,
    required this.contour,
    required this.intention,
    required this.emotion,
    required this.information,
    required this.discourse,
    required this.politeness,
    required this.delivery,
    required this.region,
    required this.phonology,
    required this.focusWord,
  });

  String get tobi => contour.tobi;
}

class LyricLineAnalysis {
  final String text;
  final List<LyricSyllable> syllables;
  final IntonationProfile profile;
  final List<Note> notes;
  final int startStep;

  const LyricLineAnalysis({
    required this.text,
    required this.syllables,
    required this.profile,
    required this.notes,
    required this.startStep,
  });
}

class LyricsPlan {
  final List<LyricLineAnalysis> lines;
  final List<Note> notes;
  final int wordCount;
  final int syllableCount;
  final int scaleRoot;
  final String scaleName;
  final LyricsRenderMode mode;

  const LyricsPlan({
    required this.lines,
    required this.notes,
    required this.wordCount,
    required this.syllableCount,
    required this.scaleRoot,
    required this.scaleName,
    required this.mode,
  });

  String get keyLabel =>
      '${theory.noteNames[((scaleRoot % 12) + 12) % 12]} $scaleName';

  /// The generated notes with each syllable attached in reading order. The
  /// piano roll renders these labels so a word's division stays visible:
  /// every syllable but the last of a word carries a trailing hyphen.
  List<Note> get annotatedNotes {
    final out = <Note>[];
    for (final line in lines) {
      for (var i = 0; i < line.notes.length; i++) {
        final note = line.notes[i].copy();
        if (i < line.syllables.length) {
          final syllable = line.syllables[i];
          note.lyric = syllable.text;
          note.lyricContinues =
              i + 1 < line.syllables.length &&
              line.syllables[i + 1].wordIndex == syllable.wordIndex;
        }
        out.add(note);
      }
    }
    return out;
  }
}

LyricsPlan analyzeLyrics(
  String text, {
  int scaleRoot = 0,
  String scaleName = 'Major',
  LyricsRenderMode mode = LyricsRenderMode.musical,
}) {
  final lines = <LyricLineAnalysis>[];
  final rawLines = text.split(RegExp(r'\r?\n'));
  var step = 0;
  var wordCount = 0;
  var syllableCount = 0;
  final totalNonEmpty = rawLines.where((l) => l.trim().isNotEmpty).length;
  var lineIndex = 0;

  for (final raw in rawLines) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final words = _wordPattern
        .allMatches(line)
        .map((m) => m.group(0)!)
        .toList();
    final sentence = _sentenceFunction(line, words);
    final focus = _pickFocus(line, words);
    final syllables = _syllablesFor(words, focus);
    final emotion = _emotion(line, words);
    final contour = _contour(line, sentence, emotion);
    final intention = _intention(line, words, sentence);
    final information = _information(line, focus, sentence);
    final discourse = _discourse(line, lineIndex, totalNonEmpty);
    final politeness = _politeness(line, sentence);
    final delivery = _delivery(line, emotion);
    final phonology = _phonology(words, focus);

    final profile = IntonationProfile(
      sentence: sentence,
      contour: contour,
      intention: intention,
      emotion: emotion,
      information: information,
      discourse: discourse,
      politeness: politeness,
      delivery: delivery,
      region: RegionalVariation.neutral,
      phonology: phonology,
      focusWord: focus,
    );

    final notes = _generateNotes(
      syllables,
      profile,
      scaleRoot: scaleRoot,
      scaleName: scaleName,
      mode: mode,
      startStep: step,
    );
    final nextStep = notes.isEmpty ? step + 2 : notes.last.end + 2;
    lines.add(
      LyricLineAnalysis(
        text: line,
        syllables: syllables,
        profile: profile,
        notes: notes,
        startStep: step,
      ),
    );
    step = nextStep;
    wordCount += words.length;
    syllableCount += syllables.length;
    lineIndex++;
  }

  return LyricsPlan(
    lines: lines,
    notes: [for (final line in lines) ...line.notes],
    wordCount: wordCount,
    syllableCount: syllableCount,
    scaleRoot: scaleRoot,
    scaleName: scaleName,
    mode: mode,
  );
}

final RegExp _wordPattern = RegExp(r"[A-Za-z]+(?:'[A-Za-z]+)*");

const Set<String> _functionWords = {
  'a',
  'an',
  'the',
  'and',
  'or',
  'but',
  'nor',
  'of',
  'to',
  'in',
  'on',
  'at',
  'for',
  'with',
  'as',
  'is',
  'are',
  'was',
  'were',
  'be',
  'been',
  'am',
  'do',
  'does',
  'did',
  'have',
  'has',
  'had',
  'will',
  'would',
  'can',
  'could',
  'shall',
  'should',
  'may',
  'might',
  'must',
  'my',
  'your',
  'his',
  'her',
  'its',
  'our',
  'their',
  'me',
  'him',
  'us',
  'them',
  'that',
  'this',
  'these',
  'those',
  'not',
  'so',
  'if',
  'then',
  'than',
  'from',
  'by',
  'into',
  'over',
  'under',
  'about',
  'after',
  'before',
  'i',
  'you',
  'he',
  'she',
  'it',
  'we',
  'they',
  'there',
  'here',
};

const Set<String> _whWords = {
  'what',
  'why',
  'how',
  'when',
  'where',
  'who',
  'whom',
  'whose',
  'which',
};

const Set<String> _auxWords = {
  'am',
  'is',
  'are',
  'was',
  'were',
  'do',
  'does',
  'did',
  'can',
  'could',
  'will',
  'would',
  'shall',
  'should',
  'may',
  'might',
  'have',
  'has',
  'had',
};

const Set<String> _imperativeStarts = {
  'go',
  'come',
  'take',
  'give',
  'hold',
  'let',
  "let's",
  'make',
  'tell',
  'say',
  'sing',
  'play',
  'stop',
  'wait',
  'listen',
  'look',
  'stay',
  'leave',
  'bring',
  'put',
  'keep',
  'turn',
  'run',
  'walk',
  'dance',
  'love',
  'remember',
  'forget',
  'try',
  'help',
  'show',
  'find',
  'call',
  'follow',
  'close',
  'open',
};

const Set<String> _subjectWords = {
  'i',
  'you',
  'he',
  'she',
  'it',
  'we',
  'they',
  'me',
  'us',
  'them',
};

const Map<String, int> _syllableOverrides = {
  'every': 2,
  'fire': 1,
  'hour': 1,
  'our': 1,
  'idea': 3,
  'area': 3,
  'radio': 3,
  'video': 3,
  'quiet': 2,
  'poem': 2,
  'poet': 2,
  'science': 2,
  'being': 2,
  'doing': 2,
  'going': 2,
  'seeing': 2,
  'cruel': 2,
  'real': 2,
  'another': 3,
  'anymore': 3,
  'alone': 2,
  'above': 2,
  'again': 2,
  'around': 2,
  'away': 2,
  'because': 2,
  'before': 2,
  'begin': 2,
  'behind': 2,
  'below': 2,
  'beside': 2,
  'between': 2,
  'beyond': 2,
  'complete': 2,
  'contain': 2,
  'decide': 2,
  'enjoy': 2,
  'enough': 2,
  'escape': 2,
  'forget': 2,
  'forgive': 2,
  'hello': 2,
  'inside': 2,
  'instead': 2,
  'machine': 2,
  'mistake': 2,
  'outside': 2,
  'perhaps': 2,
  'police': 2,
  'reply': 2,
  'return': 2,
  'reveal': 2,
  'tonight': 2,
  'until': 2,
  'upon': 2,
  'without': 2,
};

const Map<String, int> _stressOverrides = {
  'beautiful': 0,
  'forever': 1,
  'together': 1,
  'tomorrow': 1,
  'remember': 1,
  'another': 1,
  'anymore': 2,
  'alone': 1,
  'above': 1,
  'again': 1,
  'around': 1,
  'away': 1,
  'because': 1,
  'before': 1,
  'begin': 1,
  'behind': 1,
  'below': 1,
  'beside': 1,
  'between': 1,
  'beyond': 1,
  'complete': 1,
  'contain': 1,
  'decide': 1,
  'enjoy': 1,
  'enough': 1,
  'escape': 1,
  'forget': 1,
  'forgive': 1,
  'hello': 1,
  'imagine': 1,
  'inside': 1,
  'instead': 1,
  'machine': 1,
  'mistake': 1,
  'outside': 1,
  'perhaps': 1,
  'police': 1,
  'reply': 1,
  'return': 1,
  'reveal': 1,
  'tonight': 1,
  'until': 1,
  'upon': 1,
  'without': 1,
  'wonderful': 0,
  'yesterday': 0,
  'family': 0,
  'everybody': 0,
};

SentenceFunction _sentenceFunction(String line, List<String> words) {
  if (words.isEmpty) return SentenceFunction.fragment;
  final lower = line.toLowerCase();
  final first = words.first.toLowerCase();
  final hasQuestion = line.contains('?');
  final hasExclamation = line.contains('!');

  if (hasQuestion) {
    if (RegExp(
      r"(right|isn'?t it|aren'?t (you|we|they)|don'?t (you|we)|didn'?t (you|we)|can'?t you|won'?t you|okay|ok)\s*[?.!]?$",
    ).hasMatch(lower)) {
      return SentenceFunction.tagQuestion;
    }
    if (_whWords.contains(first)) return SentenceFunction.whQuestion;
    return SentenceFunction.yesNoQuestion;
  }

  if (hasExclamation) return SentenceFunction.exclamation;

  if (_looksImperative(words)) return SentenceFunction.imperative;

  if ({'oh', 'o', 'hey'}.contains(first) && words.length <= 3) {
    return SentenceFunction.vocative;
  }

  if (_auxWords.contains(first) &&
      _subjectWords.contains(words.length > 1 ? words[1].toLowerCase() : '')) {
    return SentenceFunction.yesNoQuestion;
  }

  return SentenceFunction.declarative;
}

bool _looksImperative(List<String> words) {
  if (words.isEmpty) return false;
  var index = 0;
  if (words.first.toLowerCase() == 'please' && words.length > 1) index = 1;
  final first = words[index].toLowerCase();
  if (!_imperativeStarts.contains(first)) return false;
  if (words.length == index + 1) return true;
  final next = words[index + 1].toLowerCase();
  return !_subjectWords.contains(next);
}

String _pickFocus(String line, List<String> words) {
  if (words.isEmpty) return '';
  final contrast = RegExp(
    r"\b(?:not|only|even|just|but|rather|instead)\s+([A-Za-z]+(?:'[A-Za-z]+)*)",
    caseSensitive: false,
  ).firstMatch(line);
  if (contrast != null) {
    final word = contrast.group(1)!;
    if (!_functionWords.contains(word.toLowerCase())) return word;
  }

  for (final word in words) {
    if (word.length > 1 &&
        word == word.toUpperCase() &&
        RegExp(r'[A-Z]').hasMatch(word) &&
        !_functionWords.contains(word.toLowerCase())) {
      return word;
    }
  }

  for (final word in words.reversed) {
    if (!_functionWords.contains(word.toLowerCase()) && word.length > 1) {
      return word;
    }
  }
  return words.last;
}

Emotion _emotion(String line, List<String> words) {
  final lower = line.toLowerCase();
  final letters = RegExp(r'[A-Za-z]').allMatches(line).length;
  final upper = RegExp(r'[A-Z]').allMatches(line).length;
  final shouting = letters > 3 && upper / letters > 0.65;

  if (RegExp(r'\b(yeah right|sure|whatever|oh great|thanks a lot|nice)\b')
      .hasMatch(lower)) {
    return Emotion.sarcastic;
  }
  if (RegExp(r'\b(now|hurry|quick|emergency|stop|wait|run|help)\b')
          .hasMatch(lower) &&
      (line.contains('!') || lower.contains('please'))) {
    return Emotion.urgent;
  }
  if (RegExp(r'\b(wow|whoa|woo|yeah|alive|tonight|fire|shout|dance)\b')
      .hasMatch(lower)) {
    return Emotion.excited;
  }
  if (shouting ||
      RegExp(r'\b(hate|rage|angry|damn|fight|scream|burn|liar|never)\b')
          .hasMatch(lower)) {
    return Emotion.angry;
  }
  if (RegExp(r'\b(fear|afraid|scared|dark|ghost|danger|hide|tremble)\b')
      .hasMatch(lower)) {
    return Emotion.afraid;
  }
  if (RegExp(r'\b(cry|tears|lonely|miss|lost|rain|cold|pain|broken|sad)\b')
      .hasMatch(lower)) {
    return Emotion.sad;
  }
  if (RegExp(r'\b(love|dear|baby|sweet|hold|close|heart|kiss|dream)\b')
      .hasMatch(lower)) {
    return Emotion.tender;
  }
  if (RegExp(r'\b(smile|joy|happy|sunshine|beautiful|sing|light)\b')
      .hasMatch(lower)) {
    return Emotion.happy;
  }
  if (RegExp(r'\b(wow|whoa|really|surprise|amazed|sudden)\b').hasMatch(lower)) {
    return Emotion.surprised;
  }
  if (RegExp(r'\b(tired|sleep|slow|fading|worn|quiet)\b').hasMatch(lower)) {
    return Emotion.tired;
  }
  if (RegExp(r'\b(know|will|sure|strong|stand|rise|win|believe)\b')
      .hasMatch(lower)) {
    return Emotion.confident;
  }
  if (RegExp(r'\b(maybe|perhaps|wonder|unsure|guess|seem|could)\b')
      .hasMatch(lower)) {
    return Emotion.uncertain;
  }
  if (words.isEmpty) return Emotion.neutral;
  return Emotion.neutral;
}

PitchContour _contour(String line, SentenceFunction sentence, Emotion emotion) {
  final lower = line.toLowerCase();
  if (lower.endsWith('...') || lower.endsWith('\u2014')) {
    return PitchContour.suspended;
  }
  if (lower.contains(' but ') || lower.startsWith('but ')) {
    return PitchContour.fallRise;
  }
  return switch (sentence) {
    SentenceFunction.yesNoQuestion => PitchContour.rising,
    SentenceFunction.tagQuestion => PitchContour.fallRise,
    SentenceFunction.whQuestion =>
      emotion == Emotion.uncertain || emotion == Emotion.surprised
          ? PitchContour.fallRise
          : PitchContour.falling,
    SentenceFunction.exclamation =>
      emotion == Emotion.happy || emotion == Emotion.excited
          ? PitchContour.riseFall
          : PitchContour.highLevel,
    SentenceFunction.imperative =>
      emotion == Emotion.urgent ? PitchContour.stepDown : PitchContour.falling,
    SentenceFunction.vocative => PitchContour.fallRise,
    SentenceFunction.fragment => PitchContour.level,
    SentenceFunction.declarative => switch (emotion) {
      Emotion.uncertain => PitchContour.fallRise,
      Emotion.surprised => PitchContour.riseFall,
      Emotion.sad || Emotion.tired => PitchContour.stepDown,
      Emotion.excited || Emotion.happy => PitchContour.wave,
      _ => PitchContour.falling,
    },
  };
}

ConversationalIntention _intention(
  String line,
  List<String> words,
  SentenceFunction sentence,
) {
  if (words.isEmpty) return ConversationalIntention.statement;
  final lower = line.toLowerCase();
  final first = words.first.toLowerCase();
  bool starts(Set<String> options) => options.contains(first);

  if (RegExp(r'\b(thank|thanks|grateful)\b').hasMatch(lower)) {
    return ConversationalIntention.gratitude;
  }
  if (RegExp(r'\b(sorry|apolog|forgive me)\b').hasMatch(lower)) {
    return ConversationalIntention.apology;
  }
  if (RegExp(r'\b(hello|hi|hey|good morning|good evening)\b').hasMatch(lower)) {
    return ConversationalIntention.greeting;
  }
  if (RegExp(r'\b(goodbye|bye|farewell|see you|good night)\b')
      .hasMatch(lower)) {
    return ConversationalIntention.farewell;
  }
  if (RegExp(r'\b(would you like|do you want|can i get you)\b')
      .hasMatch(lower)) {
    return ConversationalIntention.offer;
  }
  if (RegExp(r'\b(let.s|what about|how about|shall we)\b').hasMatch(lower)) {
    return ConversationalIntention.suggestion;
  }
  if (RegExp(r'\b(careful|watch out|warning|don.t|never)\b').hasMatch(lower) &&
      (sentence == SentenceFunction.imperative || line.contains('!'))) {
    return ConversationalIntention.warning;
  }
  if (starts({'please', 'could', 'would', 'can', 'will'}) ||
      RegExp(r'\b(can|could|would|will) you\b').hasMatch(lower)) {
    return ConversationalIntention.request;
  }
  if (starts({
    'try',
    'help',
    'show',
    'find',
    'call',
    'follow',
    'open',
    'close',
  })) {
    return ConversationalIntention.instruction;
  }
  if (sentence == SentenceFunction.imperative) {
    return ConversationalIntention.command;
  }
  if (RegExp(r'\b(beautiful|amazing|great|wonderful|perfect|bravo)\b')
      .hasMatch(lower)) {
    return ConversationalIntention.praise;
  }
  if (RegExp(r'\b(wrong|terrible|awful|bad|hate)\b').hasMatch(lower)) {
    return ConversationalIntention.criticism;
  }
  if (RegExp(r'\b(it.s okay|don.t worry|i promise|all right|fine)\b')
      .hasMatch(lower)) {
    return ConversationalIntention.reassurance;
  }
  if (RegExp(r'\b(wow|whoa|unbelievable|no way)\b').hasMatch(lower)) {
    return ConversationalIntention.surprise;
  }
  if (RegExp(r'\b(maybe|perhaps|not sure|doubt|really\?)\b').hasMatch(lower)) {
    return ConversationalIntention.doubt;
  }
  if (sentence == SentenceFunction.whQuestion ||
      sentence == SentenceFunction.yesNoQuestion ||
      sentence == SentenceFunction.tagQuestion) {
    return ConversationalIntention.question;
  }
  if (words.length > 12) return ConversationalIntention.narrative;
  return ConversationalIntention.statement;
}

InformationStructure _information(
  String line,
  String focus,
  SentenceFunction sentence,
) {
  final lower = line.toLowerCase();
  if (focus.isNotEmpty &&
      focus == focus.toUpperCase() &&
      RegExp(r'[A-Z]').hasMatch(focus)) {
    return InformationStructure.contrastiveFocus;
  }
  if (RegExp(r'\b(not|only|even|just|but|rather|instead)\b').hasMatch(lower)) {
    return InformationStructure.contrastiveFocus;
  }
  if (sentence == SentenceFunction.whQuestion) {
    return InformationStructure.narrowFocus;
  }
  if (RegExp(r'^(it|that|this|these|those|there)\b').hasMatch(lower)) {
    return InformationStructure.given;
  }
  if (focus.isNotEmpty && !_functionWords.contains(focus.toLowerCase())) {
    return InformationStructure.topicComment;
  }
  return InformationStructure.broadFocus;
}

DiscourseRole _discourse(String line, int index, int total) {
  final lower = line.toLowerCase();
  if (RegExp(r'\b(by the way|anyway|aside)\b').hasMatch(lower)) {
    return DiscourseRole.aside;
  }
  if (RegExp(r'\b(but|however|though|yet|still)\b').hasMatch(lower)) {
    return DiscourseRole.contrast;
  }
  if (RegExp(r'\b(and|also|then|next|because)\b').hasMatch(lower)) {
    return index == 0 ? DiscourseRole.opening : DiscourseRole.continuation;
  }
  if (index == 0) return DiscourseRole.opening;
  if (index == total - 1) return DiscourseRole.closing;
  if (RegExp(r'\b(so|finally|therefore|lastly)\b').hasMatch(lower)) {
    return DiscourseRole.transition;
  }
  if (RegExp(r'\b(which|that is|i mean|in fact)\b').hasMatch(lower)) {
    return DiscourseRole.elaboration;
  }
  return DiscourseRole.continuation;
}

Politeness _politeness(String line, SentenceFunction sentence) {
  final lower = line.toLowerCase();
  if (RegExp(r'\b(please|kindly|could you|would you|may i)\b')
      .hasMatch(lower)) {
    return Politeness.polite;
  }
  if (RegExp(r'\b(sir|madam|ma.am|mister|mr|mrs|ms|doctor)\b')
      .hasMatch(lower)) {
    return Politeness.formal;
  }
  if (RegExp(r"\b(yeah|gonna|wanna|gotta|ain't|dude|buddy)\b")
      .hasMatch(lower)) {
    return Politeness.casual;
  }
  if (RegExp(r'\b(baby|darling|honey|dear|love)\b').hasMatch(lower)) {
    return Politeness.intimate;
  }
  if (RegExp(r'\b(now|hurry|quick|immediately)\b').hasMatch(lower)) {
    return Politeness.urgent;
  }
  if (sentence == SentenceFunction.vocative) return Politeness.deferential;
  return Politeness.neutral;
}

Delivery _delivery(String line, Emotion emotion) {
  final lower = line.toLowerCase();
  final letters = RegExp(r'[A-Za-z]').allMatches(line).length;
  final upper = RegExp(r'[A-Z]').allMatches(line).length;
  if (line.contains('!') && letters > 3 && upper / letters > 0.65) {
    return Delivery.shouted;
  }
  if (line.endsWith('...') || emotion == Emotion.tender) return Delivery.soft;
  if (lower.contains('hmm') || lower.contains('oh')) return Delivery.breathy;
  if (line.contains('!') && line.length < 28) return Delivery.staccato;
  if (emotion == Emotion.sad || emotion == Emotion.tired) {
    return Delivery.legato;
  }
  return Delivery.neutral;
}

String _phonology(List<String> words, String focus) {
  final features = <String>[];
  if (words.isEmpty) return 'none';
  final lowerWords = words.map((w) => w.toLowerCase()).toList();
  if (lowerWords.any((w) => w.contains("'")) ||
      lowerWords.any((w) => {'gonna', 'wanna', 'gotta'}.contains(w))) {
    features.add('contraction');
  }
  if (lowerWords.any(_functionWords.contains)) features.add('weak forms');
  if (lowerWords.any((w) => w.endsWith('s') || w.endsWith('z'))) {
    features.add('linking /s/');
  }
  if (lowerWords.any((w) => w.endsWith('ed'))) features.add('past-tense /t d/');
  features.add('lexical stress');
  if (focus.isNotEmpty) {
    features.add('nuclear accent on ${focus.toLowerCase()}');
  }
  return features.join(' \u00b7 ');
}

int _syllableCount(String word) {
  final w = word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (w.isEmpty) return 1;
  final override = _syllableOverrides[w];
  if (override != null) return override;
  if (w.length <= 2) return 1;

  final groups = RegExp(r'[aeiouy]+').allMatches(w).toList();
  var count = groups.length;
  if (count == 0) return 1;

  final syllabicLe = RegExp(r'[^aeiou]le$').hasMatch(w);
  if (w.endsWith('e') && !syllabicLe && count > 1) count--;
  if (w.endsWith('ed') && count > 1 && !RegExp(r'[td]ed$').hasMatch(w)) {
    count--;
  }
  if (w.endsWith('es') &&
      count > 1 &&
      !RegExp(r'[sxz]es$').hasMatch(w) &&
      !w.endsWith('ches') &&
      !w.endsWith('shes')) {
    count--;
  }
  if (syllabicLe && groups.length < 2) count++;
  return math.max(1, count);
}

int _stressIndex(String word, int count) {
  if (count <= 1) return 0;
  final w = word.toLowerCase();
  final override = _stressOverrides[w];
  if (override != null) return override.clamp(0, count - 1);
  if (RegExp(r'(tion|sion|ical|ity|ify|ology|ography|omy|emy|ic)$')
      .hasMatch(w)) {
    return math.max(0, count - 2);
  }
  if (w.endsWith('ate') || w.endsWith('ize') || w.endsWith('ise')) {
    return math.max(0, count - 3);
  }
  if (count == 2 &&
      RegExp(r'^(be|re|de|pre|ex|in|un|con|com|dis|en|for|a)').hasMatch(w)) {
    return 1;
  }
  return 0;
}

List<String> _splitWord(String word, int count) {
  if (count <= 1) return [word];
  final lower = word.toLowerCase();
  final groups = RegExp(r'[aeiouy]+').allMatches(lower).toList();
  if (groups.length == count) {
    final cuts = <int>[];
    for (var i = 1; i < groups.length; i++) {
      var cut = groups[i].start;
      var start = cut;
      while (start > groups[i - 1].end &&
          start > 0 &&
          !_isVowel(lower[start - 1])) {
        start--;
      }
      final cluster = cut - start;
      if (cluster >= 2) {
        cut--;
      } else if (cluster == 1) {
        cut = start;
      }
      cuts.add(cut);
    }
    final parts = <String>[];
    var previous = 0;
    for (final cut in cuts) {
      if (cut <= previous || cut >= word.length) continue;
      parts.add(word.substring(previous, cut));
      previous = cut;
    }
    parts.add(word.substring(previous));
    if (parts.length == count) return parts;
  }

  final parts = <String>[];
  var start = 0;
  for (var i = 0; i < count; i++) {
    final remaining = count - i;
    final end = i == count - 1
        ? word.length
        : start + ((word.length - start) / remaining).round();
    parts.add(word.substring(start, end));
    start = end;
  }
  return parts.where((part) => part.isNotEmpty).toList();
}

bool _isVowel(String ch) => 'aeiouy'.contains(ch);

List<LyricSyllable> _syllablesFor(List<String> words, String focus) {
  final syllables = <LyricSyllable>[];
  final focusLower = focus.toLowerCase();
  for (var w = 0; w < words.length; w++) {
    final word = words[w];
    final lower = word.toLowerCase();
    final count = _syllableCount(word);
    final stress = _stressIndex(word, count);
    final parts = _splitWord(word, count);
    final functionWord = _functionWords.contains(lower);
    for (var i = 0; i < count; i++) {
      final isFocus = lower == focusLower && i == stress;
      syllables.add(
        LyricSyllable(
          word: word,
          text: i < parts.length ? parts[i] : '',
          wordIndex: w,
          syllableIndex: i,
          stressed: (!functionWord && i == stress) || isFocus,
          focus: isFocus,
          functionWord: functionWord,
        ),
      );
    }
  }
  return syllables;
}

List<Note> _generateNotes(
  List<LyricSyllable> syllables,
  IntonationProfile profile, {
  required int scaleRoot,
  required String scaleName,
  required LyricsRenderMode mode,
  required int startStep,
}) {
  if (syllables.isEmpty) return const <Note>[];
  final pitches = theory.scalePitches(scaleRoot, scaleName, low: 36, high: 96);
  if (pitches.isEmpty) return const <Note>[];
  final tonic = 60 + ((scaleRoot % 12) + 12) % 12;
  var tonicIndex = pitches.indexOf(tonic);
  if (tonicIndex < 0) {
    var best = 0;
    var bestDistance = 1 << 20;
    for (var i = 0; i < pitches.length; i++) {
      final distance = (pitches[i] - tonic).abs();
      if (distance < bestDistance) {
        best = i;
        bestDistance = distance;
      }
    }
    tonicIndex = best;
  }

  final shape = _contourShape(profile.contour, syllables.length);
  final emotionShift = _emotionPitch(profile.emotion);
  final notes = <Note>[];
  var step = startStep;
  final last = syllables.length - 1;

  for (var i = 0; i < syllables.length; i++) {
    final syllable = syllables[i];
    var degree = shape[i];
    if (mode == LyricsRenderMode.natural) {
      degree = 1 + ((degree - 1) * 0.55).round();
    } else {
      if (syllable.focus) {
        degree++;
      } else if (syllable.stressed && i < last) {
        degree++;
      }
    }
    degree += emotionShift;
    final index = (tonicIndex + degree).clamp(0, pitches.length - 1);
    final pitch = pitches[index];

    var velocity = syllable.functionWord ? 82 : 100;
    if (syllable.stressed) velocity = 106;
    if (syllable.focus) velocity = 118;
    velocity += _emotionVelocity(profile.emotion);
    velocity = velocity.clamp(20, 127);

    final length = _noteLength(syllable, mode: mode, isFinal: i == last);
    notes.add(Note(pitch: pitch, start: step, len: length, vel: velocity));
    step += length;
  }
  return notes;
}

List<int> _contourShape(PitchContour contour, int count) {
  const shapes = <PitchContour, List<int>>{
    PitchContour.falling: [4, 3, 2, 1, 0],
    PitchContour.rising: [0, 1, 2, 3, 4],
    PitchContour.fallRise: [3, 2, 1, 2, 4],
    PitchContour.riseFall: [0, 2, 4, 3, 1],
    PitchContour.level: [2, 2, 2, 1, 1],
    PitchContour.highLevel: [4, 4, 4, 4, 3],
    PitchContour.lowLevel: [0, 0, 1, 1, 0],
    PitchContour.stepDown: [5, 4, 3, 2, 1],
    PitchContour.stepUp: [0, 1, 2, 3, 4],
    PitchContour.circumflex: [1, 3, 4, 2, 1],
    PitchContour.wave: [1, 3, 2, 4, 2],
    PitchContour.suspended: [2, 2, 3, 2, 3],
  };
  final shape = shapes[contour]!;
  if (count <= 1) return [shape.last];
  return [
    for (var i = 0; i < count; i++)
      shape[(i * (shape.length - 1) / (count - 1)).round()],
  ];
}

int _emotionPitch(Emotion emotion) => switch (emotion) {
  Emotion.happy => 1,
  Emotion.sad => -1,
  Emotion.angry => 1,
  Emotion.afraid => 1,
  Emotion.tender => -1,
  Emotion.excited => 1,
  Emotion.tired => -1,
  Emotion.confident => 1,
  Emotion.uncertain => 1,
  Emotion.urgent => 1,
  _ => 0,
};

int _emotionVelocity(Emotion emotion) => switch (emotion) {
  Emotion.happy => 8,
  Emotion.sad => -12,
  Emotion.angry => 12,
  Emotion.afraid => -8,
  Emotion.surprised => 6,
  Emotion.tender => -15,
  Emotion.excited => 10,
  Emotion.tired => -10,
  Emotion.confident => 8,
  Emotion.uncertain => -5,
  Emotion.sarcastic => 3,
  Emotion.urgent => 10,
  Emotion.neutral => 0,
};

int _noteLength(
  LyricSyllable syllable, {
  required LyricsRenderMode mode,
  required bool isFinal,
}) {
  if (isFinal) return mode == LyricsRenderMode.musical ? 4 : 3;
  if (mode == LyricsRenderMode.natural) return syllable.focus ? 3 : 2;
  if (syllable.focus) return 3;
  if (syllable.stressed) return 2;
  return syllable.functionWord ? 1 : 2;
}
