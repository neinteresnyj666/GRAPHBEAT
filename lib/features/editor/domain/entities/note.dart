import 'note_duration.dart';
import 'musical_position.dart';
import 'instrument.dart';

/// The expressive variants a drummer can apply to a hit.
///
/// Velocity is stored on the note as well, so changing articulation updates
/// the default velocity without hiding the fact that velocity is independent
/// musical information.
enum NoteArticulation {
  normal(label: 'Note', shortLabel: 'Note', defaultVelocity: 96),
  accent(label: 'Accent', shortLabel: 'Accent', defaultVelocity: 120),
  ghost(label: 'Ghost', shortLabel: 'Ghost', defaultVelocity: 42),
  open(label: 'Open', shortLabel: 'Open', defaultVelocity: 100),
  footSplash(label: 'Foot splash', shortLabel: 'Splash', defaultVelocity: 100);

  const NoteArticulation({
    required this.label,
    required this.shortLabel,
    required this.defaultVelocity,
  });

  final String label;
  final String shortLabel;
  final int defaultVelocity;
}

/// A playing technique is orthogonal to a note's dynamic articulation.
///
/// For example, a rimshot can be accented, and a half-open hi-hat can be a
/// ghost note. Keeping these dimensions separate avoids an enum containing
/// every possible combination.
enum DrumTechnique {
  standard(label: 'Standard'),
  sideStick(label: 'Side-stick'),
  rimshot(label: 'Rimshot'),
  halfOpen(label: 'Half-open'),
  open(label: 'Open'),
  pedal(label: 'Pedal'),
  bell(label: 'Bell'),
  choked(label: 'Choked'),
  edge(label: 'Edge');

  const DrumTechnique({required this.label});

  final String label;
}

/// A linked note played shortly before its principal hit (flam).
/// Its timing is relative to the principal onset, so moving the main hit also
/// moves the grace group without creating orphaned editor events.
final class GraceHit {
  const GraceHit({
    required this.id,
    required this.instrumentId,
    required this.delayTicksBefore,
    this.velocity = 64,
    this.articulation = NoteArticulation.normal,
    this.technique = DrumTechnique.standard,
    this.sticking,
  }) : assert(delayTicksBefore > 0),
       assert(velocity >= 1 && velocity <= 127);

  final String id;
  final String instrumentId;
  final int delayTicksBefore;
  final StickingHand? sticking;
  final int velocity;
  final NoteArticulation articulation;
  final DrumTechnique technique;

  GraceHit copyWith({
    String? instrumentId,
    int? delayTicksBefore,
    int? velocity,
    NoteArticulation? articulation,
    DrumTechnique? technique,
  }) => GraceHit(
    id: id,
    instrumentId: instrumentId ?? this.instrumentId,
    delayTicksBefore: delayTicksBefore ?? this.delayTicksBefore,
    velocity: velocity ?? this.velocity,
    articulation: articulation ?? this.articulation,
    technique: technique ?? this.technique,
    sticking: sticking,
  );
}

enum GraceGroupKind {
  flam,
  drag;

  int get strokeCount => this == drag ? 2 : 1;

  // PPQ 960: a 32nd-note triplet is 120 * 2/3 = 80 ticks.
  int get strokeSpacingTicks => this == drag ? 80 : 60;
}

/// Ordered grace strokes owned by one principal note.
final class GraceGroup {
  GraceGroup({
    required this.kind,
    required List<GraceHit> hits,
    this.pair,
    this.gainScale,
    this.useHitVelocity = false,
    this.principalDelayTicks = 0,
  }) : hits = List<GraceHit>.unmodifiable(hits) {
    if (principalDelayTicks < 0 || principalDelayTicks > 3840) {
      throw ArgumentError('Invalid grace principal delay.');
    }
    if (gainScale != null &&
        (!gainScale!.isFinite || gainScale! < 0 || gainScale! > 2)) {
      throw ArgumentError('Invalid grace gain scale.');
    }
    if (this.hits.isEmpty ||
        this.hits.length > 8 ||
        this.hits.map((GraceHit hit) => hit.id).toSet().length !=
            this.hits.length ||
        this.hits.any((GraceHit hit) => hit.delayTicksBefore <= 0) ||
        this.hits.map((GraceHit hit) => hit.delayTicksBefore).toSet().length !=
            this.hits.length) {
      throw ArgumentError('Invalid grace group.');
    }
    for (var index = 1; index < this.hits.length; index++) {
      if (this.hits[index - 1].delayTicksBefore >=
          this.hits[index].delayTicksBefore) {
        throw ArgumentError(
          'Grace hits must be ordered nearest-first in time.',
        );
      }
    }
    if ((pair != null || kind == GraceGroupKind.drag) &&
        this.hits.length != kind.strokeCount) {
      throw ArgumentError('The grace group has an invalid stroke count.');
    }
  }

