import '../../../projects/presentation/project_actions.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../app/widgets/studio_brand.dart';
import '../../../../core/utilities/platform_shortcuts.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/app_toolbar.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/time_signature.dart';
import '../controllers/editor_state.dart';

/// Title bar: product identity, current chart, and global history actions.
class EditorMasthead extends StatelessWidget {
  const EditorMasthead({
    super.key,
    required this.state,
    required this.onUndo,
    required this.onRedo,
    required this.onShowHelp,
    required this.onOpenMetronome,
    required this.onOpenRhythmDictation,
    required this.onOpenPractice,
    required this.onOpenMixer,
    required this.onRename,
    required this.onNameEditingChanged,
  });

  final EditorState state;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onShowHelp;
  final VoidCallback onOpenMetronome;
  final VoidCallback onOpenRhythmDictation;
  final VoidCallback onOpenPractice;
  final VoidCallback onOpenMixer;

  /// Called with the trimmed text once inline editing is committed.
  final ValueChanged<String> onRename;

  /// Lets the screen suspend global shortcuts while the name is being typed.
  final ValueChanged<bool> onNameEditingChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 880;
        final bool showTitle = !compact;
        final bool short = MediaQuery.sizeOf(context).height < 440;
        if (constraints.maxWidth < 480) {
          return AppToolbar(
            height: short ? 48 : 60,
            child: Row(
              children: [
                if (constraints.maxWidth >= 370)
                  const Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: StudioBrand(showSubtitle: false),
                    ),
                  ),
                Expanded(
                  child: _ProjectName(
                    name: state.pattern.name,
                    onSubmitted: onRename,
                    onEditingChanged: onNameEditingChanged,
                  ),
                ),
                const ProjectActions(),
                AppIconButton(
                  icon: Icons.undo_rounded,
                  tooltip: 'Undo (${PlatformShortcuts.undo})',
                  onPressed: state.canUndo ? onUndo : null,
                  size: 36,
                ),
                AppIconButton(
                  icon: Icons.help_outline_rounded,
                  tooltip: 'Help and shortcuts',
                  onPressed: onShowHelp,
                  size: 36,
                ),
                PopupMenuButton<VoidCallback>(
                  tooltip: 'Studio tools',
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      enabled: state.canRedo,
                      value: onRedo,
                      child: const Text('Redo'),
                    ),
                    PopupMenuItem(
                      value: onOpenMetronome,
                      child: const Text('Metronome'),
                    ),
                    PopupMenuItem(
                      value: onOpenRhythmDictation,
                      child: const Text('Rhythm dictation'),
                    ),
                    PopupMenuItem(
                      value: onOpenPractice,
                      child: const Text('Practice this groove'),
                    ),
                    PopupMenuItem(
                      value: onOpenMixer,
                      child: const Text('Kit mixer'),
                    ),
                  ],
                ),
              ],
            ),
          );
        }
        return AppToolbar(
          height: short
              ? 48
              : compact
              ? 60
              : 82,
          color: Colors.transparent,
          child: Row(
            children: <Widget>[
              if (compact)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: StudioBrand(showSubtitle: false),
                  ),
                )
              else
                const StudioBrand(),
              if (showTitle) ...<Widget>[
                const SizedBox(width: AppSpacing.xl),
                Container(width: 1, height: 20, color: palette.border),
                const SizedBox(width: AppSpacing.xl),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: IntrinsicWidth(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _ProjectName(
                            name: state.pattern.name,
                            onSubmitted: onRename,
                            onEditingChanged: onNameEditingChanged,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _metaLine(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: StudioTypography.overline(
                              palette,
                              color: palette.textDisabled,
                            ).copyWith(fontSize: 10, letterSpacing: 0.7),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const ProjectActions(),
              AppIconButton(
                icon: Icons.undo_rounded,
                tooltip: 'Undo (${PlatformShortcuts.undo})',
                onPressed: state.canUndo ? onUndo : null,
                size: compact ? 36 : 46,
              ),
              const SizedBox(width: AppSpacing.xs),
              AppIconButton(
                icon: Icons.redo_rounded,
                tooltip: 'Redo (${PlatformShortcuts.redo})',
                onPressed: state.canRedo ? onRedo : null,
                size: compact ? 36 : 38,
              ),
              const SizedBox(width: AppSpacing.xs),
              AppIconButton(
                icon: Icons.timer_outlined,
                tooltip: 'Open standalone metronome',
                onPressed: onOpenMetronome,
                size: compact ? 36 : 38,
              ),
              const SizedBox(width: AppSpacing.xs),
              AppIconButton(
                icon: Icons.hearing_rounded,
                tooltip: 'Open rhythm dictation',
                onPressed: onOpenRhythmDictation,
                size: compact ? 36 : 38,
              ),
              const SizedBox(width: AppSpacing.xs),
              AppIconButton(
                icon: Icons.fitness_center_rounded,
                tooltip: 'Practice this groove',
                onPressed: onOpenPractice,
                size: compact ? 36 : 38,
              ),
              AppIconButton(
                icon: Icons.tune_rounded,
                tooltip: 'Kit mixer',
                onPressed: onOpenMixer,
                size: compact ? 36 : 38,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Container(width: 1, height: 18, color: palette.border),
              ),
              AppIconButton(
                icon: Icons.help_outline_rounded,
                tooltip: 'Help and shortcuts',
                onPressed: onShowHelp,
                size: compact ? 36 : 38,
              ),
            ],
          ),
        );
      },
    );
  }

  String _metaLine() {
    final Set<TimeSignature> signatures = state.pattern.measures
        .map((Measure m) => m.timeSignature)
        .toSet();
    final String meter = signatures.length == 1
        ? signatures.first.label
        : 'Variable meter';
    final String measures =
        '${state.pattern.measureCount} ${state.pattern.measureCount == 1 ? 'measure' : 'measures'}';
    return '$measures  ·  ${state.pattern.tempo} BPM  ·  $meter';
  }
}

