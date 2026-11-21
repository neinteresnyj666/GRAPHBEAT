/// Supported written values, independent of the input grid.
abstract final class NoteDuration {
  static const bases = [3840, 1920, 960, 480, 240, 120, 60, 30];
  static const dotted = [5760, 2880, 1440, 720, 360, 180, 90, 45];
  static bool isDotted(int ticks) => dotted.contains(ticks);
  static bool isSupported(int ticks) =>
      bases.contains(ticks) || isDotted(ticks);
  static int base(int ticks) => isDotted(ticks) ? ticks * 2 ~/ 3 : ticks;
  static int toggleDot(int ticks) =>
      isDotted(ticks) ? base(ticks) : ticks * 3 ~/ 2;
}
