import 'package:flutter_riverpod/flutter_riverpod.dart';

enum StudioSurface {
  home,
  editor,
  metronome,
  rhythmTrainer,
  practice,
  rudiments,
}

enum StudioTool { metronome, rhythmTrainer, practice }

enum StudioMode { editor, metronome, rhythmTrainer, practice }

final studioNavigationProvider =
    NotifierProvider<StudioNavigation, StudioSurface>(StudioNavigation.new);

class StudioNavigation extends Notifier<StudioSurface> {
  StudioSurface? _previousSurface;

  bool get hasPreviousSurface => _previousSurface != null;

  @override
  StudioSurface build() => StudioSurface.home;
  void home() {
    if (state != StudioSurface.home) _previousSurface = state;
    state = StudioSurface.home;
  }

  void editor() {
    open(StudioSurface.editor);
  }

  void open(StudioSurface surface) {
    if (surface == StudioSurface.home) {
      home();
      return;
    }
    _previousSurface = surface;
    state = surface;
  }

  void returnToPrevious() {
    if (state == StudioSurface.home && _previousSurface != null) {
      state = _previousSurface!;
    }
  }
}
