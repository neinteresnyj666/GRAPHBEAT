import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/app/ostinato_app.dart';
import 'package:ostinato/app/theme/app_theme.dart';
import 'package:ostinato/app/theme/app_colors.dart';
import 'package:ostinato/app/widgets/studio_backdrop.dart';
import 'package:ostinato/core/widgets/app_icon_button.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/painters/grid_hit_painter.dart';
import 'package:ostinato/features/editor/presentation/painters/note_marker_painter.dart';

class AssetPainter extends CustomPainter {
  AssetPainter(this.draw);
  final void Function(Canvas, Size) draw;
  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);
  @override
  bool shouldRepaint(AssetPainter oldDelegate) => true;
}

void main() {
  testWidgets('Export actual UI components as transparent PNG assets', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1100));
    for (final entry in {'Ahem':'assets/fonts/InterVariable.ttf', 'Roboto':'assets/fonts/InterVariable.ttf', 'Inter':'assets/fonts/InterVariable.ttf', 'Bravura':'assets/fonts/Bravura.otf', 'MaterialIcons':'C:/dev/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'}.entries) {
      final loader = FontLoader(entry.key);
      loader.addFont(Future.value(ByteData.sublistView(File(entry.value).readAsBytesSync())));
      await loader.load();
    }
    final out = Directory('exports/ui-kit');
    out.createSync(recursive: true);
    final manifest = <Map<String, dynamic>>[];
    final captures = <({String name, Widget widget, Size size})>[];
    final seen = <String>{};
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    String clean(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '_').replaceAll(RegExp('^_|_\$'), '');
    void collect(String suffix) {
      for (final e in find.byWidgetPredicate((_) => true).evaluate()) {
        final w = e.widget;
        final type = w.runtimeType.toString();
        String? folder;
        if (w is TextButton || w is IconButton || type.startsWith('AppDropdown') || type == '_ArticulationChoice' || type.startsWith('PopupMenuButton')) folder = '02_controls';
        if (w is AppIconButton) folder = '02_controls';
        if (w is Container && w.decoration != null && w.child is Text) folder = '02_controls';
        if (['StudioBrand', 'TempoControl', 'ZoomControl', 'InstrumentRail', 'EditorMasthead', 'EditorTransportBar', 'EditorScoreHeader', 'EditorSelectionBar', 'EditorStatusBar', 'EditorTools', 'EditorWorkspace'].contains(type)) folder = '03_blocks';
        if (w is Text) folder = '06_labels';
        if (w is Icon) folder = '05_icons';
        if (w is CustomPaint && w.painter != null && ['StaffPainter','NotationPainter'].contains(w.painter.runtimeType.toString())) folder = '04_notation';
        if (folder == null) continue;
        final r = e.findRenderObject();
        if (r is! RenderBox || !r.hasSize || r.size.isEmpty) continue;
        final labels = <String>[];
        void visit(Element el) {
          if (el.widget is Text) labels.add((el.widget as Text).data ?? '');
          el.visitChildren(visit);
        }
        visit(e);
        String label = labels.join('_');
        if (w is IconButton) label = w.tooltip ?? label;
        if (w is AppIconButton) label = w.tooltip;
        if (w is Icon) label = 'glyph_${w.icon?.codePoint}';
        if (w is CustomPaint) label = '${w.painter.runtimeType}_$suffix';
        if (label.length > 75) label = label.substring(0,75);
        final name = '$folder/${clean(type)}_${clean(label)}';
        if (!seen.add(name)) continue;
        Widget exported = w;
        if (w is TextButton) {
          final original = w.style?.textStyle?.resolve({});
          exported = TextButton(onPressed:w.onPressed,style:(w.style ?? const ButtonStyle()).copyWith(textStyle:WidgetStatePropertyAll((original ?? const TextStyle()).copyWith(fontFamily:'Inter'))),child:w.child!);
        }
        exported = InheritedTheme.capture(from:e,to:null).wrap(exported);
        captures.add((name:name, widget:exported, size:r.size));
      }
    }
    Future<void> writeBoundary(GlobalKey key, String name, {double scale = 3}) async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: scale);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('${out.path}/$name.png');
        file.parent.createSync(recursive:true);
        file.writeAsBytesSync(bytes!.buffer.asUint8List());
        manifest.add({'file':'$name.png','width':image.width,'height':image.height,'scale':scale});
        image.dispose();
      });
    }
    final fullKey = GlobalKey();
    await tester.pumpWidget(UncontrolledProviderScope(container:container, child:RepaintBoundary(key:fullKey,child:const OstinatoApp())));
    await tester.pumpAndSettle();
    await tester.runAsync(() => precacheImage(const AssetImage('assets/branding/logo.png'), tester.element(find.byType(StudioBackdrop).first)));
    await tester.pumpAndSettle();
    await writeBoundary(fullKey, '00_reference/full_interface',scale:1);
    collect('with_notes');
    final controller = container.read(editorControllerProvider.notifier);
    final pattern = container.read(editorControllerProvider).pattern;
    controller.selectNote(measureId:pattern.measures.first.id,noteId:pattern.measures.first.notes.first.id);
    await tester.pumpAndSettle();
    collect('selected');
    // Record empty grid and instrument labels using the same layout and painters.
    for (final m in pattern.measures) {
      for (final n in m.notes) { controller.removeNote(measureId:m.id,noteId:n.id); }
    }
    await tester.pumpAndSettle();
    collect('empty');

    Future<void> render(String name, Widget widget, Size size, {double scale=3}) async {
      final key = GlobalKey();
      await tester.pumpWidget(UncontrolledProviderScope(container:container,child:MaterialApp(theme:AppTheme.dark(),home:Material(type:MaterialType.transparency,child:Align(alignment:Alignment.topLeft,child:RepaintBoundary(key:key,child:SizedBox(width:size.width,height:size.height,child:Material(type:MaterialType.transparency,child:widget))))))));
      await tester.pumpAndSettle();
      await writeBoundary(key,name,scale:scale);
    }
    for (final c in captures) {
      await render(c.name,c.widget,c.size);
    }
    await render('01_background/window_background',const StudioBackdrop(child:SizedBox.expand()),const Size(1600,1100),scale:1);
    await render('01_background/logo_round',ClipOval(child:Image.asset('assets/branding/logo.png')),const Size(256,256));
    File('assets/branding/logo.png').copySync('${out.path}/01_background/logo_original.png');
    const p = StudioPalette.dark;
    for (final a in NoteArticulation.values) {
      for (final selected in [false,true]) {
        await render('04_notation/diamond_${a.name}${selected ? '_selected':''}',CustomPaint(painter:AssetPainter((c,s)=>GridHitPainter.paint(canvas:c,center:s.center(Offset.zero),diameter:40,instrument:DrumKit.hiHat,articulation:a,palette:p,selected:selected))),const Size(52,52));
      }
      for (final instrument in DrumKit.all) {
        await render('04_notation/note_${instrument.id}_${a.name}',CustomPaint(painter:AssetPainter((c,s)=>NoteMarkerPainter.paint(canvas:c,center:s.center(Offset.zero),instrument:instrument,articulation:a,palette:p,color:p.textPrimary))),const Size(36,40));
      }
    }
    await render('04_notation/staff_lines_only',CustomPaint(painter:AssetPainter((c,s) {
      for(var i=0;i<5;i++) {c.drawLine(Offset(0,10+i*10),Offset(s.width,10+i*10),Paint()..color=p.gridPrimary..strokeWidth=.7);}
    })),const Size(1200,60));
    for(final entry in {'window':p.surfaceElevated,'grid':p.canvas,'toolbar':p.surface}.entries) {
      await render('01_background/panel_${entry.key}',Container(decoration:BoxDecoration(color:entry.value,borderRadius:BorderRadius.circular(16),border:Border.all(color:p.borderStrong.withValues(alpha:.7)))),const Size(800,400));
    }
    File('${out.path}/manifest.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(manifest));
    await tester.pumpWidget(const SizedBox());
  });
}
