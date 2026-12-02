import 'staff_ornament_layout.dart';
import '../../domain/services/tuplet_grid.dart';
import 'tuplet_bracket_layout.dart';
import 'staff_measure_layout.dart';
import 'staff_rest_layout.dart';
import '../../domain/services/rhythmic_performance.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/musical_position.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/note_duration.dart';
import '../../domain/entities/notation_settings.dart';
import '../../domain/entities/time_signature.dart';
import '../../domain/entities/tempo_region.dart';
import '../../domain/services/staff_rhythm.dart';
import '../controllers/editor_state.dart';
import 'staff_glyphs.dart';
import '../../domain/entities/staff_voicing.dart';

final class StaffNotePreview {
  const StaffNotePreview({
    required this.measureId,
    required this.instrument,
    required this.tick,
    required this.center,
    this.existingNoteId,
    this.isRest = false,
    this.isRestTarget = false,
    this.exactPosition,
    this.restStaffOffset = 0,
    this.automaticRestKey,
    this.automaticRestKeys = const <String>{},
  });

  final String measureId;
  final DrumInstrument instrument;
  final int tick;
  final Offset center;
  final String? existingNoteId;
  final bool isRest;

  /// True only when the pointer is over a rest already present in the score.
  /// Rest placement over a note still needs a visible ghost preview.
  final bool isRestTarget;
  final MusicalPosition? exactPosition;
  final int restStaffOffset;
  final String? automaticRestKey;
  final Set<String> automaticRestKeys;
  Set<String> get allAutomaticRestKeys => <String>{
    ...automaticRestKeys,
    ?automaticRestKey,
  };

  StaffNotePreview copyWith({Offset? center, int? restStaffOffset}) =>
      StaffNotePreview(
        measureId: measureId,
        instrument: instrument,
        tick: tick,
        center: center ?? this.center,
        existingNoteId: existingNoteId,
        isRest: isRest,
        isRestTarget: isRestTarget,
        exactPosition: exactPosition,
        restStaffOffset: restStaffOffset ?? this.restStaffOffset,
        automaticRestKey: automaticRestKey,
        automaticRestKeys: automaticRestKeys,
      );

  @override
  bool operator ==(Object other) =>
      other is StaffNotePreview &&
      other.measureId == measureId &&
      other.instrument.id == instrument.id &&
      other.tick == tick &&
      other.existingNoteId == existingNoteId &&
      other.isRest == isRest &&
      other.isRestTarget == isRestTarget &&
      other.restStaffOffset == restStaffOffset &&
      other.automaticRestKey == automaticRestKey &&
      setEquals(other.automaticRestKeys, automaticRestKeys);

  @override
  int get hashCode => Object.hash(
    measureId,
    instrument.id,
    tick,
    existingNoteId,
    isRest,
    isRestTarget,
    restStaffOffset,
    automaticRestKey,
    Object.hashAll(automaticRestKeys),
  );
}

final class StaffRestHit {
  const StaffRestHit({
    required this.measureId,
    required this.restId,
    required this.instrumentId,
    required this.tick,
    required this.glyphOrigin,
    required this.durationTicks,
    this.exactPosition,
    this.exactDuration,
    this.staffOffset = 0,
    this.automaticKey,
    this.automaticKeys = const <String>{},
  });

  final String measureId;
  final String restId;
  final String instrumentId;
  final int tick;
  final Offset glyphOrigin;
  final int durationTicks;
  final MusicalPosition? exactPosition;
  final MusicalPosition? exactDuration;
  MusicalPosition get position =>
      exactPosition ?? MusicalPosition.fromTicks(tick);
  MusicalPosition get length =>
      exactDuration ?? MusicalPosition.fromTicks(durationTicks);
  final int staffOffset;
  final String? automaticKey;
  final Set<String> automaticKeys;
  Set<String> get allAutomaticKeys => <String>{...automaticKeys, ?automaticKey};

  String get selectionKey {
    if (!restId.startsWith('auto:')) return '$measureId|$restId';
    final keys = allAutomaticKeys.toList()..sort();
    return '$measureId|auto:${keys.isEmpty ? restId.substring(5) : keys.join('|')}';
  }
}

class StaffPainter extends CustomPainter {
  StaffPainter({
    required this.pattern,
    required this.palette,
    this.tieContext,
    this.selection,
    this.selectedNotes = const <NoteSelection>{},
    this.selectionRect,
    this.selectionRange,
    this.selectedRestKeys = const <String>{},
    this.zoom = 1,
    this.devicePixelRatio = 1,
    this.insertionCursorTick,
    this.voicing = StaffVoicing.handsFeet,
    this.hoveredTimeSignatureMeasureId,
    this.hoveredRestId,
    this.notePreview,
    this.previewDurationTicks = 240,
    this.highlightedMeasureId,
    this.highlightedMeasureIds = const <String>{},
    this.hoveredMeasureId,
    this.singleMeasureWidth,
    this.sheetBarWidths,
    this.notePositionOffsets = const <String, double>{},
    this.measureNumberOffset = 0,
    this.showTempoAtStart = true,
    this.showTempoMarks = true,
    this.firstMeasureContinuesSection = false,
    this.showHeaderAnnotations = true,
    this.sheetSelectionStyle = false,
  });
  final bool showHeaderAnnotations;
  final bool sheetSelectionStyle;
  final DrumPattern pattern;
  final DrumPattern? tieContext;
  final StudioPalette palette;
  final NoteSelection? selection;
  final Set<NoteSelection> selectedNotes;
  final Rect? selectionRect;
  final TimelineRangeSelection? selectionRange;
  final Set<String> selectedRestKeys;
  final double zoom;
  final double devicePixelRatio;
  final int? insertionCursorTick;
  final StaffVoicing voicing;
  final String? hoveredTimeSignatureMeasureId;
  final String? hoveredRestId;
  final StaffNotePreview? notePreview;
  final int previewDurationTicks;
  final String? highlightedMeasureId;
  final Set<String> highlightedMeasureIds;
  final String? hoveredMeasureId;

  /// Exact pre-scale width for focused editing of one measure.
  final double? singleMeasureWidth;

  /// Pre-scale widths assigned by the paginated score layout.
  final List<double>? sheetBarWidths;

  /// Session-only visual x offsets for noteheads, in unscaled painter units.
  /// This is deliberately independent from each note's musical position.
  final Map<String, double> notePositionOffsets;

  /// Global one-based measure numbering offset for reflowed score systems.
  final int measureNumberOffset;

  /// A new system only repeats its opening tempo when the tempo actually changed.
  final bool showTempoAtStart;

  /// Tempo marks are hidden in the sequencer where the tempo control already
  /// exposes the active value. Sheet views keep the engraved marks.
  final bool showTempoMarks;

  /// Prevents a section label from being repeated when a system continues it.
  final bool firstMeasureContinuesSection;
  final _restLayouts = <int, Map<StaffToken, Offset>>{};
  final _notationPlans = <int, NotationPlan>{};
  static const scale = 1.2;
  static const height = 272.0;
  static const staffLinesTop = 88.0;
  static const staffCenterY = (staffLinesTop + 20) * scale;

  static final _tupletPadding = Expando<double>();
  static double paddingFor(
    DrumPattern pattern,
  ) => _tupletPadding[pattern] ??= (() {
    var levels = 0;
    for (final bar in pattern.measures) {
      final groups = bar.notation.tuplets
          .where((g) => g.localGrid || g.independent)
          .toList();
      for (final g in groups) {
        final overlapping = groups
            .where(
              (h) =>
                  h.start.compareTo(g.end) < 0 && h.end.compareTo(g.start) > 0,
            )
            .map((h) => '${h.start}:${h.end}:${h.actualCount}:${h.normalCount}')
            .toSet()
            .length;
        levels = math.max(levels, overlapping - 1);
      }
    }
    return levels * 22.0;
  })();
  static double heightFor(DrumPattern pattern) =>
      height + paddingFor(pattern) * 2 * scale;
  double get renderedHeight => heightFor(pattern);
  double get staffTop => staffLinesTop + paddingFor(pattern);

  /// Vertical score content in the painter's scaled coordinate system.
  /// Pages can remove the editor's generous interaction margins.
  ({double top, double bottom}) paperBodyBounds({bool editing = false}) {
    var upper = staffTop - 34;
    var lower = staffTop + 62;
    if (editing) upper = 0;
    for (final (index, bar) in pattern.measures.indexed) {
      final plan = _notationPlanFor(index, bar);
      if (plan.accents.isNotEmpty) upper = math.min(upper, staffTop - 59);
      if (plan.hairpins.isNotEmpty) lower = math.max(lower, staffTop + 134);
      for (final note in bar.notes) {
        final y = staffTop + StaffRhythm.notePosition(note) * 5;
        upper = math.min(upper, y - 28);
        lower = math.max(lower, y + 34);
        if (note.sticking != null || note.graceGroup != null) {
          upper = math.min(upper, 0);
        }
        for (final grace in note.graceGroup?.hits ?? const <GraceHit>[]) {
          lower = math.max(
            lower,
            staffTop + StaffRhythm.position(grace.instrumentId) * 5 + 34,
          );
        }
      }
      for (final voice in plan.voices) {
        final directions = voice.directions;
        for (final (i, token) in voice.tokens.indexed) {
          if (token.isRest || token.baseDuration >= 3840) continue;
          final rail = StaffOrnamentLayout.stemEnd(
            voice,
            i,
            staffTop,
            up: directions[i],
          );
          upper = math.min(upper, rail - 12);
          lower = math.max(lower, rail + 18);
        }
      }
      for (final bracket in TupletBracketLayout.positions(
        plan,
        staffTop: staffTop,
      ).values) {
        if (!bracket.visible) continue;
        upper = math.min(upper, bracket.y - 17);
        lower = math.max(lower, bracket.y + 23);
      }
      final geometry = measureLayout(index);
      final rests = StaffRestLayout.positions(
        plan,
        (tick) =>
            geometry.startInset + tick / bar.lengthTicks * geometry.usable,
        staffTop: staffTop,
      );
      for (final entry in rests.entries) {
        final ink = StaffRestLayout.inkBounds(entry.key, entry.value);
        upper = math.min(upper, ink.top - 3);
        lower = math.max(lower, ink.bottom + 3);
      }
    }
    return (top: math.max(0, upper) * scale, bottom: lower * scale);
  }

  NotationPlan _notationPlanFor(int index, Measure measure) => _notationPlans
      .putIfAbsent(index, () => StaffRhythm.plan(measure, voicing));

