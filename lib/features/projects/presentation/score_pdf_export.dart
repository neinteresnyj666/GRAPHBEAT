import 'dart:math' as math;

import '../../editor/presentation/painters/staff_ornament_layout.dart';
import '../../editor/presentation/painters/tuplet_bracket_layout.dart';
import '../../editor/presentation/painters/staff_header_layout.dart';
import '../../editor/presentation/painters/staff_measure_layout.dart';
import '../../editor/presentation/painters/staff_rest_layout.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../app/theme/app_colors.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/staff_voicing.dart';
import '../../editor/domain/services/staff_rhythm.dart';
import '../../editor/presentation/painters/staff_painter.dart';
import '../../editor/presentation/painters/staff_glyphs.dart';

/// Exports the same engraved notation used by the editor as scalable PDF paths.
/// The glyph outlines are the bundled Bravura/Inter fonts, converted to paths
/// so the document remains vector based and does not depend on installed fonts.
Future<Uint8List> buildScorePdf({
  required DrumPattern pattern,
  required StaffVoicing voicing,
}) async {
  final layout = StaffPainter(
    pattern: pattern,
    palette: StudioPalette.dark,
    voicing: voicing,
  );
  final svg = await buildScoreSvg(pattern: pattern, voicing: voicing);
  final double width = layout.width;
  final double height =
      (StaffPainter.heightFor(pattern) + StaffHeaderLayout.heightFor(pattern)) *
      StaffPainter.scale;
  final document = pw.Document();
  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat(width + 32, height + 32, marginAll: 16),
      build: (_) => pw.SvgImage(svg: svg, width: width, height: height),
    ),
  );
  return Uint8List.fromList(await document.save());
}

/// Deterministic vector notation shared by PDF output and regression tests.
Future<String> buildScoreSvg({
  required DrumPattern pattern,
  required StaffVoicing voicing,
}) async {
  final layout = StaffPainter(
    pattern: pattern,
    palette: StudioPalette.dark,
    voicing: voicing,
  );
  final glyphs = jsonDecode(
    await rootBundle.loadString('assets/fonts/score_glyph_paths.json'),
  ) as Map<String, dynamic>;
  return _ScoreSvgPainter(
    pattern: pattern,
    voicing: voicing,
    barWidth: layout.barWidth,
    width: layout.width,
    glyphs: glyphs,
  ).render();
}

class _ScoreSvgPainter {
  _ScoreSvgPainter({
    required this.pattern,
    required this.voicing,
    required this.barWidth,
    required this.width,
    required this.glyphs,
  });

  final DrumPattern pattern;
  final StaffVoicing voicing;
  final double Function(int index) barWidth;
  final double width;
  final Map<String, dynamic> glyphs;
  final StringBuffer _body = StringBuffer();

  static const double _scale = StaffPainter.scale;
  double get _top =>
      StaffPainter.staffLinesTop + StaffPainter.paddingFor(pattern);
  static const String _ink = '#111111';
  static const String _staffInk = '#444444';

  double _x(double value) => value * _scale;
  double _y(double value) => value * _scale;
  String _n(double value) => value.toStringAsFixed(2);

  void _line(double x1, double y1, double x2, double y2, [double width = 1]) {
    _body.write(
      '<path d="M${_n(_x(x1))} ${_n(_y(y1))}L${_n(_x(x2))} ${_n(_y(y2))}" fill="none" stroke="$_ink" stroke-width="${_n(_x(width))}" stroke-linecap="butt"/>',
    );
  }

  void _rect(double x, double y, double width, double height) {
    _body.write(
      '<rect x="${_n(_x(x))}" y="${_n(_y(y))}" width="${_n(_x(width))}" height="${_n(_y(height))}" fill="$_ink"/>',
    );
  }

  void _circle(
    double x,
    double y,
    double radius, {
    bool filled = true,
    double width = 1,
  }) {
    _body.write(
      '<circle cx="${_n(_x(x))}" cy="${_n(_y(y))}" r="${_n(_x(radius))}" fill="${filled ? _ink : 'none'}" stroke="$_ink" stroke-width="${_n(_x(width))}"/>',
    );
  }

