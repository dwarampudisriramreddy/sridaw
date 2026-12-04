/// The 128 General MIDI melodic programs, grouped into the 16 standard
/// families. Used by the instrument browser and the mixer program picker.
library;

import 'project.dart';

class GmInstrument {
  final int program; // 0..127
  final String name;
  final String family;

  /// True for percussion kits: selecting one switches the track to the GM
  /// drum channel and shows drum names in the roll.
  final bool drum;

  const GmInstrument(this.program, this.name, this.family, {this.drum = false});
}

const List<String> gmFamilies = [
  'Piano',
  'Chromatic Percussion',
  'Organ',
  'Guitar',
  'Bass',
  'Strings',
  'Ensemble',
  'Brass',
  'Reed',
  'Pipe',
  'Synth Lead',
  'Synth Pad',
  'Synth Effects',
  'Ethnic',
  'Percussive',
  'Sound Effects',
];

const List<String> _gmNames = [
  'Acoustic Grand Piano',
  'Bright Acoustic Piano',
  'Electric Grand Piano',
  'Honky-tonk Piano',
  'Electric Piano 1',
  'Electric Piano 2',
  'Harpsichord',
  'Clavinet',
  'Celesta',
  'Glockenspiel',
  'Music Box',
  'Vibraphone',
  'Marimba',
  'Xylophone',
  'Tubular Bells',
  'Dulcimer',
  'Drawbar Organ',
  'Percussive Organ',
  'Rock Organ',
  'Church Organ',
  'Reed Organ',
  'Accordion',
  'Harmonica',
  'Tango Accordion',
  'Acoustic Guitar (nylon)',
  'Acoustic Guitar (steel)',
  'Electric Guitar (jazz)',
  'Electric Guitar (clean)',
  'Electric Guitar (muted)',
  'Overdriven Guitar',
  'Distortion Guitar',
  'Guitar Harmonics',
  'Acoustic Bass',
  'Electric Bass (finger)',
  'Electric Bass (pick)',
  'Fretless Bass',
  'Slap Bass 1',
  'Slap Bass 2',
  'Synth Bass 1',
  'Synth Bass 2',
  'Violin',
  'Viola',
  'Cello',
  'Contrabass',
  'Tremolo Strings',
  'Pizzicato Strings',
  'Orchestral Harp',
  'Timpani',
  'String Ensemble 1',
  'String Ensemble 2',
  'Synth Strings 1',
  'Synth Strings 2',
  'Choir Aahs',
  'Voice Oohs',
  'Synth Choir',
  'Orchestra Hit',
  'Trumpet',
  'Trombone',
  'Tuba',
  'Muted Trumpet',
  'French Horn',
  'Brass Section',
  'Synth Brass 1',
  'Synth Brass 2',
  'Soprano Sax',
  'Alto Sax',
  'Tenor Sax',
  'Baritone Sax',
  'Oboe',
  'English Horn',
  'Bassoon',
  'Clarinet',
  'Piccolo',
  'Flute',
  'Recorder',
  'Pan Flute',
  'Blown Bottle',
  'Shakuhachi',
  'Whistle',
  'Ocarina',
  'Lead 1 (square)',
  'Lead 2 (sawtooth)',
  'Lead 3 (calliope)',
  'Lead 4 (chiff)',
  'Lead 5 (charang)',
  'Lead 6 (voice)',
  'Lead 7 (fifths)',
  'Lead 8 (bass + lead)',
  'Pad 1 (new age)',
  'Pad 2 (warm)',
  'Pad 3 (polysynth)',
  'Pad 4 (choir)',
  'Pad 5 (bowed)',
  'Pad 6 (metallic)',
  'Pad 7 (halo)',
  'Pad 8 (sweep)',
  'FX 1 (rain)',
  'FX 2 (soundtrack)',
  'FX 3 (crystal)',
  'FX 4 (atmosphere)',
  'FX 5 (brightness)',
  'FX 6 (goblins)',
  'FX 7 (echoes)',
  'FX 8 (sci-fi)',
  'Sitar',
  'Banjo',
  'Shamisen',
  'Koto',
  'Kalimba',
  'Bag pipe',
  'Fiddle',
  'Shanai',
  'Tinkle Bell',
  'Agogo',
  'Steel Drums',
  'Woodblock',
  'Taiko Drum',
  'Melodic Tom',
  'Synth Drum',
  'Reverse Cymbal',
  'Guitar Fret Noise',
  'Breath Noise',
  'Seashore',
  'Bird Tweet',
  'Telephone Ring',
  'Helicopter',
  'Applause',
  'Gunshot',
];

/// Family shown by the drum-kit rows in the instrument picker/browser.
const String drumFamily = 'Drums';

/// Drum kits from the bundled GeneralUser-GS SoundFont (bank 128). The
/// 808/909 kit is preset 25; the others are useful starting points.
const List<GmInstrument> gmDrumKits = [
  GmInstrument(25, '808 / 909 Kit', drumFamily, drum: true),
  GmInstrument(24, 'Electronic Kit', drumFamily, drum: true),
  GmInstrument(26, 'Dance Kit', drumFamily, drum: true),
  GmInstrument(0, 'Standard Kit', drumFamily, drum: true),
  GmInstrument(8, 'Room Kit', drumFamily, drum: true),
  GmInstrument(16, 'Power Kit', drumFamily, drum: true),
  GmInstrument(32, 'Jazz Kit', drumFamily, drum: true),
  GmInstrument(40, 'Brush Kit', drumFamily, drum: true),
];

const List<String> gmFamiliesShort = [
  'Piano',
  'Chromatic',
  'Organ',
  'Guitar',
  'Bass',
  'Strings',
  'Ensemble',
  'Brass',
  'Reed',
  'Pipe',
  'Lead',
  'Pad',
  'FX',
  'Ethnic',
  'Percussive',
  'Sound FX',
];

final List<GmInstrument> gmInstruments = List.generate(
  _gmNames.length,
  (i) => GmInstrument(i, _gmNames[i], gmFamiliesShort[i ~/ 8]),
);

/// Drum kits first so they are easy to reach in the tap picker, followed by
/// the 128 melodic programs.
final List<GmInstrument> allInstruments = [...gmDrumKits, ...gmInstruments];

String gmProgramName(int program) {
  if (program < 0 || program >= _gmNames.length) return 'Program $program';
  return _gmNames[program];
}

String gmDrumKitName(int program) {
  for (final k in gmDrumKits) {
    if (k.program == program) return k.name;
  }
  return 'Drum Kit';
}

/// Human-readable instrument label for any [Track] (sampler sample name,
/// drum kit name, or GM melodic program name).
String trackInstrumentLabel(Track track) {
  if (track.isSampler) return track.displaySampleName;
  if (track.type == TrackType.drum || track.channel == 9) {
    return gmDrumKitName(track.instrument);
  }
  return gmProgramName(track.instrument);
}
