import '../../features/learning/presentation/learning_center.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../studio_navigation.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class StudioLogoMark extends StatefulWidget {
  const StudioLogoMark({
    super.key,
    required this.asset,
    required this.size,
    this.onTap,
    this.hoverEnabled = true,
    this.semanticLabel = 'Ostinato logo',
  });

  final String asset;
  final double size;
  final VoidCallback? onTap;
  final bool hoverEnabled;
  final String semanticLabel;

  @override
  State<StudioLogoMark> createState() => _StudioLogoMarkState();
}

class _StudioLogoMarkState extends State<StudioLogoMark> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.onTap == null
        ? SystemMouseCursors.basic
        : SystemMouseCursors.click,
    onEnter: (_) {
      if (widget.hoverEnabled && !_hovered) setState(() => _hovered = true);
    },
    onExit: (_) {
      if (_hovered) setState(() => _hovered = false);
    },
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 55),
        curve: Curves.linear,
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: _hovered && widget.hoverEnabled
              ? <BoxShadow>[
                  BoxShadow(
                    color: Colors.white.withValues(alpha: .15),
                    blurRadius: 10,
                    spreadRadius: .5,
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: Image.asset(
          widget.asset,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          semanticLabel: widget.semanticLabel,
          filterQuality: FilterQuality.high,
        ),
      ),
    ),
  );
}

/// Единый знак владельца; исходный файл также используется в иконках платформ.
class StudioBrand extends StatelessWidget {
  const StudioBrand({
    super.key,
    this.showSubtitle = true,
    this.homeEnabled = true,
    this.title = 'OSTINATO',
    this.subtitle = 'DRUM NOTATION STUDIO',
    this.logoSize,
  });
  final bool showSubtitle;
  final bool homeEnabled;
  final String title;
  final String subtitle;
  final double? logoSize;
  @override
  Widget build(BuildContext context) {
    final VoidCallback? onHome = !homeEnabled
        ? null
        : () {
            ProviderScope.containerOf(
              context,
              listen: false,
            ).read(studioNavigationProvider.notifier).home();
            Navigator.of(context).popUntil((route) => route.isFirst);
          };
    final StudioPalette palette = context.studio;
    final Widget titleContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: showSubtitle ? 14 : 12,
            letterSpacing: title == 'OSTINATO' ? 2.8 : 1.2,
            fontWeight: FontWeight.w600,
            color: palette.textPrimary,
          ),
        ),
        if (showSubtitle) ...<Widget>[
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 8,
              letterSpacing: .7,
              color: palette.textSecondary,
            ),
          ),
        ],
      ],
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        StudioLogoMark(
          asset: 'assets/branding/logo-mark.png',
          size: logoSize ?? (showSubtitle ? 52 : 34),
          hoverEnabled: homeEnabled,
          onTap: onHome,
        ),
        SizedBox(width: showSubtitle ? 24 : 10),
        Container(width: 1, height: 30, color: palette.borderStrong),
        const SizedBox(width: 32),
        titleContent,
      ],
    );
  }
}

class StudioReturnButton extends ConsumerWidget {
  const StudioReturnButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String label =
        ref.watch(studioNavigationProvider) == StudioSurface.home
        ? 'Back to Home'
        : 'Back to editor';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Learning Center',
          icon: const Icon(Icons.help_outline_rounded, size: 19),
          onPressed: () => showLearningCenter(
            context,
            topic: switch (ref.read(studioNavigationProvider)) {
              StudioSurface.metronome => 'metronome',
              StudioSurface.rhythmTrainer => 'trainer',
              StudioSurface.practice => 'practice',
              StudioSurface.rudiments => 'rudiments',
              _ => 'orientation',
            },
          ),
        ),
        TextButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.arrow_back_rounded, size: 17),
          label: Text(label),
          style: TextButton.styleFrom(
            foregroundColor: context.studio.textSecondary,
            textStyle: Theme.of(context).textTheme.labelLarge,
          ),
        ),
      ],
    );
  }
}