  final GraceGroupKind kind;
  final GracePair? pair;

  /// Optional educational dynamics; null retains the editor's existing sound.
  final double? gainScale;
  final bool useHitVelocity;
  final int principalDelayTicks;
  int offsetForHit(GraceHit hit) => principalDelayTicks - hit.delayTicksBefore;
  double playbackGainFor(int principalVelocity, {GraceHit? hit}) {
    if (useHitVelocity && hit != null) return hit.velocity / 127 * .38;
    final double principalGain = principalVelocity / 127 * .38;
    return principalGain *
        (gainScale ?? (kind == GraceGroupKind.flam ? 1.4 : 1));
  }

  /// Nearest-to-principal first; playback reverses this list in time.
  final List<GraceHit> hits;
}

/// Lossless originals of two ordinary hits joined into one grace group. The principal
/// keeps its ID and rhythmic slot while the instruments exchange roles.
final class GracePair {
  GracePair({
    required this.first,
    required this.second,
    this.reversed = false,
  }) {
    if (first.id.isEmpty ||
        second.id.isEmpty ||
        first.id == second.id ||
        [
          first,
          second,
        ].any((n) => n.graceGroup != null || n.roll != null || n.tieToNext)) {
      throw ArgumentError(
        'A flam pair requires two ordinary independent hits.',
      );
    }
  }
  final DrumNote first, second;
  final bool reversed;
}

enum RollKind { doubleStroke, buzz }

enum StickingLead { right, left }

/// Optional written sticking for an individual hit. It is editorial metadata;
/// it does not alter the instrument sample or the hit's timing.
enum StickingHand {
  right,
  left,
  kick,
  foot;

  String get label => switch (this) {
    right => 'R',
    left => 'L',
    kick => 'K',
    foot => 'F',
  };
}

/// A measured roll retains its source note and repeats at a fixed musical step.
final class RollSpec {
  const RollSpec({
    this.kind = RollKind.doubleStroke,
    required this.slashes,
    this.expanded = false,
    this.sourcePair,
    this.writtenDurationTicks,
    this.lead = StickingLead.right,
  }) : assert(slashes >= 1 && slashes <= 3);

  final RollKind kind;
  final int slashes;
  final bool expanded;

  /// Lossless ordinary source hits when two 64ths are compressed into a roll.
  final GracePair? sourcePair;

  /// Written source value, separate from performed tuplet duration.
  final int? writtenDurationTicks;
  final StickingLead lead;
  int get notationSlashCount => writtenDurationTicks == null
      ? slashes
      : slashes.clamp(1, maxSlashesFor(writtenDurationTicks!));

  static int maxSlashesFor(int writtenTicks) {
    final base = NoteDuration.base(writtenTicks);
    return base >= 480
        ? 3
        : base >= 240
        ? 2
        : 1;
  }

  int slashCountFor(MusicalPosition duration) => slashes.clamp(
    1,
    maxSlashesFor(
      writtenDurationTicks ??
          (duration.isWholeTick ? duration.wholeTicks : 960),
    ),
  );

  MusicalPosition stepFor(MusicalPosition duration) {
    final written =
        writtenDurationTicks ??
        (duration.isWholeTick ? duration.wholeTicks : 960);
    final base = NoteDuration.base(written).clamp(120, 960);
    final step = (base ~/ (1 << slashCountFor(duration))).clamp(60, 480);
    return writtenDurationTicks == null
        ? MusicalPosition.fromTicks(step)
        : (duration * step).dividedBy(written);
  }

  RollSpec withExpanded(bool value) => RollSpec(
    kind: kind,
    slashes: slashes,
    expanded: value,
    lead: lead,
    sourcePair: sourcePair,
    writtenDurationTicks: writtenDurationTicks,
  );

  static int automaticSlashes(int writtenTicks) => 1;

  RollSpec forWrittenDuration(int ticks) => RollSpec(
    kind: kind,
    slashes: 1,
    expanded: expanded,
    lead: lead,
    sourcePair: sourcePair,
    writtenDurationTicks: ticks,
  );

  RollSpec withSlashes(int value) => RollSpec(
    kind: kind,
    slashes: value,
    expanded: expanded,
    lead: lead,
    sourcePair: sourcePair,
    writtenDurationTicks: writtenDurationTicks,
  );

  int velocityForStroke(int index, int principalVelocity) {
    if (kind == RollKind.buzz) {
      const envelope = [1.0, .76, .64, .56, .49, .44, .39, .35];
      return (principalVelocity * envelope[index % envelope.length])
          .round()
          .clamp(1, 127);
    }
    final pair = sourcePair;
    if (pair == null || index.isEven) return principalVelocity;
    return (principalVelocity * pair.second.velocity / pair.first.velocity)
        .round()
        .clamp(1, 127);
  }

