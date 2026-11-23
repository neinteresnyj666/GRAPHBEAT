import '../../../../core/widgets/app_menu_anchor.dart';
import '../../domain/entities/playback_filter.dart';
import '../../../../core/widgets/attached_popup_menu.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/staff_voicing.dart';
import 'score_duration_glyph.dart';

import '../../domain/entities/pattern.dart';
import '../../domain/entities/pattern_variation.dart';
import '../controllers/editor_state.dart';
import '../controllers/editor_controller.dart';
import 'tempo_control.dart';
import '../../../playback/presentation/playback_controller.dart';

/// Secondary header for the score workspace: measure context and view controls.
class EditorScoreHeader extends ConsumerWidget {
  const EditorScoreHeader({
    super.key,
    required this.state,
    required this.onTempoChanged,
    this.tempoDisplayValue,
    this.playbackMeasureScopeId,
    required this.onVoicingChanged,
    required this.onVariationChanged,
    required this.onVariationCreate,
    required this.onVariationCreateFromSelection,
    required this.onVariationRename,
    required this.onVariationDelete,
    required this.selectedCount,

    this.zoomIndicatorPercent,
    required this.sheetView,
    required this.paginatedSheet,
    required this.editingPageLayout,
    required this.onTogglePageLayoutEditor,
    required this.onPaginatedSheetChanged,
    required this.onSheetViewChanged,
  });

  final EditorState state;
  final ValueChanged<int> onTempoChanged;
  final int? tempoDisplayValue;
  final String? playbackMeasureScopeId;
  final ValueChanged<StaffVoicing> onVoicingChanged;
  final ValueChanged<String> onVariationChanged;
  final VoidCallback onVariationCreate;
  final VoidCallback onVariationCreateFromSelection;
  final void Function(String id, String name) onVariationRename;
  final ValueChanged<String> onVariationDelete;
  final int selectedCount;

  final int? zoomIndicatorPercent;
  final bool sheetView;
  final bool paginatedSheet;
  final bool editingPageLayout;
  final VoidCallback onTogglePageLayoutEditor;
  final ValueChanged<bool> onPaginatedSheetChanged;
  final ValueChanged<bool> onSheetViewChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 600;

        final controls = _PlaybackControls(
          state: state,
          onTempoChanged: onTempoChanged,
          tempoDisplayValue: tempoDisplayValue,
          measureScopeId: playbackMeasureScopeId,
          palette: palette,
        );
        final bool showingSheet = sheetView;

