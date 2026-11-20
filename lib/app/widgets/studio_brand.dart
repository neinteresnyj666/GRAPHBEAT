import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../studio_navigation.dart';

import '../theme/app_spacing.dart';

/// Единый знак владельца; исходный файл также используется в иконках платформ.
class StudioBrand extends StatelessWidget {
  const StudioBrand({super.key, this.showSubtitle = true, this.homeEnabled = true});
  final bool showSubtitle;
  final bool homeEnabled;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: !homeEnabled ? null : () {
      ProviderScope.containerOf(context, listen:false).read(studioNavigationProvider.notifier).home();
      Navigator.of(context).popUntil((route) => route.isFirst);
    },
    borderRadius: BorderRadius.circular(8),
    child: Tooltip(
      message: 'Home',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipOval(
            child: Image.asset(
              'assets/branding/logo.jpg',
              width: showSubtitle ? 52 : 34,
              height: showSubtitle ? 52 : 34,
              semanticLabel: 'Ostinato logo',
              filterQuality: FilterQuality.high,
            ),
          ),
          SizedBox(width: showSubtitle ? 32 : 10),
          if (showSubtitle) ...[
            Container(width: 1, height: 30, color: context.studio.borderStrong),
            const SizedBox(width: 32),
          ],
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'OSTINATO',
                style: TextStyle(
                  fontSize: showSubtitle ? 14 : 12,
                  letterSpacing: 2.8,
                  fontWeight: FontWeight.w600,
                  color: context.studio.textPrimary,
                ),
              ),
              if (showSubtitle) ...[
                const SizedBox(height: 3),
                Text(
                  'DRUM NOTATION STUDIO',
                  style: TextStyle(
                    fontSize: 8,
                    letterSpacing: .7,
                    color: context.studio.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
  );
}
