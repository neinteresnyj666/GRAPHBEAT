import 'dart:convert';
import 'dart:typed_data';

/// A portable WAV override for one kit instrument.
///
/// The source file is retained so projects can be transferred without relying
/// on a machine-local path. PCM decoding is performed at import and playback
/// boundaries, not in the immutable project model.
final class InstrumentSample {
  const InstrumentSample({required this.name, required this.wavBase64});

  final String name;
  final String wavBase64;

  Uint8List get wavBytes => base64Decode(wavBase64);

  Map<String, Object> toJson() => <String, Object>{
    'name': name,
    'wav': wavBase64,
  };

  factory InstrumentSample.fromJson(Object? value) {
    if (value is! Map || value['name'] is! String || value['wav'] is! String) {
      throw const FormatException('Invalid instrument sample.');
    }
    final name = (value['name'] as String).trim();
    final wav = value['wav'] as String;
    if (name.isEmpty || name.length > 120 || wav.isEmpty) {
      throw const FormatException('Invalid instrument sample.');
    }
    try {
      base64Decode(wav);
    } on FormatException {
      throw const FormatException('Invalid instrument sample data.');
    }
    return InstrumentSample(name: name, wavBase64: wav);
  }

  @override
  bool operator ==(Object other) =>
      other is InstrumentSample &&
      other.name == name &&
      other.wavBase64 == wavBase64;

  @override
  int get hashCode => Object.hash(name, wavBase64);
}
