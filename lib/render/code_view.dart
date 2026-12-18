import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../input/daw_input.dart';
import '../model/music21_export.dart';
import '../model/music21_parse.dart';
import '../model/project.dart';
import '../ui/daw_theme.dart';
import '../ui/focus_manager.dart' as focus_mgr;
import 'lmms_widgets.dart';

typedef CodeApplyCallback = void Function(
  Music21ParseResult result,
  bool allTracks,
);

class CodeView extends StatefulWidget {
  final Project project;
  final ViewMode view;
  final focus_mgr.FocusManager focusManager;
  final DawAccent accent;
  final CodeApplyCallback onApplyNotes;

  const CodeView({
    super.key,
    required this.project,
    required this.view,
    required this.focusManager,
    required this.accent,
    required this.onApplyNotes,
  });

  @override
  State<CodeView> createState() => _CodeViewState();
}

class _CodeViewState extends State<CodeView> {
  bool _allTracks = false;
  bool _copied = false;
  Timer? _copyTimer;
  late final TextEditingController _controller;
  late Music21ParseResult _result;
  String _lastText = '';
  bool _syncing = false;
  int _appliedNotes = -1;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _code());
    _lastText = _controller.text;
    _controller.addListener(_handleTextChanged);
    _result = _parse(_lastText);
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    _controller.removeListener(_handleTextChanged);
    _controller.dispose();
    super.dispose();
  }

  String _code() => projectToMusic21(widget.project, allTracks: _allTracks);

  Music21ParseResult _parse(String text) => parseMusic21(
    text,
    stepsPerBeat: widget.project.stepsPerBeat,
    trackCount: widget.project.tracks.length,
  );

  void _handleTextChanged() {
    if (_syncing) return;
    final text = _controller.text;
    if (text == _lastText) return;
    _lastText = text;
    final next = _parse(text);
    setState(() => _result = next);
    if (next.hasErrors) return;
    widget.onApplyNotes(next, _allTracks);
    if (mounted) setState(() => _appliedNotes = next.noteCount);
  }

  void _reloadFromRoll() {
    _syncing = true;
    _controller.text = _code();
    _lastText = _controller.text;
    _syncing = false;
    setState(() {
      _result = _parse(_lastText);
      _appliedNotes = -1;
    });
  }

  void _setScope(bool allTracks) {
    if (_allTracks == allTracks) return;
    setState(() => _allTracks = allTracks);
    _reloadFromRoll();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _controller.text));
    if (!mounted) return;
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lineCount = '\n'.allMatches(_controller.text).length + 1;
    return focus_mgr.FocusableWidget(
      key: const Key('code-root'),
      view: widget.view,
      child: Container(
        color: DawColors.bg,
        child: Column(
          children: [
            _buildHeader(lineCount),
            if (_result.hasErrors) _buildErrorStrip(),
            Expanded(child: _buildCode()),
            _buildFooter(lineCount),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(int lineCount) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 620;
        return Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: DawColors.bgTop,
            border: Border(bottom: BorderSide(color: DawColors.borderSoft)),
          ),
          child: Row(
            children: [
              Icon(Icons.code_rounded, size: 16, color: widget.accent.accent),
              const SizedBox(width: 7),
              Text('CODE', style: DawFonts.display(size: 12, spacing: 2)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'music21 · ${_allTracks ? 'all tracks' : widget.project.track.name} · ${widget.project.bpm} BPM',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DawFonts.mono(size: 9, color: DawColors.textDim),
                ),
              ),
              const SizedBox(width: 8),
              _scopeChip('ACTIVE', active: !_allTracks, allTracks: false),
              const SizedBox(width: 4),
              _scopeChip('ALL', active: _allTracks, allTracks: true),
              const SizedBox(width: 8),
              _reloadButton(compact: compact),
              const SizedBox(width: 4),
              _copyButton(compact: compact),
            ],
          ),
        );
      },
    );
  }

  Widget _scopeChip(
    String label, {
    required bool active,
    required bool allTracks,
  }) {
    return GestureDetector(
      key: Key('code-scope-${allTracks ? 'all' : 'active'}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _setScope(allTracks),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: lmmsBevelDecoration(
          color: active
              ? widget.accent.accent.withValues(alpha: 0.2)
              : DawColors.surfaceAlt,
          borderColor: active ? widget.accent.accent : DawColors.border,
          radius: 4,
        ),
        child: Text(
          label,
          style: DawFonts.mono(
            size: 8,
            weight: FontWeight.w700,
            color: active ? widget.accent.accent : DawColors.textFaint,
          ),
        ),
      ),
    );
  }

  Widget _reloadButton({required bool compact}) {
    return GestureDetector(
      key: const Key('code-reload'),
      behavior: HitTestBehavior.opaque,
      onTap: _reloadFromRoll,
      child: Container(
        height: 26,
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9),
        decoration: lmmsBevelDecoration(
          color: DawColors.surfaceAlt,
          borderColor: DawColors.border,
          radius: 4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.refresh_rounded, size: 14, color: DawColors.textDim),
            if (!compact) ...[
              const SizedBox(width: 4),
              Text(
                'SYNC',
                style: DawFonts.mono(
                  size: 8,
                  weight: FontWeight.w700,
                  color: DawColors.textDim,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _copyButton({required bool compact}) {
    return GestureDetector(
      key: const Key('code-copy'),
      behavior: HitTestBehavior.opaque,
      onTap: _copy,
      child: Container(
        height: 26,
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9),
        decoration: lmmsBevelDecoration(
          color: widget.accent.accent.withValues(alpha: 0.16),
          borderColor: widget.accent.accent,
          radius: 4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _copied ? Icons.check_rounded : Icons.copy_rounded,
              size: 14,
              color: widget.accent.accent,
            ),
            if (!compact) ...[
              const SizedBox(width: 4),
              Text(
                _copied ? 'COPIED' : 'COPY',
                style: DawFonts.mono(
                  size: 8,
                  weight: FontWeight.w700,
                  color: widget.accent.accent,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildErrorStrip() {
    final issue = _result.issues.first;
    final more = _result.issues.length - 1;
    return Container(
      key: const Key('code-error'),
      height: 30,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: DawColors.error.withValues(alpha: 0.12),
        border: Border(
          bottom: BorderSide(color: DawColors.error.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 14,
            color: DawColors.error,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Line ${issue.line}:${issue.column}  ${issue.message}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DawFonts.mono(
                size: 9,
                weight: FontWeight.w600,
                color: DawColors.error,
              ),
            ),
          ),
          if (more > 0) ...[
            const SizedBox(width: 8),
            Text(
              '+$more more',
              style: DawFonts.mono(size: 8, color: DawColors.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCode() {
    return Container(
      margin: const EdgeInsets.all(10),
      decoration: lmmsBevelDecoration(
        color: DawColors.lcdBg,
        recessed: true,
        radius: 5,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: TextField(
        key: const Key('code-text'),
        controller: _controller,
        expands: true,
        maxLines: null,
        minLines: null,
        textAlignVertical: TextAlignVertical.top,
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.newline,
        autocorrect: false,
        enableSuggestions: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        textCapitalization: TextCapitalization.none,
        style: DawFonts.mono(
          size: 10.5,
          weight: FontWeight.w500,
          color: DawColors.text,
        ),
        cursorColor: widget.accent.accent,
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: 'music21 code…',
          hintStyle: DawFonts.mono(size: 10.5, color: DawColors.textFaint),
        ),
      ),
    );
  }

  Widget _buildFooter(int lineCount) {
    final errors = _result.issues.length;
    final String status;
    final Color statusColor;
    if (errors > 0) {
      status = '$errors syntax error(s) · roll unchanged';
      statusColor = DawColors.error;
    } else if (_appliedNotes >= 0) {
      status = 'applied · $_appliedNotes note(s)';
      statusColor = widget.accent.accent;
    } else {
      status = 'editable · edits update the roll';
      statusColor = DawColors.textFaint;
    }
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(top: BorderSide(color: DawColors.borderSoft)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$lineCount line(s) · $errors error(s) · '
              '${_result.noteCount} note(s) parsed · Python / music21',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DawFonts.mono(size: 8, color: DawColors.textFaint),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DawFonts.mono(
                size: 8,
                weight: FontWeight.w600,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
