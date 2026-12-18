import 'project.dart';

/// A single problem found while parsing the editable music21 code tab.
class CodeIssue {
  final int line; // 1-based
  final int column; // 1-based
  final String message;

  const CodeIssue({
    required this.line,
    required this.column,
    required this.message,
  });

  @override
  String toString() => 'line $line:$column: $message';
}

/// Result of parsing the music21 script back into piano-roll [Note]s.
class Music21ParseResult {
  /// Track index (0-based) -> notes, in step/grid coordinates.
  final Map<int, List<Note>> notesByTrack;

  /// Track indices declared with `part_x = stream.Part(...)`, even when they
  /// have no notes (so deleting every add_note line clears that track).
  final Set<int> definedTracks;

  final List<CodeIssue> issues;
  final int stepsPerBeat;

  const Music21ParseResult({
    required this.notesByTrack,
    required this.definedTracks,
    required this.issues,
    required this.stepsPerBeat,
  });

  bool get hasErrors => issues.isNotEmpty;

  int get noteCount =>
      notesByTrack.values.fold<int>(0, (sum, notes) => sum + notes.length);

  List<Note> notesForTrack(int index) => notesByTrack[index] ?? const <Note>[];
}

const Map<String, int> _pitchClasses = {
  'C': 0,
  'D': 2,
  'E': 4,
  'F': 5,
  'G': 7,
  'A': 9,
  'B': 11,
};