        final leading = Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            _VoicingSelector(
              voicing: state.voicing,
              palette: palette,
              onChanged: onVoicingChanged,
            ),
            const SizedBox(width: 6),
            _VariationSelector(
              variations: state.pattern.variations,
              activeVariationId: state.pattern.activeVariationId,
              palette: palette,
              onSelected: onVariationChanged,
              onCreate: onVariationCreate,
              onCreateFromSelection: onVariationCreateFromSelection,
              selectedCount: selectedCount,
              onRename: onVariationRename,
              onDelete: onVariationDelete,
            ),
            const SizedBox(width: 6),
            _PlaybackFilterSelector(
              filter: state.playbackFilter,
              palette: palette,
              onChanged: ref
                  .read(editorControllerProvider.notifier)
                  .setPlaybackFilter,
            ),
            const SizedBox(width: 8),
          ],
        );
        final trailing = Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            SizedBox.square(
              dimension: 34,
              child: showingSheet
                  ? IconButton(
                      tooltip: 'Edit page layout',
                      isSelected: editingPageLayout,
                      onPressed: onTogglePageLayoutEditor,
                      icon: const Icon(Icons.straighten_rounded, size: 17),
                      selectedIcon: Icon(
                        Icons.straighten_rounded,
                        size: 17,
                        color: palette.accent,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: editingPageLayout
                            ? palette.selectedOverlay
                            : null,
                      ),
                      padding: EdgeInsets.zero,
                    )
                  : null,
            ),
            _ScoreViewModeControl(
              sheetView: sheetView,
              onChanged: onSheetViewChanged,
              paginatedSheet: paginatedSheet,
              onPaginatedChanged: onPaginatedSheetChanged,
              palette: palette,
            ),
          ],
        );
        final Widget header;
        if (compact || constraints.maxWidth < 1200) {
          header = Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(height: 40, child: Center(child: controls)),
              SizedBox(
                height: 40,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      leading,
                      const SizedBox(width: 12),
                      trailing,
                    ],
                  ),
                ),
              ),
            ],
          );
        } else {
          header = SizedBox(
            height: 40,
            child: LayoutBuilder(
              builder:
                  (BuildContext context, BoxConstraints headerConstraints) =>
                      Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          Positioned(
                            left: 0,
                            width: headerConstraints.maxWidth * .36,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: leading,
                            ),
                          ),
                          Center(child: controls),
                          Positioned(
                            right: 0,
                            width: headerConstraints.maxWidth * .2,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: trailing,
                            ),
                          ),
                        ],
                      ),
            ),
          );
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            SizedBox(width: double.infinity, child: header),
            Positioned(
              right: 0,
              bottom: -14,
              child: IgnorePointer(
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  child: zoomIndicatorPercent == null
                      ? const SizedBox.shrink()
                      : DecoratedBox(
                          decoration: BoxDecoration(
                            color: palette.surfaceElevated,
                            border: Border.all(color: palette.borderStrong),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            child: Text(
                              '$zoomIndicatorPercent%',
                              style: StudioTypography.figure(
                                palette,
                                size: 10.5,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ScoreViewModeControl extends StatefulWidget {
  const _ScoreViewModeControl({
    required this.sheetView,
    required this.onChanged,
    required this.paginatedSheet,
    required this.onPaginatedChanged,
    required this.palette,
  });

  final bool sheetView;
  final ValueChanged<bool> onChanged;
  final bool paginatedSheet;
  final ValueChanged<bool> onPaginatedChanged;
  final StudioPalette palette;

  @override
  State<_ScoreViewModeControl> createState() => _ScoreViewModeControlState();
}

class _ScoreViewModeControlState extends State<_ScoreViewModeControl> {
  String? _hoveredOption;

  void _toggleSheetLayout() =>
      widget.onPaginatedChanged(!widget.paginatedSheet);

  @override
  Widget build(BuildContext context) {
    Widget option({
      required String id,
      required bool selected,
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) => InkWell(
      onTap: onTap,
      onHover: (hovering) {
        if (hovering) {
          if (_hoveredOption != id) setState(() => _hoveredOption = id);
        } else if (_hoveredOption == id) {
          setState(() => _hoveredOption = null);
        }
      },
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: _hoveredOption == id
              ? widget.palette.textPrimary.withValues(
                  alpha: selected ? .18 : .08,
                )
              : selected
              ? widget.palette.textPrimary.withValues(alpha: .12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 14,
              color: selected || _hoveredOption == id
                  ? widget.palette.textPrimary
                  : widget.palette.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected || _hoveredOption == id
                    ? widget.palette.textPrimary
                    : widget.palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );

    final Widget sheetOption = Focus(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            HardwareKeyboard.instance.isShiftPressed &&
            event.logicalKey == LogicalKeyboardKey.f10) {
          _toggleSheetLayout();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: option(
        id: 'sheet',
        selected: widget.sheetView,
        icon: Icons.menu_book_rounded,
        label: 'SHEET',
        onTap: () {
          if (widget.sheetView) {
            _toggleSheetLayout();
          } else {
            widget.onChanged(true);
          }
        },
      ),
    );
    return Container(
      height: 36,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: widget.palette.surface.withValues(alpha: .55),
        border: Border.all(
          color: widget.palette.borderStrong.withValues(alpha: .8),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          option(
            id: 'sequencer',
            selected: !widget.sheetView,
            icon: Icons.grid_on_rounded,
            label: 'SEQUENCER',
            onTap: () => widget.onChanged(false),
          ),
          sheetOption,
        ],
      ),
    );
  }
}

class _VariationSelector extends StatelessWidget {
  const _VariationSelector({
    required this.variations,
    required this.activeVariationId,
    required this.palette,
    required this.onSelected,
    required this.onCreate,
    required this.onCreateFromSelection,
    required this.selectedCount,
    required this.onRename,
    required this.onDelete,
  });

  final List<PatternVariation> variations;
  final String? activeVariationId;
  final StudioPalette palette;
  final ValueChanged<String> onSelected;
  final VoidCallback onCreate;
  final VoidCallback onCreateFromSelection;
  final int selectedCount;
  final void Function(String id, String name) onRename;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    PatternVariation? active;
    for (final PatternVariation variation in variations) {
      if (variation.id == activeVariationId) active = variation;
    }
    return AttachedPopupMenuButton<String>(
      tooltip: 'Pattern variations',
      menuWidth: 220,
      onSelected: (String action) async {
        if (action == 'create') {
          onCreate();
        } else if (action == 'create-from-selection') {
          onCreateFromSelection();
        } else if (action.startsWith('select:')) {
          onSelected(action.substring(7));
        } else if (action == 'rename' && active != null) {
          final PatternVariation current = active;
          final TextEditingController input = TextEditingController(
            text: current.name,
          );
          final String? name = await showDialog<String>(
            context: context,
            builder: (BuildContext dialogContext) => AppDialog(
              eyebrow: 'Variation',
              title: 'Rename variation',
              content: TextField(
                controller: input,
                autofocus: true,
                maxLength: 32,
                onSubmitted: (String value) =>
                    Navigator.of(dialogContext).pop(value),
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              actions: <Widget>[
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
                AppButton(
                  label: 'Save',
                  variant: AppButtonVariant.primary,
                  onPressed: () => Navigator.of(dialogContext).pop(input.text),
                ),
              ],
            ),
          );
          input.dispose();
          if (name != null && name.trim().isNotEmpty) {
            onRename(current.id, name.trim());
          }
        } else if (action == 'delete' && active != null) {
          final PatternVariation current = active;
          final bool confirmed = await showAppConfirmation(
            context: context,
            title: 'Delete “${current.name}”?',
            description: 'This removes the alternate note arrangement. The action can be undone.',
            confirmLabel: 'Delete variation',
            destructive: true,
          );
          if (confirmed) onDelete(current.id);
        }
      },
      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
        if (variations.isNotEmpty)
          for (final PatternVariation variation in variations)
            CheckedPopupMenuItem<String>(
              value: 'select:${variation.id}',
              checked: variation.id == activeVariationId,
              child: Text(variation.name),
            ),
        if (variations.isNotEmpty) const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'create-from-selection',
          enabled: selectedCount > 0 && variations.length < 16,
          child: const Text('Create variation from selection'),
        ),
        PopupMenuItem<String>(
          value: 'create',
          enabled: variations.length < 16,
          child: const Text('Create variation'),
        ),
        if (active != null) ...<PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'rename',
            child: const Text('Rename current'),
          ),
          PopupMenuItem<String>(
            value: 'delete',
            child: const Text('Delete current'),
          ),
        ],
      ],
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: palette.canvas,
          border: Border.all(
            color: palette.borderStrong.withValues(alpha: .72),
          ),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'VARIATION',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                letterSpacing: .7,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              active?.name ?? '—',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 14,
              color: palette.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _VoicingSelector extends StatelessWidget {
  const _VoicingSelector({
    required this.voicing,
    required this.palette,
    required this.onChanged,
  });

  final StaffVoicing voicing;
  final StudioPalette palette;
  final ValueChanged<StaffVoicing> onChanged;

  @override
  Widget build(BuildContext context) => AttachedPopupMenuButton<StaffVoicing>(
    tooltip: 'Score voicing',
    onSelected: onChanged,
    itemBuilder: (_) => [
      for (final StaffVoicing mode in StaffVoicing.values)
        CheckedPopupMenuItem<StaffVoicing>(
          value: mode,
          checked: voicing == mode,
          child: Text(mode.label),
        ),
    ],
    child: Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: palette.canvas,
        border: Border.all(color: palette.borderStrong.withValues(alpha: .72)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'VOICING',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: .7,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            voicing.label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(width: 2),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 14,
            color: palette.textSecondary,
          ),
        ],
      ),
    ),
  );
}

class _PlaybackFilterSelector extends StatelessWidget {
  const _PlaybackFilterSelector({
    required this.filter,
    required this.palette,
    required this.onChanged,
  });

  final PlaybackFilter filter;
  final StudioPalette palette;
  final ValueChanged<PlaybackFilter> onChanged;

  @override
  Widget build(BuildContext context) => AttachedPopupMenuButton<PlaybackFilter>(
    tooltip: 'Playback mode',
    onSelected: onChanged,
    itemBuilder: (_) => [
      for (final PlaybackFilter option in PlaybackFilter.values)
        CheckedPopupMenuItem<PlaybackFilter>(
          value: option,
          checked: option == filter,
          child: Text(option.label),
        ),
    ],
    child: Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: palette.canvas,
        border: Border.all(color: palette.borderStrong.withValues(alpha: .72)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            'PLAYBACK',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: .7,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _playbackFilterShortLabel(filter),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(width: 2),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 14,
            color: palette.textSecondary,
          ),
        ],
      ),
    ),
  );

  String _playbackFilterShortLabel(PlaybackFilter value) => switch (value) {
    PlaybackFilter.all => 'Standard',
    PlaybackFilter.hands => 'Hands',
    PlaybackFilter.feet => 'Feet',
    PlaybackFilter.drums => 'Drums',
    PlaybackFilter.cymbals => 'Cymbals',
  };
}

