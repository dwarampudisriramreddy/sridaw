import 'package:flutter/material.dart';

import '../model/gm_instruments.dart';
import '../model/project_store.dart';
import '../theory/pattern_library.dart';
import '../ui/daw_theme.dart';
import 'lmms_widgets.dart';

enum SidebarCategory { instruments, beats, chords, projects }

/// Classic LMMS left-hand asset browser sidebar: vertical icon strip on the
/// far left + searchable asset tree for Instruments, Beat/Chord patterns, and
/// Saved Projects.
class LmmsSidebar extends StatefulWidget {
  final ProjectStore projectStore;
  final Color accent;
  final int activeProgram;
  final bool activeDrum;
  final void Function(GmInstrument instrument, {bool newTrack}) onLoadInstrument;
  final void Function(LibPattern pattern) onApplyPattern;
  final void Function(String projectName) onOpenProject;
  final VoidCallback onClose;

  const LmmsSidebar({
    super.key,
    required this.projectStore,
    required this.accent,
    required this.activeProgram,
    required this.activeDrum,
    required this.onLoadInstrument,
    required this.onApplyPattern,
    required this.onOpenProject,
    required this.onClose,
  });

  @override
  State<LmmsSidebar> createState() => _LmmsSidebarState();
}

class _LmmsSidebarState extends State<LmmsSidebar> {
  SidebarCategory _category = SidebarCategory.instruments;
  final TextEditingController _search = TextEditingController();
  String? _expandedFamily = drumFamily;
  Future<List<SavedProject>>? _projectsFuture;