/// Parses the subset of Python/music21 emitted by the Code tab:
/// `add_note(part, offset, 'Pitch', quarterLength, velocity)`.
///
/// It intentionally does not execute Python. It validates the generated
/// calls, converts them back onto the project step grid, and reports syntax
/// problems so the editor can show errors without touching the piano roll.
Music21ParseResult parseMusic21(
  String source, {
  int stepsPerBeat = 4,
  int? trackCount,
}) {
  var spb = stepsPerBeat <= 0 ? 4 : stepsPerBeat;
  final header = RegExp(r'steps/beat:\s*(\d+)').firstMatch(source);
  if (header != null) {
    final parsed = int.tryParse(header.group(1)!);
    if (parsed != null && parsed > 0) spb = parsed;
  }

  final issues = <CodeIssue>[];
  final notesByTrack = <int, List<Note>>{};
  final definedTracks = <int>{};

  _checkBalance(source, issues);

  final lines = source.split('\n');

  // Pass 1: map `part_1` -> track index (0-based) from stream.Part(id=...).
  final partDefs = <String, int>{};
  for (final raw in lines) {
    final line = _stripComment(raw).trim();
    final match = RegExp(r'^([A-Za-z_]\w*)\s*=\s*stream\.Part\s*\(')
        .firstMatch(line);
    if (match == null) continue;
    final varName = match.group(1)!;
    final idMatch = RegExp(r'''id\s*=\s*['"]([^'"]*)['"]''').firstMatch(line);
    int? index;
    if (idMatch != null) {
      index = _trailingIndex(idMatch.group(1)!);
    }
    index ??= _trailingIndex(varName);
    if (index != null && index >= 0) {
      partDefs[varName] = index;
      definedTracks.add(index);
    }
  }

  // Pass 2: parse add_note(...) calls. Calls may wrap across lines.
  for (var i = 0; i < lines.length; i++) {
    var code = _stripComment(lines[i]);
    final trimmed = code.trim();
    if (trimmed.isEmpty || trimmed.startsWith('def ')) continue;
    final callStart = code.indexOf('add_note(');
    if (callStart < 0) continue;
    final open = code.indexOf('(', callStart);
    if (open < 0) continue;

    var close = _matchingParen(code, open);
    var endLine = i;
    while (close < 0 && endLine + 1 < lines.length) {
      endLine++;
      code = '$code\n${_stripComment(lines[endLine])}';
      close = _matchingParen(code, open);
    }
    final lineNumber = i + 1;
    if (close < 0) {
      issues.add(
        CodeIssue(
          line: lineNumber,
          column: open + 1,
          message: "unclosed add_note( call; expected ')'",
        ),
      );
      i = endLine;
      continue;
    }

    final args = _splitArguments(code.substring(open + 1, close));
    i = endLine;

    if (args.length < 4) {
      issues.add(
        CodeIssue(
          line: lineNumber,
          column: open + 1,
          message:
              'add_note() expects at least 4 arguments '
              '(part, offset, pitch, quarterLength)',
        ),
      );
      continue;
    }
    if (args.length > 5) {
      issues.add(
        CodeIssue(
          line: lineNumber,
          column: open + 1,
          message: 'add_note() expects at most 5 arguments',
        ),
      );
      continue;
    }

    final partArg = args[0].trim();
    final partName = RegExp(r'^([A-Za-z_]\w*)$').firstMatch(partArg);
    if (partName == null) {
      issues.add(
        CodeIssue(
          line: lineNumber,
          column: open + 1,
          message: "part must be a name like 'part_1', got '$partArg'",
        ),
      );
      continue;
    }
    final trackIndex =
        partDefs[partName.group(1)!] ?? _trailingIndex(partName.group(1)!);
    if (trackIndex == null) {
      issues.add(
        CodeIssue(
          line: lineNumber,
          column: open + 1,
          message: "unknown part '${partName.group(1)}'",
        ),
      );
      continue;
    }

    final offset = _evalNumber(args[1]);
    if (offset == null || offset < 0) {
      issues.add(
        CodeIssue(
          line: lineNumber,
          column: open + 1,
          message:
              'offset must be a non-negative number, got '
              "'${args[1].trim()}'",
        ),
      );
      continue;
    }

    final pitch = _pitchToMidi(args[2]);
    if (pitch == null) {
      issues.add(
        CodeIssue(
          line: lineNumber,
          column: open + 1,
          message: "invalid pitch '${args[2].trim()}' (expected e.g. C4, F#3)",
        ),
      );
      continue;
    }

    final quarterLength = _evalNumber(args[3]);
    if (quarterLength == null || quarterLength <= 0) {
      issues.add(
        CodeIssue(
          line: lineNumber,
          column: open + 1,
          message:
              'quarterLength must be a positive number, got '
              "'${args[3].trim()}'",
        ),
      );
      continue;
    }

    var velocity = 100;
    if (args.length == 5) {
      final parsedVelocity = _evalNumber(args[4]);
      if (parsedVelocity == null) {
        issues.add(
          CodeIssue(
            line: lineNumber,
            column: open + 1,
            message: "invalid velocity '${args[4].trim()}'",
          ),
        );
        continue;
      }
      velocity = parsedVelocity.round();
      if (velocity < 1 || velocity > 127) {
        issues.add(
          CodeIssue(
            line: lineNumber,
            column: open + 1,
            message: 'velocity must be between 1 and 127, got $velocity',
          ),
        );
        continue;
      }
    }

    final start = (offset * spb).round();
    final length = (quarterLength * spb).round();
    final note = Note(
      pitch: pitch,
      start: start,
      len: length < 1 ? 1 : length,
      vel: velocity,
    );
    notesByTrack.putIfAbsent(trackIndex, () => <Note>[]).add(note);
  }

  if (trackCount != null) {
    for (final index in <int>{...definedTracks, ...notesByTrack.keys}) {
      if (index < 0 || index >= trackCount) {
        issues.add(
          CodeIssue(
            line: 1,
            column: 1,
            message:
                'part ${index + 1} refers to a missing track '
                '(project has $trackCount)',
          ),
        );
      }
    }
  }

  for (final notes in notesByTrack.values) {
    notes.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      return a.pitch.compareTo(b.pitch);
    });
  }

  return Music21ParseResult(
    notesByTrack: notesByTrack,
    definedTracks: definedTracks,
    issues: issues.take(25).toList(),
    stepsPerBeat: spb,
  );
}

