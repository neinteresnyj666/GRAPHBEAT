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
    if (DrumKit.familyId(id) == 'snare') ...<DrumTechnique>[
      DrumTechnique.sideStick,
      DrumTechnique.rimshot,
    ],
    if (family == InstrumentFamily.hiHat &&
        id != 'hi-hat-splash') ...<DrumTechnique>[
      DrumTechnique.halfOpen,
      DrumTechnique.open,
      DrumTechnique.pedal,
    ],
    if (DrumKit.familyId(id) == 'ride') ...[
      DrumTechnique.bell,
      DrumTechnique.edge,
    ],
    if (family == InstrumentFamily.cymbal && id != 'stack')
      DrumTechnique.choked,
  ];

  DrumTechnique get defaultTechnique => DrumKit.defaultTechnique(id);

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
  int midiNoteFor(DrumTechnique technique) =>
      switch ((DrumKit.familyId(id), technique)) {
        ('snare', DrumTechnique.sideStick) => 37,
        ('hi-hat' || 'closed-hi-hat', DrumTechnique.halfOpen) => 46,
        ('hi-hat' || 'closed-hi-hat', DrumTechnique.open) => 46,
        ('hi-hat' || 'closed-hi-hat', DrumTechnique.pedal) => 44,
        ('ride', DrumTechnique.bell) => 53,
        ('ride', DrumTechnique.edge) => 93,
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

  static const DrumInstrument hiHatSplash = DrumInstrument(
    id: 'hi-hat-splash',
    name: 'Hi-Hat Splash',
    shortName: 'HHS',
    family: InstrumentFamily.hiHat,
    voice: DrumVoice.foot,
    midiNote: 44,
    glyph: NoteheadGlyph.circleCross,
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
    midiNote: 35,
    glyph: NoteheadGlyph.solid,
    supportsGhost: false,
  );
  static const kickF = DrumInstrument(
    id: 'kick-f',
    name: 'Kick (Fa)',
    shortName: 'BD-F',
    family: InstrumentFamily.bassDrum,
    voice: DrumVoice.foot,
    midiNote: 36,
    glyph: NoteheadGlyph.solid,
    supportsGhost: false,
  );
  static const veryLowTom = DrumInstrument(
    id: 'very-low-tom',
    name: 'Very Low Tom',
    shortName: 'VLT',
    family: InstrumentFamily.tom,
    voice: DrumVoice.hand,
    midiNote: 43,
    glyph: NoteheadGlyph.solid,
  );

  static const DrumInstrument crash = DrumInstrument(
    id: 'crash',
    name: 'Crash High',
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
  static const DrumInstrument rideEdge = DrumInstrument(
    id: 'ride-edge',
    name: 'Ride Edge',
    shortName: 'RE',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 93,
    glyph: NoteheadGlyph.cross,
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

  static const halfOpenHiHat = DrumInstrument(
    id: 'half-open-hi-hat',
    name: 'Half-open Hi-Hat',
    shortName: 'HO',
    family: InstrumentFamily.hiHat,
    voice: DrumVoice.hand,
    midiNote: 46,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );
  static const sideStick = DrumInstrument(
    id: 'snare-side-stick',
    name: 'Side stick',
    shortName: 'SS',
    family: InstrumentFamily.snare,
    voice: DrumVoice.hand,
    midiNote: 37,
    glyph: NoteheadGlyph.cross,
    supportsGhost: true,
  );
  static const rimshot = DrumInstrument(
    id: 'snare-rimshot',
    name: 'Rimshot',
    shortName: 'RS',
    family: InstrumentFamily.snare,
    voice: DrumVoice.hand,
    midiNote: 38,
    glyph: NoteheadGlyph.diamond,
    supportsGhost: true,
  );
  static const rideChoke = DrumInstrument(
    id: 'ride-choked',
    name: 'Ride Choke',
    shortName: 'RC',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 51,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );
  static const rideEdgeChoke = DrumInstrument(
    id: 'ride-edge-choked',
    name: 'Ride Edge Choke',
    shortName: 'REC',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 93,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );
  static const crashChoke = DrumInstrument(
    id: 'crash-choked',
    name: 'Crash Choke',
    shortName: 'CC',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 49,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );
  static const secondCrashChoke = DrumInstrument(
    id: 'crash-2-choked',
    name: 'Crash Medium Choke',
    shortName: 'C2C',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 57,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );
  static const splashChoke = DrumInstrument(
    id: 'splash-choked',
    name: 'Splash Choke',
    shortName: 'SC',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 55,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );
  static const chinaChoke = DrumInstrument(
    id: 'china-choked',
    name: 'China Choke',
    shortName: 'NC',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 52,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );
  static const secondCrash = DrumInstrument(
    id: 'crash-2',
    name: 'Crash Medium',
    shortName: 'C2',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 57,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );
  static const secondRide = DrumInstrument(
    id: 'ride-2',
    name: 'Ride 2',
    shortName: 'R2',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 59,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );
  // Presentation-only parent rows; never add these IDs to musical patterns.
  static const hiHatSummary = DrumInstrument(
    id: 'hi-hat-summary',
    name: 'Hi-Hat',
    shortName: 'HH',
    family: InstrumentFamily.hiHat,
    voice: DrumVoice.hand,
    midiNote: 42,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );
  static const crashSummary = DrumInstrument(
    id: 'crash-summary',
    name: 'Crash',
    shortName: 'CR',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 49,
    glyph: NoteheadGlyph.circleCross,
    supportsGhost: false,
  );
  static const rideSummary = DrumInstrument(
    id: 'ride-summary',
    name: 'Ride',
    shortName: 'RD',
    family: InstrumentFamily.cymbal,
    voice: DrumVoice.hand,
    midiNote: 51,
    glyph: NoteheadGlyph.cross,
    supportsGhost: false,
  );
  static const tomsSummary = DrumInstrument(
    id: 'toms-summary',
    name: 'Toms',
    shortName: 'TMS',
    family: InstrumentFamily.tom,
    voice: DrumVoice.hand,
    midiNote: 50,
    glyph: NoteheadGlyph.solid,
    supportsGhost: false,
  );
  static const kickSummary = DrumInstrument(
    id: 'kick-summary',
    name: 'Kick',
    shortName: 'BD',
    family: InstrumentFamily.bassDrum,
    voice: DrumVoice.foot,
    midiNote: 35,
    glyph: NoteheadGlyph.solid,
    supportsGhost: false,
  );
  static const List<DrumInstrument> all = <DrumInstrument>[
    halfOpenHiHat,
    sideStick,
    rimshot,
    rideChoke,
    rideEdgeChoke,
    crashChoke,
    secondCrashChoke,
    splashChoke,
    chinaChoke,
    hiHat,
    snare,
    kick,
    kickF,
    closedHiHat,
    openHiHat,
    pedalHiHat,
    hiHatSplash,
    highTom,
    midTom,
    lowTom,
    veryLowTom,
    crash,
    secondCrash,
    ride,
    rideEdge,
    secondRide,
    rideBell,
    china,
    splash,
    cowbell,
    stack,
  ];

  /// The three voices shown in the first editor milestone.
  static const List<String> initialRowIds = <String>['hi-hat', 'snare', 'kick'];

  static const Map<String, DrumInstrument> _byId = <String, DrumInstrument>{
    'hi-hat-summary': hiHatSummary,
    'crash-summary': crashSummary,
    'ride-summary': rideSummary,
    'toms-summary': tomsSummary,
    'kick-summary': kickSummary,
    'half-open-hi-hat': halfOpenHiHat,
    'snare-side-stick': sideStick,
    'snare-rimshot': rimshot,
    'ride-choked': rideChoke,
    'ride-edge-choked': rideEdgeChoke,
    'crash-choked': crashChoke,
    'crash-2-choked': secondCrashChoke,
    'splash-choked': splashChoke,
    'china-choked': chinaChoke,
    'hi-hat': hiHat,
    'snare': snare,
    'kick': kick,
    'kick-f': kickF,
    'closed-hi-hat': closedHiHat,
    'open-hi-hat': openHiHat,
    'pedal-hi-hat': pedalHiHat,
    'hi-hat-splash': hiHatSplash,
    'high-tom': highTom,
    'mid-tom': midTom,
    'low-tom': lowTom,
    'very-low-tom': veryLowTom,
    'crash': crash,
    'crash-2': secondCrash,
    'ride': ride,
    'ride-edge': rideEdge,
    'ride-2': secondRide,
    'ride-bell': rideBell,
    'china': china,
    'splash': splash,
    'cowbell': cowbell,
    'stack': stack,
  };

  static const variants = <String, List<String>>{
    'hi-hat': [
      'hi-hat',
      'half-open-hi-hat',
      'open-hi-hat',
      'pedal-hi-hat',
      'hi-hat-splash',
    ],
    'ride': [
      'ride',
      'ride-bell',
      'ride-edge',
      'ride-choked',
      'ride-edge-choked',
    ],
    'snare': ['snare', 'snare-side-stick', 'snare-rimshot'],
    'crash': ['crash', 'crash-2', 'crash-choked', 'crash-2-choked'],
    'splash': ['splash', 'splash-choked'],
    'china': ['china', 'china-choked'],
  };

  static const tomIds = <String>[
    'high-tom',
    'mid-tom',
    'low-tom',
    'very-low-tom',
  ];
  static const summaries = <String, String>{
    'hi-hat-summary': 'hi-hat',
    'crash-summary': 'crash',
    'ride-summary': 'ride',
    'toms-summary': 'toms',
    'kick-summary': 'kick',
  };

  static String rowGroupId(String id) =>
      summaries[id] ?? (tomIds.contains(id) ? 'toms' : familyId(id));

  static String instrumentIdForRow(String id) => switch (id) {
    'hi-hat-summary' => 'hi-hat',
    'crash-summary' => 'crash',
    'ride-summary' => 'ride',
    'toms-summary' => 'high-tom',
    'kick-summary' => 'kick',
    _ => id,
  };

  static String familyId(String id) {
    if (summaries.containsKey(id)) return summaries[id]!;
    if (id == 'closed-hi-hat') return 'hi-hat';
    if (id == 'kick-f') return 'kick';
    if (id == 'crash-2') return 'crash';
    for (final entry in variants.entries) {
      if (entry.key == id || entry.value.contains(id)) return entry.key;
    }
    return id;
  }

  static List<String> expandedRows(String id) => switch (familyId(id)) {
    'hi-hat' => variants['hi-hat']!,
    'crash' => const ['crash', 'crash-2'],
    'ride' => const ['ride', 'ride-bell', 'ride-edge'],
    'toms' => tomIds,
    'kick' => const ['kick', 'kick-f'],
    'snare' => variants['snare']!,
    _ => const [],
  };

  static List<String> expandedRailRows(String id) {
    final family = rowGroupId(id);
    final summaryId = switch (family) {
      'hi-hat' => 'hi-hat-summary',
      'crash' => 'crash-summary',
      'ride' => 'ride-summary',
      'toms' => 'toms-summary',
      'kick' => 'kick-summary',
      _ => null,
    };
    final children = expandedRows(id);
    return summaryId == null || children.isEmpty
        ? children
        : [summaryId, ...children];
  }

  static String familyName(String id) => switch (id) {
    'crash' || 'crash-summary' => 'Crash',
    'hi-hat-summary' => 'Hi-Hat',
    'ride-summary' => 'Ride',
    'toms' || 'toms-summary' => 'Toms',
    _ => requireById(id).name,
  };

  static String baseHitId(String id) => switch (id) {
    'crash-choked' => 'crash',
    'crash-2-choked' => 'crash-2',
    'ride-choked' => 'ride',
    'ride-edge-choked' => 'ride-edge',
    'china-choked' => 'china',
    'splash-choked' => 'splash',
    _ => id,
  };

  static String expandedRowId(String id, DrumTechnique technique) {
    final canonical = variantId(id, technique);
    if (canonical.endsWith('-choked')) return canonical;
    return familyId(canonical) == 'crash' ? baseHitId(canonical) : canonical;
  }

  static DrumTechnique defaultTechnique(String id) => switch (id) {
    'half-open-hi-hat' => DrumTechnique.halfOpen,
    'open-hi-hat' => DrumTechnique.open,
    'pedal-hi-hat' => DrumTechnique.pedal,
    'hi-hat-splash' => DrumTechnique.standard,
    'ride-bell' => DrumTechnique.bell,
    'ride-edge' => DrumTechnique.edge,
    'snare-side-stick' => DrumTechnique.sideStick,
    'snare-rimshot' => DrumTechnique.rimshot,
    'ride-choked' ||
    'ride-edge-choked' ||
    'crash-choked' ||
    'crash-2-choked' ||
    'splash-choked' ||
    'china-choked' => DrumTechnique.choked,
    _ => DrumTechnique.standard,
  };

  static String variantId(String id, DrumTechnique technique) =>
      switch ((id, technique)) {
        ('kick-f', DrumTechnique.standard) => id,
        ('hi-hat-splash', DrumTechnique.standard) => id,
        ('crash-2', DrumTechnique.choked) => 'crash-2-choked',
        ('ride-edge', DrumTechnique.choked) => 'ride-edge-choked',
        ('crash-2-choked', DrumTechnique.standard) => 'crash-2',
        ('ride-edge-choked', DrumTechnique.standard) => 'ride-edge',
        ('crash-2-choked' || 'ride-edge-choked', DrumTechnique.choked) => id,
        ('ride-bell', DrumTechnique.choked) => id,
        ('crash-2', DrumTechnique.standard) => id,
        ('ride-edge', DrumTechnique.standard) => id,
        _ => _techniqueVariant(id, technique),
      };

  static String _techniqueVariant(String id, DrumTechnique technique) =>
      switch ((familyId(id), technique)) {
        ('hi-hat', DrumTechnique.standard) => 'hi-hat',
        ('hi-hat', DrumTechnique.halfOpen) => 'half-open-hi-hat',
        ('hi-hat', DrumTechnique.open) => 'open-hi-hat',
        ('hi-hat', DrumTechnique.pedal) => 'pedal-hi-hat',
        ('snare', DrumTechnique.sideStick) => 'snare-side-stick',
        ('snare', DrumTechnique.rimshot) => 'snare-rimshot',
        ('ride', DrumTechnique.bell) => 'ride-bell',
        ('ride', DrumTechnique.edge) => 'ride-edge',
        (final family, DrumTechnique.choked)
            when variants.containsKey(family) &&
                family != 'hi-hat' &&
                family != 'snare' =>
          '$family-choked',
        (final family, DrumTechnique.standard) => family,
        _ => id,
      };

  static List<String> families(Iterable<String> ids) =>
      ids.map(familyId).toSet().toList();
  static Set<String> members(String id) => {
    familyId(id),
    if (familyId(id) == 'hi-hat') 'closed-hi-hat',
    ...?variants[familyId(id)],
    ...expandedRows(familyId(id)),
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