class _CountInButton extends ConsumerWidget {
  const _CountInButton({required this.palette});

  final StudioPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackCountInSettings settings = ref.watch(playbackCountInProvider);
    final PlaybackCountInController controller = ref.read(
      playbackCountInProvider.notifier,
    );
    final ThemeData theme = Theme.of(context);
    final MenuStyle menuStyle = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(
        theme.colorScheme.surfaceContainerHighest,
      ),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(0),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(vertical: 4, horizontal: 6),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(216, 0)),
      maximumSize: const WidgetStatePropertyAll(Size(216, double.infinity)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: BorderSide(color: palette.borderStrong),
        ),
      ),
    );

    return AppMenuAnchor(
      animated: true,
      alignmentOffset: const Offset(0, 4),
      style: menuStyle,
      builder: (BuildContext context, MenuController menu, Widget? child) =>
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onSecondaryTap: () => menu.isOpen ? menu.close() : menu.open(),
            child: child,
          ),
      menuChildren: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 7),
          child: Text(
            'COUNT-IN LENGTH',
            style: theme.textTheme.labelSmall?.copyWith(
              color: palette.textSecondary,
              letterSpacing: .9,
              fontSize: 9,
            ),
          ),
        ),
        for (int bars = 1; bars <= 4; bars++)
          MenuItemButton(
            onPressed: () => controller.setBars(bars),
            leadingIcon: Icon(
              settings.bars == bars
                  ? Icons.check_rounded
                  : Icons.circle_outlined,
              size: 14,
              color: settings.bars == bars
                  ? palette.textPrimary
                  : Colors.transparent,
            ),
            child: Text('$bars ${bars == 1 ? 'bar' : 'bars'}'),
          ),
        Divider(height: 8, color: palette.border),
        MenuItemButton(
          onPressed: controller.toggleAccentFirstBeat,
          leadingIcon: Icon(
            settings.accentFirstBeat
                ? Icons.check_rounded
                : Icons.circle_outlined,
            size: 14,
            color: settings.accentFirstBeat
                ? palette.textPrimary
                : Colors.transparent,
          ),
          child: const Text('Accent first pulse'),
        ),
      ],
      child: IconButton(
        style: IconButton.styleFrom(
          minimumSize: const Size(40, 38),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          side: BorderSide(color: palette.borderStrong),
        ),
        tooltip: settings.enabled
            ? 'Count-in on · ${settings.bars} ${settings.bars == 1 ? 'bar' : 'bars'} (right-click for settings)'
            : 'Count-in off (right-click for settings)',
        onPressed: controller.toggleEnabled,
        icon: Icon(
          Icons.hourglass_bottom_rounded,
          size: 19,
          color: settings.enabled ? palette.textPrimary : null,
          shadows: settings.enabled
              ? <Shadow>[
                  Shadow(
                    color: palette.textPrimary.withValues(alpha: .28),
                    blurRadius: 3,
                  ),
                  Shadow(
                    color: palette.textPrimary.withValues(alpha: .32),
                    blurRadius: 1.3,
                  ),
                ]
              : null,
        ),
      ),
    );
  }
}

