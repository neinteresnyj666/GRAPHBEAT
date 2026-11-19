import 'note.dart';

enum InstrumentFamily { bassDrum, snare, hiHat, tom, cymbal, percussion }

enum DrumVoice { hand, foot }

/// How a notehead is drawn. Keeping this on the instrument (rather than in a
/// painter switch) makes custom kits and future instruments data-driven.
enum NoteheadGlyph { solid, cross, circleCross, diamond, triangle }

/// An instrument on the drum kit. This is a definition, not an event: notes
/// reference instruments by [id], which keeps the musical data light and
/// lets articulations or display names evolve independently.
final class DrumInstrument {
  const DrumInstrument({
    required this.id,
    required this.name,
    required this.shortName,
    required this.family,
    required this.voice,
    required this.midiNote,
    required this.glyph,
    this.supportsAccent = true,
    this.supportsGhost = true,
  });

  final String id;
  final String name;
  final String shortName;
  final InstrumentFamily family;
  final DrumVoice voice;
  final int midiNote;
  final NoteheadGlyph glyph;
  final bool supportsAccent;
  final bool supportsGhost;

  bool get isCymbal => family == InstrumentFamily.cymbal;

  bool get isHiHat => family == InstrumentFamily.hiHat;
  bool get supportsGraceTechnique =>
      family == InstrumentFamily.snare || family == InstrumentFamily.tom;

  /// Techniques supported by this instrument. This stays separate from
  /// [supportedArticulations] because technique and dynamics may combine.
  List<DrumTechnique> get supportedTechniques => <DrumTechnique>[
    DrumTechnique.standard,
    if (id == 'snare') ...<DrumTechnique>[
      DrumTechnique.sideStick,
      DrumTechnique.rimshot,
    ],
    if (family == InstrumentFamily.hiHat &&
        id != 'pedal-hi-hat') ...<DrumTechnique>[
      DrumTechnique.halfOpen,
      DrumTechnique.open,
      DrumTechnique.pedal,
    ],
    if (id == 'ride') DrumTechnique.bell,
    if (family == InstrumentFamily.cymbal) DrumTechnique.choked,
  ];

  bool supportsTechnique(DrumTechnique technique) =>
      supportedTechniques.contains(technique);

  /// Returns the Drum Key head for the selected technique while preserving
  /// the instrument's normal glyph for all other techniques.
  NoteheadGlyph noteheadFor(DrumTechnique technique) => switch (technique) {
    DrumTechnique.sideStick => NoteheadGlyph.cross,
    DrumTechnique.halfOpen => NoteheadGlyph.circleCross,
    DrumTechnique.bell => NoteheadGlyph.diamond,
    _ => glyph,
  };

  /// GM percussion pitch when the technique has a clear standard mapping.
  /// Rimshot keeps the instrument pitch because GM does not
  /// define portable dedicated drum-key notes for those techniques.
  int midiNoteFor(DrumTechnique technique) => switch ((id, technique)) {
    ('snare', DrumTechnique.sideStick) => 37,
    ('hi-hat' || 'closed-hi-hat', DrumTechnique.halfOpen) => 46,
    ('hi-hat' || 'closed-hi-hat', DrumTechnique.open) => 46,
    ('hi-hat' || 'closed-hi-hat', DrumTechnique.pedal) => 44,
    ('ride', DrumTechnique.bell) => 53,
    _ => midiNote,
  };

  /// Articulations offered by the editor for this instrument. Open hats are
  /// meaningful for the hat family, while accents and ghost notes are useful
  /// across the kit.
  List<NoteArticulation> get supportedArticulations => <NoteArticulation>[
    NoteArticulation.normal,
    if (id == 'pedal-hi-hat') NoteArticulation.footSplash,
    if (id != 'pedal-hi-hat' && supportsAccent) NoteArticulation.accent,
    if (id != 'pedal-hi-hat' &&
        (supportsGhost || family == InstrumentFamily.hiHat))
      NoteArticulation.ghost,
  ];

  bool supportsArticulation(NoteArticulation articulation) =>
      supportedArticulations.contains(articulation);

  @override
  String toString() => name;
}

/// The built-in acoustic kit, ordered top-to-bottom as it appears in drum
/// notation (hands and cymbals above, feet below).
abstract final class DrumKit {
  static const DrumInstrument hiHat = DrumInstrument(
    id: 'hi-hat',
    name: 'Hi-Hat',
    shortName: 'HH',
    family: InstrumentFamily.hiHat,
    voice: DrumVoice.hand,
    midiNote: 42,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );

  static const DrumInstrument closedHiHat = DrumInstrument(
    id: 'closed-hi-hat',
    name: 'Closed Hi-Hat',
    shortName: 'CH',
    family: InstrumentFamily.hiHat,
    voice: DrumVoice.hand,
    midiNote: 42,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );

  static const DrumInstrument openHiHat = DrumInstrument(
    id: 'open-hi-hat',
    name: 'Open Hi-Hat',
    shortName: 'OH',
    family: InstrumentFamily.hiHat,
    voice: DrumVoice.hand,
    midiNote: 46,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );

  static const DrumInstrument pedalHiHat = DrumInstrument(
    id: 'pedal-hi-hat',
    name: 'Pedal Hi-Hat',
    shortName: 'PH',
    family: InstrumentFamily.hiHat,
    voice: DrumVoice.foot,
    midiNote: 44,
    glyph: NoteheadGlyph.cross,
    supportsAccent: false,
    supportsGhost: false,
  );

  static const DrumInstrument snare = DrumInstrument(
    id: 'snare',
    name: 'Snare',
    shortName: 'SN',
    family: InstrumentFamily.snare,
    voice: DrumVoice.hand,
    midiNote: 38,
    glyph: NoteheadGlyph.solid,
  );

  static const DrumInstrument lowTom = DrumInstrument(
    id: 'low-tom',
    name: 'Low Tom',
    shortName: 'LT',
    family: InstrumentFamily.tom,
    voice: DrumVoice.hand,
    midiNote: 45,
    glyph: NoteheadGlyph.solid,
  );

  static const DrumInstrument midTom = DrumInstrument(
    id: 'mid-tom',
    name: 'Mid Tom',
    shortName: 'MT',
    family: InstrumentFamily.tom,
    voice: DrumVoice.hand,
    midiNote: 47,
    glyph: NoteheadGlyph.solid,
  );

  static const DrumInstrument highTom = DrumInstrument(
    id: 'high-tom',
    name: 'High Tom',
    shortName: 'HT',
    family: InstrumentFamily.tom,
    voice: DrumVoice.hand,
    midiNote: 50,
    glyph: NoteheadGlyph.solid,
  );

  static const DrumInstrument kick = DrumInstrument(
    id: 'kick',
    name: 'Kick',
    shortName: 'BD',
    family: InstrumentFamily.bassDrum,
    voice: DrumVoice.foot,
    midiNote: 36,
    glyph: NoteheadGlyph.solid,
    supportsGhost: false,
  );

  static const DrumInstrument crash = DrumInstrument(
    id: 'crash',
    name: 'Crash',
    shortName: 'CR',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 49,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );

  static const DrumInstrument ride = DrumInstrument(
    id: 'ride',
    name: 'Ride',
    shortName: 'RD',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 51,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );

  static const DrumInstrument rideBell = DrumInstrument(
    id: 'ride-bell',
    name: 'Ride Bell',
    shortName: 'RB',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 53,
    glyph: NoteheadGlyph.diamond,
    supportsGhost: false,
  );

  static const DrumInstrument china = DrumInstrument(
    id: 'china',
    name: 'China',
    shortName: 'CN',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 52,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );

  static const DrumInstrument splash = DrumInstrument(
    id: 'splash',
    name: 'Splash',
    shortName: 'SP',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 55,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );

  static const DrumInstrument cowbell = DrumInstrument(
    id: 'cowbell',
    name: 'Cowbell',
    shortName: 'CB',
    family: InstrumentFamily.percussion,
    voice: DrumVoice.hand,
    midiNote: 56,
    glyph: NoteheadGlyph.triangle,
    supportsGhost: false,
  );

  static const DrumInstrument stack = DrumInstrument(
    id: 'stack',
    name: 'Stack',
    shortName: 'ST',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 57,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );

  static const List<DrumInstrument> all = <DrumInstrument>[
    hiHat,
    snare,
    kick,
    closedHiHat,
    openHiHat,
    pedalHiHat,
    highTom,
    midTom,
    lowTom,
    crash,
    ride,
    rideBell,
    china,
    splash,
    cowbell,
    stack,
  ];

  /// The three voices shown in the first editor milestone.
  static const List<String> initialRowIds = <String>['hi-hat', 'snare', 'kick'];

  static const Map<String, DrumInstrument> _byId = <String, DrumInstrument>{
    'hi-hat': hiHat,
    'snare': snare,
    'kick': kick,
    'closed-hi-hat': closedHiHat,
    'open-hi-hat': openHiHat,
    'pedal-hi-hat': pedalHiHat,
    'high-tom': highTom,
    'mid-tom': midTom,
    'low-tom': lowTom,
    'crash': crash,
    'ride': ride,
    'ride-bell': rideBell,
    'china': china,
    'splash': splash,
    'cowbell': cowbell,
    'stack': stack,
  };

  /// Безопасный lookup известного инструмента; неизвестный ID возвращает null.
  static DrumInstrument? byId(String id) => _byId[id];

  /// Строгий lookup для уже проверенной музыки; неизвестный ID вызывает ArgumentError.
  static DrumInstrument requireById(String id) {
    final DrumInstrument? instrument = _byId[id];
    if (instrument == null) {
      throw ArgumentError.value(id, 'id', 'Unknown drum instrument');
    }
    return instrument;
  }
}
