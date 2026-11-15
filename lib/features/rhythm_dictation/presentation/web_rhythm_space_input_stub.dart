typedef SpaceInputHandler = bool Function(double performanceTimeMs);

final class WebRhythmSpaceInput {
  void listen(
    SpaceInputHandler handler,
    bool Function() enabled,
    bool Function() consumeSpace,
  ) {}

  void dispose() {}
}