class _PlaybackControls extends ConsumerWidget {
  const _PlaybackControls({
    required this.state,
    required this.onTempoChanged,
    required this.tempoDisplayValue,
    required this.measureScopeId,
    required this.palette,
  });

  final EditorState state;
  final ValueChanged<int> onTempoChanged;
  final int? tempoDisplayValue;
  final String? measureScopeId;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(
      playbackProvider.select((value) {
        final pulse = value.playing && value.click;
        return (
          playing: value.playing,
          busy: value.busy,
          loop: value.loop,
          sectionLoop: value.sectionLoop,
          pulse: pulse,
          beat: pulse ? _beatAtTick(state.pattern, value.tick) : (0, 0),
        );
      }),
    );
    final controller = ref.read(playbackProvider.notifier);
    final beat = playback.beat;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          style: IconButton.styleFrom(
            minimumSize: const Size(40, 38),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            side: BorderSide(color: palette.borderStrong),
          ),
          tooltip: playback.playing ? 'Stop playback' : 'Play pattern',
          onPressed: () => controller.toggle(measureScopeId: measureScopeId),
          icon: Icon(
            playback.playing || playback.busy
                ? Icons.stop_rounded
                : Icons.play_arrow_rounded,
          ),
        ),
        const SizedBox(width: 8),
        _TempoPulse(
          tempo: tempoDisplayValue ?? state.tempoControlValue,
          onTempoChanged: onTempoChanged,
          palette: palette,
          active: playback.pulse,
          beatKey: '${beat.$1}:${beat.$2}',
          downbeat: beat.$2 == 0,
        ),
        const SizedBox(width: 8),
        _CountInButton(palette: palette),
        const SizedBox(width: 4),
        _MetronomeSettingsButton(palette: palette),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onSecondaryTap: () =>
              controller.toggleSectionLoop(measureScopeId: measureScopeId),
          child: IconButton(
            tooltip: playback.sectionLoop
                ? 'Loop section (right-click to disable)'
                : 'Loop playback (right-click for section loop)',
            onPressed: () =>
                controller.toggleLoop(measureScopeId: measureScopeId),
            icon: playback.sectionLoop
                ? const _SectionLoopGlyph()
                : Icon(
                    Icons.repeat,
                    size: 19,
                    color: playback.loop ? palette.textPrimary : null,
                    shadows: playback.loop
                        ? <Shadow>[
                            Shadow(
                              color: palette.textPrimary.withValues(alpha: .28),
                              blurRadius: 3,
                            ),
                            Shadow(
                              color: palette.textPrimary.withValues(alpha: .32),
                              blurRadius: 1.3,
                            ),
                          ]
                        : null,
                  ),
          ),
        ),
      ],
    );
  }
}