  Map<String, double> _headOffsets(
    List<DrumNote> notes, {
    required bool stemsUp,
  }) {
    final ordered = [...notes]
      ..sort((a, b) {
        final int positionOrder = StaffRhythm.notePosition(a)
            .compareTo(StaffRhythm.notePosition(b));
        if (positionOrder != 0) return positionOrder;
        return DrumKit.all
            .indexWhere((instrument) => instrument.id == a.instrumentId)
            .compareTo(
              DrumKit.all.indexWhere(
                (instrument) => instrument.id == b.instrumentId,
              ),
            );
      });
    final offsets = <String, double>{};
    var clusterStart = 0;
    for (var index = 1; index <= ordered.length; index++) {
      final bool clusterEnded =
          index == ordered.length ||
          StaffRhythm.notePosition(ordered[index]) -
                  StaffRhythm.notePosition(ordered[index - 1]) >
              1;
      if (!clusterEnded) continue;

      final int clusterLength = index - clusterStart;
      final List<DrumNote> cluster = ordered.sublist(clusterStart, index);
      final List<DrumNote> crossHeads = cluster
          .where(
            (note) =>
                DrumKit.requireById(note.instrumentId).glyph ==
                NoteheadGlyph.cross,
          )
          .toList();
      final List<DrumNote> adjacentHeads = crossHeads.length == 1
          ? cluster
                .where(
                  (note) =>
                      note.id != crossHeads.single.id &&
                      (StaffRhythm.notePosition(note) -
                                  StaffRhythm.position(
                                    crossHeads.single.instrumentId,
                                  ))
                              .abs() ==
                          1,
                )
                .toList()
          : <DrumNote>[];
      final DrumNote? offsetHead = adjacentHeads.isEmpty
          ? null
          : adjacentHeads.first;
      for (var offsetIndex = 0; offsetIndex < clusterLength; offsetIndex++) {
        final int alternatingIndex = stemsUp
            ? offsetIndex
            : clusterLength - offsetIndex - 1;
        final DrumNote note = ordered[clusterStart + offsetIndex];
        if (offsetHead != null) {
          // Keep the cross and the stem at the onset; move only the adjacent
          // standard head far enough right for its edge to meet the stem.
          offsets[note.id] = note.id == offsetHead.id ? 12 : 0;
        } else {
          offsets[note.id] = alternatingIndex.isEven ? 0 : -9;
        }
      }
      clusterStart = index;
    }
    return offsets;
  }

  /// Preserve standard head alignment; only the ride-bell diamond has a
  /// deliberate one-physical-pixel left engraving correction.
  double _headStemwardOffset(
    DrumInstrument instrument,
    DrumTechnique technique,
    bool stemsUp,
  ) {
    final double pixel = 1 / (scale * devicePixelRatio);
    if (instrument.id == 'ride-bell') {
      return -pixel;
    }
    // Keep the established placement for all other noteheads. The pixel
    // correction above is deliberately limited to the ride-bell diamond.
    return 0;
  }

  /// Filled oval heads sit one physical screen pixel closer to their stem.
  /// Keep this correction off hollow heads and non-round percussion glyphs.
  double _filledHeadStemwardNudge(
    DrumInstrument instrument,
    int baseDuration,
    DrumTechnique technique,
    bool stemsUp,
  ) {
    if (StaffGlyphs.headCode(instrument, baseDuration, technique) != 0xE0A4) {
      return 0;
    }
    final double pixel = 1 / (scale * devicePixelRatio);
    return stemsUp ? pixel : -pixel;
  }

  /// Cowbell's triangle sits one physical pixel lower than its staff position.
  double _cowbellHeadOffsetY(DrumInstrument instrument) =>
      instrument.id == 'cowbell' ? 1 / (scale * devicePixelRatio) : 0;

  List<int> get voices {
    final active = <int>{
      for (final bar in pattern.measures)
        for (final note in bar.notes)
          voicing.voiceOf(DrumKit.requireById(note.instrumentId)),
      for (final bar in pattern.measures)
        for (final StaffRest rest in bar.rests)
          voicing.voiceOf(DrumKit.requireById(rest.instrumentId)),
    };
    return active.isEmpty ? [0] : (active.toList()..sort());
  }

  /// Keeps measures readable according to actual attack spacing. Engraved
  /// rests and the final note's duration must not stretch the whole measure.
  double barWidth(int index) => _barWidths[index];

  static final _spacingByMeasure = Expando<double>();
  static final _headOffsetsByMeasure =
      Expando<Map<StaffVoicing, Map<String, double>>>();

  late final _barWidths =
      sheetBarWidths ??
      [
        for (final bar in pattern.measures)
          if (pattern.measureCount == 1 && singleMeasureWidth != null)
            math.max(240.0, singleMeasureWidth!)
          else
            _naturalBarWidth(bar),
      ];

  double _naturalBarWidth(Measure bar) {
    final base = math.max(
      math.max(240, bar.lengthTicks / 960 * 152) * zoom,
      _spacingByMeasure[bar] ??= _spacingWidth(bar),
    );
    return base + StaffMeasureLayout(bar, base).leadingPadding;
  }

  late final _measureLayouts = [
    for (var i = 0; i < pattern.measureCount; i++)
      StaffMeasureLayout(pattern.measures[i], barWidth(i)),
  ];
  StaffMeasureLayout measureLayout(int index) => _measureLayouts[index];

  static double _spacingWidth(Measure bar) {
    final onsetTicks =
        bar.notes
            .map((note) => note.musicalPosition.approximateTicks)
            .toSet()
            .toList()
          ..sort();
    var minimumOnsetGap = bar.lengthTicks.toDouble();
    for (var index = 1; index < onsetTicks.length; index++) {
      minimumOnsetGap = math.min(
        minimumOnsetGap,
        onsetTicks[index] - onsetTicks[index - 1],
      );
    }
    // Only nearby attacks need extra spacing. A tiny rest or a short note at
    // the end of the bar is not evidence that every beat needs more room.
    return onsetTicks.length < 2
        ? 0
        : bar.lengthTicks / minimumOnsetGap * 18 + 60;
  }

  Map<String, double> _offsetsForMeasure(Measure measure) {
    final cache = _headOffsetsByMeasure[measure] ??= {};
    return cache.putIfAbsent(voicing, () {
      final offsets = <String, double>{};
      for (final lane in StaffRhythm.plan(measure, voicing).voices) {
        final tokens = lane.tokens;
        final directions = lane.directions;
        for (var index = 0; index < tokens.length; index++) {
          offsets.addAll({
            for (final e in _headOffsets(
              tokens[index].notes,
              stemsUp: directions[index],
            ).entries)
              e.key: e.value + lane.engravingOffset,
          });
        }
      }
      return offsets;
    });
  }

  double get width => layoutWidth * scale;

  late final double layoutWidth = 72 + _barWidths.fold(0.0, (a, b) => a + b);
  late final int timelineLength = pattern.totalTicks;

  /// Unscaled curves shared with PDF, including fragments at system breaks.
  List<({Offset start, Offset control, Offset end})> get manualTieCurves {
    final ties = RhythmicPerformance(tieContext ?? pattern).ties;
    if (ties.isEmpty) return const [];
    final first = <String, Offset>{}, last = <String, Offset>{};
    final ups = <String, bool>{};
    final edges = <String, ({double left, double right})>{};
    var left = 60.0;
    for (var i = 0; i < pattern.measures.length; i++) {
      final bar = pattern.measures[i];
      edges[bar.id] = (left: left + 4, right: left + barWidth(i) - 10);
      for (final voice in StaffRhythm.plan(bar, voicing).voices) {
        for (var j = 0; j < voice.tokens.length; j++) {
          final token = voice.tokens[j];
          final offsets = _headOffsets(
            token.notes,
            stemsUp: voice.directions[j],
          );
          for (final note in token.notes) {
            final point = Offset(
              left +
                  measureLayout(i).x(token.positionTicks) +
                  (offsets[note.id] ?? 0) +
                  (notePositionOffsets[note.id] ?? 0) +
                  voice.engravingOffset +
                  _headStemwardOffset(
                    DrumKit.requireById(note.instrumentId),
                    note.technique,
                    voice.directions[j],
                  ) +
                  _filledHeadStemwardNudge(
                    DrumKit.requireById(note.instrumentId),
                    token.baseDuration,
                    note.technique,
                    voice.directions[j],
                  ),
              staffTop +
                  StaffRhythm.notePosition(note) * 5.0 +
                  _cowbellHeadOffsetY(DrumKit.requireById(note.instrumentId)),
            );
            first.putIfAbsent(note.id, () => point);
            last[note.id] = point;
            ups[note.id] = voice.directions[j];
          }
        }
      }
      left += barWidth(i);
    }
    final result = <({Offset start, Offset control, Offset end})>[];
    for (final tie in ties) {
      final a = last[tie.from.id], b = first[tie.to.id];
      if (a == null && b == null) continue;
      final side = (ups[tie.from.id] ?? ups[tie.to.id] ?? true) ? 1.0 : -1.0;
      final start = a == null
          ? Offset(edges[tie.toBar.id]!.left, b!.dy + side * 8)
          : a.translate(5, side * 8);
      final end = b == null
          ? Offset(edges[tie.fromBar.id]!.right, a!.dy + side * 8)
          : b.translate(-5, side * 8);
      if (end.dx <= start.dx) continue;
      result.add((
        start: start,
        end: end,
        control: Offset(
          (start.dx + end.dx) / 2,
          (start.dy + end.dy) / 2 + side * 12,
        ),
      ));
    }
    return result;
  }

  Iterable<
    ({
      DrumNote note,
      MusicalPosition position,
      double offset,
      double verticalOffset,
    })
  >
  _headsForMeasure(Measure measure) sync* {
    for (final lane in StaffRhythm.plan(measure, voicing).voices) {
      final directions = lane.directions;
      for (var i = 0; i < lane.tokens.length; i++) {
        final token = lane.tokens[i];
        final offsets = _headOffsets(token.notes, stemsUp: directions[i]);
        for (final note in token.notes) {
          yield (
            note: note,
            position: token.position,
            verticalOffset: _cowbellHeadOffsetY(
              DrumKit.requireById(note.instrumentId),
            ),
            offset:
                (offsets[note.id] ?? 0) +
                (notePositionOffsets[note.id] ?? 0) +
                lane.engravingOffset +
                _headStemwardOffset(
                  DrumKit.requireById(note.instrumentId),
                  note.technique,
                  directions[i],
                ) +
                _filledHeadStemwardNudge(
                  DrumKit.requireById(note.instrumentId),
                  token.baseDuration,
                  note.technique,
                  directions[i],
                ),
          );
        }
      }
    }
  }

  /// Exact rendered head anchor for overlays, using the same engraving and
  /// chord offsets as painting/hit-testing. Continuation heads are excluded.
  Offset? noteCenterFor(NoteSelection reference) {
    return noteCentersFor({reference})[reference];
  }

