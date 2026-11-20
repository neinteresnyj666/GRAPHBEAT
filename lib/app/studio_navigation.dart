import 'package:flutter_riverpod/flutter_riverpod.dart';

enum StudioSurface { home, editor }

enum StudioTool { metronome, rhythmTrainer, practice }

final studioNavigationProvider =
    NotifierProvider<StudioNavigation, StudioSurface>(StudioNavigation.new);

class StudioNavigation extends Notifier<StudioSurface> {
  @override
  StudioSurface build() => StudioSurface.home;
  void home() => state = StudioSurface.home;
  void editor() => state = StudioSurface.editor;
}