class _SectionLoopGlyph extends StatelessWidget {
  const _SectionLoopGlyph();

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 30,
    child: Stack(
      alignment: Alignment.center,
      children: <Widget>[
        Icon(
          Icons.repeat,
          size: 19,
          color: Colors.white,
          shadows: <Shadow>[
            Shadow(color: Colors.white.withValues(alpha: .28), blurRadius: 3),
            Shadow(color: Colors.white.withValues(alpha: .32), blurRadius: 1.3),
          ],
        ),
        const CustomPaint(
          size: Size.square(30),
          painter: _SectionLoopGlyphPainter(),
        ),
      ],
    ),
  );
}

class _SectionLoopGlyphPainter extends CustomPainter {
  const _SectionLoopGlyphPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter;
    final double left = size.width * .07;
    final double right = size.width * .93;
    final double top = size.height * .13;
    final double bottom = size.height * .87;
    final double bracket = size.width * .10;

    canvas
      ..drawLine(Offset(left + bracket, top), Offset(left, top), paint)
      ..drawLine(Offset(left, top), Offset(left, bottom), paint)
      ..drawLine(Offset(left, bottom), Offset(left + bracket, bottom), paint)
      ..drawLine(Offset(right - bracket, top), Offset(right, top), paint)
      ..drawLine(Offset(right, top), Offset(right, bottom), paint)
      ..drawLine(Offset(right, bottom), Offset(right - bracket, bottom), paint);
  }

  @override
  bool shouldRepaint(_SectionLoopGlyphPainter oldDelegate) => false;
}