int? _trailingIndex(String value) {
  final match = RegExp(r'(\d+)\s*$').firstMatch(value.trim());
  if (match == null) return null;
  final number = int.tryParse(match.group(1)!);
  if (number == null || number <= 0) return null;
  return number - 1;
}

String _stripComment(String line) {
  String? quote;
  var escaped = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quote != null) {
      if (escaped) {
        escaped = false;
      } else if (ch == '\\') {
        escaped = true;
      } else if (ch == quote) {
        quote = null;
      }
      continue;
    }
    if (ch == '#' || ch == '\r') return line.substring(0, i);
    if (ch == "'" || ch == '"') quote = ch;
  }
  return line;
}

int _matchingParen(String text, int open) {
  var depth = 0;
  String? quote;
  var escaped = false;
  for (var i = open; i < text.length; i++) {
    final ch = text[i];
    if (quote != null) {
      if (escaped) {
        escaped = false;
      } else if (ch == '\\') {
        escaped = true;
      } else if (ch == quote) {
        quote = null;
      }
      continue;
    }
    if (ch == '#' || ch == '\r' || ch == '\n') continue;
    if (ch == "'" || ch == '"') {
      quote = ch;
      continue;
    }
    if (ch == '(') {
      depth++;
    } else if (ch == ')') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

List<String> _splitArguments(String text) {
  final args = <String>[];
  final buffer = StringBuffer();
  var depth = 0;
  String? quote;
  var escaped = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (quote != null) {
      buffer.write(ch);
      if (escaped) {
        escaped = false;
      } else if (ch == '\\') {
        escaped = true;
      } else if (ch == quote) {
        quote = null;
      }
      continue;
    }
    if (ch == "'" || ch == '"') {
      quote = ch;
      buffer.write(ch);
      continue;
    }
    if (ch == '(' || ch == '[' || ch == '{') {
      depth++;
      buffer.write(ch);
      continue;
    }
    if (ch == ')' || ch == ']' || ch == '}') {
      depth--;
      buffer.write(ch);
      continue;
    }
    if (ch == ',' && depth == 0) {
      args.add(buffer.toString().trim());
      buffer.clear();
      continue;
    }
    buffer.write(ch);
  }
  final last = buffer.toString().trim();
  if (last.isNotEmpty || (args.isNotEmpty && text.trimRight().endsWith(','))) {
    args.add(last);
  }
  return args.where((arg) => arg.isNotEmpty).toList();
}

int? _pitchToMidi(String argument) {
  final literal = _unquote(argument.trim());
  if (literal == null) return null;
  final match = RegExp(r'^([A-Ga-g])([#b\-]{0,2})(-?\d+)$')
      .firstMatch(literal.trim());
  if (match == null) return null;
  var semitone = _pitchClasses[match.group(1)!.toUpperCase()]!;
  for (final accidental in match.group(2)!.split('')) {
    if (accidental == '#') {
      semitone++;
    } else if (accidental == 'b' || accidental == '-') {
      semitone--;
    }
  }
  final octave = int.parse(match.group(3)!);
  final midi = (octave + 1) * 12 + semitone;
  if (midi < 0 || midi > 127) return null;
  return midi;
}

String? _unquote(String value) {
  if (value.length < 2) return null;
  final quote = value[0];
  if ((quote != "'" && quote != '"') || value[value.length - 1] != quote) {
    return null;
  }
  final body = value.substring(1, value.length - 1);
  final buffer = StringBuffer();
  var escaped = false;
  for (var i = 0; i < body.length; i++) {
    final ch = body[i];
    if (escaped) {
      buffer.write(switch (ch) {
        'n' => '\n',
        'r' => '\r',
        't' => '\t',
        _ => ch,
      });
      escaped = false;
    } else if (ch == '\\') {
      escaped = true;
    } else {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

double? _evalNumber(String expression) {
  try {
    final parser = _NumberParser(expression);
    final value = parser.parse();
    if (value.isNaN || value.isInfinite) return null;
    return value;
  } on FormatException {
    return null;
  }
}

class _NumberParser {
  final String source;
  int index = 0;

  _NumberParser(this.source);

  double parse() {
    final value = _expression();
    _skipSpace();
    if (index != source.length) {
      throw const FormatException('unexpected trailing input');
    }
    return value;
  }

  double _expression() {
    var value = _term();
    while (true) {
      _skipSpace();
      if (index >= source.length) break;
      final op = source[index];
      if (op != '+' && op != '-') break;
      index++;
      final right = _term();
      value = op == '+' ? value + right : value - right;
    }
    return value;
  }

  double _term() {
    var value = _factor();
    while (true) {
      _skipSpace();
      if (index >= source.length) break;
      final op = source[index];
      if (op != '*' && op != '/') break;
      index++;
      final right = _factor();
      if (op == '/' && right == 0) {
        throw const FormatException('division by zero');
      }
      value = op == '*' ? value * right : value / right;
    }
    return value;
  }

  double _factor() {
    _skipSpace();
    if (index >= source.length) {
      throw const FormatException('expected a number');
    }
    final ch = source[index];
    if (ch == '+') {
      index++;
      return _factor();
    }
    if (ch == '-') {
      index++;
      return -_factor();
    }
    if (ch == '(') {
      index++;
      final value = _expression();
      _skipSpace();
      if (index >= source.length || source[index] != ')') {
        throw const FormatException("expected ')'");
      }
      index++;
      return value;
    }
    final start = index;
    while (index < source.length) {
      final unit = source.codeUnitAt(index);
      final isDigit = unit >= 48 && unit <= 57;
      if (!isDigit && source[index] != '.') break;
      index++;
    }
    if (start == index) {
      throw const FormatException('expected a number');
    }
    final text = source.substring(start, index);
    final value = double.tryParse(text);
    if (value == null) {
      throw FormatException('bad number "$text"');
    }
    return value;
  }

  void _skipSpace() {
    while (index < source.length &&
        (source[index] == ' ' || source[index] == '\t')) {
      index++;
    }
  }
}

void _checkBalance(String source, List<CodeIssue> issues) {
  final stack = <({String char, int line, int column})>[];
  String? quote;
  var escaped = false;
  var line = 1;
  var column = 1;
  var inComment = false;
  for (var i = 0; i < source.length; i++) {
    final ch = source[i];
    if (ch == '\n') {
      line++;
      column = 1;
      inComment = false;
      continue;
    }
    if (inComment) {
      column++;
      continue;
    }
    if (quote != null) {
      if (escaped) {
        escaped = false;
      } else if (ch == '\\') {
        escaped = true;
      } else if (ch == quote) {
        quote = null;
      }
      column++;
      continue;
    }
    if (ch == '#') {
      inComment = true;
      column++;
      continue;
    }
    if (ch == "'" || ch == '"') {
      quote = ch;
      column++;
      continue;
    }
    if (ch == '(' || ch == '[' || ch == '{') {
      stack.add((char: ch, line: line, column: column));
    } else if (ch == ')' || ch == ']' || ch == '}') {
      final expected = ch == ')' ? '(' : (ch == ']' ? '[' : '{');
      if (stack.isEmpty) {
        issues.add(
          CodeIssue(line: line, column: column, message: "unmatched '$ch'"),
        );
      } else {
        final top = stack.removeLast();
        if (top.char != expected) {
          issues.add(
            CodeIssue(
              line: line,
              column: column,
              message:
                  "expected closing for '${top.char}' opened on line "
                  '${top.line}',
            ),
          );
        }
      }
    }
    column++;
  }
  if (quote != null) {
    issues.add(
      CodeIssue(line: line, column: column, message: 'unterminated string'),
    );
  }
  for (final opener in stack) {
    issues.add(
      CodeIssue(
        line: opener.line,
        column: opener.column,
        message: "unclosed '${opener.char}'",
      ),
    );
  }
}
