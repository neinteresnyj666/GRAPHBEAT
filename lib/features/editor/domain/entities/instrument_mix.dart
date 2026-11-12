/// Per-track playback settings stored with the project.
///
/// Values are deliberately independent from note velocity/articulation: a
/// track fader changes the instrument's overall balance, while accent gain
/// only affects notes marked as accented.
final class InstrumentMixSettings {
  const InstrumentMixSettings({
    this.gain = 1,
    this.accentGain = 1,
    this.muted = false,
    this.solo = false,
  }) : assert(gain >= 0 && gain <= 1.5),
       assert(accentGain >= 0 && accentGain <= 1.5);

  static const defaults = InstrumentMixSettings();

  final double gain;
  final double accentGain;
  final bool muted;
  final bool solo;

  InstrumentMixSettings copyWith({
    double? gain,
    double? accentGain,
    bool? muted,
    bool? solo,
  }) => InstrumentMixSettings(
    gain: gain ?? this.gain,
    accentGain: accentGain ?? this.accentGain,
    muted: muted ?? this.muted,
    solo: solo ?? this.solo,
  );

  Map<String, Object> toJson() => <String, Object>{
    'gain': gain,
    'accentGain': accentGain,
    'muted': muted,
    'solo': solo,
  };

  static InstrumentMixSettings fromJson(Object? value) {
    if (value is! Map) throw const FormatException('Invalid track mix.');
    final Object? rawGain = value['gain'];
    final Object? rawAccentGain = value['accentGain'];
    final Object? rawMuted = value['muted'];
    final Object? rawSolo = value['solo'];
    final double gain = rawGain is num ? rawGain.toDouble() : 1;
    final double accentGain = rawAccentGain is num
        ? rawAccentGain.toDouble()
        : 1;
    if (!gain.isFinite ||
        gain < 0 ||
        gain > 1.5 ||
        !accentGain.isFinite ||
        accentGain < 0 ||
        accentGain > 1.5 ||
        (rawMuted != null && rawMuted is! bool) ||
        (rawSolo != null && rawSolo is! bool)) {
      throw const FormatException('Invalid track mix.');
    }
    return InstrumentMixSettings(
      gain: gain,
      accentGain: accentGain,
      muted: rawMuted as bool? ?? false,
      solo: rawSolo as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is InstrumentMixSettings &&
      other.gain == gain &&
      other.accentGain == accentGain &&
      other.muted == muted &&
      other.solo == solo;

  @override
  int get hashCode => Object.hash(gain, accentGain, muted, solo);
}
