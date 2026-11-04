import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/app/ostinato_app.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';

void main() {
  testWidgets('capture workspace controls', (tester) async {
    for (final entry in {
      'Inter': 'assets/fonts/InterVariable.ttf',
      'Bravura': 'assets/fonts/Bravura.otf',
      'MaterialIcons': 'C:/dev/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(entry.key)..addFont(
            Future.value(
              ByteData.sublistView(File(entry.value).readAsBytesSync()),
            ),
          ))
          .load();
    }
    for (final size in [const Size(1920, 1080), const Size(390, 844)]) {
      await tester.binding.setSurfaceSize(size);
      final key = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          child: RepaintBoundary(key: key, child: const OstinatoApp()),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      final bar = container.read(editorControllerProvider).pattern.measures.first;
      container.read(editorControllerProvider.notifier).selectNote(measureId: bar.id, noteId: bar.notes.first.id);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/branding/logo.png'),
          tester.element(find.byType(Scaffold).first),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('docs/screenshots/workspace-${size.width.toInt()}.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