  /// Exact onsets, including one initial hit for a note shorter than the step.
  /// A partial final interval is clipped, never stretched or rounded.
  List<MusicalPosition> strokePositions(MusicalPosition duration) {
    if (kind == RollKind.buzz) {
      // Rebounds within one hand stroke, not a measured binary roll. The
      // shortening intervals and decaying velocities model a pressed bounce.
      return [
        for (final part in [0, 18, 34, 48, 61, 73, 84, 94])
          (duration * part).dividedBy(100),
      ];
    }
    final result = <MusicalPosition>[];
    final step = stepFor(duration);
    for (
      var p = MusicalPosition.fromTicks(0);
      p.compareTo(duration) < 0;
      p = p + step
    ) {
      result.add(p);
    }
    return result;
  }

  int strokeCountFor(MusicalPosition duration) =>
      strokePositions(duration).length;

  List<double> strokeOffsets(MusicalPosition duration) =>
      strokePositions(duration)
          .map((p) => p.approximateTicks)
          .toList(growable: false);
}

/// Manual, notation-only rule for the beam after this note. It never changes
/// the hit's tick, duration, articulation, or playback.
enum BeamDirective { automatic, connect, breakBeam, breakSecondary }

/// Per-note stem override used by notation engraving.
enum StemDirection { automatic, up, down }

/// Engraved dynamic contour over a selected passage. Hit velocities remain the
/// audible result; this mark preserves the notational hairpin across reloads.
enum DynamicMark { none, crescendo, diminuendo }

/// A single musical event, positioned in ticks relative to the start of its
/// measure. Pixel coordinates are deliberately absent from this model.
final class DrumNote {
  // ignore: prefer_initializing_formals
  const DrumNote({
    required this.id,
    required this.instrumentId,
    required this.tick,
    required this.durationTicks,
    this.articulation = NoteArticulation.normal,
    DrumTechnique technique = DrumTechnique.standard,
    this.graceGroup,
    this.roll,
    this.sticking,
    this.velocity = 96,
    this.beamDirective = BeamDirective.automatic,
    this.stemDirection = StemDirection.automatic,
    this.linearStemDirection,
    this.dynamicMark = DynamicMark.none,
    this.dynamicGroupId,
    this.dynamicBaseVelocity,
    this.articulationBaseArticulation,
    this.articulationBaseVelocity,
    this.teacherComment,
    this.importedStaffPosition,
    this.importedVoice,
    this.exactPosition,
    this.exactDuration,
    this.durationIsExplicit = false,
    this.tieToNext = false,
    // ignore: prefer_initializing_formals
  }) : _technique = technique,
       assert(tick >= 0, 'Note ticks cannot be negative.'),
       assert(durationTicks > 0, 'A note must have a positive duration.'),
       assert(
         velocity >= 1 && velocity <= 127,
         'Velocity must fit MIDI range.',
       );

  final String id;
  final String instrumentId;
  final int tick;
  final int durationTicks;
  final NoteArticulation articulation;
  final DrumTechnique _technique;
  DrumTechnique get technique => instrumentId == 'stack'
      ? DrumTechnique.standard
      : _technique == DrumTechnique.standard
      ? DrumKit.defaultTechnique(instrumentId)
      : _technique;
  final GraceGroup? graceGroup;
  final RollSpec? roll;
  final StickingHand? sticking;
  final int velocity;
  final BeamDirective beamDirective;
  final StemDirection stemDirection;

  /// Optional manual direction used only by Linear engraving. Null keeps the
  /// legacy behaviour; automatic explicitly restores Linear's default.
  final StemDirection? linearStemDirection;
  final DynamicMark dynamicMark;

  /// Shared identity for all notes belonging to one applied dynamic contour.
  final String? dynamicGroupId;

  /// Original velocity retained while a dynamic contour is active.
  final int? dynamicBaseVelocity;

  /// Articulation that was present before a toggleable accent/ghost modifier.
  final NoteArticulation? articulationBaseArticulation;

  /// Velocity before an accent/ghost modifier, so toggling it off is lossless.
  final int? articulationBaseVelocity;
  final String? teacherComment;

  /// Authored drum-head step relative to the top staff line of an import.
  final int? importedStaffPosition;
  final int? importedVoice;

  bool canDisplayArticulation(DrumInstrument instrument) =>
      instrument.supportsArticulation(articulation) ||
      (importedVoice != null && articulation == NoteArticulation.ghost);

  /// Lossless PPQ-tick position for rhythmic values between integer ticks.
  /// [tick] remains the nearest-tick compatibility projection while existing
  /// renderers and playback are migrated to exact-time consumers.
  final MusicalPosition? exactPosition;

