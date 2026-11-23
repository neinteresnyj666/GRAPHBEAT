import 'dart:math' as math;

import '../painters/staff_painter.dart';

/// A fixed paper layout. Viewport size and zoom affect display only.
abstract final class SheetPageLayout {
  static const width = 794.0;
  static const height = 1123.0;
  static const sideMargin = 40.0;
  static const topMargin = 40.0;
  static const footerSpace = 48.0;
  static const systemScale = .32;
  static const systemGap = 9.0;
  static const viewportInset = 16.0;
  static const pageGap = 20.0;
  static const minZoomPercent = 25;
  static const maxZoomPercent = 500;
  static const defaultMeasuresPerRow = 4;
  static const maxMeasuresPerRow = 8;

  /// Leaves enough space for the engraver's fixed clef and note insets.
  static const minMeasureFraction = .07;

  static double get engravingWidth => (width - sideMargin * 2) / systemScale;
  static double get measureAreaWidth =>
      engravingWidth / StaffPainter.scale - 72;

  static int systemsPerPage(double staffHeight) {
    final staff = staffHeight * systemScale;
    return math.max(
      1,
      ((height - topMargin - footerSpace + systemGap) / (staff + systemGap))
          .floor(),
    );
  }

  static int pagesPerRow(double viewportWidth, double displayedPageWidth) =>
      math.max(
        1,
        ((viewportWidth - 2 * viewportInset + pageGap) /
                (displayedPageWidth + pageGap))
            .floor(),
      );
}

/// Layout overrides for a score in the current editor session.
final class SheetPageSettings {
  final measuresPerRow = <int, int>{};
  final widthsByRow = <(String first, String last, int count), List<double>>{};

  /// Temporary engraving offsets used by Edit Page Layout. These affect the
  /// score's visual spacing only; the underlying musical positions stay exact.
  final noteOffsets = <String, double>{};
}

List<double> resizeSheetMeasures(
  List<double> widths,
  int boundary,
  double position, {
  required bool align,
}) {
  const minimum = SheetPageLayout.minMeasureFraction;
  final before = widths.take(boundary).fold(0.0, (sum, width) => sum + width);
  if (!align) {
    final delta = (position - before).clamp(
      math.min(0.0, minimum - widths[boundary - 1]),
      math.max(0.0, widths[boundary] - minimum),
    );
    return [...widths]
      ..[boundary - 1] += delta
      ..[boundary] -= delta;
  }

  // Keep relative spacing on either side of the aligned barline.
  final remaining = widths.length - boundary;
  return [
    for (final (index, width) in widths.indexed)
      minimum +
          (index < boundary
              ? _resizedShare(width, boundary, before, position)
              : _resizedShare(width, remaining, 1 - before, 1 - position)),
  ];
}

double _resizedShare(double width, int count, double oldSize, double newSize) {
  const minimum = SheetPageLayout.minMeasureFraction;
  final flexible = oldSize - count * minimum;
  final share = flexible > 1e-9 ? (width - minimum) / flexible : 1 / count;
  return share * (newSize - count * minimum);
}
