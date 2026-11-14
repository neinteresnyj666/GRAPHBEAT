typedef SpaceInputHandler = void Function(double performanceTimeMs);

final class WebRhythmSpaceInput {
  void listen(SpaceInputHandler handler, bool Function() enabled) {}

  void dispose() {}
}
