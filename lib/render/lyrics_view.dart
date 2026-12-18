import 'package:flutter/material.dart';

import '../input/daw_input.dart';
import '../model/project.dart';
import '../music_theory.dart' as theory;
import '../theory/lyrics_intonation.dart';
import '../ui/daw_theme.dart';
import '../ui/focus_manager.dart' as focus_mgr;
import 'lmms_widgets.dart';

class LyricsView extends StatefulWidget {
  final Project project;
  final ViewMode view;
  final focus_mgr.FocusManager focusManager;
  final DawAccent accent;
  final TextEditingController controller;
  final int cursorStep;
  final void Function(List<Note>) onPreview;
  final void Function(List<Note>, String) onInsert;

  const LyricsView({
    super.key,
    required this.project,
    required this.view,
    required this.focusManager,
    required this.accent,
    required this.controller,
    required this.cursorStep,
    required this.onPreview,
    required this.onInsert,
  });

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  LyricsRenderMode _mode = LyricsRenderMode.musical;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  LyricsPlan _plan() => analyzeLyrics(
    widget.controller.text,
    scaleRoot: widget.project.scaleRoot,
    scaleName: widget.project.scaleName,
    mode: _mode,
  );

  void _preview() {
    final plan = _plan();
    if (plan.notes.isNotEmpty) widget.onPreview(plan.notes);
  }

