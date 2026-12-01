import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';

/// Deliberately small, offline Markdown subset for the authored guide: headings,
/// paragraphs, lists, emphasis, inline keys and tables. No HTML or remote embeds.
class GuideArticleView extends StatelessWidget {
  const GuideArticleView({super.key, required this.text});
  final String text;
  List<InlineSpan> _inline(String line, StudioPalette p) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`)');
    var cursor = 0;
    for (final m in pattern.allMatches(line)) {
      spans.add(TextSpan(text: line.substring(cursor, m.start)));
      final raw = m[0]!;
      spans.add(
        TextSpan(
          text: raw.startsWith('**')
              ? raw.substring(2, raw.length - 2)
              : raw.substring(1, raw.length - 1),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
            backgroundColor: raw.startsWith('`') ? p.surfaceInteractive : null,
          ),
        ),
      );
      cursor = m.end;
    }
    spans.add(TextSpan(text: line.substring(cursor)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<StudioPalette>()!;
    final blocks = <Widget>[];
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trim();
      if (line.isEmpty || line.startsWith('# ')) continue;
      if (line.startsWith('|')) {
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          final cells = lines[i].trim().split('|');
          if (!RegExp(r'^\|[\s:|\-]+$').hasMatch(lines[i].trim())) {
            rows.add(
              cells.sublist(1, cells.length - 1).map((e) => e.trim()).toList(),
            );
          }
          i++;
        }
        i--;
        blocks.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: p.border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                for (var r = 0; r < rows.length; r++)
                  Container(
                    decoration: BoxDecoration(
                      color: r == 0 ? p.surfaceInteractive : null,
                      border: r == 0
                          ? null
                          : Border(top: BorderSide(color: p.border)),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final cell in rows[r])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: SelectableText.rich(
                                TextSpan(children: _inline(cell, p)),
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.55,
                                  color: p.textPrimary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
        continue;
      }
      final heading = line.startsWith('##');
      final bullet = line.startsWith('- ');
      if (heading) line = line.replaceFirst(RegExp(r'^#+\s*'), '');
      if (bullet) line = line.substring(2);
      // Join soft-wrapped Markdown paragraphs without joining list entries.
      if (!heading) {
        while (i + 1 < lines.length &&
            lines[i + 1].trim().isNotEmpty &&
            !RegExp(r'^(#|\||- |\d+\. )').hasMatch(lines[i + 1].trim())) {
          line += ' ${lines[++i].trim()}';
        }
      }
      blocks.add(
        Padding(
          padding: EdgeInsets.only(
            top: heading ? 20 : 5,
            bottom: heading ? 8 : 5,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (bullet)
                const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: Text('•'),
                ),
              Expanded(
                child: SelectableText.rich(
                  TextSpan(children: _inline(line, p)),
                  style: TextStyle(
                    fontSize: heading ? 16 : 13,
                    height: 1.65,
                    fontWeight: heading ? FontWeight.w600 : FontWeight.normal,
                    color: heading ? p.textPrimary : p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: blocks,
    );
  }
}
