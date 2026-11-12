/// Non-browser fallback for the browser-only Web MIDI adapter.
final class WebMidiInput {
  Future<String> connect(void Function() onHit) async => throw UnsupportedError(
    'Web MIDI is available only in a supported browser.',
  );

  Future<void> disconnect() async {}
}