  /// Lossless PPQ-tick duration. [durationTicks] remains the legacy
  /// compatibility projection during migration.
  final MusicalPosition? exactDuration;

  /// True when the user explicitly chose the written value in the score.
  /// Older notes keep inferred engraving so existing grooves do not change.
  final bool durationIsExplicit;

  /// Tie to the contiguous next event of this instrument. Invalid stale links
  /// are ignored by the shared performance/engraving resolver.
  final bool tieToNext;

  MusicalPosition get musicalPosition =>
      exactPosition ?? MusicalPosition.fromTicks(tick);

  MusicalPosition get musicalDuration =>
      exactDuration ?? MusicalPosition.fromTicks(durationTicks);

  MusicalPosition get musicalEnd => musicalPosition + musicalDuration;

  int get endTick => tick + durationTicks;

  /// Копирует музыкальные параметры с сохранением ID; не выполняет snapping и не знает границ такта.
  DrumNote copyWith({
    String? id,
    String? instrumentId,
    int? tick,
    int? durationTicks,
    NoteArticulation? articulation,
    DrumTechnique? technique,
    GraceGroup? graceGroup,
    bool clearGraceGroup = false,
    RollSpec? roll,
    bool clearRoll = false,
    StickingHand? sticking,
    bool clearSticking = false,
    int? velocity,
    BeamDirective? beamDirective,
    StemDirection? stemDirection,
    StemDirection? linearStemDirection,
    bool clearLinearStemDirection = false,
    DynamicMark? dynamicMark,
    String? dynamicGroupId,
    int? dynamicBaseVelocity,
    NoteArticulation? articulationBaseArticulation,
    int? articulationBaseVelocity,
    bool clearDynamicContour = false,
    bool clearArticulationBaseVelocity = false,
    bool clearArticulationBase = false,
    String? teacherComment,
    int? importedStaffPosition,
    int? importedVoice,
    bool clearTeacherComment = false,
    MusicalPosition? exactPosition,
    MusicalPosition? exactDuration,
    bool? durationIsExplicit,
    bool? tieToNext,
  }) {
    final nextInstrument = technique != null
        ? DrumKit.variantId(instrumentId ?? this.instrumentId, technique)
        : instrumentId ?? this.instrumentId;
    final nextTechnique =
        technique ??
        (instrumentId != null && instrumentId != this.instrumentId
            ? DrumKit.defaultTechnique(instrumentId)
            : this.technique);
    return DrumNote(
      id: id ?? this.id,
      instrumentId: nextInstrument,
      tick: tick ?? this.tick,
      durationTicks: durationTicks ?? this.durationTicks,
      articulation: articulation ?? this.articulation,
      technique: nextTechnique,
      graceGroup: clearGraceGroup ? null : graceGroup ?? this.graceGroup,
      roll: clearRoll ? null : roll ?? this.roll,
      sticking: clearSticking ? null : sticking ?? this.sticking,
      velocity: velocity ?? this.velocity,
      beamDirective: beamDirective ?? this.beamDirective,
      stemDirection: stemDirection ?? this.stemDirection,
      linearStemDirection: clearLinearStemDirection
          ? null
          : linearStemDirection ?? this.linearStemDirection,
      dynamicMark: clearDynamicContour
          ? DynamicMark.none
          : dynamicMark ?? this.dynamicMark,
      dynamicGroupId: clearDynamicContour
          ? null
          : dynamicGroupId ?? this.dynamicGroupId,
      dynamicBaseVelocity: clearDynamicContour
          ? null
          : dynamicBaseVelocity ?? this.dynamicBaseVelocity,
      articulationBaseArticulation: clearArticulationBase
          ? null
          : articulationBaseArticulation ?? this.articulationBaseArticulation,
      articulationBaseVelocity: clearArticulationBaseVelocity
          ? null
          : articulationBaseVelocity ?? this.articulationBaseVelocity,
      importedStaffPosition:
          importedStaffPosition ??
          (nextInstrument == this.instrumentId
              ? this.importedStaffPosition
              : null),
      importedVoice: importedVoice ?? this.importedVoice,
      teacherComment: clearTeacherComment
          ? null
          : teacherComment ?? this.teacherComment,
      exactPosition: tick != null
          ? exactPosition
          : exactPosition ?? this.exactPosition,
      exactDuration: durationTicks != null
          ? exactDuration
          : exactDuration ?? this.exactDuration,
      durationIsExplicit: durationIsExplicit ?? this.durationIsExplicit,
      tieToNext: tieToNext ?? this.tieToNext,
    );
  }

  @override
  String toString() =>
      'DrumNote($id, $instrumentId @ $tick, ${articulation.name})';
}