class _MetronomeSettingsButton extends ConsumerStatefulWidget {
  const _MetronomeSettingsButton({required this.palette});

  final StudioPalette palette;

  @override
  ConsumerState<_MetronomeSettingsButton> createState() =>
      _MetronomeSettingsButtonState();
}

class _MetronomeSettingsButtonState
    extends ConsumerState<_MetronomeSettingsButton> {
  static const Duration _closeDelay = Duration(milliseconds: 250);

  final MenuController _menuController = MenuController();
  final GlobalKey _metronomeAnchorKey = GlobalKey();
  Timer? _closeTimer;

  void _onHover(bool hovering) {
    _closeTimer?.cancel();
    if (!hovering && _menuController.isOpen) {
      _closeTimer = Timer(_closeDelay, () {
        if (mounted && !_isHoveringTrigger && !_isHoveringMenu) {
          _menuController.close();
        }
      });
    }
  }

  bool _isHoveringTrigger = false;
  bool _isHoveringMenu = false;

  void _onTriggerHover(bool hovering) {
    _isHoveringTrigger = hovering;
    _onHover(hovering || _isHoveringMenu);
  }

  void _onMenuHover(bool hovering) {
    _isHoveringMenu = hovering;
    _onHover(hovering || _isHoveringTrigger);
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playback = ref.watch(
      playbackProvider.select(
        (value) => (
          click: value.click,
          clickOnly: value.clickOnly,
          metronomeRate: value.metronomeRate,
        ),
      ),
    );
    final controller = ref.read(playbackProvider.notifier);
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = widget.palette;
    final menuItemStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(228, 38)),
      fixedSize: const WidgetStatePropertyAll(Size(228, 38)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      alignment: Alignment.centerLeft,
      foregroundColor: WidgetStatePropertyAll(palette.textPrimary),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)) {
          return palette.hoverOverlay;
        }
        return Colors.transparent;
      }),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      shape: WidgetStateProperty.resolveWith<OutlinedBorder>((states) {
        final bool hovered =
            states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused);
        return RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm),
          side: BorderSide(
            color: hovered ? palette.borderStrong : Colors.transparent,
          ),
        );
      }),
    );

    return AppMenuAnchor(
      controller: _menuController,
      animated: true,
      alignmentOffset: const Offset(0, 4),
      onClose: () {
        _closeTimer?.cancel();
        _isHoveringMenu = false;
      },
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(
          theme.colorScheme.surfaceContainerHighest,
        ),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        minimumSize: const WidgetStatePropertyAll(Size(252, 0)),
        maximumSize: const WidgetStatePropertyAll(Size(252, double.infinity)),
        // Center the settings panel directly under the metronome button, as in
        // the reference. MenuAnchor otherwise pins its left edge to the icon.
        alignment: AlignmentDirectional.topCenter,
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
            side: BorderSide(color: palette.borderStrong),
          ),
        ),
      ),
      menuChildren: <Widget>[
        MouseRegion(
          onEnter: (_) => _onMenuHover(true),
          onExit: (_) => _onMenuHover(false),
          child: SizedBox(
            width: 252,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                    child: Text(
                      'METRONOME',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.textSecondary,
                        letterSpacing: .9,
                        fontSize: 9,
                      ),
                    ),
                  ),
                  MenuItemButton(
                    style: menuItemStyle,
                    onPressed: () =>
                        controller.setClickOnly(!playback.clickOnly),
                    leadingIcon: Icon(
                      Icons.volume_off_outlined,
                      size: 16,
                      color: palette.textSecondary,
                    ),
                    trailingIcon: playback.clickOnly
                        ? Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: palette.textPrimary,
                          )
                        : const SizedBox(width: 16),
                    child: const Text('Click only'),
                  ),
                  const Divider(height: 12, indent: 8, endIndent: 8),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                    child: Text(
                      'CLICK RATE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.textSecondary,
                        letterSpacing: .9,
                        fontSize: 9,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final rate in MetronomeRate.values) ...[
                          if (rate != MetronomeRate.quarter)
                            const SizedBox(width: 8),
                          _MetronomeRateButton(
                            rate: rate,
                            selected: playback.metronomeRate == rate,
                            palette: palette,
                            onPressed: () => controller.setMetronomeRate(rate),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      builder: (context, menuController, child) => MouseRegion(
        onEnter: (_) => _onTriggerHover(true),
        onExit: (_) => _onTriggerHover(false),
        child: GestureDetector(
          key: _metronomeAnchorKey,
          onSecondaryTapDown: (_) {
            if (menuController.isOpen) {
              menuController.close();
            } else {
              final box =
                  _metronomeAnchorKey.currentContext!.findRenderObject()!
                      as RenderBox;
              const double menuWidth = 252;
              menuController.open(
                position: Offset(
                  (box.size.width - menuWidth) / 2,
                  box.size.height + 4,
                ),
              );
            }
          },
          child: IconButton(
            style: IconButton.styleFrom(
              minimumSize: const Size(40, 38),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              side: BorderSide(color: palette.borderStrong),
            ),
            tooltip: playback.click
                ? 'Turn metronome off · right-click for settings'
                : 'Turn metronome on · right-click for settings',
            onPressed: controller.toggleClick,
            icon: Icon(
              Icons.timer_outlined,
              size: 19,
              color: playback.click ? palette.textPrimary : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _MetronomeRateButton extends StatelessWidget {
  const _MetronomeRateButton({
    required this.rate,
    required this.selected,
    required this.palette,
    required this.onPressed,
  });

  final MetronomeRate rate;
  final bool selected;
  final StudioPalette palette;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: rate.label,
    onPressed: onPressed,
    style: ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(38, 38)),
      fixedSize: const WidgetStatePropertyAll(Size(38, 38)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (selected) return palette.surfaceInteractive;
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)) {
          return palette.hoverOverlay;
        }
        return Colors.transparent;
      }),
      side: WidgetStateProperty.resolveWith((states) {
        final bool highlighted =
            selected ||
            states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused);
        return BorderSide(
          color: highlighted ? palette.borderStrong : palette.border,
        );
      }),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    icon: CustomPaint(
      size: const Size(24, 26),
      painter: ScoreDurationGlyphPainter(
        color: palette.textPrimary,
        flags: switch (rate) {
          MetronomeRate.quarter => 0,
          MetronomeRate.eighth => 1,
          MetronomeRate.sixteenth => 2,
        },
      ),
    ),
  );
}

