import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../model/project.dart';
import '../music_theory.dart' as theory;
import '../theory/raga_data.dart';
import '../theory/raga_phrases.dart';
import '../ui/daw_theme.dart';

/// A read-only guide to the 66 transcribed ragas, opened from the roll's RAGA
/// chip. Ragas are divided by mode first, then by the Sa used for auditioning,
/// then by raga. Every Lakshana and every Tana in the source entry is shown;
/// phrases can be previewed and inserted at the roll cursor.
class RagaGuidePanel extends StatefulWidget {
  final int initialKeyRoot;
  final int stepsPerBeat;
  final Color accent;
  final void Function(List<Note> notes) onPreview;
  final void Function(List<Note> notes, String label) onInsert;
  final ValueChanged<Raga?> onActiveChanged;

  const RagaGuidePanel({
    super.key,
    required this.initialKeyRoot,
    required this.stepsPerBeat,
    required this.accent,
    required this.onPreview,
    required this.onInsert,
    required this.onActiveChanged,
  });

  @override
  State<RagaGuidePanel> createState() => _RagaGuidePanelState();
}

class _RagaGuidePanelState extends State<RagaGuidePanel> {
  late int _keyRoot = widget.initialKeyRoot;
  int _mode = 1;
  bool _otherScales = false;
  bool _includeBracketed = false;
  String _query = '';
  Raga? _selected;