  void _poly(List<Offset> points, {bool close = false, double width = 1.2}) {
    final path = StringBuffer(
      'M${_n(_x(points.first.dx))} ${_n(_y(points.first.dy))}',
    );
    for (final point in points.skip(1)) {
      path.write('L${_n(_x(point.dx))} ${_n(_y(point.dy))}');
    }
    if (close) path.write('Z');
    _body.write(
      '<path d="$path" fill="${close ? _ink : 'none'}" stroke="$_ink" stroke-width="${_n(_x(width))}" stroke-linecap="round" stroke-linejoin="round"/>',
    );
  }

  Map<String, dynamic> _font(String family) =>
      glyphs[family]! as Map<String, dynamic>;

  Map<String, dynamic>? _glyph(String family, int code) =>
      (_font(family)['glyphs'] as Map<String, dynamic>)[code.toRadixString(16)]
          as Map<String, dynamic>?;

  void _drawGlyph(
    String family,
    int code,
    double x,
    double baselineY,
    double size, {
    bool centered = true,
    bool centerVertically = false,
  }) {
    final glyph = _glyph(family, code);
    if (glyph == null || (glyph['path'] as String).isEmpty) return;
    final double em = (_font(family)['unitsPerEm'] as num).toDouble();
    final double advance = (glyph['advance'] as num).toDouble();
    final double left = centered ? x - advance * size / em / 2 : x;
    var baseline = baselineY;
    if (centerVertically) {
      final bounds = (glyph['bbox'] as List<dynamic>)
          .map((value) => (value as num).toDouble())
          .toList();
      baseline -= (bounds[1] + bounds[3]) * size / em / 2;
    }
    _body.write(
      '<path d="${glyph['path']}" transform="translate(${_n(_x(left))} ${_n(_y(baseline))}) scale(${_x(size / em).toStringAsFixed(6)})" fill="$_ink"/>',
    );
  }

  void _drawInterText(
    String text,
    double centerX,
    double centerY,
    double size, {
    bool alignLeft = false,
    String fill = _ink,
  }) {
    final font = _font('inter');
    final data = font['glyphs'] as Map<String, dynamic>;
    final double em = (font['unitsPerEm'] as num).toDouble();
    final chars = text.codeUnits;
    final glyphList = chars
        .map(
          (code) =>
              (data[code.toRadixString(16)] ?? data['3f'])
                  as Map<String, dynamic>,
        )
        .toList();
    final double total =
        glyphList.fold<double>(
          0,
          (sum, glyph) => sum + (glyph['advance'] as num).toDouble(),
        ) *
        size /
        em;
    final double asc = (font['ascender'] as num).toDouble();
    final double desc = (font['descender'] as num).toDouble();
    var x = alignLeft ? centerX : centerX - total / 2;
    final baseline = centerY + (asc + desc) * size / em / 2;
    for (final glyph in glyphList) {
      final String path = glyph['path'] as String;
      if (path.isNotEmpty) {
        _body.write(
          '<path d="$path" transform="translate(${_n(_x(x))} ${_n(_y(baseline))}) scale(${_x(size / em).toStringAsFixed(6)})" fill="$fill"/>',
        );
      }
      x += (glyph['advance'] as num).toDouble() * size / em;
    }
  }

  void _drawGhostParentheses(
    double centerX,
    double centerY,
    DrumInstrument instrument,
    int duration,
    DrumTechnique technique,
  ) {
    final double halfWidth = StaffGlyphs.headHalfWidth(
      instrument,
      duration,
      technique,
    );
    final double parenthesisHalfWidth = StaffGlyphs.ghostParenthesisAdvance / 2;
    final double offset =
        halfWidth + StaffGlyphs.ghostParenthesisGap + parenthesisHalfWidth;
    _drawInterText(
      '(',
      centerX - offset,
      centerY,
      StaffGlyphs.ghostParenthesisFontSize,
    );
    _drawInterText(
      ')',
      centerX + offset,
      centerY,
      StaffGlyphs.ghostParenthesisFontSize,
    );
  }

