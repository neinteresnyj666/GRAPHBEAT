/// Non-browser fallback for the browser-only Web MIDI adapter.
typedef MidiInputMessageHandler = void Function({
  required bool noteOn,
  required double performanceTimeMs,
});

final class WebMidiInput {
  Future<List<MidiInputDevice>> listInputs() async => throw UnsupportedError(
    'Web MIDI is available only in a supported browser.',
  );

  Future<String> connect(
    MidiInputMessageHandler onMessage, {
    String? deviceId,
    void Function(bool connected)? onConnectionChanged,
  }) async => throw UnsupportedError(
    'Web MIDI is available only in a supported browser.',
  );

  Future<void> disconnect() async {}
}

final class MidiInputDevice {
  const MidiInputDevice({required this.id, required this.name});

  final String id;
  final String name;
}
