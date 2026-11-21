import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/studio_navigation.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/widgets/studio_brand.dart';

import '../../projects/data/project_database.dart';
import '../data/recent_projects.dart';

StudioPalette _palette(BuildContext context) =>
    Theme.of(context).extension<StudioPalette>() ?? StudioPalette.dark;

class HomeDashboard extends ConsumerWidget {
  const HomeDashboard({
    super.key,
    required this.onNew,
    required this.onLibrary,
    required this.onImport,
    required this.onTemplates,
    required this.onRudiments,
    required this.onSettings,
    required this.onEditor,
    required this.onTool,
    required this.onOpen,
    required this.onDelete,
  });
  final VoidCallback onNew,
      onLibrary,
      onImport,
      onTemplates,
      onRudiments,
      onSettings,
      onEditor;
  final ValueChanged<StudioTool> onTool;
  final ValueChanged<String> onOpen, onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(studioNavigationProvider);
    return Scaffold(
      backgroundColor: _palette(context).background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxWidth < 900 && box.maxHeight > box.maxWidth;
            final scale = math.min(box.maxWidth / 1672, box.maxHeight / 941);
            final design = Size(box.maxWidth / scale, box.maxHeight / scale);
            return Stack(
              children: [
                Positioned.fill(child: _HomeBackdrop()),
                Positioned.fill(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox(
                      key: ValueKey('home-fit-canvas'),
                      width: compact ? 390 : design.width,
                      height: compact ? 680 : design.height,
                      child: compact
                          ? _compact(context, ref)
                          : _desktop(context, ref, design),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _desktop(BuildContext context, WidgetRef ref, Size design) {
    final modesTop = design.height - 357;
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 188,
          child: SizedBox(
            key: const ValueKey('home-sidebar'),
            child: _sidebar(context, ref),
          ),
        ),
        Positioned(
          left: 251,
          top: 184,
          width: 990,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 49,
                height: 2,
                color: _palette(context).accentSecondary,
              ),
              SizedBox(height: 19),
              Text(
                'CREATE. EDIT. PLAY.',
                style: TextStyle(
                  fontSize: 56,
                  height: 1.15,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w600,
                  color: _palette(context).textPrimary,
                ),
              ),
              SizedBox(height: 16),
              Text(
                'The modern drum notation studio\nfor creators and performers.',
                style: TextStyle(
                  fontSize: 25,
                  height: 1.3,
                  color: _palette(context).textSecondary,
                ),
              ),
              SizedBox(height: 49),
              Row(
                children: [
                  SizedBox(
                    width: 242,
                    child: _action(
                      context,
                      'Create New Project',
                      Icons.play_arrow_outlined,
                      onNew,
                      primary: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          left: 240,
          top: modesTop,
          width: design.width - 655,
          height: 194,
          child: Row(
            key: ValueKey('home-mode-cards'),
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i != 0) SizedBox(width: 23),
                Expanded(
                  child: _HomeModeCard(index: i, onTap: _modeAction(i)),
                ),
              ],
            ],
          ),
        ),
        Positioned(
          right: 34,
          top: 140,
          width: 348,
          height: modesTop + 194 - 140,
          child: _panel(
            context,
            key: ValueKey('home-recent-projects'),
            child: _recentContent(context, ref),
          ),
        ),
        Positioned(
          left: 240,
          top: design.height - 88,
          width: design.width - 274,
          height: 64,
          child: _panel(
            context,
            key: const ValueKey('home-footer'),
            child: Row(
              children: [
                SizedBox(width: 24),
                SizedBox(
                  width: 111,
                  height: 32,
                  child: CustomPaint(painter: _FooterMark(_palette(context))),
                ),
                SizedBox(width: 24),
                Expanded(
                  child: Text(
                    'Your ultimate drum notation companion',
                    style: TextStyle(
                      fontSize: 13,
                      color: _palette(context).textSecondary,
                    ),
                  ),
                ),
                Icon(
                  Icons.keyboard_double_arrow_right_rounded,
                  size: 36,
                  color: _palette(context).textDisabled,
                ),
                SizedBox(width: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  VoidCallback _modeAction(int index) => switch (index) {
    0 => onEditor,
    1 => () => onTool(StudioTool.metronome),
    2 => () => onTool(StudioTool.rhythmTrainer),
    _ => () => onTool(StudioTool.practice),
  };

  Widget _compact(BuildContext context, WidgetRef ref) => Padding(
    padding: EdgeInsets.all(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _mobileNavigation(context, ref),
        SizedBox(height: 24),
        Container(
          width: 42,
          height: 2,
          color: _palette(context).accentSecondary,
        ),
        SizedBox(height: 14),
        SizedBox(
          height: 34,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'CREATE. EDIT. PLAY.',
              style: TextStyle(
                fontSize: 29,
                height: 1.12,
                fontWeight: FontWeight.w600,
                letterSpacing: .4,
              ),
            ),
          ),
        ),
        SizedBox(height: 10),
        SizedBox(
          height: 42,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'The modern drum notation studio\nfor creators and performers.',
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: _palette(context).textSecondary,
              ),
            ),
          ),
        ),
        SizedBox(height: 19),
        SizedBox(
          width: double.infinity,
          child: _compactAction(
            context,
            'Create New Project',
            onNew,
            primary: true,
          ),
        ),
        SizedBox(height: 22),
        SizedBox(
          height: 214,
          child: Column(
            children: [
              for (var row = 0; row < 2; row++) ...[
                if (row != 0) SizedBox(height: 10),
                Expanded(
                  child: Row(
                    children: [
                      for (var col = 0; col < 2; col++) ...[
                        if (col != 0) SizedBox(width: 10),
                        Expanded(
                          child: _HomeModeCard(
                            index: row * 2 + col,
                            compact: true,
                            onTap: _modeAction(row * 2 + col),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: 16),
        Expanded(child: _compactRecent(context, ref)),
        SizedBox(height: 12),
        Text(
          'OSTINATO  /  YOUR RHYTHM. YOUR STUDIO.',
          style: TextStyle(
            fontSize: 9,
            letterSpacing: .8,
            color: _palette(context).textDisabled,
          ),
        ),
      ],
    ),
  );

  Widget _compactRecent(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(homeProjectsProvider);
    final history = ref.watch(recentProjectsProvider);
    return _panel(
      context,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.history_rounded, size: 18),
                SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Recent Projects',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: onLibrary,
                  child: Text('See all \u2192', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: projects.when(
                  loading: () => LinearProgressIndicator(minHeight: 1),
                  error: (_, _) => TextButton(
                    onPressed: () => ref.invalidate(homeProjectsProvider),
                    child: Text('Retry'),
                  ),
                  data: (items) {
                    final recent =
                        items.where((p) => history.containsKey(p.id)).toList()
                          ..sort(
                            (a, b) => history[b.id]!.compareTo(history[a.id]!),
                          );
                    if (recent.isEmpty) {
                      return Text(
                        'Your next groove starts here.',
                        style: TextStyle(
                          fontSize: 12,
                          color: _palette(context).textSecondary,
                        ),
                      );
                    }
                    final p = recent.first;
                    return InkWell(
                      onTap: () => onOpen(p.id),
                      child: SizedBox(
                        height: 40,
                        child: Row(
                          children: [
                            Icon(Icons.audio_file_outlined, size: 23),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(Icons.arrow_forward_rounded, size: 18),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _compactAction(
    BuildContext context,
    String text,
    VoidCallback onTap, {
    bool primary = false,
  }) => SizedBox(
    height: 43,
    child: primary
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: _palette(context).textPrimary,
              foregroundColor: Colors.black,
              padding: EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(text, style: TextStyle(fontSize: 12, letterSpacing: 0)),
          )
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(text, style: TextStyle(fontSize: 12, letterSpacing: 0)),
          ),
  );

  Widget _sidebar(BuildContext context, WidgetRef ref) => Container(
    decoration: BoxDecoration(
      color: _palette(context).background.withValues(alpha: .96),
      border: Border(right: BorderSide(color: _palette(context).border)),
    ),
    child: Column(
      children: [
        SizedBox(height: 46),
        StudioLogoMark(
          asset: 'assets/branding/logo-mark.png',
          size: 78,
          hoverEnabled: ref
              .read(studioNavigationProvider.notifier)
              .hasPreviousSurface,
          onTap: ref.read(studioNavigationProvider.notifier).hasPreviousSurface
              ? () => ref
                    .read(studioNavigationProvider.notifier)
                    .returnToPrevious()
              : null,
        ),
        SizedBox(height: 12),
        Text(
          'OSTINATO',
          style: TextStyle(
            fontSize: 18,
            letterSpacing: 3,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'DRUM NOTATION STUDIO',
          style: TextStyle(
            fontSize: 8,
            color: _palette(context).textDisabled,
            letterSpacing: .6,
          ),
        ),
        SizedBox(height: 44),
        _nav(context, 'Projects', Icons.folder_open_outlined, onLibrary),
        _nav(context, 'Templates', Icons.grid_view_rounded, onTemplates),
        _nav(context, 'Rudiments', Icons.queue_music_rounded, onRudiments),
        _nav(context, 'Settings', Icons.settings_outlined, onSettings),
        _nav(
          context,
          'About',
          Icons.info_outline_rounded,
          () => _about(context),
        ),
        Spacer(),
        Padding(
          padding: EdgeInsets.all(26),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'v0.2.0\nWEB EDITION',
              style: TextStyle(
                fontSize: 9,
                height: 1.8,
                color: _palette(context).textDisabled,
                letterSpacing: .8,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _mobileNavigation(BuildContext context, WidgetRef ref) => Row(
    children: [
      StudioLogoMark(
        asset: 'assets/branding/logo-mark.png',
        size: 40,
        hoverEnabled: ref
            .read(studioNavigationProvider.notifier)
            .hasPreviousSurface,
        onTap: ref.read(studioNavigationProvider.notifier).hasPreviousSurface
            ? () =>
                  ref.read(studioNavigationProvider.notifier).returnToPrevious()
            : null,
      ),
      SizedBox(width: 12),
      Expanded(
        child: Text(
          'OSTINATO',
          style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.w600),
        ),
      ),
      PopupMenuButton<String>(
        tooltip: 'Home navigation',
        onSelected: (v) {
          switch (v) {
            case 'Projects':
              onLibrary();
            case 'Templates':
              onTemplates();
            case 'Rudiments':
              onRudiments();
            case 'Settings':
              onSettings();
            case 'About':
              _about(context);
          }
        },
        itemBuilder: (_) => [
          for (final title in [
            'Projects',
            'Templates',
            'Rudiments',
            'Settings',
            'About',
          ])
            PopupMenuItem(value: title, child: Text(title)),
        ],
      ),
    ],
  );
  Widget _nav(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback action, {
    bool selected = false,
  }) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: action,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 53,
          padding: EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected
                  ? _palette(context).borderStrong
                  : Colors.transparent,
            ),
            gradient: selected
                ? LinearGradient(
                    colors: [
                      _palette(context).surfaceInteractive,
                      _palette(context).surface,
                    ],
                  )
                : null,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 22,
                color: selected
                    ? _palette(context).textPrimary
                    : _palette(context).textSecondary,
              ),
              SizedBox(width: 13),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: selected
                        ? _palette(context).textPrimary
                        : _palette(context).textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _recentContent(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(homeProjectsProvider);
    final history = ref.watch(recentProjectsProvider);
    return Padding(
      padding: EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history_rounded, size: 23),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Recent Projects',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                ),
              ),
              TextButton(
                onPressed: onLibrary,
                child: Text('See all \u2192', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          SizedBox(height: 16),
          projects.when(
            loading: () => Padding(
              padding: EdgeInsets.all(24),
              child: LinearProgressIndicator(minHeight: 1),
            ),
            error: (e, s) => Column(
              children: [
                Text(
                  'Could not load projects.',
                  style: TextStyle(fontSize: 12),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(homeProjectsProvider),
                  child: Text('Retry'),
                ),
              ],
            ),
            data: (items) {
              final recent =
                  items.where((p) => history.containsKey(p.id)).toList()
                    ..sort((a, b) => history[b.id]!.compareTo(history[a.id]!));
              if (recent.isEmpty) {
                return Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.library_music_outlined,
                        size: 36,
                        color: _palette(context).textDisabled,
                      ),
                      SizedBox(height: 20),
                      Text(
                        'Your next groove starts here.',
                        style: TextStyle(fontSize: 14),
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Open a saved project to find it here\nthe next time you return.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.8,
                          color: _palette(context).textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: [
                  for (final p in recent.take(6))
                    _recentRow(context, p, history[p.id]!),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _recentRow(BuildContext context, Project p, int opened) => Padding(
    padding: EdgeInsets.symmetric(vertical: 4),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onOpen(p.id),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Container(
                width: 35,
                height: 42,
                decoration: BoxDecoration(
                  color: _palette(context).surfaceElevated,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: _palette(context).borderStrong),
                ),
                child: Icon(
                  Icons.audio_file_outlined,
                  size: 23,
                  color: _palette(context).textPrimary,
                ),
              ),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13),
                    ),
                    SizedBox(height: 5),
                    Text(
                      _relative(opened),
                      style: TextStyle(
                        fontSize: 11,
                        color: _palette(context).textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Project actions: ${p.name}',
                icon: Icon(
                  Icons.more_vert,
                  size: 17,
                  color: _palette(context).textDisabled,
                ),
                onSelected: (value) {
                  if (value == 'open') {
                    onOpen(p.id);
                  } else {
                    onDelete(p.id);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'open', child: Text('Open project')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete saved project'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  static String _relative(int stamp) {
    final d = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(stamp),
    );
    return d.inMinutes < 1
        ? 'Just opened'
        : d.inHours < 1
        ? '${d.inMinutes}m ago'
        : d.inDays < 1
        ? '${d.inHours}h ago'
        : '${d.inDays}d ago';
  }

  static Widget _panel(
    BuildContext context, {
    Key? key,
    required Widget child,
  }) => Container(
    key: key,
    decoration: BoxDecoration(
      color: _palette(context).surface.withValues(alpha: .88),
      border: Border.all(color: _palette(context).border),
      borderRadius: BorderRadius.circular(14),
      boxShadow: [
        BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 12)),
      ],
    ),
    child: child,
  );
  static Widget _action(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback callback, {
    bool primary = false,
  }) => SizedBox(
    height: 52,
    child: primary
        ? FilledButton.icon(
            onPressed: callback,
            style: FilledButton.styleFrom(
              backgroundColor: _palette(context).textPrimary,
              foregroundColor: _palette(context).background,
              padding: EdgeInsets.symmetric(horizontal: 22),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            icon: Icon(icon, size: 24),
            label: Text(
              title,
              style: TextStyle(
                fontSize: 16,
                letterSpacing: 0,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        : OutlinedButton.icon(
            onPressed: callback,
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: 22),
              side: BorderSide(color: _palette(context).borderStrong),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            icon: Icon(icon, size: 22),
            label: Text(
              title,
              style: TextStyle(fontSize: 16, letterSpacing: 0),
            ),
          ),
  );
  void _about(BuildContext context) => showAboutDialog(
    context: context,
    applicationName: 'Ostinato',
    applicationIcon: Image.asset(
      'assets/branding/logo-mark.png',
      width: 52,
      height: 52,
    ),
    children: [
      Text('Drum Notation Studio\nCreate, edit and practice your rhythm.'),
    ],
  );
}

class _HomeBackdrop extends StatelessWidget {
  const _HomeBackdrop();
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/branding/home-drums-cyberpunk.png',
          color: _palette(context).accentSecondary,
          colorBlendMode: BlendMode.modulate,
          fit: BoxFit.cover,
          alignment: Alignment.centerRight,
          filterQuality: FilterQuality.high,
          excludeFromSemantics: true,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0x30000000), Color(0x08000000), Color(0x40000000)],
              stops: [0, .58, 1],
            ),
          ),
        ),
        IgnorePointer(
          child: CustomPaint(painter: _HomeGrid(_palette(context))),
        ),
      ],
    ),
  );
}

class _HomeModeCard extends StatelessWidget {
  const _HomeModeCard({
    required this.index,
    required this.onTap,
    this.compact = false,
  });
  final int index;
  final VoidCallback onTap;
  final bool compact;
  static const titles = [
    'Editor',
    'Metronome',
    'Rhythm Trainer',
    'Practice Mode',
  ];
  static const descriptions = [
    'Compose and edit\ndrum notation',
    'Find your pulse\nand keep your time',
    'Improve your timing\nand accuracy',
    'Loop, repeat, and\nmaster your grooves',
  ];
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          _palette(context).surface.withValues(alpha: .94),
          _palette(context).background.withValues(alpha: .96),
        ],
      ),
      border: Border.all(color: _palette(context).border),
      borderRadius: BorderRadius.circular(13),
      boxShadow: [
        BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 8)),
      ],
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        hoverColor: _palette(context).hoverOverlay,
        child: Padding(
          padding: EdgeInsets.all(compact ? 13 : 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: compact ? 44 : 72,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: compact ? 42 : 68,
                    height: compact ? 42 : 68,
                    child: CustomPaint(
                      painter: _HomeModeGlyph(index, _palette(context)),
                    ),
                  ),
                ),
              ),
              SizedBox(height: compact ? 5 : 10),
              Text(
                titles[index],
                maxLines: 1,
                style: TextStyle(
                  fontSize: compact ? 14 : 19,
                  fontWeight: FontWeight.w500,
                  color: _palette(context).textPrimary,
                ),
              ),
              if (!compact) ...[
                SizedBox(height: 7),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          descriptions[index],
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.3,
                            color: _palette(context).textSecondary,
                          ),
                        ),
                      ),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: _palette(context).border),
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 17,
                          color: _palette(context).textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Original vectors, with one optical weight across all four mode cards.
class _HomeModeGlyph extends CustomPainter {
  _HomeModeGlyph(this.index, this.palette);
  final StudioPalette palette;
  final int index;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 72, size.height / 72);
    final pen = Paint()
      ..color = palette.textPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = palette.textPrimary;
    void line(double x, double y, double a, double b) =>
        canvas.drawLine(Offset(x, y), Offset(a, b), pen);
    switch (index) {
      case 0:
        // Music sheet and a pencil: edit the score rather than a generic text icon.
        canvas.drawPath(
          Path()
            ..moveTo(52, 32)
            ..lineTo(52, 19)
            ..lineTo(43, 10)
            ..lineTo(13, 10)
            ..lineTo(13, 62)
            ..lineTo(34, 62)
            ..moveTo(46, 62)
            ..lineTo(52, 62)
            ..lineTo(52, 51),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(43, 10)
            ..lineTo(43, 20)
            ..lineTo(52, 20),
          pen,
        );
        for (final y in [31.0, 37.0, 43.0]) {
          line(20, y, 39, y);
        }
        canvas.drawOval(Rect.fromLTWH(22, 47, 7, 5), fill);
        line(29, 49, 29, 36);
        canvas.drawPath(
          Path()
            ..moveTo(38, 53)
            ..lineTo(55, 34)
            ..lineTo(61, 39)
            ..lineTo(44, 58)
            ..lineTo(36, 61)
            ..close(),
          pen,
        );
        line(53, 37, 58, 42);
        line(37, 57, 41, 60);
      case 1:
        // A real pendulum metronome, drawn at the same scale as the other icons.
        canvas.drawPath(
          Path()
            ..moveTo(20, 58)
            ..lineTo(29, 12)
            ..quadraticBezierTo(30, 8, 34, 8)
            ..lineTo(38, 8)
            ..quadraticBezierTo(42, 8, 43, 12)
            ..lineTo(52, 58)
            ..close(),
          pen,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(18, 58, 36, 7),
            Radius.circular(2),
          ),
          pen,
        );
        line(36, 53, 48, 20);
        canvas.drawCircle(Offset(36, 53), 2.1, fill);
        canvas.save();
        canvas.translate(44, 31);
        canvas.rotate(.35);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-3, -4, 6, 8),
            Radius.circular(1),
          ),
          pen,
        );
        canvas.restore();
        line(33, 21, 39, 21);
        line(32, 28, 38, 28);
        line(31, 35, 36, 35);
      case 2:
        // A friendly listening ear with a small curl and two beat pulses.
        canvas.drawPath(
          Path()
            ..moveTo(21, 32)
            ..cubicTo(18, 16, 30, 7, 41, 10)
            ..cubicTo(57, 14, 57, 34, 46, 42)
            ..cubicTo(40, 47, 44, 55, 36, 60)
            ..cubicTo(29, 65, 21, 60, 22, 53),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(29, 30)
            ..cubicTo(26, 19, 36, 16, 42, 21)
            ..cubicTo(49, 27, 43, 34, 37, 34)
            ..cubicTo(31, 34, 30, 42, 36, 44),
          pen,
        );
        canvas.drawArc(Rect.fromLTWH(5, 23, 17, 25), -.9, 1.8, false, pen);
        canvas.drawArc(Rect.fromLTWH(-2, 16, 24, 39), -.75, 1.5, false, pen);
        canvas.drawCircle(Offset(58, 42), 1.7, fill);
        canvas.drawCircle(Offset(62, 49), 1.7, fill);
      default:
        // Compact drum kit: bass, two toms and two independent cymbal stands.
        canvas.drawCircle(Offset(36, 48), 14, pen);
        canvas.drawCircle(Offset(39, 52), 3.5, pen);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(22, 22, 12, 12),
            Radius.circular(2),
          ),
          pen,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(38, 22, 12, 12),
            Radius.circular(2),
          ),
          pen,
        );
        line(28, 34, 31, 35);
        line(44, 34, 42, 35);
        canvas.drawOval(Rect.fromLTWH(2, 17, 20, 4), pen);
        line(12, 14, 12, 57);
        line(12, 57, 6, 63);
        line(12, 57, 18, 63);
        canvas.drawOval(Rect.fromLTWH(52, 13, 18, 4), pen);
        line(61, 10, 61, 58);
        line(61, 58, 55, 64);
        line(61, 58, 67, 64);
        line(27, 59, 24, 65);
        line(45, 59, 48, 65);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HomeModeGlyph old) =>
      old.index != index || old.palette != palette;
}

class _HomeGrid extends CustomPainter {
  _HomeGrid(this.palette);
  final StudioPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = palette.gridPrimary.withValues(alpha: .045)
      ..strokeWidth = .5;
    for (double x = 0; x < size.width; x += 44) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
    }
    for (double y = 0; y < size.height; y += 44) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
    }
  }

  @override
  bool shouldRepaint(_HomeGrid old) => old.palette != palette;
}

class _FooterMark extends CustomPainter {
  _FooterMark(this.palette);
  final StudioPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    const heights = [.2, .4, .65, .95, .7, .5, .8, .6, .35, .2, .1, .25];
    for (var i = 0; i < heights.length; i++) {
      final p = Paint()
        ..color = Color.lerp(palette.textSecondary, palette.border, i / 11)!;
      final h = heights[i] * size.height;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * size.width / 12, size.height - h, 2.5, h),
          Radius.circular(1),
        ),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_FooterMark old) => old.palette != palette;
}