/// Project name in the masthead. Hovering glows like the meter glyphs in the
/// staff; a left click swaps the label for an inline field. Enter or a click
/// elsewhere commits, Escape reverts. A blank or unchanged name does nothing.
class _ProjectName extends StatefulWidget {
  const _ProjectName({
    required this.name,
    required this.onSubmitted,
    required this.onEditingChanged,
  });

  final String name;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<bool> onEditingChanged;

  @override
  State<_ProjectName> createState() => _ProjectNameState();
}

class _ProjectNameState extends State<_ProjectName> {
  static const int _maxLength = 120;
  static const double _rowHeight = 28;

  late final TextEditingController _controller = TextEditingController(
    text: widget.name,
  );
  final FocusNode _focusNode = FocusNode(debugLabel: 'project-name');

  bool _editing = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _editing) _commit();
  }

  void _startEditing() {
    if (_editing) return;
    _controller.text = widget.name;
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.name.length,
    );
    setState(() => _editing = true);
    widget.onEditingChanged(true);
    _focusNode.requestFocus();
  }

  void _cancel() {
    if (!_editing) return;
    setState(() => _editing = false);
    widget.onEditingChanged(false);
    _focusNode.unfocus();
  }

  void _commit() {
    if (!_editing) return;
    final String next = _controller.text.trim();
    setState(() => _editing = false);
    widget.onEditingChanged(false);
    _focusNode.unfocus();
    if (next.isEmpty || next == widget.name) return;
    widget.onSubmitted(next);
  }

  List<Shadow> _glow(Color color) => <Shadow>[
    Shadow(color: color.withValues(alpha: 0.45), blurRadius: 5),
    Shadow(color: color.withValues(alpha: 0.35), blurRadius: 1.6),
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    final TextStyle baseStyle =
        theme.textTheme.titleMedium?.copyWith(fontSize: 13, letterSpacing: 0) ??
        const TextStyle(fontSize: 13);
    final Color color = baseStyle.color ?? palette.textPrimary;

    if (_editing) {
      final OutlineInputBorder border = OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.xs),
        borderSide: BorderSide(color: palette.border),
      );
      return SizedBox(
        height: _rowHeight,
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): _cancel,
          },
          child: TextField(
            key: const Key('project-name-field'),
            controller: _controller,
            focusNode: _focusNode,
            autofocus: true,
            maxLines: 1,
            textAlignVertical: TextAlignVertical.center,
            textInputAction: TextInputAction.done,
            inputFormatters: <TextInputFormatter>[
              LengthLimitingTextInputFormatter(_maxLength),
            ],
            style: baseStyle.copyWith(color: color),
            cursorColor: color,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: palette.canvas,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: BorderSide(color: palette.borderStrong),
              ),
            ),
            onSubmitted: (_) => _commit(),
            onTapOutside: (_) => _commit(),
          ),
        ),
      );
    }

    return Tooltip(
      message: 'Click to rename this project',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _startEditing,
          child: SizedBox(
            height: _rowHeight,
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedDefaultTextStyle(
                key: const Key('project-name'),
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                style: baseStyle.copyWith(
                  color: color,
                  shadows: _hovered ? _glow(color) : null,
                ),
                child: Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
