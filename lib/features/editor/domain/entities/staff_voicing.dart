import 'instrument.dart';

enum StaffVoicing {
  linear('Linear', 'All instruments in one voice'),
  handsFeet('Hands / feet', 'Hands up, feet down'),
  drumsCymbals('Drums / cymbals', 'Cymbals up, drums down');

  const StaffVoicing(this.label, this.description);
  final String label;
  final String description;
  int get voiceCount => this == linear ? 1 : 2;

  int voiceOf(DrumInstrument instrument) => switch (this) {
    linear => 0,
    handsFeet => instrument.voice == DrumVoice.hand ? 0 : 1,
    drumsCymbals => instrument.isCymbal || instrument.isHiHat ? 0 : 1,
  };
}
