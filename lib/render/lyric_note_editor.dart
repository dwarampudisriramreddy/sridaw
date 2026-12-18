import 'package:flutter/material.dart';

import '../theory/lyrics_intonation.dart';
import '../ui/daw_theme.dart';
import 'lmms_widgets.dart';

/// Dialog for assigning lyric syllables to the notes selected in the piano
/// roll. Words are divided automatically, while explicit hyphens are kept as
/// syllable boundaries.
class LyricNoteEditor extends StatefulWidget {
  final int noteCount;
  final String initialText;
  final Color accent;
  final ValueChanged<List<LyricSyllablePart>> onApply;

  const LyricNoteEditor({
    super.key,
    required this.noteCount,
    required this.initialText,
    required this.accent,
    required this.onApply,
  });

  @override
  State<LyricNoteEditor> createState() => _LyricNoteEditorState();
}

class _LyricNoteEditorState extends State<LyricNoteEditor> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );
  bool _divideWords = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<LyricSyllablePart> get _parts =>
      parseLyricSyllables(_controller.text, divideWords: _divideWords);

  void _apply() {
    widget.onApply(_parts);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 460,
      child: Container(
        decoration: BoxDecoration(
          color: DawColors.surface,
          borderRadius: BorderRadius.circular(DawLayout.radius),
          border: Border.all(color: DawColors.border),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            const SizedBox(height: 10),
            Container(
              decoration: lmmsBevelDecoration(
                color: DawColors.lcdBg,
                recessed: true,
                radius: 5,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              child: TextField(
                key: const Key('lyric-note-field'),
                controller: _controller,
                autofocus: true,
                minLines: 1,
                maxLines: 3,
                style: DawFonts.mono(
                  size: 12,
                  weight: FontWeight.w500,
                  color: DawColors.text,
                ),
                cursorColor: widget.accent,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: 'beautiful morning',
                  hintStyle: DawFonts.mono(
                    size: 11,
                    color: DawColors.textFaint,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _divideToggle(),
            const SizedBox(height: 10),
            _preview(),
            const SizedBox(height: 12),
            _actions(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NOTES · LYRICS',
                style: DawFonts.display(size: 11, spacing: 1.5),
              ),
              const SizedBox(height: 2),
              Text(
                '${widget.noteCount} note(s) selected · syllables fill in time order',
                overflow: TextOverflow.ellipsis,
                style: DawFonts.uiSmall.copyWith(color: DawColors.textFaint),
              ),
            ],
          ),
        ),
        GestureDetector(
          key: const Key('lyric-note-close'),
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(Icons.close_rounded, size: 16, color: DawColors.textDim),
          ),
        ),
      ],
    );
  }

  Widget _divideToggle() {
    return GestureDetector(
      key: const Key('lyric-note-divide'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _divideWords = !_divideWords),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: lmmsBevelDecoration(
          color: _divideWords
              ? widget.accent.withValues(alpha: 0.18)
              : DawColors.surfaceAlt,
          borderColor: _divideWords ? widget.accent : DawColors.border,
          radius: 4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _divideWords
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 13,
              color: _divideWords ? widget.accent : DawColors.textFaint,
            ),
            const SizedBox(width: 4),
            Text(
              'DIVIDE WORDS INTO SYLLABLES',
              style: DawFonts.mono(
                size: 8,
                weight: FontWeight.w700,
                color: _divideWords ? widget.accent : DawColors.textFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview() {
    final parts = _parts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'SYLLABLES',
              style: DawFonts.display(size: 9, spacing: 1.4),
            ),
            const Spacer(),
            Text(
              '${parts.length} / ${widget.noteCount} note(s)',
              style: DawFonts.mono(
                size: 8,
                color: parts.length > widget.noteCount
                    ? DawColors.warn
                    : DawColors.textFaint,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          key: const Key('lyric-note-preview'),
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.all(7),
          decoration: lmmsBevelDecoration(color: DawColors.surfaceAlt, radius: 5),
          child: parts.isEmpty
              ? Text(
                  'Type words or syllables above.',
                  style: DawFonts.mono(size: 9, color: DawColors.textFaint),
                )
              : Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final part in parts)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: DawColors.lcdBg,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: DawColors.borderSoft),
                        ),
                        child: Text(
                          part.continues ? '${part.text}-' : part.text,
                          style: DawFonts.mono(
                            size: 9,
                            weight: FontWeight.w600,
                            color: DawColors.text,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _actions() {
    final parts = _parts;
    final enabled = parts.isNotEmpty || widget.initialText.isNotEmpty;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(
          key: const Key('lyric-note-clear'),
          onPressed: () {
            widget.onApply(const <LyricSyllablePart>[]);
            Navigator.of(context).pop();
          },
          style: TextButton.styleFrom(
            foregroundColor: DawColors.textDim,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          ),
          child: Text(
            'CLEAR',
            style: DawFonts.mono(size: 9, weight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 6),
        TextButton(
          key: const Key('lyric-note-apply'),
          onPressed: enabled ? _apply : null,
          style: TextButton.styleFrom(
            foregroundColor: widget.accent,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          child: Text(
            'APPLY',
            style: DawFonts.mono(
              size: 9,
              weight: FontWeight.w700,
              color: widget.accent,
            ),
          ),
        ),
      ],
    );
  }
}