  @override
  void initState() {
    super.initState();
    _selected = primaryRagasForMode(_mode).firstOrNull ?? allRagas.firstOrNull;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onActiveChanged(_selected);
    });
  }

  List<Raga> get _visible {
    final base = _otherScales
        ? secondaryAndChromaticRagas
        : primaryRagasForMode(_mode);
    final needle = _query.trim().toLowerCase();
    if (needle.isEmpty) return base;
    final number = int.tryParse(needle);
    return [
      for (final raga in base)
        if (raga.name.toLowerCase().contains(needle) ||
            raga.signature.toLowerCase().contains(needle) ||
            (number != null && raga.number == number))
          raga,
    ];
  }

  void _pickMode(int mode) {
    setState(() {
      _mode = mode;
      _otherScales = false;
      _selected = primaryRagasForMode(mode).firstOrNull ?? _selected;
    });
    widget.onActiveChanged(_selected);
  }

  void _pickOther() {
    setState(() {
      _otherScales = true;
      _selected = secondaryAndChromaticRagas.firstOrNull ?? _selected;
    });
    widget.onActiveChanged(_selected);
  }

  void _pickRaga(Raga raga) {
    setState(() => _selected = raga);
    widget.onActiveChanged(raga);
  }

  List<Note> _phraseNotes(Raga raga, RagaPhrase phrase) =>
      compilePhrase(
        phrase,
        keyRoot: _keyRoot,
        startCol: 0,
        stepsPerBeat: widget.stepsPerBeat,
        includeBracketed: _includeBracketed,
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(880.0, math.max(320.0, size.width - 36));
    final height = math.min(680.0, math.max(360.0, size.height - 36));
    final wide = width >= 740;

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
                        SizedBox(width: 262, child: _leftPane()),
                        const SizedBox(width: 12),
                        Container(width: 1, color: DawColors.border),
                        const SizedBox(width: 12),
                        Expanded(child: _detailPane()),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: (height * 0.42).clamp(190.0, 290.0),
                          child: _leftPane(),
                        ),
                        const SizedBox(height: 8),
                        Container(height: 1, color: DawColors.border),
                        const SizedBox(height: 8),
                        Expanded(child: _detailPane()),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'RAGA GUIDE',
                style: DawFonts.display(size: 12, spacing: 1.6),
              ),
              const SizedBox(height: 2),
              Text(
                'mode → Sa → raga · every Lakshana and Tana from the treatise',
                style: DawFonts.uiSmall.copyWith(color: DawColors.textFaint),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        TextButton(
          key: const Key('raga-done'),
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

  Widget _leftPane() {
    final ragas = _visible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel('MODE'),
        const SizedBox(height: 5),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (var mode = 1; mode <= 7; mode++)
              _choice(
                key: Key('raga-mode-$mode'),
                label: modeRoman[mode - 1],
                tooltip: modeAmsaPairs[mode],
                active: !_otherScales && _mode == mode,
                onTap: () => _pickMode(mode),
              ),
            _choice(
              key: const Key('raga-mode-other'),
              label: 'SEC/CHROM',
              tooltip: 'Secondary and chromatic scales',
              active: _otherScales,
              onTap: _pickOther,
            ),
          ],
        ),
        const SizedBox(height: 10),
        _sectionLabel('SA (KEY)'),
      const SizedBox(height: 5),
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var i = 0; i < theory.noteNames.length; i++)
            _choice(
              key: Key('raga-key-${theory.noteNames[i]}'),
              label: theory.noteNames[i],
              tooltip: '${theory.noteNames[i]} = Sa',
              active: i == _keyRoot,
              onTap: () => setState(() => _keyRoot = i),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        'names show Western + Sargam (Sa Re Ga Ma Pa Dha Ni) + interval from Sa',
        style: DawFonts.mono(size: 8, color: DawColors.textFaint),
      ),
        const SizedBox(height: 10),
        GestureDetector(
          key: const Key('raga-bracketed-toggle'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _includeBracketed = !_includeBracketed),
          child: Row(
            children: [
              Icon(
                _includeBracketed
                    ? Icons.check_box
                    : Icons.check_box_outline_blank,
                size: 16,
                color: _includeBracketed
                    ? widget.accent
                    : DawColors.textFaint,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'include [bracketed] notes',
                  style: DawFonts.mono(
                    size: 9.5,
                    color: _includeBracketed
                        ? widget.accent
                        : DawColors.textDim,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 32,
          child: TextField(
            key: const Key('raga-search'),
            onChanged: (value) => setState(() => _query = value),
            style: DawFonts.mono(size: 11, color: DawColors.text),
            cursorColor: widget.accent,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'search raga',
              hintStyle: DawFonts.mono(
                size: 10,
                color: DawColors.textFaint,
              ),
              prefixIcon: Icon(
                Icons.search,
                size: 15,
                color: DawColors.textFaint,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 8,
              ),
              filled: true,
              fillColor: DawColors.surfaceAlt,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(5),
                borderSide: const BorderSide(color: DawColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(5),
                borderSide: const BorderSide(color: DawColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(5),
                borderSide: BorderSide(color: widget.accent),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ragas.isEmpty
              ? Center(
                  child: Text(
                    'no ragas in this group',
                    style: DawFonts.body(
                      size: 10,
                      color: DawColors.textFaint,
                    ),
                  ),
                )
              : ListView.builder(
                  key: const Key('raga-list'),
                  itemCount: ragas.length,
                  itemBuilder: (context, index) {
                    final raga = ragas[index];
                    return _ragaTile(raga);
                  },
                ),
        ),
      ],
    );
  }

  Widget _ragaTile(Raga raga) {
    final selected = raga.number == _selected?.number;
    return GestureDetector(
      key: Key('raga-item-${raga.number}'),
      onTap: () => _pickRaga(raga),
      child: Container(
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? widget.accent.withValues(alpha: 0.16)
              : DawColors.surfaceAlt,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: selected ? widget.accent : DawColors.borderSoft,
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Text(
                '${raga.number}',
                style: DawFonts.mono(
                  size: 9,
                  color: selected ? widget.accent : DawColors.textFaint,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    raga.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DawFonts.body(
                      size: 10.5,
                      color: selected ? widget.accent : DawColors.text,
                      weight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    raga.isPrimary
                        ? 'Mode ${raga.mode ?? '?'} · ${raga.scale ?? ''}'
                        : raga.scale ?? raga.signature,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DawFonts.mono(
                      size: 8,
                      color: DawColors.textFaint,
                    ),
                  ),
                ],
              ),
            ),
            if (raga.uncertain)
              Icon(Icons.warning_amber, size: 12, color: DawColors.warn),
          ],
        ),
      ),
    );
  }

  Widget _detailPane() {
    final raga = _selected;
    if (raga == null) {
      return Center(
        child: Text(
          'select a raga',
          style: DawFonts.body(size: 11, color: DawColors.textFaint),
        ),
      );
    }
    return SingleChildScrollView(
      key: const Key('raga-detail'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '${raga.number}. ${raga.name}',
                  style: DawFonts.display(size: 15),
                ),
              ),
              const SizedBox(width: 8),
              _pill(raga.confidence, raga.uncertain),
            ],
          ),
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
          _intervalRow(raga),
          const SizedBox(height: 4),
          _infoRow('AMSAS', raga.amsas),
          _pcsRow('AMSAS · INT', pcsFromField(raga.amsas)),
          _infoRow('VARJITA', raga.varjita),
          _infoRow('NYASA', raga.nyasa),
          _pcsRow('NYASA · INT', pcsFromField(raga.nyasa)),
          _infoRow('APANYASA', raga.apanyasa),
          _infoRow('VADI', raga.vadi),
          _infoRow('APA-VADI', raga.apavadi),
          _infoRow(
            'TIME',
            raga.time == null ? null : '${raga.time} · ${raga.cadenceNorm ?? ''}',
          ),
          _pcsRow('PHRASE PCS', _phrasePcs(raga)),
          if (raga.lakshana.isNotEmpty) ...[
            const SizedBox(height: 10),
            _sectionLabel('LAKSHANA'),
            const SizedBox(height: 4),
            for (final entry in raga.lakshana.entries)
              _lakshanaRow(entry.key, entry.value),
          ],
          if (raga.tables.isNotEmpty) ...[
            const SizedBox(height: 12),
            _sectionLabel('NOTES'),
            const SizedBox(height: 4),
            for (final table in raga.tables) _noteTable(table),
          ],
          const SizedBox(height: 12),
          _sectionLabel('TANAS & PHRASES'),
          const SizedBox(height: 4),
          if (raga.phrases.isEmpty)
            Text(
              'no Tana transcribed in the source for this raga',
              style: DawFonts.body(size: 10, color: DawColors.textFaint),
            )
          else
            for (var i = 0; i < raga.phrases.length; i++)
              _phraseCard(raga, raga.phrases[i], i),
          const SizedBox(height: 10),
          Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              key: const Key('raga-full-entry'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(top: 4),
            title: Text(
              'FULL SOURCE ENTRY',
              style: DawFonts.mono(size: 9.5, color: DawColors.textDim),
            ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(
                    raga.detail,
                    style: DawFonts.mono(
                      size: 9,
                      color: DawColors.textFaint,
                    ).copyWith(height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _phraseCard(Raga raga, RagaPhrase phrase, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: DawColors.surfaceAlt,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: DawColors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  phrase.label.isEmpty ? phrase.role.label : phrase.label,
                  style: DawFonts.body(
                    size: 10.5,
                    color: DawColors.text,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
              _pill(phrase.role.label, false),
              if (phrase.uncertain) ...[
                const SizedBox(width: 4),
                _pill('UNCERTAIN', true),
              ],
            ],
          ),
          const SizedBox(height: 3),
          if (phrase.swaras.isNotEmpty)
            Text(
              phrase.swaras,
              style: DawFonts.mono(size: 10.5, color: DawColors.text),
            ),
          if (phrase.western.isNotEmpty)
            Text(
              phrase.western,
              style: DawFonts.mono(size: 9, color: DawColors.textFaint),
            ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _action(
                key: Key('raga-preview-$index'),
                label: 'PREVIEW',
                icon: Icons.play_arrow,
                onTap: () {
                  final notes = _phraseNotes(raga, phrase);
                  if (notes.isNotEmpty) widget.onPreview(notes);
                },
              ),
              const SizedBox(width: 6),
              _action(
                key: Key('raga-insert-$index'),
                label: 'INSERT',
                icon: Icons.add,
                onTap: () {
                  final notes = _phraseNotes(raga, phrase);
                  if (notes.isEmpty) return;
                  widget.onInsert(
                    notes,
                    '${raga.name} · ${phrase.label}',
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _action({
    required Key key,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: widget.accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: widget.accent.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: widget.accent),
            const SizedBox(width: 3),
            Text(
              label,
              style: DawFonts.mono(size: 8.5, color: widget.accent),
            ),
          ],
        ),
      ),
    );
  }

  Widget _intervalRow(Raga raga) {
    final parts = [
      for (var rel = 0; rel < 12; rel++)
        '${theory.sargamNames[rel]} ${theory.degreeNumbers[rel]} '
            '${theory.intervalForPc(rel, 0)}',
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            'SARGAM',
            style: DawFonts.mono(size: 8.5, color: DawColors.textFaint),
          ),
        ),
        Expanded(
          child: Text(
            'Sa=${theory.noteNames[_keyRoot]} · ${parts.join('  ')}',
            style: DawFonts.mono(size: 9, color: DawColors.textDim),
          ),
        ),
      ],
    );
  }

  Set<int> _phrasePcs(Raga raga) {
    final pcs = <int>{};
    for (final phrase in raga.phrases) {
      final western = parseWesternPhrase(phrase.western);
      final notes = western.notes.isEmpty
          ? parseSwaraPhrase(phrase.swaras).notes
          : western.notes;
      pcs.addAll(notes.map((n) => n.pc));
    }
    return pcs;
  }

  Widget _pcsRow(String label, Set<int> pcs) {
    if (pcs.isEmpty) return const SizedBox.shrink();
    final sorted = pcs.toList()..sort();
    final text = [
      for (final pc in sorted)
        '${theory.sargamForPc(pc, 0)} ${theory.degreeNumbers[pc]} '
            '${theory.intervalForPc(pc, 0)}',
    ].join(' · ');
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
              style: DawFonts.mono(size: 9, color: DawColors.textDim),
            ),
          ),
        ],
      ),
    );
  }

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

  Widget _lakshanaRow(String key, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 86,
            child: Text(
              key,
              style: DawFonts.mono(size: 8.5, color: DawColors.textFaint),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: DawFonts.body(size: 10, color: DawColors.textDim),
            ),
          ),
        ],
      ),
    );
  }

  Widget _noteTable(List<List<String>> table) {
    if (table.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: DawColors.surfaceAlt,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: DawColors.borderSoft),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var r = 0; r < table.length; r++)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = 0; c < table[r].length; c++)
                    SizedBox(
                      width: c == 0 ? 118 : 62,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 1,
                        ),
                        child: Text(
                          table[r][c],
                          style: DawFonts.mono(
                            size: 8.5,
                            color: r == 0
                                ? DawColors.text
                                : DawColors.textDim,
                            weight: r == 0
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String label) => Text(
    label,
    style: DawFonts.display(size: 9, spacing: 1.6, color: DawColors.textDim),
  );

  Widget _pill(String label, bool warn) {
    final color = warn ? DawColors.warn : widget.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: DawFonts.mono(size: 7.5, color: color),
      ),
    );
  }

  Widget _choice({
    required Key key,
    required String label,
    required bool active,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final child = GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? widget.accent.withValues(alpha: 0.2)
              : DawColors.surfaceAlt,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: active ? widget.accent : DawColors.border,
          ),
        ),
        child: Text(
          label,
          style: DawFonts.mono(
            size: 9,
            color: active ? widget.accent : DawColors.text,
          ),
        ),
      ),
    );
    if (tooltip == null) return child;
    return Tooltip(message: tooltip, child: child);
  }
}