  @override
  void initState() {
    super.initState();
    _projectsFuture = widget.projectStore.list();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _selectCategory(SidebarCategory cat) {
    setState(() {
      _category = cat;
      if (cat == SidebarCategory.projects) {
        _projectsFuture = widget.projectStore.list();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('lmms-sidebar'),
      width: 228,
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(right: BorderSide(color: DawColors.borderDark, width: 1.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildIconStrip(),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                _buildSearchBar(),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconStrip() {
    return Container(
      width: 34,
      decoration: const BoxDecoration(
        color: DawColors.surfaceAlt,
        border: Border(right: BorderSide(color: DawColors.borderDark)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 4),
          _railBtn(
            Icons.piano,
            'Instruments',
            SidebarCategory.instruments,
          ),
          _railBtn(
            Icons.grid_view_rounded,
            'Beat Patterns',
            SidebarCategory.beats,
          ),
          _railBtn(
            Icons.music_note_rounded,
            'Chord & Motif Presets',
            SidebarCategory.chords,
          ),
          _railBtn(
            Icons.folder_open_rounded,
            'My Projects',
            SidebarCategory.projects,
          ),
        ],
      ),
    );
  }

  Widget _railBtn(IconData icon, String tooltip, SidebarCategory cat) {
    final active = _category == cat;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectCategory(cat),
        child: Container(
          width: 28,
          height: 28,
          margin: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: active ? DawColors.lcdBg : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: active ? widget.accent : Colors.transparent,
            ),
          ),
          child: Icon(
            icon,
            size: 16,
            color: active ? widget.accent : DawColors.textDim,
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final title = switch (_category) {
      SidebarCategory.instruments => 'INSTRUMENTS',
      SidebarCategory.beats => 'BEAT PRESETS',
      SidebarCategory.chords => 'CHORDS / MOTIFS',
      SidebarCategory.projects => 'MY PROJECTS',
    };
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: DawColors.surfaceAlt,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: DawFonts.mono(
                size: 9.5,
                weight: FontWeight.w700,
                color: DawColors.text,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          GestureDetector(
            onTap: widget.onClose,
            child: const Icon(Icons.chevron_left, size: 15, color: DawColors.textDim),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: DawColors.borderSoft)),
      ),
      child: SizedBox(
        height: 26,
        child: TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          style: DawFonts.mono(size: 10, color: DawColors.text),
          decoration: InputDecoration(
            hintText: 'Filter...',
            hintStyle: DawFonts.mono(size: 10, color: DawColors.textFaint),
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 13, color: DawColors.textFaint),
            prefixIconConstraints: const BoxConstraints(minWidth: 24),
            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            filled: true,
            fillColor: DawColors.lcdBg,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(3),
              borderSide: const BorderSide(color: DawColors.borderDark),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(3),
              borderSide: const BorderSide(color: DawColors.borderDark),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(3),
              borderSide: BorderSide(color: widget.accent),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final q = _search.text.trim().toLowerCase();
    return switch (_category) {
      SidebarCategory.instruments => _buildInstruments(q),
      SidebarCategory.beats => _buildPatterns(rhythmPatterns, q),
      SidebarCategory.chords => _buildPatterns([...chordPatterns, ...melodyPatterns], q),
      SidebarCategory.projects => _buildProjects(q),
    };
  }

  Widget _buildInstruments(String q) {
    if (q.isNotEmpty) {
      final hits = allInstruments
          .where((e) =>
              e.name.toLowerCase().contains(q) ||
              e.family.toLowerCase().contains(q))
          .toList();
      return ListView.builder(
        itemCount: hits.length,
        itemBuilder: (_, i) => _instrumentRow(hits[i]),
      );
    }

    final families = [drumFamily, ...gmFamiliesShort];
    return ListView.builder(
      itemCount: families.length,
      itemBuilder: (_, i) {
        final fam = families[i];
        final expanded = _expandedFamily == fam;
        final items = allInstruments.where((e) => e.family == fam).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _expandedFamily = expanded ? null : fam),
              child: Container(
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                color: expanded ? DawColors.surfaceHi : DawColors.surface,
                child: Row(
                  children: [
                    Icon(
                      expanded ? Icons.folder_open : Icons.folder,
                      size: 13,
                      color: expanded ? widget.accent : DawColors.lmmsAmber,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        fam,
                        overflow: TextOverflow.ellipsis,
                        style: DawFonts.body(
                          size: 10.5,
                          weight: FontWeight.w600,
                          color: expanded ? DawColors.text : DawColors.textDim,
                        ),
                      ),
                    ),
                    Text(
                      '${items.length}',
                      style: DawFonts.mono(size: 8.5, color: DawColors.textFaint),
                    ),
                  ],
                ),
              ),
            ),
            if (expanded)
              for (final inst in items) _instrumentRow(inst),
          ],
        );
      },
    );
  }

  Widget _instrumentRow(GmInstrument inst) {
    final active =
        inst.drum == widget.activeDrum && inst.program == widget.activeProgram;
    return Container(
      height: 26,
      padding: const EdgeInsets.only(left: 16, right: 6),
      color: active ? widget.accent.withValues(alpha: 0.14) : DawColors.lcdBg,
      child: Row(
        children: [
          Icon(
            inst.drum ? Icons.album : Icons.music_note,
            size: 11,
            color: active ? widget.accent : DawColors.textFaint,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onLoadInstrument(inst, newTrack: false),
              child: Text(
                inst.name,
                overflow: TextOverflow.ellipsis,
                style: DawFonts.body(
                  size: 10,
                  weight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? widget.accent : DawColors.textDim,
                ),
              ),
            ),
          ),
          GestureDetector(
            onTap: () => widget.onLoadInstrument(inst, newTrack: true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: lmmsBevelDecoration(
                color: DawColors.surfaceAlt,
                radius: 2,
              ),
              child: Text(
                '+TRK',
                style: DawFonts.mono(size: 7.5, color: widget.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPatterns(List<LibPattern> list, String q) {
    final items = q.isEmpty
        ? list.take(60).toList()
        : list
              .where((p) =>
                  p.title.toLowerCase().contains(q) ||
                  p.id.toLowerCase().contains(q) ||
                  p.section.toLowerCase().contains(q))
              .toList();
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (_, i) {
        final p = items[i];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onApplyPattern(p),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: DawColors.borderSoft)),
            ),
            child: Row(
              children: [
                Text(
                  p.id.toUpperCase(),
                  style: DawFonts.mono(size: 8.5, color: widget.accent),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    p.title,
                    overflow: TextOverflow.ellipsis,
                    style: DawFonts.body(size: 10, color: DawColors.textDim),
                  ),
                ),
                const Icon(Icons.add_circle_outline, size: 12, color: DawColors.textFaint),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildProjects(String q) {
    return FutureBuilder<List<SavedProject>>(
      future: _projectsFuture,
      builder: (context, snapshot) {
        final all = snapshot.data ?? const [];
        final items = q.isEmpty
            ? all
            : all.where((p) => p.name.toLowerCase().contains(q)).toList();
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'No saved projects.\nUse :w <name> or tap the project chip.',
                textAlign: TextAlign.center,
                style: DawFonts.body(size: 10, color: DawColors.textFaint),
              ),
            ),
          );
        }
        return ListView.builder(
          itemCount: items.length,
          itemBuilder: (_, i) {
            final p = items[i];
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onOpenProject(p.name),
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: DawColors.borderSoft)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.audio_file_outlined, size: 13, color: widget.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        p.name,
                        overflow: TextOverflow.ellipsis,
                        style: DawFonts.body(size: 10.5, color: DawColors.text),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
