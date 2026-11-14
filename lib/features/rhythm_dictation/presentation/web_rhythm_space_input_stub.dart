typedef SpaceInputHandler = void Function(double performanceTimeMs);

final class WebRhythmSpaceInput {
  void listen(SpaceInputHandler handler) {}

  void dispose() {}
}
