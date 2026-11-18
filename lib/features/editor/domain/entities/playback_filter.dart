import 'instrument.dart';

/// A temporary audition view; never changes the saved musical material.
enum PlaybackFilter {
  all('Standard playback'),
  hands('Hands only'),
  feet('Feet only'),
  drums('Drums only'),
  cymbals('Cymbals only');

  const PlaybackFilter(this.label);
  final String label;

  bool includes(DrumInstrument instrument) => switch (this) {
    all => true,
    hands => instrument.voice == DrumVoice.hand,
    feet => instrument.voice == DrumVoice.foot,
    drums => !instrument.isCymbal && !instrument.isHiHat,
    cymbals => instrument.isCymbal || instrument.isHiHat,
  };
}
