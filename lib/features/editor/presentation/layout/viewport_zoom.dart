import 'dart:math' as math;

/// A view-only zoom with a viewport-dependent lower bound. Staying at the
/// lower bound also stays fitted after reflow (resize, rows, or visible bars).
final class ViewportZoom {
  ViewportZoom({required this.maxFactor});
  final double maxFactor;
  double factor = 1;
  double minimumFactor = 0;

  double resolve({
    required double fitScale,
    required double baseScale,
    double? minimumFactorFloor,
    bool preserveMinimumAcrossReflow = false,
  }) {
    if (fitScale <= 0 || baseScale <= 0) return baseScale * factor;
    final bool wasFitted = (factor - minimumFactor).abs() < 1e-9;
    final base = math.max(baseScale, fitScale);
    final double nextMinimum = fitScale / base;
    if (preserveMinimumAcrossReflow && minimumFactor > 0) {
      minimumFactor = math.min(minimumFactor, nextMinimum);
    } else {
      minimumFactor = nextMinimum;
    }
    final double factorFloor = minimumFactorFloor ?? 0;
    minimumFactor = math.min(
      minimumFactor,
      factorFloor == 0 ? minimumFactor : factorFloor,
    );
    if ((!preserveMinimumAcrossReflow && wasFitted) || factor < minimumFactor) {
      factor = minimumFactor;
    }
    return math.max(fitScale, base * factor);
  }

  double next(double multiplier) =>
      (factor * multiplier).clamp(minimumFactor, maxFactor).toDouble();

  void reset() {
    factor = 1;
    minimumFactor = 0;
  }
}
