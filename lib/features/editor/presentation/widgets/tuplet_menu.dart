import 'package:flutter/material.dart';

import '../../../../core/widgets/app_context_menu.dart';
import '../../../../app/theme/app_colors.dart';
import 'studio_menu.dart';

final class TupletMenuResult {
  const TupletMenuResult(this.action, {this.actual = 3, this.normal = 2});
  final String action;
  final int actual, normal;
}

Future<TupletMenuResult?> showTupletMenu(
  BuildContext context,
  Offset position, {
  required int actual,
  required int normal,
  required bool hasGroup,
}) async {
  final palette = Theme.of(context).extension<StudioPalette>()!;
  final choice = await showAppContextMenu<String>(
    context: context,
    globalPosition: position,
    closeOnPointerExit: false,
    skin: AppContextMenuSkin(
      menu: studioMenuStyle(palette, alignment: AlignmentDirectional.topStart),
      item: studioMenuButtonStyle(palette),
    ),
    items: [
      for (final ratio in [(3, 2), (5, 4), (6, 4), (7, 4), (9, 8)])
        AppMenuItem(
          value: '${ratio.$1}:${ratio.$2}',
          label:
              '${{3: 'Triplets', 5: 'Quintuplets', 6: 'Sextuplets', 7: 'Septuplets', 9: 'Nonuplets'}[ratio.$1]} · ${ratio.$1}:${ratio.$2}',
          checked: actual == ratio.$1 && normal == ratio.$2,
        ),
      const AppMenuItem(value: 'custom', label: 'Custom ratio N:M…'),
      AppMenuItem(
        value: 'remove',
        label: 'Remove local grid — keep timing',
        enabled: hasGroup,
      ),
    ],
  );
  if (choice == null || !context.mounted) return null;
  if (choice == 'custom') {
    return showDialog<TupletMenuResult>(
      context: context,
      builder: (_) => _CustomTupletDialog(actual: actual, normal: normal),
    );
  }
  if (choice == 'remove') {
    return TupletMenuResult(choice);
  }
  final values = choice.split(':');
  return TupletMenuResult(
    'choose',
    actual: int.parse(values[0]),
    normal: int.parse(values[1]),
  );
}

class _CustomTupletDialog extends StatefulWidget {
  const _CustomTupletDialog({required this.actual, required this.normal});
  final int actual, normal;
  @override
  State<_CustomTupletDialog> createState() => _CustomTupletDialogState();
}

class _CustomTupletDialogState extends State<_CustomTupletDialog> {
  late final a = TextEditingController(text: '${widget.actual}');
  late final n = TextEditingController(text: '${widget.normal}');
  @override
  void dispose() {
    a.dispose();
    n.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actual = int.tryParse(a.text), normal = int.tryParse(n.text);
    final valid =
        actual != null &&
        actual >= 2 &&
        actual <= 32 &&
        normal != null &&
        normal >= 1 &&
        normal <= 32;
    return AlertDialog(
      title: const Text('Tuplet ratio'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'N written values in the time of M ordinary values. The selected range sets their duration.',
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: a,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'N · parts (2–32)',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Text(':'),
                ),
                Expanded(
                  child: TextField(
                    controller: n,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'M · ordinary values (1–32)',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(
                  context,
                  TupletMenuResult('choose', actual: actual, normal: normal),
                )
              : null,
          child: const Text('Choose'),
        ),
      ],
    );
  }
}