  void _drawMeter(String value, double centerX, double baselineY) {
    final font = _font('bravura');
    final data = font['glyphs'] as Map<String, dynamic>;
    final double em = (font['unitsPerEm'] as num).toDouble();
    final glyphList = value.codeUnits
        .map(
          (digit) =>
              data[(0xE080 + digit - 48).toRadixString(16)]
                  as Map<String, dynamic>,
        )
        .toList();
    final double total =
        glyphList.fold<double>(
          0,
          (sum, glyph) => sum + (glyph['advance'] as num).toDouble(),
        ) *
        40 /
        em;
    var x = centerX - total / 2;
    for (final glyph in glyphList) {
      final String path = glyph['path'] as String;
      if (path.isNotEmpty) {
        _body.write(
          '<path d="$path" transform="translate(${_n(_x(x))} ${_n(_y(baselineY))}) scale(${_n(_x(40 / em))})" fill="$_ink"/>',
        );
      }
      x += (glyph['advance'] as num).toDouble() * 40 / em;
    }
  }

  Map<String, double> _headOffsets(
    List<DrumNote> notes, {
    required bool stemsUp,
  }) {
    final ordered = [...notes]
      ..sort((a, b) {
        final int positionOrder = StaffRhythm.position(a.instrumentId)
            .compareTo(StaffRhythm.position(b.instrumentId));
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
          StaffRhythm.position(ordered[index].instrumentId) -
                  StaffRhythm.position(ordered[index - 1].instrumentId) >
              1;
      if (!clusterEnded) continue;
      final cluster = ordered.sublist(clusterStart, index);
      final crossHeads = cluster
          .where(
            (note) =>
                DrumKit.requireById(note.instrumentId).glyph ==
                NoteheadGlyph.cross,
          )
          .toList();
      final adjacentHeads = crossHeads.length == 1
          ? cluster
                .where(
                  (note) =>
                      note.id != crossHeads.single.id &&
                      (StaffRhythm.position(note.instrumentId) -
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
      final int clusterLength = index - clusterStart;
      for (var offsetIndex = 0; offsetIndex < clusterLength; offsetIndex++) {
        final int alternatingIndex = stemsUp
            ? offsetIndex
            : clusterLength - offsetIndex - 1;
        final DrumNote note = ordered[clusterStart + offsetIndex];
        offsets[note.id] = offsetHead != null
            ? (note.id == offsetHead.id ? 12 : 0)
            : (alternatingIndex.isEven ? 0 : -9);
      }
      clusterStart = index;
    }
    return offsets;
  }

  int _headCode(
    DrumInstrument instrument,
    int duration,
    DrumTechnique technique,
  ) => StaffGlyphs.headCode(instrument, duration, technique);

  double _headStemwardOffset(
    DrumInstrument instrument,
    DrumTechnique technique,
    bool stemsUp,
  ) {
    if (instrument.id == 'ride-bell') {
      return -1;
    }
    return 0;
  }

  double _cowbellHeadOffsetY(DrumInstrument instrument) =>
      instrument.id == 'cowbell' ? 1 : 0;

  void _rest(double x, double y, int duration) {
    final code = switch (duration) {
      >= 3840 => 0xE4E3,
      >= 1920 => 0xE4E4,
      >= 960 => 0xE4E5,
      >= 480 => 0xE4E6,
      >= 240 => 0xE4E7,
      >= 120 => 0xE4E8,
      _ => 0xE4E9,
    };
    // TextPainter centers a Bravura rest in its line box; these glyph bounds
    // are nearly symmetric around their font baseline.
    _drawGlyph('bravura', code, x, y, 31);
  }

  void _drawNotehead(
    DrumInstrument instrument,
    Offset center,
    int duration,
    DrumTechnique technique, {
    double size = 40,
  }) {
    if (instrument.id == 'crash') {
      final double halfExtent = size * .16;
      _line(
        center.dx - halfExtent,
        center.dy - halfExtent,
        center.dx + halfExtent,
        center.dy + halfExtent,
        size * .06,
      );
      _line(
        center.dx + halfExtent,
        center.dy - halfExtent,
        center.dx - halfExtent,
        center.dy + halfExtent,
        size * .06,
      );
      return;
    }
    _drawGlyph(
      'bravura',
      _headCode(instrument, duration, technique),
      center.dx,
      center.dy,
      size,
    );
    if (instrument.id == 'splash') {
      _line(
        center.dx - size * .1925,
        center.dy,
        center.dx + size * .1925,
        center.dy,
        size * .035,
      );
    }
  }

  void _drawVoice(
    Measure measure,
    NotationVoice lane,
    double Function(num tick) x,
    Map<StaffToken, Offset> restPositions,
  ) {
    final tokens = lane.tokens;
    final beamLinks = lane.beams;
    final directions = lane.directions;
    for (var index = 0; index < tokens.length; index++) {
      final token = tokens[index];
      if (token.isSpacer) continue;
      final up = directions[index];
      final double stemEnd =
          (up ? 47 : 169) +
          _top -
          StaffPainter.staffLinesTop +
          (up ? -1 : 1) * lane.engravingLevel * 18;
      final double xx = x(token.positionTicks) + lane.engravingOffset;
      if (token.isRest) {
        _rest(
          token.isMeasureRest
              ? x(measure.lengthTicks / 2) - 12
              : (restPositions[token]?.dx ?? xx),
          token.isMeasureRest
              ? _top + 20
              : (restPositions[token]?.dy ??
                    ((up ? 77 : 143) + _top - StaffPainter.staffLinesTop)),
          token.isMeasureRest ? 3840 : token.baseDuration,
        );
      } else {
        final headOffsets = _headOffsets(token.notes, stemsUp: up);
        for (final note in token.notes) {
          final instrument = DrumKit.requireById(note.instrumentId);
          final int position = StaffRhythm.position(note.instrumentId);
          final double yy =
              _top + position * 5 + _cowbellHeadOffsetY(instrument);
          final double headX =
              xx +
              (headOffsets[note.id] ?? 0) +
              _headStemwardOffset(instrument, note.technique, up);
          if (yy <= _top - 10 || yy >= _top + 50) {
            for (
              var ledger = yy < _top ? _top - 10 : _top + 50;
              yy < _top ? ledger >= yy : ledger <= yy;
              ledger += yy < _top ? -10 : 10
            ) {
              _line(headX - 8, ledger, headX + 8, ledger, .7);
            }
          }
          _drawNotehead(
            instrument,
            Offset(headX, yy),
            token.baseDuration,
            note.technique,
          );
          if (!token.isContinuation && note.sticking != null) {
            final sticking = note.sticking!;
            _drawInterText(sticking.label, headX, 12, 12, fill: '#3A3A3A');
          }
          final bool articulationAtAttack = note.tick == token.tick;
          final articulation =
              instrument.supportsArticulation(note.articulation)
              ? note.articulation
              : NoteArticulation.normal;
          if (articulationAtAttack &&
              (instrument.id == 'open-hi-hat' ||
                  articulation == NoteArticulation.open ||
                  note.technique == DrumTechnique.open ||
                  articulation == NoteArticulation.footSplash)) {
            _circle(headX, yy - 14, 2.6, filled: false, width: 1);
          }
          if (articulationAtAttack && note.technique == DrumTechnique.choked) {
            _circle(headX, yy - 14, 2.2, filled: true);
          }
          if (articulationAtAttack && articulation == NoteArticulation.ghost) {
            _drawGhostParentheses(
              headX,
              yy,
              instrument,
              token.baseDuration,
              note.technique,
            );
          }
          if (articulationAtAttack) {
            if (!token.isContinuation && note.graceGroup != null) {
              final group = note.graceGroup!;
              final graceStemUp = StaffOrnamentLayout.graceStemsUp(group);
              for (
                var graceIndex = 0;
                graceIndex < group.hits.length;
                graceIndex++
              ) {
                final GraceHit grace = group.hits[graceIndex];
                final DrumInstrument graceInstrument = DrumKit.requireById(
                  grace.instrumentId,
                );
                final double graceLead = group.kind == GraceGroupKind.drag
                    ? StaffMeasureLayout.dragGraceLead
                    : StaffMeasureLayout.graceLead;
                final double graceX = StaffMeasureLayout.graceX(
                  headX,
                  graceIndex,
                  lead: graceLead,
                );
                final double graceY =
                    _top + StaffRhythm.position(grace.instrumentId) * 5;
                if (grace.sticking != null) {
                  _drawInterText(
                    grace.sticking!.label.toLowerCase(),
                    graceX,
                    12,
                    9,
                    fill: '#3A3A3A',
                  );
                }
                final double graceHeadX = graceX + 1;
                _drawNotehead(
                  graceInstrument,
                  Offset(graceHeadX, graceY),
                  240,
                  grace.technique,
                  size: group.kind == GraceGroupKind.drag
                      ? StaffOrnamentLayout.dragHeadSize
                      : 24,
                );
                final double graceStemX =
                    graceHeadX +
                    (graceStemUp ? 1 : -1) *
                        (group.kind == GraceGroupKind.drag
                            ? StaffGlyphs.stemAttachmentX(
                                graceInstrument,
                                grace.technique,
                                240,
                                size: StaffOrnamentLayout.dragHeadSize,
                              )
                            : 3.2);
                final double graceStemEnd = group.kind == GraceGroupKind.drag
                    ? _top +
                          group.hits
                              .map(
                                (hit) =>
                                    StaffRhythm.position(hit.instrumentId) *
                                    5.0,
                              )
                              .reduce(graceStemUp ? math.min : math.max) +
                          (graceStemUp ? -1 : 1) *
                              StaffOrnamentLayout.dragStemHeight
                    : graceY - 23;
                _line(graceStemX, graceY, graceStemX, graceStemEnd, .85);
                // A diagonal slash distinguishes the grace stroke from a normal
                // small note while retaining the same Bravura notehead mapping.
                if (group.kind != GraceGroupKind.drag) {
                  final double graceSlashY = graceY - 11.5;
                  _line(
                    graceStemX - 2,
                    graceSlashY + 2,
                    graceStemX + 2,
                    graceSlashY - 2,
                    1,
                  );
                }
                if (group.kind == GraceGroupKind.drag) {
                  if (graceIndex > 0) {
                    final previous = group.hits[graceIndex - 1];
                    final previousInstrument = DrumKit.requireById(
                      previous.instrumentId,
                    );
                    final previousX =
                        StaffMeasureLayout.graceX(
                          headX,
                          graceIndex - 1,
                          lead: graceLead,
                        ) +
                        1 +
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
                      _line(
                        graceStemX,
                        graceStemEnd + (graceStemUp ? 1 : -1) * offset,
                        previousX,
                        graceStemEnd + (graceStemUp ? 1 : -1) * offset,
                        StaffOrnamentLayout.dragBeamThickness,
                      );
                    }
                  }
                } else {
                  _drawGlyph(
                    'bravura',
                    0xE240,
                    graceStemX,
                    graceStemEnd,
                    25,
                    centered: false,
                  );
                }
              }
            }
          }
        }
        final DrumNote anchor = StaffGlyphs.stemAnchorNote(
          token.notes,
          headOffsets,
          stemsUp: up,
        );
        final DrumInstrument anchorInstrument = DrumKit.requireById(
          anchor.instrumentId,
        );
        if (token.baseDuration >= 3840) {
          final rolled = token.notes.where((n) => n.roll != null).firstOrNull;
          if (rolled?.roll case final RollSpec roll) {
            final yy = _top + StaffRhythm.position(rolled!.instrumentId) * 5;
            if (roll.kind == RollKind.buzz) {
              _drawGlyph(
                'bravura',
                0xE22A,
                xx + StaffGlyphs.buzzRollCenteringOffset,
                yy - 28,
                40,
                centerVertically: true,
              );
            }
            for (final points
                in (roll.kind == RollKind.buzz
                    ? <List<Offset>>[]
                    : StaffOrnamentLayout.rollStrokes(
                        stemX: xx,
                        stemEnd: yy - 37,
                        stemsUp: true,
                        beamCount: 0,
                        strokeCount: roll.slashCountFor(rolled.musicalDuration),
                      ))) {
              final coordinates = points
                  .map((p) => '${_n(_x(p.dx))},${_n(_y(p.dy))}')
                  .join(' ');
              _body.write('<polygon points="$coordinates" fill="$_ink"/>');
            }
          }
          continue;
        }
        final int headDuration = token.baseDuration;
        final double stemX =
            xx +
            (headOffsets[anchor.id] ?? 0) +
            _headStemwardOffset(anchorInstrument, anchor.technique, up) +
            (up ? 1 : -1) *
                StaffGlyphs.stemAttachmentX(
                  anchorInstrument,
                  anchor.technique,
                  headDuration,
                );
        final double stemStart =
            _top +
            StaffRhythm.position(anchor.instrumentId) * 5 +
            _cowbellHeadOffsetY(anchorInstrument) +
            StaffGlyphs.stemAttachmentOffset(
              anchorInstrument,
              anchor.technique,
              stemsUp: up,
            );
        _line(stemX, stemStart, stemX, stemEnd, 1.1);
        final DrumNote? rolledNote = token.notes
            .where((DrumNote note) => note.roll != null)
            .firstOrNull;
        if (rolledNote?.roll case final RollSpec roll) {
          if (roll.kind == RollKind.buzz) {
            _drawGlyph(
              'bravura',
              0xE22A,
              stemX + StaffGlyphs.buzzRollCenteringOffset,
              stemEnd + (up ? 20 : -20),
              40,
              centerVertically: true,
            );
          }
          for (final points
              in (roll.kind == RollKind.buzz
                  ? <List<Offset>>[]
                  : StaffOrnamentLayout.rollStrokes(
                      stemX: stemX,
                      stemEnd: stemEnd,
                      stemsUp: up,
                      beamCount: token.beams,
                      strokeCount: roll.slashCountFor(
                        rolledNote!.musicalDuration,
                      ),
                    ))) {
            final coordinates = points
                .map((p) => '${_n(_x(p.dx))},${_n(_y(p.dy))}')
                .join(' ');
            _body.write('<polygon points="$coordinates" fill="$_ink"/>');
          }
        }
        final next = index + 1 < tokens.length ? tokens[index + 1] : null;
        if (token.tieToNext && next != null) {
          for (final note in token.notes) {
            if (!next.sourceIds.contains(note.id)) continue;
            final y =
                _top +
                StaffRhythm.position(note.instrumentId) * 5 +
                (up ? 7 : -7);
            final endX = x(next.positionTicks) - 5;
            _body.write(
              '<path d="M${_n(_x(xx + 5))} ${_n(_y(y))} Q${_n(_x((xx + endX) / 2))} ${_n(_y(y + (up ? 9 : -9)))} ${_n(_x(endX))} ${_n(_y(y))}" fill="none" stroke="$_ink" stroke-width="${_n(_x(1.1))}"/>',
            );
          }
        }
        final int forwardBeams = beamLinks[index].forward;
        final int backwardBeams = beamLinks[index].backward;
        for (var beam = 0; beam < token.beams; beam++) {
          final double yy =
              stemEnd + (up ? 1 : -1) * beam * StaffGlyphs.beamSeparation;
          if (beam < forwardBeams) {
            final nextToken = next!;
            final nextHeadOffsets = _headOffsets(nextToken.notes, stemsUp: up);
            final DrumNote nextAnchor = StaffGlyphs.stemAnchorNote(
              nextToken.notes,
              nextHeadOffsets,
              stemsUp: up,
            );
            final DrumInstrument nextInstrument = DrumKit.requireById(
              nextAnchor.instrumentId,
            );
            final double nextStemX =
                x(nextToken.positionTicks) +
                lane.engravingOffset +
                (nextHeadOffsets[nextAnchor.id] ?? 0) +
                _headStemwardOffset(nextInstrument, nextAnchor.technique, up) +
                (up ? 1 : -1) *
                    StaffGlyphs.stemAttachmentX(
                      nextInstrument,
                      nextAnchor.technique,
                      nextToken.baseDuration,
                    );
            _line(stemX, yy, nextStemX, yy, StaffGlyphs.beamThickness);
          } else if (beam >= backwardBeams) {
            if (forwardBeams > 0 || backwardBeams > 0) {
              final direction = StaffRhythm.beamletDirection(
                tokens,
                beamLinks,
                index,
              );
              if (direction == null) continue;
              _line(
                stemX,
                yy,
                stemX + direction * 9,
                yy,
                StaffGlyphs.beamThickness,
              );
            } else if (beam == 0) {
              final int code = 0xE240 + (token.beams - 1) * 2 + (up ? 0 : 1);
              _drawGlyph('bravura', code, stemX, stemEnd, 40, centered: false);
            }
          }
        }
      }
      if (token.dotted) {
        if (token.isRest) {
          final origin =
              restPositions[token] ??
              Offset(xx, (up ? 77 : 143) + _top - StaffPainter.staffLinesTop);
          _circle(origin.dx + 11, origin.dy - 1, 1.6);
        } else {
          final headOffsets = _headOffsets(token.notes, stemsUp: up);
          for (final note in token.notes) {
            final int position = StaffRhythm.position(note.instrumentId);
            final DrumInstrument instrument = DrumKit.requireById(
              note.instrumentId,
            );
            final double y =
                _top +
                position * 5 -
                (position.isEven ? 5 : 0) +
                _cowbellHeadOffsetY(instrument);
            final NoteArticulation articulation =
                instrument.supportsArticulation(note.articulation)
                ? note.articulation
                : NoteArticulation.normal;
            final double dotOffset = articulation == NoteArticulation.ghost
                ? StaffGlyphs.ghostDottedNoteOffset(
                    instrument,
                    token.baseDuration,
                    note.technique,
                  )
                : 11;
            _circle(
              xx +
                  (headOffsets[note.id] ?? 0) +
                  _headStemwardOffset(instrument, note.technique, up) +
                  dotOffset,
              y,
              1.6,
            );
          }
        }
      }
    }
    for (final group in lane.tuplets) {
      final bracket = TupletBracketLayout.positions(
        StaffRhythm.plan(measure, voicing),
        staffTop: _top,
      )[group]!;
      if (!bracket.visible) continue;
      _drawTripletBracket(
        x(group.start.approximateTicks),
        x((group.end - group.unit).approximateTicks),
        group.actualCount,
        lane.tupletUp(group) ? 0 : 1,
        bracketY: bracket.y,
      );
    }
  }

  void _drawTripletBracket(
    double startX,
    double endX,
    int count,
    int voice, {
    double? bracketY,
  }) {
    const double inset = 7;
    final double left = startX - inset;
    final double right = endX + inset;
    final double middle = (startX + endX) / 2;
    final double y = bracketY ?? (voice == 0 ? _top - 54 : _top + 40 + 54);
    final double hook = voice == 0 ? 4 : -4;
    _line(left, y + hook, left, y, 1.25);
    _line(left, y, middle - 10, y, 1.25);
    _line(middle + 10, y, right, y, 1.25);
    _line(right, y, right, y + hook, 1.25);
    _drawInterText('$count', middle, y + (voice == 0 ? 4 : 14), 15);
  }

  String render() {
    final header = StaffHeaderLayout(pattern, barWidth);
    final headerOffset = header.height * _scale;
    final double height =
        StaffPainter.heightFor(pattern) * _scale + headerOffset;
    _body.write('<g transform="translate(0 ${_n(headerOffset)})">');
    // The canvas painter's staff has the same five lines and percussion clef.
    for (var line = 0; line < 5; line++) {
      _body.write(
        '<path d="M${_n(_x(16))} ${_n(_y(_top + line * 10))}H${_n(width - _x(8))}" fill="none" stroke="$_staffInk" stroke-width="${_n(_x(.7))}"/>',
      );
    }
    _rect(26, _top + 10, 4, 20);
    _rect(35, _top + 10, 4, 20);
    var left = 60.0;
    for (var index = 0; index < pattern.measureCount; index++) {
      final measure = pattern.measures[index];
      final double width = barWidth(index);
      final geometry = StaffMeasureLayout(measure, width);
      final double start = left + geometry.startInset;
      final double usable = geometry.usable;
      double x(num tick) => start + tick / measure.lengthTicks * usable;
      _drawInterText('${index + 1}', left - 5, _top - 12, 12);
      final bool showMeter =
          index == 0 ||
          measure.timeSignature != pattern.measures[index - 1].timeSignature;
      if (showMeter) {
        final meterTop = measure.timeSignature.numerator.toString();
        final meterBottom = measure.timeSignature.denominator.toString();
        _drawMeter(meterTop, left + 13, _top + 10);
        _drawMeter(meterBottom, left + 13, _top + 30);
      }
      final plan = StaffRhythm.plan(measure, voicing);
      final restPositions = StaffRestLayout.positions(plan, x, staffTop: _top);
      for (final lane in plan.voices) {
        _drawVoice(measure, lane, x, restPositions);
      }
      for (final accent in plan.accents) {
        final ax = x(accent.position.approximateTicks);
        _poly(
          accent.marcato
              ? [
                  Offset(ax - 5, _top - 50),
                  Offset(ax, _top - 56),
                  Offset(ax + 5, _top - 50),
                ]
              : [
                  Offset(ax - 5, _top - 56),
                  Offset(ax + 5, _top - 53),
                  Offset(ax - 5, _top - 50),
                ],
          width: 1.3,
        );
      }
      for (final hairpin in plan.hairpins) {
        final start = x(hairpin.start.approximateTicks),
            end = x(hairpin.end.approximateTicks);
        final openStart = hairpin.crescendo ? 0.0 : 7.0,
            openEnd = hairpin.crescendo ? 7.0 : 0.0;
        _line(start, _top + 52 - openStart, end, _top + 52 - openEnd, 1.1);
        _line(start, _top + 52 + openStart, end, _top + 52 + openEnd, 1.1);
      }
      _line(left + width - 8, _top, left + width - 8, _top + 40, 1.1);
      left += width;
    }
    final geometry = StaffPainter(
      pattern: pattern,
      palette: StudioPalette.dark,
      voicing: voicing,
    );
    for (final curve in geometry.manualTieCurves) {
      _body.write(
        '<path d="M${_n(_x(curve.start.dx))} ${_n(_y(curve.start.dy))} Q${_n(_x(curve.control.dx))} ${_n(_y(curve.control.dy))} ${_n(_x(curve.end.dx))} ${_n(_y(curve.end.dy))}" fill="none" stroke="$_ink" stroke-width="${_n(_x(1.2))}"/>',
      );
    }
    _body.write('</g>');
    for (final item in header.primitives) {
      switch (item) {
        case HeaderGlyph():
          _drawGlyph(
            'bravura',
            item.code,
            item.at.dx,
            item.at.dy,
            item.size,
            centered: item.code != 0xE240,
          );
        case HeaderLine():
          _line(item.a.dx, item.a.dy, item.b.dx, item.b.dy, item.width);
        case HeaderDot():
          _circle(item.at.dx, item.at.dy, item.radius);
        case HeaderText():
          _drawInterText(
            item.text,
            item.at.dx,
            item.at.dy + item.size * .6,
            item.size,
            alignLeft: true,
          );
      }
    }
    return '<svg xmlns="http://www.w3.org/2000/svg" width="${_n(width)}" height="${_n(height)}" viewBox="0 0 ${_n(width)} ${_n(height)}"><rect width="100%" height="100%" fill="#ffffff"/>$_body</svg>';
  }
}
