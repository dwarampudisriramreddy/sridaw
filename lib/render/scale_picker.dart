import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../music_theory.dart' as theory;
import '../theory/raga_data.dart';
import '../ui/daw_theme.dart';

/// Key/mode/raga chooser opened from the toolbar's scale chip.
///
/// The seven modes double as the Western diatonic scales (I = Ionian/Major,
/// II = Dorian, …). Picking a mode sets the project scale and lists the ragas
/// that belong to that mode; picking a raga shows its Lakshana information and
/// applies the raga tint to the roll.
class ScalePicker extends StatefulWidget {
  final int activeRoot;
  final String activeScale;
  final bool keysOnly;
  final int? activeRagaNumber;
  final Color accent;
  final void Function(int root, String scale, bool keysOnly) onChanged;
  final ValueChanged<Raga?> onRagaChanged;

  const ScalePicker({
    super.key,
    required this.activeRoot,
    required this.activeScale,
    required this.keysOnly,
    required this.activeRagaNumber,
    required this.accent,
    required this.onChanged,
    required this.onRagaChanged,
  });

  @override
  State<ScalePicker> createState() => _ScalePickerState();
}

class _ScalePickerState extends State<ScalePicker> {
  late int _root = widget.activeRoot;
  late String _scale = widget.activeScale;
  late bool _keysOnly = widget.keysOnly;
  late int _mode;
  Raga? _selectedRaga;

  @override
  void initState() {
    super.initState();
    final active = widget.activeRagaNumber == null
        ? null
        : ragaByNumber(widget.activeRagaNumber!);
    _selectedRaga = active;
    _mode = active?.mode ?? _modeForScale(widget.activeScale);
  }

  static int _modeForScale(String scale) {
    final index = theory.modeScaleNames.indexOf(scale);
    return index < 0 ? 1 : index + 1;
  }

  List<Raga> get _modeRagas => [
    for (final raga in allRagas)
      if (raga.mode == _mode) raga,
  ];

  void _change({int? root, bool? keysOnly}) {
    setState(() {
      if (root != null) _root = root;
      if (keysOnly != null) _keysOnly = keysOnly;
    });
    widget.onChanged(_root, _scale, _keysOnly);
  }

  void _pickMode(int mode) {
    final scale = theory.modeScaleNames[mode - 1];
    setState(() {
      _mode = mode;
      _scale = scale;
      _selectedRaga = null;
    });
    widget.onChanged(_root, scale, _keysOnly);
    widget.onRagaChanged(null);
  }

