import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../model/drum_map.dart';
import '../model/gm_instruments.dart';
import '../model/project.dart';
import '../ui/daw_theme.dart';

class TrackRail extends StatelessWidget {
  static const double width = 132;

  final Project project;
  final int activeTrack;
  final Color accent;
  final ValueChanged<int> onTrackTap;
  final ValueChanged<int> onMuteTap;
  final ValueChanged<int> onSoloTap;
  final VoidCallback onAddTrack;
  final ValueChanged<int>? onDeleteTrack;

  const TrackRail({
    super.key,
    required this.project,
    required this.activeTrack,
    required this.accent,
    required this.onTrackTap,
    required this.onMuteTap,
    required this.onSoloTap,
    required this.onAddTrack,
    this.onDeleteTrack,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: DawColors.surface,
        border: Border(right: BorderSide(color: DawColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 26,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'TRACKS',
                  style: DawFonts.mono(size: 9, color: DawColors.textFaint),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: project.tracks.length + 1,
              itemBuilder: (context, index) {
                if (index == project.tracks.length) return _addTile();
                return _trackTile(index, project.tracks[index]);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _trackTile(int index, Track track) {
    final selected = index == activeTrack;
    final drum = track.channel == drumMidiChannel;
    final color = _trackColor(index);
    return GestureDetector(
      key: Key('track-tile-$index'),
      behavior: HitTestBehavior.opaque,
      onTap: () => onTrackTap(index),
      child: Container(
        height: 92,
        decoration: BoxDecoration(
          color: selected ? DawColors.surfaceHi : DawColors.surface,
          border: Border(
            bottom: const BorderSide(color: DawColors.borderSoft),
            left: BorderSide(
              color: selected ? color : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: track.mute ? DawColors.textFaint : color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      track.name,
                      overflow: TextOverflow.ellipsis,
                      style: DawFonts.body(
                        size: 11,
                        weight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? DawColors.text : DawColors.textDim,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                drum ? 'DRUM KIT' : gmProgramName(track.instrument),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: DawFonts.mono(size: 8, color: DawColors.textFaint),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 26,
                child: CustomPaint(
                  painter: _MiniRollPainter(
                    notes: track.notes,
                    totalSteps: project.totalSteps,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  _trackToggle(
                    key: Key('track-mute-$index'),
                    label: 'M',
                    active: track.mute,
                    color: DawColors.warn,
                    onTap: () => onMuteTap(index),
                  ),
                  const SizedBox(width: 4),
                  _trackToggle(
                    key: Key('track-solo-$index'),
                    label: 'S',
                    active: track.solo,
                    color: accent,
                    onTap: () => onSoloTap(index),
                  ),
                  const Spacer(),
                  if (project.tracks.length > 1 && onDeleteTrack != null)
                    GestureDetector(
                      onTap: () => onDeleteTrack!(index),
                      child: const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.close,
                          size: 11,
                          color: DawColors.textFaint,
                        ),
                      ),
                    ),
                  Text(
                    '${track.notes.length}',
                    style: DawFonts.mono(size: 8, color: DawColors.textFaint),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _trackToggle({
    required Key key,
    required String label,
    required bool active,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        width: 18,
        height: 14,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.25) : DawColors.surfaceAlt,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: active ? color : DawColors.border),
        ),
        child: Text(
          label,
          style: DawFonts.mono(
            size: 8,
            color: active ? color : DawColors.textFaint,
          ),
        ),
      ),
    );
  }

  Widget _addTile() {
    return GestureDetector(
      key: const Key('add-track'),
      onTap: onAddTrack,
      child: Container(
        height: 42,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: DawColors.borderSoft)),
        ),
        child: Text(
          '+ TRACK',
          style: DawFonts.mono(size: 10, color: DawColors.textDim),
        ),
      ),
    );
  }

  Color _trackColor(int index) {
    const colors = [
      Color(0xFF10D868),
      Color(0xFF42C4E8),
      Color(0xFFE5A93B),
      Color(0xFFE05263),
      Color(0xFFA77BFF),
      Color(0xFF28B89A),
      Color(0xFFE67E22),
      Color(0xFF6B8AE8),
    ];
    return colors[index % colors.length];
  }
}

class _MiniRollPainter extends CustomPainter {
  final List<Note> notes;
  final int totalSteps;
  final Color color;

  const _MiniRollPainter({
    required this.notes,
    required this.totalSteps,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = DawColors.rollBg;
    canvas.drawRect(Offset.zero & size, bg);

    final grid = Paint()..color = DawColors.borderSoft;
    for (var i = 1; i < 4; i++) {
      final x = size.width * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }

    if (notes.isEmpty) return;
    var lo = notes.first.pitch;
    var hi = notes.first.pitch;
    for (final n in notes) {
      lo = math.min(lo, n.pitch);
      hi = math.max(hi, n.pitch);
    }
    lo = math.max(0, lo - 2);
    hi = math.min(127, hi + 2);
    final span = math.max(1, hi - lo);
    final steps = math.max(1, totalSteps);
    final paint = Paint()..color = color.withValues(alpha: 0.85);
    for (final n in notes) {
      final x = n.start / steps * size.width;
      final w = math.max(2.0, n.len / steps * size.width);
      final y = (1 - (n.pitch - lo) / span) * (size.height - 4) + 2;
      canvas.drawRect(
        Rect.fromLTWH(
          x.clamp(0.0, size.width),
          y.clamp(0.0, size.height - 3),
          w,
          3,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniRollPainter old) =>
      old.notes != notes || old.totalSteps != totalSteps || old.color != color;
}