  Map<NoteSelection, Offset> noteCentersFor(Set<NoteSelection> references) {
    final centers = <NoteSelection, Offset>{};
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final measure = pattern.measures[i];
      for (final head in _headsForMeasure(measure)) {
        final reference = NoteSelection(
          measureId: measure.id,
          noteId: head.note.id,
        );
        if (references.contains(reference) &&
            head.position == head.note.musicalPosition) {
          centers[reference] =
              Offset(
                left +
                    measureLayout(i).x(head.position.approximateTicks) +
                    head.offset,
                staffTop +
                    StaffRhythm.notePosition(head.note) * 5.0 +
                    head.verticalOffset,
              ) *
              scale;
        }
      }
      left += barWidth(i);
    }
    return centers;
  }

  /// Hit-test исходных головок в локальных координатах canvas; радиус выбора 12 px.
  NoteSelection? noteAt(Offset point) {
    point = point / scale;
    var left = 60.0;
    NoteSelection? nearest;
    var nearestDistance = 1.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final m = pattern.measures[i];
      final w = barWidth(i);
      if (point.dx < left - 16 || point.dx > left + w + 16) {
        left += w;
        continue;
      }
      for (final head in _headsForMeasure(m)) {
        final n = head.note;
        final headXOffset = head.offset;
        final center = Offset(
          left +
              measureLayout(i).x(head.position.approximateTicks) +
              headXOffset,
          staffTop + StaffRhythm.notePosition(n) * 5.0 + head.verticalOffset,
        );
        // Use the visible notehead's practical hit region in both axes. A
        // round 12 px radius was smaller than some drum glyphs and made clicks
        // near their edge feel intermittent, especially when rests overlap.
        final Offset delta = point - center;
        final double normalizedDistance = math.sqrt(
          math.pow(delta.dx / 16, 2) + math.pow(delta.dy / 13, 2),
        );
        if (normalizedDistance < nearestDistance) {
          nearestDistance = normalizedDistance;
          nearest = NoteSelection(measureId: m.id, noteId: n.id);
        }
      }
      left += w;
    }
    return nearest;
  }

  /// Hit-tests the visible ink of an explicitly entered rest, using the same
  /// layout positions as painting so rests remain targetable when collision
  /// avoidance moves them away from their rhythmic onset.
  StaffRestHit? restAt(Offset point) {
    final Offset localPoint = point / scale;
    var left = 60.0;
    for (var index = 0; index < pattern.measureCount; index++) {
      final Measure measure = pattern.measures[index];
      final NotationPlan plan = _notationPlanFor(index, measure);
      final StaffMeasureLayout geometry = measureLayout(index);
      final double start = left + geometry.startInset;
      final double usable = geometry.usable;
      double x(num tick) => start + tick / measure.lengthTicks * usable;
      final Map<StaffToken, Offset> positions = _restLayouts.putIfAbsent(
        index,
        () => StaffRestLayout.positions(plan, x, staffTop: staffTop),
      );

      for (final voice in plan.voices) {
        for (final StaffToken token in voice.tokens) {
          if (!token.isRest || token.isSpacer || token.isMeasureRest) {
            continue;
          }
          final Offset? origin = positions[token];
          if (origin == null ||
              !StaffRestLayout.hitBounds(
                token,
                origin,
              ).inflate(4).contains(localPoint)) {
            continue;
          }
          final double tokenTick = token.positionTicks;
          final StaffRest? sourceRest = measure.rests.where((StaffRest rest) {
            return token.restSourceIds.contains(rest.id) &&
                tokenTick >= rest.tick - .001 &&
                tokenTick < rest.tick + rest.durationTicks - .001;
          }).firstOrNull;
          if (token.restSourceIds.isNotEmpty) {
            if (sourceRest == null) continue;
            final String offsetKey = NotationSettings.enteredRestKey(
              sourceRest.instrumentId,
              sourceRest.tick,
              sourceRest.durationTicks,
            );
            return StaffRestHit(
              measureId: measure.id,
              restId: sourceRest.id,
              instrumentId: sourceRest.instrumentId,
              tick: sourceRest.tick,
              durationTicks: sourceRest.durationTicks,
              exactPosition: MusicalPosition.fromTicks(sourceRest.tick),
              exactDuration: MusicalPosition.fromTicks(
                sourceRest.durationTicks,
              ),
              staffOffset:
                  measure.notation.enteredRestStaffOffsets[offsetKey] ?? 0,
              glyphOrigin: origin * scale,
              automaticKeys: token.automaticRestKeys,
            );
          }
          final List<DrumNote> voiceNotes = measure.notes
              .where(
                (DrumNote note) =>
                    voicing.voiceOf(DrumKit.requireById(note.instrumentId)) ==
                    voice.profileVoice,
              )
              .toList();
          if (voiceNotes.isEmpty) continue;
          voiceNotes.sort(
            (a, b) => (a.musicalPosition - token.position).approximateTicks
                .abs()
                .compareTo(
                  (b.musicalPosition - token.position).approximateTicks.abs(),
                ),
          );
          final Set<String> automaticKeys = token.automaticRestKeys.isEmpty
              ? <String>{
                  NotationSettings.autoRestKey(
                    voice.profileVoice,
                    token.position,
                    token.length,
                  ),
                }
              : token.automaticRestKeys;
          final String automaticKey = automaticKeys.first;
          return StaffRestHit(
            measureId: measure.id,
            restId: 'auto:$automaticKey',
            instrumentId: voiceNotes.first.instrumentId,
            tick: token.position.approximateTicks.round(),
            durationTicks: token.length.approximateTicks.round(),
            exactPosition: token.position,
            exactDuration: token.length,
            glyphOrigin: origin * scale,
            automaticKey: automaticKey,
            automaticKeys: automaticKeys,
          );
        }
      }
      left += barWidth(index);
    }
    return null;
  }

  /// Returns every authored or inferred rest symbol whose visible ink meets
  /// the score marquee. Combined glyphs retain all authored source IDs.
  List<StaffRestHit> restsInRect(Rect screenRect) {
    final Rect rect = Rect.fromLTRB(
      screenRect.left / scale,
      screenRect.top / scale,
      screenRect.right / scale,
      screenRect.bottom / scale,
    );
    final Map<String, StaffRestHit> hits = <String, StaffRestHit>{};
    var left = 60.0;
    for (var index = 0; index < pattern.measureCount; index++) {
      final Measure measure = pattern.measures[index];
      final NotationPlan plan = _notationPlanFor(index, measure);
      final StaffMeasureLayout geometry = measureLayout(index);
      final double start = left + geometry.startInset;
      final double usable = geometry.usable;
      double x(num tick) => start + tick / measure.lengthTicks * usable;
      final Map<StaffToken, Offset> positions = _restLayouts.putIfAbsent(
        index,
        () => StaffRestLayout.positions(plan, x, staffTop: staffTop),
      );
      for (final voice in plan.voices) {
        for (final StaffToken token in voice.tokens) {
          if (!token.isRest || token.isSpacer || token.isMeasureRest) continue;
          final Offset? origin = positions[token];
          if (origin == null ||
              !StaffRestLayout.hitBounds(token, origin).overlaps(rect)) {
            continue;
          }
          if (token.restSourceIds.isNotEmpty) {
            for (final StaffRest rest in measure.rests) {
              if (!token.restSourceIds.contains(rest.id)) continue;
              final String offsetKey = NotationSettings.enteredRestKey(
                rest.instrumentId,
                rest.tick,
                rest.durationTicks,
              );
              final hit = StaffRestHit(
                measureId: measure.id,
                restId: rest.id,
                instrumentId: rest.instrumentId,
                tick: rest.tick,
                durationTicks: rest.durationTicks,
                exactPosition: MusicalPosition.fromTicks(rest.tick),
                exactDuration: MusicalPosition.fromTicks(rest.durationTicks),
                staffOffset:
                    measure.notation.enteredRestStaffOffsets[offsetKey] ?? 0,
                glyphOrigin: origin * scale,
                automaticKeys: token.automaticRestKeys,
              );
              hits[hit.selectionKey] = hit;
            }
          }
          if (token.restSourceIds.isNotEmpty &&
              token.automaticRestKeys.isEmpty) {
            continue;
          }
          final List<DrumNote> voiceNotes = measure.notes
              .where(
                (DrumNote note) =>
                    voicing.voiceOf(DrumKit.requireById(note.instrumentId)) ==
                    voice.profileVoice,
              )
              .toList();
          if (voiceNotes.isEmpty) continue;
          voiceNotes.sort(
            (a, b) => (a.musicalPosition - token.position).approximateTicks
                .abs()
                .compareTo(
                  (b.musicalPosition - token.position).approximateTicks.abs(),
                ),
          );
          final Set<String> automaticKeys = token.automaticRestKeys.isEmpty
              ? <String>{
                  NotationSettings.autoRestKey(
                    voice.profileVoice,
                    token.position,
                    token.length,
                  ),
                }
              : token.automaticRestKeys;
          final String automaticKey = automaticKeys.first;
          final hit = StaffRestHit(
            measureId: measure.id,
            restId: 'auto:$automaticKey',
            instrumentId: voiceNotes.first.instrumentId,
            tick: token.position.approximateTicks.round(),
            durationTicks: token.length.approximateTicks.round(),
            exactPosition: token.position,
            exactDuration: token.length,
            glyphOrigin: origin * scale,
            automaticKey: automaticKey,
            automaticKeys: automaticKeys,
          );
          hits[hit.selectionKey] = hit;
        }
      }
      left += barWidth(index);
    }
    return hits.values.toList(growable: false);
  }

  double restPreviewY(
    Measure measure,
    DrumInstrument instrument,
    int ticks, {
    int staffOffset = 0,
  }) {
    return StaffRestLayout.preferredY(
          defaultUp: false,
          multipleVoices: false,
          staffTop: staffTop,
        ) +
        staffOffset * 5.0;
  }

  /// Maps a score hover to the nearest drum pitch and selected note value.
  /// The preview is limited to the currently selected measure.
  StaffNotePreview? previewAt(
    Offset screenPoint, {
    required String selectedMeasureId,
    required List<DrumInstrument> visibleInstruments,
    required int durationTicks,
    bool isRest = false,
    bool snapToNearestInstrument = false,
  }) {
    if (!NoteDuration.isSupported(durationTicks)) {
      return null;
    }
    final int measureIndex = pattern.indexOfMeasure(selectedMeasureId);
    if (measureIndex < 0 || visibleInstruments.isEmpty) return null;
    final Measure measure = pattern.measures[measureIndex];
    final Offset point = screenPoint / scale;
    double left = 60;
    for (var index = 0; index < measureIndex; index++) {
      left += barWidth(index);
    }
    final geometry = measureLayout(measureIndex);
    final double start = left + geometry.startInset;
    final double usable = geometry.usable;
    if (point.dx < start - 2 || point.dx > start + usable + 2) return null;

    DrumNote? closestNote;
    DrumInstrument? closestNoteInstrument;
    var closestDistance = 12.0;
    for (final DrumNote note in measure.notes) {
      final DrumInstrument? instrument = DrumKit.byId(note.instrumentId);
      if (instrument == null ||
          !visibleInstruments.any((item) => item.id == instrument.id)) {
        continue;
      }
      final Offset center = Offset(
        start +
            note.musicalPosition.approximateTicks /
                measure.lengthTicks *
                usable,
        staffTop + StaffRhythm.position(instrument.id) * 5.0,
      );
      final double distance = (center - point).distance;
      if (distance < closestDistance) {
        closestDistance = distance;
        closestNote = note;
        closestNoteInstrument = instrument;
      }
    }
    final DrumNote? hoveredNote = closestNote;
    final DrumInstrument? hoveredInstrument = closestNoteInstrument;
    if (hoveredNote != null && hoveredInstrument != null) {
      return StaffNotePreview(
        measureId: measure.id,
        instrument: hoveredInstrument,
        tick: hoveredNote.tick,
        center: Offset(
          start +
              hoveredNote.musicalPosition.approximateTicks /
                  measure.lengthTicks *
                  usable,
          isRest
              ? staffTop + 20
              : staffTop + StaffRhythm.position(hoveredInstrument.id) * 5.0,
        ),
        existingNoteId: hoveredNote.id,
        isRest: isRest,
      );
    }

    DrumInstrument? instrument;
    var pitchDistance = double.infinity;
    for (final DrumInstrument candidate in visibleInstruments) {
      final double y = staffTop + StaffRhythm.position(candidate.id) * 5.0;
      final double distance = (point.dy - y).abs();
      if (distance < pitchDistance) {
        pitchDistance = distance;
        instrument = candidate;
      }
    }
    if (instrument == null ||
        (!snapToNearestInstrument && pitchDistance > 2.6)) {
      return null;
    }
    DrumInstrument selectedInstrument = instrument;

    final double rawTick = ((point.dx - start) / usable) * measure.lengthTicks;
    final localPosition = MusicalPosition((rawTick * 1000000).round(), 1000000);
    final localGroup = TupletGrid.groupAt(
      measure,
      selectedInstrument.id,
      localPosition,
    );
    if (localGroup != null) {
      final p = TupletGrid.snapIn(localGroup, localPosition);
      final existing = measure.notes
          .where(
            (n) =>
                n.instrumentId == selectedInstrument.id &&
                n.musicalPosition == p,
          )
          .firstOrNull;
      return StaffNotePreview(
        measureId: measure.id,
        instrument: selectedInstrument,
        tick: p.approximateTicks.round(),
        exactPosition: p,
        center: Offset(
          start + p.approximateTicks / measure.lengthTicks * usable,
          staffTop + StaffRhythm.position(selectedInstrument.id) * 5,
        ),
        existingNoteId: existing?.id,
        isRest: isRest,
      );
    }
    final int maxOnset =
        ((measure.lengthTicks - 1) ~/ durationTicks) * durationTicks;
    final int tick = (((rawTick / durationTicks).round()) * durationTicks)
        .clamp(0, maxOnset);
    final int staffPosition = StaffRhythm.position(instrument.id);
    DrumNote? existingAtPosition;
    for (final DrumNote note in measure.notes) {
      if (note.tick == tick &&
          StaffRhythm.notePosition(note) == staffPosition) {
        existingAtPosition = note;
        selectedInstrument = DrumKit.requireById(note.instrumentId);
        break;
      }
    }
    final int voice = voicing.voiceOf(selectedInstrument);
    final StaffRest? existingRest = isRest
        ? measure.rests.where((StaffRest rest) {
            return voicing.voiceOf(DrumKit.requireById(rest.instrumentId)) ==
                    voice &&
                rest.tick == tick;
          }).firstOrNull
        : null;
    return StaffNotePreview(
      measureId: measure.id,
      instrument: selectedInstrument,
      tick: tick,
      center: Offset(
        start + tick / measure.lengthTicks * usable,
        isRest
            ? restPreviewY(measure, instrument, durationTicks)
            : staffTop + staffPosition * 5.0,
      ),
      existingNoteId: existingAtPosition?.id ?? existingRest?.id,
      isRest: isRest,
      isRestTarget: existingRest != null,
    );
  }

  /// Returns the x coordinate of the nearest rendered notehead.
  double snapXToNearestNote(double screenX) {
    double? nearestX;
    double nearestDistance = double.infinity;
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final m = pattern.measures[i];
      final double width = barWidth(i);
      for (final note in m.notes) {
        final double x =
            (left + measureLayout(i).x(note.musicalPosition.approximateTicks)) *
            scale;
        final double distance = (x - screenX).abs();
        if (distance < nearestDistance) {
          nearestX = x;
          nearestDistance = distance;
        }
      }
      left += width;
    }
    return nearestX ?? screenX;
  }

  /// Maps an absolute musical tick to the corresponding score note position.
  double xForTimelineTick(double timelineTick) {
    var measureStartTick = 0.0;
    var left = 60.0;
    for (var index = 0; index < pattern.measureCount; index++) {
      final m = pattern.measures[index];
      final double measureEndTick = measureStartTick + m.lengthTicks;
      final double width = barWidth(index);
      if (timelineTick < measureEndTick || index == pattern.measureCount - 1) {
        final double localTick = (timelineTick - measureStartTick)
            .clamp(0.0, m.lengthTicks.toDouble())
            .toDouble();
        return (left + measureLayout(index).x(localTick)) * scale;
      }
      measureStartTick = measureEndTick;
      left += width;
    }
    return width;
  }

  /// Inverts the same spacing used to paint notes in this measure.
  double measureTickForX(int index, double screenX) {
    var left = 60.0;
    for (var i = 0; i < index; i++) {
      left += barWidth(i);
    }
    final length = pattern.measures[index].lengthTicks.toDouble();
    return ((screenX / scale - left - measureLayout(index).startInset) /
            measureLayout(index).usable *
            length)
        .clamp(0.0, length);
  }

  int snappedMeasureTickForX(
    String measureId,
    double screenX,
    GridSubdivision grid,
  ) {
    final index = pattern.indexOfMeasure(measureId);
    if (index < 0) return 0;
    return grid.snapTick(
      measureTickForX(index, screenX).round(),
      pattern.measures[index].lengthTicks,
    );
  }

  /// A notehead click follows its engraved column, including off-grid tuplets
  /// and tied continuations. Only blank-space clicks use the input grid.
  int scoreCursorTickForPoint(
    String measureId,
    Offset point,
    GridSubdivision grid,
  ) {
    final index = pattern.indexOfMeasure(measureId);
    if (index < 0) return 0;
    var left = 60.0;
    for (var i = 0; i < index; i++) {
      left += barWidth(i);
    }
    final local = point / scale;
    double nearest = 12;
    int? tick;
    final measure = pattern.measures[index];
    for (final head in _headsForMeasure(measure)) {
      final center = Offset(
        left +
            measureLayout(index).x(head.position.approximateTicks) +
            head.offset,
        staffTop +
            StaffRhythm.notePosition(head.note) * 5.0 +
            head.verticalOffset,
      );
      final distance = (local - center).distance;
      if (distance < nearest) {
        nearest = distance;
        tick = head.position.approximateTicks.round();
      }
    }
    return tick?.clamp(0, measure.lengthTicks - 1) ??
        snappedMeasureTickForX(measureId, point.dx, grid);
  }

  double _cursorXBeforeNote(int measureIndex, int localTick, double onsetX) {
    final Measure measure = pattern.measures[measureIndex];
    final List<DrumNote> notesAtTick = measure.notes
        .where((note) => note.tick == localTick)
        .toList();
    if (notesAtTick.isEmpty) return onsetX;

    double leftmostHeadEdge = double.infinity;
    for (final int voice in voices) {
      final List<DrumNote> voiceNotes = notesAtTick
          .where(
            (note) =>
                voicing.voiceOf(DrumKit.requireById(note.instrumentId)) ==
                voice,
          )
          .toList();
      if (voiceNotes.isEmpty) continue;
      final Map<String, double> offsets = _offsetsForMeasure(measure);
      for (final DrumNote note in voiceNotes) {
        final DrumInstrument instrument = DrumKit.requireById(
          note.instrumentId,
        );
        final double halfWidth = instrument.glyph == NoteheadGlyph.cross
            ? 8.5
            : 7.5;
        leftmostHeadEdge = math.min(
          leftmostHeadEdge,
          onsetX + (offsets[note.id] ?? 0) - halfWidth,
        );
      }
    }
    // Leave the cursor just to the left of the visible notehead edge.
    return leftmostHeadEdge.isFinite ? leftmostHeadEdge - 2 : onsetX;
  }

  /// Converts a score pointer position to an absolute musical tick.
  double timelineTickForX(double screenX) {
    final double x = screenX / scale;
    var measureStartTick = 0.0;
    var left = 60.0;
    double nearestTick = 0;
    double nearestDistance = double.infinity;
    for (var index = 0; index < pattern.measureCount; index++) {
      final m = pattern.measures[index];
      final double bar = barWidth(index);
      final double start = left + measureLayout(index).startInset;
      final double usable = measureLayout(index).usable;
      for (final note in m.notes) {
        final double noteX =
            start +
            note.musicalPosition.approximateTicks / m.lengthTicks * usable;
        final double distance = (x - noteX).abs();
        if (distance < nearestDistance) {
          nearestDistance = distance;
          nearestTick =
              measureStartTick + note.musicalPosition.approximateTicks;
        }
      }
      final double projectedX = x.clamp(start, left + bar - 18).toDouble();
      final double projectedDistance = (x - projectedX).abs();
      if (projectedDistance < nearestDistance) {
        nearestDistance = projectedDistance;
        nearestTick =
            measureStartTick +
            ((projectedX - start) / usable * m.lengthTicks)
                .clamp(0.0, m.lengthTicks.toDouble())
                .toDouble();
      }
      measureStartTick += m.lengthTicks;
      left += bar;
    }
    return nearestTick;
  }

  /// Maps a marquee pointer coordinate directly to the continuous score
  /// timeline without snapping it to a note onset.
  double continuousTimelineTickForX(double screenX) {
    final double x = screenX / scale;
    var measureStartTick = 0.0;
    var left = 60.0;
    double nearestTick = 0;
    double nearestDistance = double.infinity;
    for (var index = 0; index < pattern.measureCount; index++) {
      final measure = pattern.measures[index];
      final double bar = barWidth(index);
      final double start = left + measureLayout(index).startInset;
      final double end = left + bar - 18;
      final double projectedX = x.clamp(start, end).toDouble();
      final double distance = (x - projectedX).abs();
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestTick =
            measureStartTick +
            ((projectedX - start) / (end - start) * measure.lengthTicks)
                .clamp(0.0, measure.lengthTicks.toDouble())
                .toDouble();
      }
      measureStartTick += measure.lengthTicks;
      left += bar;
    }
    return nearestTick;
  }

  Rect? rangeSelectionRectForTimeline(TimelineRangeSelection? range) {
    if (range == null) return null;
    final double firstX = xForTimelineTick(range.startTick);
    final double lastX = xForTimelineTick(range.endTick);
    final double left = math.min(firstX, lastX);
    final double right = math.max(firstX, lastX);
    return Rect.fromLTRB(
      left,
      2,
      right > left ? right : left + 1,
      renderedHeight - 26,
    );
  }

  bool isInsideRangeSelection(Offset point, TimelineRangeSelection? range) {
    final Rect? marquee = rangeSelectionRectForTimeline(range);
    if (marquee == null) return false;
    final RRect shape = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        marquee.left - 14,
        marquee.top,
        marquee.right + 40,
        marquee.bottom,
      ),
      const Radius.circular(11),
    );
    return shape.contains(point);
  }

  Set<NoteSelection> notesInRect(Rect screenRect) {
    final Rect rect = Rect.fromLTRB(
      screenRect.left / scale,
      screenRect.top / scale,
      screenRect.right / scale,
      screenRect.bottom / scale,
    );
    final Set<NoteSelection> found = <NoteSelection>{};
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final m = pattern.measures[i];
      final w = barWidth(i);
      if (rect.right < left || rect.left > left + w) {
        left += w;
        continue;
      }
      for (final head in _headsForMeasure(m)) {
        final n = head.note;
        final headOffset = head.offset;
        final Offset center = Offset(
          left +
              measureLayout(i).x(head.position.approximateTicks) +
              headOffset,
          staffTop + StaffRhythm.notePosition(n) * 5.0 + head.verticalOffset,
        );
        if (rect.contains(center)) {
          found.add(NoteSelection(measureId: m.id, noteId: n.id));
        }
      }
      left += w;
    }
    return found;
  }

  /// Tight screen-space bounds around selected noteheads in this score system.
  Rect? boundsForNotes(Set<NoteSelection> selected) {
    if (selected.isEmpty) return null;
    var left = 60.0;
    Rect? bounds;
    for (var i = 0; i < pattern.measureCount; i++) {
      final Measure measure = pattern.measures[i];
      final double width = barWidth(i);
      for (final head in _headsForMeasure(measure)) {
        final note = head.note;
        if (!selected.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final headOffset = head.offset;
        final Offset center = Offset(
          (left +
                  measureLayout(i).x(head.position.approximateTicks) +
                  headOffset) *
              scale,
          (staffTop +
                  StaffRhythm.notePosition(note) * 5.0 +
                  head.verticalOffset) *
              scale,
        );
        final Rect headBounds = Rect.fromCenter(
          center: center,
          width: 16 * scale,
          height: 13 * scale,
        );
        bounds = bounds == null
            ? headBounds
            : bounds.expandToInclude(headBounds);
      }
      left += width;
    }
    return bounds?.inflate(8);
  }

  /// Only the pinned overlay expands vertically. Hit testing keeps its narrow band.
  Rect? pinnedSheetSelectionRect(
    Set<NoteSelection> selected, {
    TimelineRangeSelection? range,
  }) {
    final rect =
        rangeSelectionRectForTimeline(range) ?? boundsForNotes(selected);
    if (rect == null) return null;
    var left = 60.0, tick = 0;
    double? firstEdge, lastEdge;
    for (var i = 0; i < pattern.measureCount; i++) {
      final bar = pattern.measures[i];
      final touched = range != null
          ? range.startTick < tick + bar.lengthTicks && range.endTick > tick
          : selected.any((n) => n.measureId == bar.id);
      if (touched) {
        firstEdge ??= (left - 8) * scale;
        lastEdge = (left + barWidth(i) - 8) * scale;
      }
      tick += bar.lengthTicks;
      left += barWidth(i);
    }
    return Rect.fromLTRB(
      math.max(rect.left, firstEdge ?? rect.left),
      2,
      math.min(rect.right, lastEdge ?? rect.right),
      renderedHeight - 26,
    );
  }

  Rect? _rangeRectForTimeline() {
    return rangeSelectionRectForTimeline(selectionRange);
  }

  /// Returns the measure under a score tap, including empty rhythmic space.
  String? measureAt(Offset point) {
    final x = point.dx / scale;
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final right = left + barWidth(i);
      if (x >= left && x < right) return pattern.measures[i].id;
      left = right;
    }
    return null;
  }

  /// Hit-tests a measure only across the vertical footprint of the score
  /// notation. The surrounding empty system area is intentionally not a
  /// measure target.
  String? measureAtStaff(Offset point) {
    if (!isWithinMeasureHitBand(point)) return null;
    return measureAt(point);
  }

  bool isWithinMeasureHitBand(Offset point) {
    final double y = point.dy / scale;
    // Keep selection close to the notation. Include the measure number,
    // cymbal heads above the staff, and low-drum heads below it, while leaving
    // the large blank margins of each system available for deselection.
    final double hitTop = staffTop - 28;
    final double hitBottom = staffTop + 62;
    return y >= hitTop && y <= hitBottom;
  }

  /// Marquee measure selection should only be triggered by the five-line staff
  /// itself, not the wider click target used for ordinary measure selection.
  bool isWithinStaffLineBand(Offset point) {
    final double y = point.dy / scale;
    return y >= staffTop && y <= staffTop + 40;
  }

  /// Hit-tests the compact measure number label independently from the full
  /// measure body, so its hover affordance only appears when the label itself
  /// is targeted.
  String? measureNumberAt(Offset point) {
    point = point / scale;
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final Rect labelBounds = Rect.fromCenter(
        center: Offset(left - 5, staffTop - 12),
        width: 24,
        height: 20,
      );
      if (labelBounds.contains(point)) return pattern.measures[i].id;
      left += barWidth(i);
    }
    return null;
  }

  /// Hit-test visible meter glyphs; unchanged meters intentionally have no target.
  String? timeSignatureMeasureAt(Offset point) {
    point = point / scale;
    var left = 60.0;
    for (var i = 0; i < pattern.measureCount; i++) {
      final measure = pattern.measures[i];
      final bool visible =
          i == 0 ||
          measure.timeSignature != pattern.measures[i - 1].timeSignature;
      if (visible &&
          _timeSignatureBounds(left, measure.timeSignature).contains(point)) {
        return measure.id;
      }
      left += barWidth(i);
    }
    return null;
  }

  Rect _timeSignatureBounds(double left, TimeSignature signature) {
    final digits = math.max(
      signature.numerator.toString().length,
      signature.denominator.toString().length,
    );
    final width = math.max(34.0, digits * 22.0 + 8);
    return Rect.fromCenter(
      center: Offset(left + 13, staffTop + 20),
      width: width,
      height: 58,
    );
  }

  /// Рисует текст центрированно; music выбирает Bravura для SMuFL-пауз.
  void text(
    Canvas c,
    String s,
    double x,
    double y, {
    double size = 12,
    bool music = false,
    bool alignLeft = false,
    bool glow = false,
    Color? color,
  }) {
    final Color foreground = color ?? palette.textPrimary;
    final p = TextPainter(
      text: TextSpan(
        text: s,
        style: music
            ? TextStyle(
                fontFamily: 'Bravura',
                fontSize: size,
                color: foreground,
                shadows: glow
                    ? [
                        Shadow(
                          color: foreground.withValues(alpha: .28),
                          blurRadius: size * .16,
                        ),
                        Shadow(
                          color: foreground.withValues(alpha: .32),
                          blurRadius: size * .07,
                        ),
                      ]
                    : null,
              )
            : StudioTypography.figure(palette, size: size, color: foreground),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(c, Offset(alignLeft ? x : x - p.width / 2, y - p.height / 2));
  }

  @override
  /// Рисует оба голоса из StaffRhythm, затем тактовые черты и курсор. Музыкальное состояние не изменяет.
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    final Rect? marquee = selectionRect ?? _rangeRectForTimeline();
    if (marquee != null && !marquee.isEmpty) {
      final double leftInset = !sheetSelectionStyle && selectionRect == null
          ? 14
          : 0;
      final double rightInset = !sheetSelectionStyle && selectionRect == null
          ? 40
          : 0;
      final Rect scaledRect = Rect.fromLTRB(
        (marquee.left / scale - leftInset / scale).clamp(
          sheetSelectionStyle ? 52.0 : double.negativeInfinity,
          double.infinity,
        ),
        sheetSelectionStyle ? 2 / scale : marquee.top / scale,
        (marquee.right / scale + rightInset / scale).clamp(
          double.negativeInfinity,
          sheetSelectionStyle ? layoutWidth - 20 : double.infinity,
        ),
        sheetSelectionStyle
            ? (renderedHeight - 26) / scale
            : marquee.bottom / scale,
      );
      final RRect selection = RRect.fromRectAndRadius(
        scaledRect,
        Radius.circular(11 / scale),
      );
      canvas.save();
      if (sheetSelectionStyle) canvas.clipRect(scaledRect);
      canvas.drawRRect(
        selection,
        Paint()..color = palette.textPrimary.withValues(alpha: .11),
      );
      canvas.drawRRect(
        selection,
        Paint()
          ..color = palette.textPrimary.withValues(alpha: .15)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / scale,
      );
      canvas.restore();
    }
    final ink = Paint()
      ..color = palette.textPrimary
      ..strokeWidth = 1.1;
    final line = Paint()
      ..color = palette.gridPrimary
      ..strokeWidth = .7;
    final top = staffTop;
    final double staffLineWidth = 1 / (scale * devicePixelRatio);
    for (var i = 0; i < 5; i++) {
      final double y = _snapStaffStrokeCoordinate(top + i * 10, staffLineWidth);
      final double firstMeasureStart = _snapStaffCoordinate(60);
      canvas.drawLine(
        Offset(_snapStaffCoordinate(16), y),
        Offset(firstMeasureStart, y),
        Paint()
          ..color = palette.gridPrimary
          ..strokeWidth = staffLineWidth,
      );
      double measureLeft = 60;
      for (
        var measureIndex = 0;
        measureIndex < pattern.measureCount;
        measureIndex++
      ) {
        final Measure measure = pattern.measures[measureIndex];
        final double segmentEnd = measureLeft + barWidth(measureIndex);
        final bool highlighted =
            measure.id == highlightedMeasureId ||
            highlightedMeasureIds.contains(measure.id);
        canvas.drawLine(
          Offset(_snapStaffCoordinate(measureLeft), y),
          Offset(_snapStaffCoordinate(segmentEnd), y),
          Paint()
            ..color = highlighted
                ? Color.lerp(palette.gridPrimary, palette.textPrimary, .34)!
                : palette.gridPrimary
            ..strokeWidth = staffLineWidth,
        );
        measureLeft = segmentEnd;
      }
      canvas.drawLine(
        Offset(_snapStaffCoordinate(measureLeft), y),
        Offset(_snapStaffCoordinate(layoutWidth - 8), y),
        Paint()
          ..color = palette.gridPrimary
          ..strokeWidth = staffLineWidth,
      );
    }
    // Neutral percussion clef: two vertical bars spanning the middle lines.
    canvas.drawRect(Rect.fromLTWH(26, staffTop + 10, 4, 20), ink);
    canvas.drawRect(Rect.fromLTWH(35, staffTop + 10, 4, 20), ink);
    var left = 60.0;
    var absolute = 0;
    for (var index = 0; index < pattern.measureCount; index++) {
      final m = pattern.measures[index];
      final w = barWidth(index);
      final start = left + measureLayout(index).startInset;
      final usable = measureLayout(index).usable;
      double x(num tick) => start + tick / m.lengthTicks * usable;
      final String? sectionName = m.sectionName;
      final bool startsSection =
          sectionName != null &&
          (index == 0
              ? !firstMeasureContinuesSection
              : pattern.measures[index - 1].sectionName != sectionName);
      if (showHeaderAnnotations && startsSection) {
        text(
          canvas,
          sectionName.toUpperCase(),
          left + 12,
          7,
          alignLeft: true,
          size: 9,
          color: palette.textSecondary,
        );
      }
      if (showHeaderAnnotations && m.notation.tripletFeel != null) {
        text(
          canvas,
          m.notation.tripletFeel!.label,
          left + w - 85,
          7,
          size: 9,
          color: palette.textSecondary,
        );
      }
      text(
        canvas,
        '${measureNumberOffset + index + 1}',
        left - 5,
        staffTop - 12,
        color: m.id == hoveredMeasureId ? Colors.white : palette.textSecondary,
      );
      final bool showTimeSignature =
          index == 0 ||
          m.timeSignature != pattern.measures[index - 1].timeSignature;
      final restExclusions = <Rect>[];
      if (showHeaderAnnotations && showTempoMarks) {
        for (final TempoMark mark in pattern.tempoMarks) {
          if (mark.tick == 0 && !showTempoAtStart) continue;
          if (mark.tick < absolute || mark.tick >= absolute + m.lengthTicks) {
            continue;
          }
          final int localTick = mark.tick - absolute;
          double markerX = localTick == 0 ? left + 12 : x(localTick);
          final String noteGlyph = String.fromCharCode(0xE1D5);
          final TextPainter noteMeasure = TextPainter(
            text: TextSpan(
              text: noteGlyph,
              style: const TextStyle(fontFamily: 'Bravura', fontSize: 24),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final TextPainter equals = TextPainter(
            text: TextSpan(
              text: '=',
              style: StudioTypography.figure(
                palette,
                size: 14,
                color: palette.textPrimary,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final TextPainter bpmDigits = TextPainter(
            text: TextSpan(
              text: StaffGlyphs.meter(mark.bpm),
              style: TextStyle(
                fontFamily: 'Bravura',
                fontSize: 22,
                color: palette.textPrimary,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          const double labelGap = 5;
          final labelRight =
              noteMeasure.width / 2 +
              labelGap * 2 +
              equals.width +
              bpmDigits.width;
          // A sparse opening tuplet can occupy the tempo label's usual row.
          // Keep both complete marks legible by using the available left margin.
          for (final lane in StaffRhythm.plan(
            m,
            voicing,
          ).voices.where((v) => v.defaultUp)) {
            for (final group in lane.tuplets) {
              final bracketLeft = x(group.start.approximateTicks) - 7;
              final bracketRight =
                  x((group.end - group.unit).approximateTicks) + 7;
              if (markerX + labelRight + 4 > bracketLeft &&
                  markerX - noteMeasure.width / 2 - 4 < bracketRight) {
                markerX = bracketLeft - 8 - labelRight;
              }
            }
          }
          StaffGlyphs.drawCentered(
            canvas,
            noteGlyph,
            Offset(markerX, 33),
            palette.textPrimary,
            size: 24,
          );
          final double equalsLeft = markerX + noteMeasure.width / 2 + labelGap;
          restExclusions.add(
            Rect.fromLTRB(
              markerX - noteMeasure.width / 2 - 4,
              10,
              equalsLeft + equals.width + labelGap + bpmDigits.width + 4,
              44,
            ),
          );
          equals.paint(canvas, Offset(equalsLeft, 28 - equals.height / 2));
          bpmDigits.paint(
            canvas,
            Offset(
              equalsLeft + equals.width + labelGap,
              28 - bpmDigits.height / 2,
            ),
          );
          noteMeasure.dispose();
          equals.dispose();
          bpmDigits.dispose();
        }
      }
      if (showTimeSignature) {
        StaffGlyphs.draw(
          canvas,
          StaffGlyphs.meter(m.timeSignature.numerator),
          Offset(left + 13, staffTop + 10),
          palette.textPrimary,
          glow: hoveredTimeSignatureMeasureId == m.id,
        );
        StaffGlyphs.draw(
          canvas,
          StaffGlyphs.meter(m.timeSignature.denominator),
          Offset(left + 13, 118),
          palette.textPrimary,
          glow: hoveredTimeSignatureMeasureId == m.id,
        );
      }
      if (insertionCursorTick != null &&
          insertionCursorTick! >= absolute &&
          insertionCursorTick! < absolute + m.lengthTicks) {
        final int localTick = insertionCursorTick! - absolute;
        final double xx = _cursorXBeforeNote(index, localTick, x(localTick));
        final Offset start = Offset(xx, 38);
        final Offset end = Offset(xx, 185);
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = palette.textPrimary.withValues(alpha: .32)
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = palette.textPrimary
            ..strokeWidth = 1
            ..strokeCap = StrokeCap.round,
        );
      }
      final notationPlan = _notationPlanFor(index, m);
      final List<NotationTuplet> measureTuplets = notationPlan.voices
          .expand((voice) => voice.tuplets)
          .toList(growable: false);
      final restPositions = _restLayouts.putIfAbsent(
        index,
        () => StaffRestLayout.positions(
          notationPlan,
          x,
          exclusions: restExclusions,
          staffTop: staffTop,
        ),
      );
      for (final notationVoice in notationPlan.voices) {
        final tokens = notationVoice.tokens;
        final beamLinks = notationVoice.beams;
        final stemDirections = notationVoice.directions;
        for (var ti = 0; ti < tokens.length; ti++) {
          final t = tokens[ti];
          if (t.isSpacer) continue;
          final up = stemDirections[ti];
          final stemEnd = StaffOrnamentLayout.stemEnd(
            notationVoice,
            ti,
            staffTop,
            up: up,
          );
          // Staff note anchors can land between raster pixels after the
          // painter's 1.2x scale. Snap the complete rhythmic column once so
          // noteheads, stems and beams stay aligned at high zoom as well.
          final xx = _snapStaffCoordinate(
            x(t.positionTicks) + notationVoice.engravingOffset,
          );
          if (t.isRest) {
            final glyph = StaffRestLayout.glyphForDuration(t.baseDuration);
            final Offset restOrigin =
                restPositions[t] ??
                Offset(xx, (up ? 77 : 143) + paddingFor(pattern));
            final bool restHovered =
                hoveredRestId != null &&
                t.restSourceIds.contains(hoveredRestId);
            final bool restSelected = t.restSourceIds.isNotEmpty
                ? t.restSourceIds.any(
                        (String id) => selectedRestKeys.contains('${m.id}|$id'),
                      ) ||
                      t.automaticRestKeys.any(
                        (String key) =>
                            selectedRestKeys.contains('${m.id}|auto:$key'),
                      )
                : t.automaticRestKeys.isEmpty
                ? selectedRestKeys.contains(
                    '${m.id}|auto:${NotationSettings.autoRestKey(notationVoice.profileVoice, t.position, t.length)}',
                  )
                : t.automaticRestKeys.any(
                    (String key) =>
                        selectedRestKeys.contains('${m.id}|auto:$key'),
                  );
            StaffGlyphs.draw(
              canvas,
              glyph,
              restOrigin,
              palette.textPrimary,
              size: 31,
              glow: restHovered || restSelected,
            );
            if (t.dotted) {
              canvas.drawCircle(restOrigin + const Offset(11, -1), 1.6, ink);
            }
          } else {
            final headOffsets = _headOffsets(t.notes, stemsUp: up);
            for (final n in t.notes) {
              final instrument = DrumKit.requireById(n.instrumentId);
              final articulation = n.canDisplayArticulation(instrument)
                  ? n.articulation
                  : NoteArticulation.normal;
              final yy = _snapStaffCoordinate(
                top + StaffRhythm.notePosition(n) * 5,
              );
              final headX = _snapStaffCoordinate(
                xx +
                    (headOffsets[n.id] ?? 0) +
                    (notePositionOffsets[n.id] ?? 0) +
                    _headStemwardOffset(instrument, n.technique, up) +
                    _filledHeadStemwardNudge(
                      instrument,
                      t.baseDuration,
                      n.technique,
                      up,
                    ),
              );
              final double noteY = yy + _cowbellHeadOffsetY(instrument);
              if (yy <= top - 10 || yy >= top + 50) {
                for (
                  var ledger = yy < top ? top - 10 : top + 50;
                  yy < top ? ledger >= yy : ledger <= yy;
                  ledger += yy < top ? -10 : 10
                ) {
                  canvas.drawLine(
                    Offset(headX - 8, ledger),
                    Offset(headX + 8, ledger),
                    line,
                  );
                }
              }
              StaffGlyphs.head(
                canvas,
                Offset(headX, noteY),
                instrument,
                t.baseDuration,
                n.musicalPosition.approximateTicks == t.positionTicks &&
                        articulation != NoteArticulation.accent
                    ? articulation
                    : NoteArticulation.normal,
                palette.textPrimary,
                technique: n.technique,
                selected:
                    _isNoteSelected(m.id, n.id) ||
                    notePreview?.existingNoteId == n.id,
              );
              if (!t.isContinuation && n.sticking != null) {
                final sticking = n.sticking!;
                text(
                  canvas,
                  sticking.label,
                  headX,
                  12,
                  size: 12,
                  color: Color.lerp(
                    palette.textPrimary,
                    palette.textSecondary,
                    .28,
                  ),
                );
              }
              final GraceGroup? graceGroup = t.isContinuation
                  ? null
                  : n.graceGroup;
              if (graceGroup != null) {
                final graceStemUp = StaffOrnamentLayout.graceStemsUp(
                  graceGroup,
                );
                for (
                  var graceIndex = 0;
                  graceIndex < graceGroup.hits.length;
                  graceIndex++
                ) {
                  final GraceHit grace = graceGroup.hits[graceIndex];
                  final DrumInstrument graceInstrument = DrumKit.requireById(
                    grace.instrumentId,
                  );
                  final double graceLead =
                      graceGroup.kind == GraceGroupKind.drag
                      ? StaffMeasureLayout.dragGraceLead
                      : StaffMeasureLayout.graceLead;
                  final double graceX = StaffMeasureLayout.graceX(
                    headX,
                    graceIndex,
                    lead: graceLead,
                  );
                  final double graceY =
                      top + StaffRhythm.position(grace.instrumentId) * 5;
                  if (grace.sticking != null) {
                    text(
                      canvas,
                      grace.sticking!.label.toLowerCase(),
                      graceX,
                      12,
                      size: 9,
                      color: palette.textSecondary,
                    );
                  }
                  final double graceHeadX = _snapStaffCoordinate(
                    graceX +
                        _headStemwardOffset(
                          graceInstrument,
                          grace.technique,
                          graceStemUp,
                        ) +
                        _filledHeadStemwardNudge(
                          graceInstrument,
                          240,
                          grace.technique,
                          graceStemUp,
                        ),
                  );
                  StaffGlyphs.head(
                    canvas,
                    Offset(graceHeadX, graceY),
                    graceInstrument,
                    240,
                    NoteArticulation.normal,
                    palette.textPrimary,
                    technique: grace.technique,
                    size: graceGroup.kind == GraceGroupKind.drag
                        ? StaffOrnamentLayout.dragHeadSize
                        : 24,
                  );
                  // Drum flams use the conventional small, flagged grace
                  // note above the principal note, regardless of the voice
                  // direction used by the main rhythmic part.
                  final double graceStemX =
                      graceHeadX +
                      (graceStemUp ? 1 : -1) *
                          (graceGroup.kind == GraceGroupKind.drag
                              ? StaffGlyphs.stemAttachmentX(
                                  graceInstrument,
                                  grace.technique,
                                  240,
                                  size: StaffOrnamentLayout.dragHeadSize,
                                )
                              : 3.2);
                  final double graceStemEnd =
                      graceGroup.kind == GraceGroupKind.drag
                      ? top +
                            graceGroup.hits
                                .map(
                                  (hit) =>
                                      StaffRhythm.position(hit.instrumentId) *
                                      5.0,
                                )
                                .reduce(graceStemUp ? math.min : math.max) +
                            (graceStemUp ? -1 : 1) *
                                StaffOrnamentLayout.dragStemHeight
                      : graceY - 23;
                  canvas.drawLine(
                    Offset(graceStemX, graceY),
                    Offset(graceStemX, graceStemEnd),
                    Paint()
                      ..color = palette.textPrimary
                      ..strokeWidth = 1.1,
                  );
                  if (graceGroup.kind != GraceGroupKind.drag) {
                    final double graceSlashY = graceY - 11.5;
                    canvas.drawLine(
                      Offset(graceStemX - 3, graceSlashY + 4),
                      Offset(graceStemX + 5, graceSlashY - 4),
                      Paint()
                        ..color = palette.textPrimary
                        ..strokeWidth = 1.5
                        ..strokeCap = StrokeCap.round,
                    );
                  }
                  if (graceGroup.kind == GraceGroupKind.drag) {
                    if (graceIndex > 0) {
                      final previous = graceGroup.hits[graceIndex - 1];
                      final previousInstrument = DrumKit.requireById(
                        previous.instrumentId,
                      );
                      final previousHeadX = _snapStaffCoordinate(
                        StaffMeasureLayout.graceX(
                              headX,
                              graceIndex - 1,
                              lead: graceLead,
                            ) +
                            _headStemwardOffset(
                              previousInstrument,
                              previous.technique,
                              graceStemUp,
                            ) +
                            _filledHeadStemwardNudge(
                              previousInstrument,
                              240,
                              previous.technique,
                              graceStemUp,
                            ),
                      );
                      final previousX =
                          previousHeadX +
                          (graceStemUp ? 1 : -1) *
                              StaffGlyphs.stemAttachmentX(
                                previousInstrument,
                                previous.technique,
                                240,
                                size: StaffOrnamentLayout.dragHeadSize,
                              );
                      for (final offset in [
                        0.0,
                        StaffOrnamentLayout.dragBeamSeparation,
                      ]) {
                        _drawSnappedBeam(
                          canvas,
                          graceStemX,
                          previousX,
                          graceStemEnd + (graceStemUp ? 1 : -1) * offset,
                          StaffOrnamentLayout.dragBeamThickness,
                        );
                      }
                    }
                  } else {
                    StaffGlyphs.flag(
                      canvas,
                      Offset(graceStemX, graceStemEnd),
                      1,
                      graceStemUp,
                      palette.textPrimary,
                      size: 25,
                    );
                  }
                }
              }
            }
            if (t.baseDuration >= 3840) {
              final rolled = t.notes.where((n) => n.roll != null).firstOrNull;
              if (rolled?.roll case final RollSpec roll) {
                final yy = staffTop + StaffRhythm.notePosition(rolled!) * 5;
                if (roll.kind == RollKind.buzz) {
                  StaffGlyphs.drawCentered(
                    canvas,
                    '\uE22A',
                    Offset(xx + StaffGlyphs.buzzRollCenteringOffset, yy - 28),
                    palette.textPrimary,
                  );
                }
                for (final points
                    in (roll.kind == RollKind.buzz
                        ? <List<Offset>>[]
                        : StaffOrnamentLayout.rollStrokes(
                            stemX: xx + (notePositionOffsets[rolled.id] ?? 0),
                            stemEnd: yy - 37,
                            stemsUp: true,
                            beamCount: 0,
                            strokeCount: roll.slashCountFor(
                              rolled.musicalDuration,
                            ),
                          ))) {
                  canvas.drawPath(
                    Path()..addPolygon(points, true),
                    Paint()..color = palette.textPrimary,
                  );
                }
              }
              continue;
            }
            final double stemWidth = _staffStrokeWidth(1.1);
            final DrumNote anchor = StaffGlyphs.stemAnchorNote(
              t.notes,
              headOffsets,
              stemsUp: up,
            );
            final DrumInstrument anchorInstrument = DrumKit.requireById(
              anchor.instrumentId,
            );
            final int headDuration = t.baseDuration;
            final stemX = _snapStaffStrokeCoordinate(
              xx +
                  (headOffsets[anchor.id] ?? 0) +
                  (notePositionOffsets[anchor.id] ?? 0) +
                  _headStemwardOffset(anchorInstrument, anchor.technique, up) +
                  (up ? 1 : -1) *
                      StaffGlyphs.stemAttachmentX(
                        anchorInstrument,
                        anchor.technique,
                        headDuration,
                      ),
              1.1,
            );
            final double snappedStemEnd = _snapStaffCoordinate(stemEnd);
            {
              final double stemStart = _snapStaffCoordinate(
                top +
                    StaffRhythm.notePosition(anchor) * 5 +
                    _cowbellHeadOffsetY(anchorInstrument) +
                    StaffGlyphs.stemAttachmentOffset(
                      anchorInstrument,
                      anchor.technique,
                      stemsUp: up,
                    ),
              );
              canvas.drawLine(
                Offset(stemX, stemStart),
                Offset(stemX, snappedStemEnd),
                Paint()
                  ..color = palette.textPrimary
                  ..strokeWidth = stemWidth
                  ..strokeCap = StrokeCap.butt,
              );
            }
            final DrumNote? rolledNote = t.notes
                .where((DrumNote note) => note.roll != null)
                .firstOrNull;
            if (rolledNote?.roll case final RollSpec roll) {
              if (roll.kind == RollKind.buzz) {
                StaffGlyphs.drawCentered(
                  canvas,
                  '\uE22A',
                  Offset(
                    stemX + StaffGlyphs.buzzRollCenteringOffset,
                    stemEnd + (up ? 20 : -20),
                  ),
                  palette.textPrimary,
                );
              }
              for (final points
                  in (roll.kind == RollKind.buzz
                      ? <List<Offset>>[]
                      : StaffOrnamentLayout.rollStrokes(
                          stemX: stemX,
                          stemEnd: stemEnd,
                          stemsUp: up,
                          beamCount: t.beams,
                          strokeCount: roll.slashCountFor(
                            rolledNote!.musicalDuration,
                          ),
                        ))) {
                canvas.drawPath(
                  Path()..addPolygon(points, true),
                  Paint()..color = palette.textPrimary,
                );
              }
            }
            final next = ti + 1 < tokens.length ? tokens[ti + 1] : null;
            if (t.tieToNext && next != null) {
              for (final note in t.notes) {
                if (!next.sourceIds.contains(note.id)) continue;
                final y =
                    top + StaffRhythm.notePosition(note) * 5 + (up ? 7 : -7);
                final endX = x(next.positionTicks) - 5;
                final path = Path()
                  ..moveTo(xx + 5, y)
                  ..quadraticBezierTo(
                    (xx + endX) / 2,
                    y + (up ? 9 : -9),
                    endX,
                    y,
                  );
                canvas.drawPath(
                  path,
                  Paint()
                    ..color = palette.textPrimary
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 1.1,
                );
              }
            }
            final int forwardBeams = beamLinks[ti].forward;
            final int backwardBeams = beamLinks[ti].backward;
            final bool hasAnyBeamLink = forwardBeams > 0 || backwardBeams > 0;
            final NotationTuplet? enclosingTuplet = t.tupletId == null
                ? measureTuplets
                      .where(
                        (group) =>
                            t.notes.isNotEmpty &&
                            t.position.compareTo(group.start) >= 0 &&
                            t.position.compareTo(group.end) < 0 &&
                            t.beams >
                                switch (group.baseDuration) {
                                  >= 960 => 0,
                                  >= 480 => 1,
                                  >= 240 => 2,
                                  >= 120 => 3,
                                  _ => 4,
                                },
                      )
                      .firstOrNull
                : measureTuplets
                      .where((group) => group.id == t.tupletId)
                      .firstOrNull;
            final int tupletBeamCount = enclosingTuplet == null
                ? 0
                : switch (enclosingTuplet.baseDuration) {
                    >= 960 => 0,
                    >= 480 => 1,
                    >= 240 => 2,
                    >= 120 => 3,
                    _ => 4,
                  };
            final bool hasExtraTupletBeam =
                enclosingTuplet != null && t.beams > tupletBeamCount;
            final bool tupletBeamContinues =
                hasExtraTupletBeam &&
                notationPlan.voices.any((candidateVoice) {
                  final bool hasSameGroup = candidateVoice.tuplets.any(
                    (group) =>
                        group.start == enclosingTuplet.start &&
                        group.end == enclosingTuplet.end &&
                        group.baseDuration == enclosingTuplet.baseDuration &&
                        group.actualCount == enclosingTuplet.actualCount &&
                        group.normalCount == enclosingTuplet.normalCount,
                  );
                  return hasSameGroup &&
                      candidateVoice.tokens.any(
                        (candidate) =>
                            candidate.notes.isNotEmpty &&
                            candidate.position.compareTo(
                                  enclosingTuplet.start,
                                ) >=
                                0 &&
                            candidate.position.compareTo(enclosingTuplet.end) <
                                0 &&
                            candidate.beams >= tupletBeamCount,
                      );
                });
            final double beamWidth = _staffStrokeWidth(
              StaffGlyphs.beamThickness,
            );
            for (var b = 0; b < t.beams; b++) {
              final yy = _snapStaffStrokeCoordinate(
                stemEnd + (up ? 1 : -1) * b * StaffGlyphs.beamSeparation,
                beamWidth,
              );
              if (b < forwardBeams) {
                final nextToken = next!;
                final nextHeadOffsets = _headOffsets(
                  nextToken.notes,
                  stemsUp: up,
                );
                final DrumNote nextAnchor = StaffGlyphs.stemAnchorNote(
                  nextToken.notes,
                  nextHeadOffsets,
                  stemsUp: up,
                );
                final DrumInstrument nextInstrument = DrumKit.requireById(
                  nextAnchor.instrumentId,
                );
                final double nextStemX = _snapStaffStrokeCoordinate(
                  _snapStaffCoordinate(
                        x(nextToken.positionTicks) +
                            notationVoice.engravingOffset,
                      ) +
                      (nextHeadOffsets[nextAnchor.id] ?? 0) +
                      (notePositionOffsets[nextAnchor.id] ?? 0) +
                      _headStemwardOffset(
                        nextInstrument,
                        nextAnchor.technique,
                        up,
                      ) +
                      (up ? 1 : -1) *
                          StaffGlyphs.stemAttachmentX(
                            nextInstrument,
                            nextAnchor.technique,
                            nextToken.baseDuration,
                          ),
                  1.1,
                );
                _drawSnappedBeam(canvas, stemX, nextStemX, yy, beamWidth);
              } else if (hasExtraTupletBeam &&
                  hasAnyBeamLink &&
                  b >= tupletBeamCount &&
                  b >= backwardBeams) {
                final int? direction = t.tupletId == enclosingTuplet.id
                    ? StaffRhythm.beamletDirection(
                        tokens,
                        beamLinks,
                        ti,
                        beamLevel: b,
                      )
                    : t.position.compareTo(
                            enclosingTuplet.start +
                                (enclosingTuplet.end - enclosingTuplet.start)
                                    .dividedBy(2),
                          ) <=
                          0
                    ? 1
                    : -1;
                if (direction == null) continue;
                _drawSnappedBeam(
                  canvas,
                  stemX,
                  stemX + direction * 9,
                  yy,
                  beamWidth,
                );
              } else if (b >= backwardBeams) {
                if (forwardBeams > 0 || backwardBeams > 0) {
                  final direction = StaffRhythm.beamletDirection(
                    tokens,
                    beamLinks,
                    ti,
                  );
                  if (direction == null) continue;
                  _drawSnappedBeam(
                    canvas,
                    stemX,
                    stemX + direction * 9,
                    yy,
                    beamWidth,
                  );
                } else {
                  if (b == 0 && (!tupletBeamContinues || !hasAnyBeamLink)) {
                    StaffGlyphs.flag(
                      canvas,
                      Offset(stemX, stemEnd),
                      t.beams,
                      up,
                      palette.textPrimary,
                    );
                  }
                }
              }
            }
          }
          if (t.dotted) {
            if (t.isRest) {
              final restOrigin =
                  restPositions[t] ??
                  Offset(xx, (up ? 77 : 143) + paddingFor(pattern));
              canvas.drawCircle(restOrigin + const Offset(11, -1), 1.6, ink);
            } else {
              final headOffsets = _headOffsets(t.notes, stemsUp: up);
              for (final note in t.notes) {
                final int position = StaffRhythm.notePosition(note);
                final double y = top + position * 5 - (position.isEven ? 5 : 0);
                final DrumInstrument instrument = DrumKit.requireById(
                  note.instrumentId,
                );
                final NoteArticulation articulation =
                    note.canDisplayArticulation(instrument)
                    ? note.articulation
                    : NoteArticulation.normal;
                final double dotOffset = articulation == NoteArticulation.ghost
                    ? StaffGlyphs.ghostDottedNoteOffset(
                        instrument,
                        t.baseDuration,
                        note.technique,
                      )
                    : 11;
                canvas.drawCircle(
                  Offset(
                    xx +
                        (headOffsets[note.id] ?? 0) +
                        (notePositionOffsets[note.id] ?? 0) +
                        _headStemwardOffset(instrument, note.technique, up) +
                        _filledHeadStemwardNudge(
                          instrument,
                          t.baseDuration,
                          note.technique,
                          up,
                        ) +
                        dotOffset,
                    y,
                  ),
                  1.6,
                  ink,
                );
              }
            }
          }
        }
        final bracketPositions = TupletBracketLayout.positions(
          notationPlan,
          staffTop: staffTop,
        );
        for (final group in notationVoice.tuplets) {
          final bracket = bracketPositions[group]!;
          if (!bracket.visible) continue;
          final first = x(bracket.start.approximateTicks);
          final last = x(bracket.end.approximateTicks);
          _drawTripletBracket(
            canvas,
            first,
            last,
            group.actualCount,
            notationVoice.tupletUp(group),
            palette,
            centerX: (first + last) / 2,
            bracketY: bracketPositions[group]!.y,
          );
        }
      }
      final NotationPlan measurePlan = StaffRhythm.plan(m, voicing);
      for (final accent in measurePlan.accents) {
        final accentY = top - 53;
        final accentX = x(accent.position.approximateTicks);
        final marcato = accent.marcato;
        canvas.drawPath(
          marcato
              ? (Path()
                  ..moveTo(accentX - 5, accentY + 3)
                  ..lineTo(accentX, accentY - 3)
                  ..lineTo(accentX + 5, accentY + 3))
              : (Path()
                  ..moveTo(accentX - 5, accentY - 3)
                  ..lineTo(accentX + 5, accentY)
                  ..lineTo(accentX - 5, accentY + 3)),
          Paint()
            ..color = palette.textPrimary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );
      }
      final Map<String, double> headOffsets = _offsetsForMeasure(m);
      final Map<String, int> writtenDurations = <String, int>{
        for (final voice in measurePlan.voices)
          for (
            var tokenIndex = 0;
            tokenIndex < voice.tokens.length;
            tokenIndex++
          )
            for (final note in voice.tokens[tokenIndex].notes)
              note.id: voice.tokens[tokenIndex].baseDuration,
      };
      final Map<String, bool> headDirections = <String, bool>{
        for (final voice in measurePlan.voices)
          for (
            var tokenIndex = 0;
            tokenIndex < voice.tokens.length;
            tokenIndex++
          )
            for (final note in voice.tokens[tokenIndex].notes)
              note.id: voice.directions[tokenIndex],
      };
      for (final hairpin in measurePlan.hairpins) {
        const double hairpinOverhang = 2.0;
        final DynamicMark dynamicMark = hairpin.crescendo
            ? DynamicMark.crescendo
            : DynamicMark.diminuendo;
        final List<DrumNote> startNotes = m.notes
            .where(
              (note) =>
                  note.dynamicMark == dynamicMark &&
                  note.musicalPosition == hairpin.start,
            )
            .toList();
        final List<DrumNote> endNotes = m.notes
            .where(
              (note) =>
                  note.dynamicMark == dynamicMark &&
                  note.musicalPosition == hairpin.end,
            )
            .toList();
        double noteheadEdge(List<DrumNote> notes, {required bool leftEdge}) {
          if (notes.isEmpty) {
            return x((leftEdge ? hairpin.start : hairpin.end).approximateTicks);
          }
          final List<double> edges = notes
              .map((note) {
                final DrumInstrument instrument = DrumKit.requireById(
                  note.instrumentId,
                );
                final double center = _snapStaffCoordinate(
                  x(note.musicalPosition.approximateTicks) +
                      (headOffsets[note.id] ?? 0) +
                      (notePositionOffsets[note.id] ?? 0) +
                      _headStemwardOffset(
                        instrument,
                        note.technique,
                        headDirections[note.id] ?? true,
                      ) +
                      _filledHeadStemwardNudge(
                        instrument,
                        writtenDurations[note.id] ?? note.durationTicks,
                        note.technique,
                        headDirections[note.id] ?? true,
                      ),
                );
                final double halfWidth = StaffGlyphs.headHalfWidth(
                  instrument,
                  writtenDurations[note.id] ?? note.durationTicks,
                  note.technique,
                );
                return center + (leftEdge ? -halfWidth : halfWidth);
              })
              .toList(growable: false);
          return leftEdge ? edges.reduce(math.min) : edges.reduce(math.max);
        }

        final double startX =
            noteheadEdge(startNotes, leftEdge: true) - hairpinOverhang;
        final double endX =
            noteheadEdge(endNotes, leftEdge: false) + hairpinOverhang;
        if (endX - startX < 10) continue;
        // Keep the dynamic hairpin below downward stems and lower tuplet
        // brackets; drawing it near the staff edge made long stems cross it.
        const centerY = 124.0;
        const opening = 7.0;
        final startOpening = hairpin.crescendo ? 0.0 : opening;
        final endOpening = hairpin.crescendo ? opening : 0.0;
        canvas.drawLine(
          Offset(startX, top + centerY - startOpening),
          Offset(endX, top + centerY - endOpening),
          Paint()
            ..color = palette.textPrimary
            ..strokeWidth = 1.5,
        );
        canvas.drawLine(
          Offset(startX, top + centerY + startOpening),
          Offset(endX, top + centerY + endOpening),
          Paint()
            ..color = palette.textPrimary
            ..strokeWidth = 1.5,
        );
      }
      canvas.drawLine(
        Offset(left + w - 8, top),
        Offset(left + w - 8, top + 40),
        ink,
      );
      absolute += m.lengthTicks;
      left += w;
    }
    for (final curve in manualTieCurves) {
      canvas.drawPath(
        Path()
          ..moveTo(curve.start.dx, curve.start.dy)
          ..quadraticBezierTo(
            curve.control.dx,
            curve.control.dy,
            curve.end.dx,
            curve.end.dy,
          ),
        Paint()
          ..color = palette.textPrimary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    final StaffNotePreview? preview = notePreview;
    if (preview != null &&
        (preview.existingNoteId == null ||
            (preview.isRest && !preview.isRestTarget))) {
      final Color previewColor = palette.textPrimary.withValues(alpha: .24);
      if (preview.isRest) {
        final String glyph = switch (previewDurationTicks) {
          >= 3840 => '\uE4E3',
          >= 1920 => '\uE4E4',
          >= 960 => '\uE4E5',
          >= 480 => '\uE4E6',
          >= 240 => '\uE4E7',
          >= 120 => '\uE4E8',
          _ => '\uE4E9',
        };
        StaffGlyphs.draw(canvas, glyph, preview.center, previewColor, size: 31);
      } else {
        StaffGlyphs.head(
          canvas,
          preview.center,
          preview.instrument,
          NoteDuration.base(previewDurationTicks),
          NoteArticulation.normal,
          previewColor,
        );
      }
      if (NoteDuration.isDotted(previewDurationTicks)) {
        canvas.drawCircle(
          preview.center + const Offset(10, -2),
          1.6,
          Paint()..color = previewColor,
        );
      }
    }
    canvas.restore();
  }

  void _drawTripletBracket(
    Canvas canvas,
    double startX,
    double endX,
    int count,
    bool stemsUp,
    StudioPalette palette, {
    double? centerX,
    double? bracketY,
  }) {
    const double inset = 7;
    final double left = startX - inset;
    final double right = endX + inset;
    final double middle = centerX ?? (startX + endX) / 2;
    // Keep the top and bottom tuplet brackets the same distance from the
    // outer staff lines: 54 logical px on either side.
    final double y = bracketY ?? (stemsUp ? staffTop - 54 : staffTop + 40 + 54);
    final double hook = stemsUp ? 4 : -4;
    final Paint bracket = Paint()
      ..color = palette.textPrimary
      ..strokeWidth = 1.25;
    canvas.drawLine(Offset(left, y + hook), Offset(left, y), bracket);
    canvas.drawLine(Offset(left, y), Offset(middle - 16, y), bracket);
    canvas.drawLine(Offset(middle + 16, y), Offset(right, y), bracket);
    canvas.drawLine(Offset(right, y), Offset(right, y + hook), bracket);
    if (count <= 9) {
      StaffGlyphs.drawCentered(
        canvas,
        String.fromCharCode(0xE880 + count),
        Offset(middle, y + (stemsUp ? 4 : 12)),
        palette.textPrimary,
        size: 40,
      );
    } else {
      text(
        canvas,
        '$count',
        middle,
        y + (stemsUp ? 7 : 14),
        size: 15,
        color: palette.textPrimary,
      );
    }
  }

  bool _isNoteSelected(String measureId, String noteId) {
    final note = NoteSelection(measureId: measureId, noteId: noteId);
    return selection == note || selectedNotes.contains(note);
  }

  @override
  bool shouldRepaint(StaffPainter old) =>
      tieContext != old.tieContext ||
      voicing != old.voicing ||
      hoveredTimeSignatureMeasureId != old.hoveredTimeSignatureMeasureId ||
      hoveredRestId != old.hoveredRestId ||
      notePreview != old.notePreview ||
      previewDurationTicks != old.previewDurationTicks ||
      highlightedMeasureId != old.highlightedMeasureId ||
      !setEquals(highlightedMeasureIds, old.highlightedMeasureIds) ||
      hoveredMeasureId != old.hoveredMeasureId ||
      singleMeasureWidth != old.singleMeasureWidth ||
      !listEquals(sheetBarWidths, old.sheetBarWidths) ||
      !mapEquals(notePositionOffsets, old.notePositionOffsets) ||
      measureNumberOffset != old.measureNumberOffset ||
      showTempoAtStart != old.showTempoAtStart ||
      showTempoMarks != old.showTempoMarks ||
      firstMeasureContinuesSection != old.firstMeasureContinuesSection ||
      !listEquals(pattern.measures, old.pattern.measures) ||
      pattern.tempo != old.pattern.tempo ||
      !listEquals(pattern.tempoRegions, old.pattern.tempoRegions) ||
      showHeaderAnnotations != old.showHeaderAnnotations ||
      sheetSelectionStyle != old.sheetSelectionStyle ||
      selection != old.selection ||
      !setEquals(selectedNotes, old.selectedNotes) ||
      selectionRect != old.selectionRect ||
      selectionRange != old.selectionRange ||
      !setEquals(selectedRestKeys, old.selectedRestKeys) ||
      zoom != old.zoom ||
      devicePixelRatio != old.devicePixelRatio ||
      palette != old.palette ||
      insertionCursorTick != old.insertionCursorTick;

  double _snapStaffCoordinate(double coordinate) {
    final double pixelsPerStaffUnit = scale * devicePixelRatio;
    return (coordinate * pixelsPerStaffUnit).round() / pixelsPerStaffUnit;
  }

  double _staffStrokeWidth(double logicalWidth) {
    final double pixelsPerStaffUnit = scale * devicePixelRatio;
    final int physicalWidth = (logicalWidth * pixelsPerStaffUnit).round();
    return physicalWidth / pixelsPerStaffUnit;
  }

  double _snapStaffStrokeCoordinate(double coordinate, double logicalWidth) {
    final double pixelsPerStaffUnit = scale * devicePixelRatio;
    final int physicalWidth = (logicalWidth * pixelsPerStaffUnit).round();
    // Odd-width strokes need a half-pixel centre; even-width strokes need an
    // integer centre so both edges land on physical pixel boundaries.
    final double centerOffset = physicalWidth.isOdd ? .5 : 0;
    final double pixelCoordinate = coordinate * pixelsPerStaffUnit;
    return ((pixelCoordinate - centerOffset).round() + centerOffset) /
        pixelsPerStaffUnit;
  }

  void _drawSnappedBeam(
    Canvas canvas,
    double startX,
    double endX,
    double centerY,
    double width,
  ) {
    // Use exactly the same snapped onset as the stem at each endpoint.
    // Cover its full stroke, never stop at a separately rounded centre: a
    // half-pixel centre can otherwise leave a dark pixel at the join.
    final double halfStemWidth = _staffStrokeWidth(1.1) / 2;
    final double snappedLeft = _snapStaffCoordinate(
      math.min(startX, endX) - halfStemWidth,
    );
    final double snappedRight = _snapStaffCoordinate(
      math.max(startX, endX) + halfStemWidth,
    );
    final double snappedCenterY = _snapStaffStrokeCoordinate(centerY, width);
    final double snappedTop = _snapStaffCoordinate(snappedCenterY - width / 2);
    final double snappedBottom = _snapStaffCoordinate(
      snappedCenterY + width / 2,
    );
    if (snappedRight <= snappedLeft || snappedBottom <= snappedTop) return;
    canvas.drawRect(
      Rect.fromLTRB(snappedLeft, snappedTop, snappedRight, snappedBottom),
      Paint()
        ..color = palette.textPrimary
        ..isAntiAlias = false,
    );
  }
}