  void _pickRaga(Raga raga) {
    setState(() => _selectedRaga = raga);
    widget.onRagaChanged(raga);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(760.0, math.max(260.0, size.width - 36));
    final height = math.min(640.0, math.max(320.0, size.height - 36));
    final wide = width >= 640;

    return SizedBox(
      width: width,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          color: DawColors.surface,
          borderRadius: BorderRadius.circular(DawLayout.radius),
          border: Border.all(color: DawColors.border),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            const SizedBox(height: 10),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 304,
                          child: SingleChildScrollView(child: _controls()),
                        ),
                        const SizedBox(width: 12),
                        Container(width: 1, color: DawColors.border),
                        const SizedBox(width: 12),
                        Expanded(child: _infoPane(scrollable: true)),
                      ],
                    )
                  : SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _controls(),
                          const SizedBox(height: 10),
                          Container(height: 1, color: DawColors.border),
                          const SizedBox(height: 10),
                          _infoPane(scrollable: false),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            _keysToggle(),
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
                'KEY & SCALE',
                style: DawFonts.display(size: 12, spacing: 1.6),
              ),
              const SizedBox(height: 2),
              Text(
                'mode sets the scale · select a raga to inspect its Lakshana',
                style: DawFonts.uiSmall.copyWith(color: DawColors.textFaint),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        TextButton(
          key: const Key('scale-done'),
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: DawColors.text,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'DONE',
            style: DawFonts.mono(size: 10, color: widget.accent),
          ),
        ),
      ],
    );
  }

  Widget _controls() {
    final ragas = _modeRagas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel('KEY'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < theory.noteNames.length; i++)
              _choice(
                key: Key('scale-root-${theory.noteNames[i]}'),
                label: theory.noteNames[i],
                active: i == _root,
                onTap: () => _change(root: i),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _sectionLabel('MODE / WESTERN SCALE'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var mode = 1; mode <= 7; mode++)
              _choice(
                key: Key('scale-mode-$mode'),
                label: _modeLabel(mode),
                active: mode == _mode,
                onTap: () => _pickMode(mode),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _sectionLabel('RAGAS · ${_modeLabel(_mode)}'),
        const SizedBox(height: 6),
        if (ragas.isEmpty)
          Text(
            'no ragas in this mode',
            style: DawFonts.body(size: 10, color: DawColors.textFaint),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final raga in ragas)
                _choice(
                  key: Key('scale-raga-${raga.number}'),
                  label: raga.title,
                  active: raga.number == _selectedRaga?.number,
                  onTap: () => _pickRaga(raga),
                ),
            ],
          ),
      ],
    );
  }

  Widget _keysToggle() {
    return GestureDetector(
      key: const Key('scale-keys-toggle'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _change(keysOnly: !_keysOnly),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: _keysOnly
              ? widget.accent.withValues(alpha: 0.16)
              : DawColors.surfaceAlt,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: _keysOnly ? widget.accent : DawColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              _keysOnly ? Icons.check_box : Icons.check_box_outline_blank,
              size: 18,
              color: _keysOnly ? widget.accent : DawColors.textFaint,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SCALE KEYS ONLY',
                    style: DawFonts.mono(
                      size: 10,
                      color: _keysOnly ? widget.accent : DawColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _keysOnly
                        ? 'rows follow the scale · chromatic notes hidden'
                        : 'show every chromatic key',
                    style: DawFonts.uiSmall.copyWith(
                      color: DawColors.textFaint,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoPane({required bool scrollable}) {
    final raga = _selectedRaga;
    if (raga == null) {
      final hint = Padding(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 6),
        child: Text(
          'Select a raga to show its Amsas, Varjita, Nyasa, Vadi and phrases.',
          style: DawFonts.body(size: 11, color: DawColors.textFaint),
        ),
      );
      return scrollable ? SingleChildScrollView(child: hint) : hint;
    }

    final content = Column(
      key: const Key('scale-raga-info'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${raga.number}. ${raga.name}', style: DawFonts.display(size: 15)),
        const SizedBox(height: 3),
        Text(
          '${raga.signature}${raga.pages.isEmpty ? '' : ' · pp. ${raga.pages}'}',
          style: DawFonts.mono(size: 9.5, color: DawColors.textDim),
        ),
        if (raga.section != null && raga.section!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            raga.section!,
            style: DawFonts.body(size: 9, color: DawColors.textFaint),
          ),
        ],
        const SizedBox(height: 10),
        _infoRow('MODE', raga.mode == null ? null : _modeLabel(raga.mode!)),
        _infoRow(
          'BOOK SCALE',
          raga.scale == null
              ? null
              : '${raga.scale} '
                    '(${ragaScaleName(raga.scale) ?? 'unmapped'})',
        ),
        _infoRow('AMSAS', raga.amsas),
        _infoRow('VARJITA', raga.varjita),
        _infoRow('NYASA', raga.nyasa),
        _infoRow('APANYASA', raga.apanyasa),
        _infoRow('VADI', raga.vadi),
        _infoRow('APA-VADI', raga.apavadi),
        _infoRow(
          'TIME',
          raga.time == null ? null : '${raga.time} · ${raga.cadenceNorm ?? ''}',
        ),
        if (raga.lakshana.isNotEmpty) ...[
          const SizedBox(height: 10),
          _sectionLabel('LAKSHANA'),
          const SizedBox(height: 4),
          for (final entry in raga.lakshana.entries)
            _infoRow(entry.key.toUpperCase(), entry.value),
        ],
        const SizedBox(height: 10),
        _sectionLabel('TANAS & PHRASES'),
        const SizedBox(height: 4),
        if (raga.phrases.isEmpty)
          Text(
            'no Tana transcribed in the source for this raga',
            style: DawFonts.body(size: 10, color: DawColors.textFaint),
          )
        else
          for (final phrase in raga.phrases) _phraseLine(phrase),
      ],
    );

    return scrollable ? SingleChildScrollView(child: content) : content;
  }

  Widget _phraseLine(RagaPhrase phrase) {
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: DawColors.surfaceAlt,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: DawColors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            phrase.label.isEmpty ? phrase.role.label : phrase.label,
            style: DawFonts.body(
              size: 10,
              color: DawColors.text,
              weight: FontWeight.w600,
            ),
          ),
          if (phrase.swaras.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              phrase.swaras,
              style: DawFonts.mono(size: 10, color: DawColors.text),
            ),
          ],
          if (phrase.western.isNotEmpty)
            Text(
              phrase.western,
              style: DawFonts.mono(size: 9, color: DawColors.textFaint),
            ),
        ],
      ),
    );
  }

  String _modeLabel(int mode) =>
      '${modeRoman[mode - 1]} / ${theory.modeNames[mode - 1]}';

  Widget _sectionLabel(String label) => Text(
    label,
    style: DawFonts.display(size: 10, spacing: 2, color: DawColors.textDim),
  );

  Widget _infoRow(String label, String? value) {
    final text = cleanField(value);
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: DawFonts.mono(size: 8.5, color: DawColors.textFaint),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: DawFonts.body(size: 10.5, color: DawColors.textDim),
            ),
          ),
        ],
      ),
    );
  }

  Widget _choice({
    required Key key,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? widget.accent.withValues(alpha: 0.2)
              : DawColors.surfaceAlt,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: active ? widget.accent : DawColors.border),
        ),
        child: Text(
          label,
          style: DawFonts.mono(
            size: 10,
            color: active ? widget.accent : DawColors.text,
          ),
        ),
      ),
    );
  }
}
