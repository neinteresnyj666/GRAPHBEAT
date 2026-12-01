import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

typedef LearningRegion = Rect? Function(String target, Size size);

class LearningTargetRegistry {
  final Map<
    String,
    ({GlobalKey key, LearningRegion? region, ValueChanged<String>? reveal})
  >
  targets = {};
  VoidCallback? onChanged;
  bool reveal(String target) {
    final id = target.split(':').first;
    final entry = targets[id] ?? (id == 'ruler' ? targets['grid'] : null);
    if (entry == null) return false;
    entry.reveal?.call(target);
    return true;
  }

  Rect? resolve(String target) {
    final id = target.split(':').first;
    final entry =
        targets[id] ??
        targets[switch (id) {
          'ruler' => 'grid',
          'view' => 'transport',
          'score' || 'structure' => 'workspace',
          _ => id,
        }];
    final box = entry?.key.currentContext?.findRenderObject();
    if (entry == null || box is! RenderBox || !box.attached || !box.hasSize) {
      return null;
    }
    RenderObject? ancestor = box;
    while (ancestor != null) {
      if (ancestor is RenderOffstage && ancestor.offstage) return null;
      ancestor = ancestor.parent;
    }
    final rect =
        entry.region?.call(target, box.size) ?? (Offset.zero & box.size);
    return Rect.fromPoints(
      box.localToGlobal(rect.topLeft),
      box.localToGlobal(rect.bottomRight),
    );
  }
}

class LearningTargets extends InheritedWidget {
  const LearningTargets({
    super.key,
    required this.registry,
    required super.child,
  });
  final LearningTargetRegistry registry;
  static LearningTargetRegistry? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LearningTargets>()?.registry;
  @override
  bool updateShouldNotify(LearningTargets oldWidget) =>
      oldWidget.registry != registry;
}

class LearningTarget extends StatefulWidget {
  const LearningTarget({
    super.key,
    required this.id,
    required this.child,
    this.region,
    this.reveal,
  });
  final String id;
  final Widget child;
  final LearningRegion? region;
  final ValueChanged<String>? reveal;
  @override
  State<LearningTarget> createState() => _LearningTargetState();
}

class _LearningTargetState extends State<LearningTarget> {
  final _key = GlobalKey();
  LearningTargetRegistry? _registry;
  void _changed() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _registry?.onChanged?.call();
  });
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _registry = LearningTargets.of(context);
    _register();
  }

  void _register() {
    _registry?.targets[widget.id] = (
      key: _key,
      region: widget.region,
      reveal: widget.reveal,
    );
    _changed();
  }

  @override
  void didUpdateWidget(LearningTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _register();
  }

  @override
  void dispose() {
    if (_registry?.targets[widget.id]?.key == _key) {
      _registry?.targets.remove(widget.id);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _registry == null
      ? widget.child
      : KeyedSubtree(key: _key, child: widget.child);
}