  void _insert() {
    final plan = _plan();
    if (plan.notes.isEmpty) return;
    widget.onInsert(
      plan.annotatedNotes,
      '${plan.lines.length} phrase(s)',
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan();
    return focus_mgr.FocusableWidget(
      key: const Key('lyrics-root'),
      view: widget.view,
      child: Container(
        color: DawColors.bg,
        child: Column(
          children: [
            _buildHeader(plan),
            Expanded(child: _buildBody(plan)),
            _buildFooter(plan),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(LyricsPlan plan) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 650;
        return Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: DawColors.bgTop,
            border: Border(bottom: BorderSide(color: DawColors.borderSoft)),
          ),
          child: Row(
            children: [
              Icon(Icons.lyrics_rounded, size: 16, color: widget.accent.accent),
              const SizedBox(width: 7),
              Text('LYRICS', style: DawFonts.display(size: 12, spacing: 2)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${widget.project.track.name} · ${plan.keyLabel} · '
                  'phrase ${widget.cursorStep + 1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DawFonts.mono(size: 9, color: DawColors.textDim),
                ),
              ),
              const SizedBox(width: 8),
              _modeChip(LyricsRenderMode.natural),
              const SizedBox(width: 4),
              _modeChip(LyricsRenderMode.musical),
              const SizedBox(width: 8),
              _actionButton(
                key: const Key('lyrics-preview'),
                icon: Icons.play_arrow_rounded,
                label: compact ? null : 'PREVIEW',
                onTap: _preview,
              ),
              const SizedBox(width: 4),
              _actionButton(
                key: const Key('lyrics-insert'),
                icon: Icons.add_rounded,
                label: compact ? null : 'INSERT',
                filled: true,
                onTap: _insert,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _modeChip(LyricsRenderMode mode) {
    final active = _mode == mode;
    return GestureDetector(
      key: Key('lyrics-mode-${mode.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _mode = mode),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        alignment: Alignment.center,
        decoration: lmmsBevelDecoration(
          color: active
              ? widget.accent.accent.withValues(alpha: 0.2)
              : DawColors.surfaceAlt,
          borderColor: active ? widget.accent.accent : DawColors.border,
          radius: 4,
        ),
        child: Text(
          mode.label,
          style: DawFonts.mono(
            size: 8,
            weight: FontWeight.w700,
            color: active ? widget.accent.accent : DawColors.textFaint,
          ),
        ),
      ),
    );
  }

  Widget _actionButton({
    Key? key,
    required IconData icon,
    required String? label,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 26,
        padding: EdgeInsets.symmetric(horizontal: label == null ? 7 : 8),
        decoration: lmmsBevelDecoration(
          color: filled
              ? widget.accent.accent.withValues(alpha: 0.18)
              : DawColors.surfaceAlt,
          borderColor: filled ? widget.accent.accent : DawColors.border,
          radius: 4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: filled ? widget.accent.accent : DawColors.textDim,
            ),
            if (label != null) ...[
              const SizedBox(width: 4),
              Text(
                label,
                style: DawFonts.mono(
                  size: 8,
                  weight: FontWeight.w700,
                  color: filled ? widget.accent.accent : DawColors.textDim,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LyricsPlan plan) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 4, child: _buildEditor()),
              Container(width: 1, color: DawColors.borderSoft),
              Expanded(flex: 6, child: _buildAnalysis(plan)),
            ],
          );
        }
        return Column(
          children: [
            Expanded(flex: 2, child: _buildEditor()),
            Container(height: 1, color: DawColors.borderSoft),
            Expanded(flex: 3, child: _buildAnalysis(plan)),
          ],
        );
      },
    );
  }

  Widget _buildEditor() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      color: DawColors.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'LYRIC TEXT',
                style: DawFonts.display(size: 9, spacing: 1.4),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'one line = one intonational phrase',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DawFonts.mono(size: 8, color: DawColors.textFaint),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              decoration: lmmsBevelDecoration(
                color: DawColors.lcdBg,
                recessed: true,
                radius: 5,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              child: TextField(
                key: const Key('lyrics-field'),
                controller: widget.controller,
                expands: true,
                maxLines: null,
                minLines: null,
                textAlignVertical: TextAlignVertical.top,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                style: DawFonts.mono(
                  size: 12,
                  weight: FontWeight.w500,
                  color: DawColors.text,
                ),
                cursorColor: widget.accent.accent,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: 'Write one lyric phrase per line…',
                  hintStyle: DawFonts.mono(
                    size: 11,
                    color: DawColors.textFaint,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnalysis(LyricsPlan plan) {
    return Container(
      color: DawColors.bgTop,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
        children: [
          _buildSummary(plan),
          if (plan.lines.isEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: lmmsBevelDecoration(
                color: DawColors.surface,
                radius: 6,
              ),
              child: Text(
                'Add a lyric line to classify its sentence function, '
                'intonation contour, speech act, emotion, focus, discourse '
                'role, politeness, delivery, ToBI tones and phonological form.',
                style: DawFonts.body(
                  size: 10.5,
                  color: DawColors.textDim,
                  height: 1.45,
                ),
              ),
            ),
          ] else
            for (var i = 0; i < plan.lines.length; i++)
              _buildLine(plan.lines[i], i),
          const SizedBox(height: 4),
          _buildContourPalette(plan),
          const SizedBox(height: 10),
          _buildTaxonomy(plan),
          const SizedBox(height: 10),
          _buildHierarchy(),
          const SizedBox(height: 10),
          _buildRegionalNote(),
        ],
      ),
    );
  }

  Widget _buildSummary(LyricsPlan plan) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: lmmsBevelDecoration(color: DawColors.surface, radius: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'PROSODY PLAN',
                style: DawFonts.display(size: 9, spacing: 1.5),
              ),
              const Spacer(),
              Text(
                plan.mode.label,
                style: DawFonts.mono(
                  size: 8,
                  weight: FontWeight.w700,
                  color: widget.accent.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              _stat('${plan.lines.length}', 'PHRASES'),
              _stat('${plan.wordCount}', 'WORDS'),
              _stat('${plan.syllableCount}', 'SYLLABLES'),
              _stat('${plan.notes.length}', 'NOTES'),
              _stat(plan.keyLabel, 'KEY'),
            ],
          ),
          if (plan.lines.isEmpty) ...[
            const SizedBox(height: 7),
            Text(
              'No lyric text yet.',
              style: DawFonts.mono(size: 9, color: DawColors.textFaint),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: DawColors.lcdBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: DawColors.borderSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: DawFonts.mono(
              size: 9,
              weight: FontWeight.w700,
              color: DawColors.text,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: DawFonts.mono(
              size: 7.5,
              weight: FontWeight.w600,
              color: DawColors.textFaint,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLine(LyricLineAnalysis line, int index) {
    final profile = line.profile;
    final shownNotes = line.notes.take(14).toList();
    return Container(
      key: Key('lyrics-line-$index'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: lmmsBevelDecoration(color: DawColors.surface, radius: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${index + 1}'.padLeft(2, '0'),
                style: DawFonts.mono(
                  size: 10,
                  weight: FontWeight.w700,
                  color: widget.accent.accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  line.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: DawFonts.body(
                    size: 11,
                    weight: FontWeight.w500,
                    color: DawColors.text,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${line.notes.length} note(s)',
                style: DawFonts.mono(size: 8, color: DawColors.textFaint),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _tag(profile.sentence.label, color: widget.accent.accent),
              _tag(profile.contour.label, color: widget.accent.accent),
              _tag(profile.intention.label),
              _tag(profile.emotion.label),
              _tag(profile.information.label),
              _tag(profile.discourse.label),
              _tag(profile.politeness.label),
              _tag(profile.delivery.label),
              _tag(
                'FOCUS ${profile.focusWord.isEmpty ? '—' : profile.focusWord}',
              ),
              _tag('ToBI ${profile.tobi}'),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            profile.phonology,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: DawFonts.mono(
              size: 8,
              color: DawColors.textFaint,
              weight: FontWeight.w500,
            ),
          ),
          if (line.syllables.isNotEmpty) ...[
            const SizedBox(height: 7),
            Wrap(
              spacing: 3,
              runSpacing: 3,
              children: [
                for (var i = 0; i < line.syllables.length; i++)
                  _syllableChip(
                    line.syllables[i],
                    continues:
                        i + 1 < line.syllables.length &&
                        line.syllables[i + 1].wordIndex ==
                            line.syllables[i].wordIndex,
                  ),
              ],
            ),
          ],
          if (shownNotes.isNotEmpty) ...[
            const SizedBox(height: 7),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var i = 0; i < shownNotes.length; i++)
                  _pitchChip(shownNotes[i], index, i),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _pitchChip(Note note, int lineIndex, int noteIndex) {
    return GestureDetector(
      key: Key('lyrics-pitch-$lineIndex-$noteIndex'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        widget.onPreview([
          Note(
            pitch: note.pitch,
            start: 0,
            len: note.len,
            vel: note.vel,
          ),
        ]);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: widget.accent.accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: widget.accent.accent.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.play_arrow_rounded,
              size: 10,
              color: widget.accent.accent,
            ),
            const SizedBox(width: 3),
            Text(
              _pitchLabel(note.pitch),
              style: DawFonts.mono(
                size: 8,
                weight: FontWeight.w600,
                color: widget.accent.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tag(String label, {Color? color}) {
    final c = color ?? DawColors.textDim;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: c.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: DawFonts.mono(size: 7.5, weight: FontWeight.w700, color: c),
      ),
    );
  }

  Widget _syllableChip(LyricSyllable syllable, {bool continues = false}) {
    final color = syllable.focus
        ? widget.accent.accent
        : syllable.stressed
        ? DawColors.text
        : DawColors.textFaint;
    final label = syllable.text.isEmpty
        ? '·'
        : continues
        ? '${syllable.text}-'
        : syllable.text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: syllable.focus
            ? widget.accent.accent.withValues(alpha: 0.18)
            : DawColors.lcdBg,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: syllable.focus ? widget.accent.accent : DawColors.borderSoft,
        ),
      ),
      child: Text(
        label,
        style: DawFonts.mono(
          size: 8.5,
          weight: syllable.stressed || syllable.focus
              ? FontWeight.w700
              : FontWeight.w500,
          color: color,
        ),
      ),
    );
  }

  Widget _buildContourPalette(LyricsPlan plan) {
    final active = plan.lines.map((line) => line.profile.contour).toSet();
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: lmmsBevelDecoration(color: DawColors.surface, radius: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PITCH CONTOUR PALETTE',
            style: DawFonts.display(size: 9, spacing: 1.5),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final contour in PitchContour.values)
                _tag(
                  contour.label,
                  color: active.contains(contour)
                      ? widget.accent.accent
                      : DawColors.textFaint,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTaxonomy(LyricsPlan plan) {
    final sentences = {
      for (final line in plan.lines) line.profile.sentence.label,
    };
    final intentions = {
      for (final line in plan.lines) line.profile.intention.label,
    };
    final emotions = {
      for (final line in plan.lines) line.profile.emotion.label,
    };
    final information = {
      for (final line in plan.lines) line.profile.information.label,
    };
    final discourse = {
      for (final line in plan.lines) line.profile.discourse.label,
    };
    final politeness = {
      for (final line in plan.lines) line.profile.politeness.label,
    };
    final delivery = {
      for (final line in plan.lines) line.profile.delivery.label,
    };
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: lmmsBevelDecoration(color: DawColors.surface, radius: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CLASSIFICATION TAXONOMY',
            style: DawFonts.display(size: 9, spacing: 1.5),
          ),
          const SizedBox(height: 7),
          _taxonomyGroup('SENTENCE FUNCTION', [
            for (final value in SentenceFunction.values) value.label,
          ], sentences),
          _taxonomyGroup('CONVERSATIONAL INTENTION', [
            for (final value in ConversationalIntention.values) value.label,
          ], intentions),
          _taxonomyGroup('EMOTION / ATTITUDE', [
            for (final value in Emotion.values) value.label,
          ], emotions),
          _taxonomyGroup('INFORMATION STRUCTURE', [
            for (final value in InformationStructure.values) value.label,
          ], information),
          _taxonomyGroup('DISCOURSE ROLE', [
            for (final value in DiscourseRole.values) value.label,
          ], discourse),
          _taxonomyGroup('POLITENESS / SOCIAL', [
            for (final value in Politeness.values) value.label,
          ], politeness),
          _taxonomyGroup('DELIVERY / VOICE', [
            for (final value in Delivery.values) value.label,
          ], delivery),
          _taxonomyGroup(
            'TOBI TONES',
            [for (final value in PitchContour.values) value.tobi],
            {for (final line in plan.lines) line.profile.tobi},
          ),
        ],
      ),
    );
  }

  Widget _taxonomyGroup(String title, List<String> values, Set<String> active) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: DawFonts.mono(
              size: 7.5,
              weight: FontWeight.w700,
              color: DawColors.textFaint,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 3,
            runSpacing: 3,
            children: [
              for (final value in values)
                _tag(
                  value,
                  color: active.contains(value)
                      ? widget.accent.accent
                      : DawColors.textFaint,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHierarchy() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: lmmsBevelDecoration(color: DawColors.surface, radius: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'INTONATION HIERARCHY',
            style: DawFonts.display(size: 9, spacing: 1.5),
          ),
          const SizedBox(height: 7),
          Text(
            'PHONETIC contour  →  GRAMMATICAL sentence  →  '
            'COMMUNICATIVE intention  →  EMOTIONAL affect  →  '
            'INFORMATION focus  →  DISCOURSE role  →  '
            'SOCIAL politeness  →  PHONOLOGICAL form',
            style: DawFonts.mono(
              size: 8,
              weight: FontWeight.w500,
              color: DawColors.textDim,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegionalNote() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: lmmsBevelDecoration(color: DawColors.surface, radius: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.public_rounded, size: 13, color: DawColors.textFaint),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              'REGIONAL VARIATION · text-only analysis is accent-neutral. '
              'British, American, Irish, Australian, Indian English and '
              'Southern US labels require audio or lexical evidence.',
              style: DawFonts.mono(
                size: 8,
                weight: FontWeight.w500,
                color: DawColors.textFaint,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(LyricsPlan plan) {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(top: BorderSide(color: DawColors.borderSoft)),
      ),
      child: Row(
        children: [
          Text(
            '${plan.lines.length} phrase(s) · ${plan.notes.length} note(s) '
            '· insert at roll cursor',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DawFonts.mono(size: 8, color: DawColors.textFaint),
          ),
          const Spacer(),
          Text(
            '${widget.project.bpm} BPM · ${plan.scaleName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DawFonts.mono(size: 8, color: DawColors.textFaint),
          ),
        ],
      ),
    );
  }

  String _pitchLabel(int pitch) {
    final octave = pitch ~/ 12 - 1;
    return theory.noteLabel(octave, pitch % 12);
  }
}