/// A soft white shadow gives the tempo display a short pulse on each metronome
/// beat. Beat changes come from the audio player's playhead position.
class _TempoPulse extends StatefulWidget {
  const _TempoPulse({
    required this.tempo,
    required this.onTempoChanged,
    required this.palette,
    required this.active,
    required this.beatKey,
    required this.downbeat,
  });

  final int tempo;
  final ValueChanged<int> onTempoChanged;
  final StudioPalette palette;
  final bool active;
  final String beatKey;
  final bool downbeat;

  @override
  State<_TempoPulse> createState() => _TempoPulseState();
}

class _TempoPulseState extends State<_TempoPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void didUpdateWidget(covariant _TempoPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      _pulse.value = 0;
    } else if (!oldWidget.active || widget.beatKey != oldWidget.beatKey) {
      _pulse.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _pulse,
    builder: (BuildContext context, Widget? child) {
      final intensity = widget.active
          ? (1 - Curves.easeOut.transform(_pulse.value)) *
                (widget.downbeat ? 0.82 : 0.56)
          : 0.0;
      return TempoControl(
        tempo: widget.tempo,
        onChanged: widget.onTempoChanged,
        palette: widget.palette,
        pulseIntensity: intensity,
      );
    },
  );
}

(int, int) _beatAtTick(DrumPattern pattern, double tick) {
  var offset = 0;
  for (
    var measureIndex = 0;
    measureIndex < pattern.measures.length;
    measureIndex++
  ) {
    final measure = pattern.measures[measureIndex];
    final end = offset + measure.lengthTicks;
    if (tick < end || measureIndex == pattern.measures.length - 1) {
      final beat =
          ((tick - offset).clamp(0, measure.lengthTicks - 1) /
                  measure.timeSignature.pulseTicks)
              .floor();
      return (measureIndex, beat);
    }
    offset = end;
  }
  return (0, 0);
}
