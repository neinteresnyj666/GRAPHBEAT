import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/widgets/studio_mode_transition.dart';

void main() {
  testWidgets(
    'mode enters with a centered fade and scale without translation',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: StudioModeTransition(
            animation: AlwaysStoppedAnimation(.5),
            child: Text('Screen'),
          ),
        ),
      );
      final transition = find.byType(StudioModeTransition);
      final fade = tester.widget<FadeTransition>(
        find.descendant(of: transition, matching: find.byType(FadeTransition)),
      );
      final scale = tester.widget<ScaleTransition>(
        find.descendant(of: transition, matching: find.byType(ScaleTransition)),
      );
      expect(fade.opacity.value, inExclusiveRange(.6, .9));
      expect(scale.scale.value, inExclusiveRange(.975, 1));
      expect(scale.alignment, Alignment.center);
      expect(
        find.descendant(of: transition, matching: find.byType(SlideTransition)),
        findsNothing,
      );
    },
  );

  testWidgets(
    'retained screen fades out, reverses safely and keeps its state',
    (tester) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      var mounts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder(
            valueListenable: visible,
            builder: (_, value, _) => StudioSurfaceTransition(
              visible: value,
              child: _Probe(onMount: () => mounts++),
            ),
          ),
        ),
      );
      visible.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      final fade = tester.widget<FadeTransition>(
        find.byType(FadeTransition).last,
      );
      expect(fade.opacity.value, inExclusiveRange(0, 1));
      expect(
        tester.widget<IgnorePointer>(find.byType(IgnorePointer).last).ignoring,
        isTrue,
      );
      visible.value = true;
      await tester.pumpAndSettle();
      expect(find.text('Retained screen'), findsOneWidget);
      expect(mounts, 1);
      visible.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Retained screen'), findsNothing);
      expect(find.text('Retained screen', skipOffstage: false), findsOneWidget);
      visible.value = true;
      await tester.pumpAndSettle();
      expect(mounts, 1);
    },
  );

  testWidgets('a new editor animates its first appearance', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: StudioSurfaceTransition(
          visible: true,
          animateFirstShow: true,
          child: Text('New editor'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      tester
          .widget<FadeTransition>(find.byType(FadeTransition).last)
          .opacity
          .value,
      inExclusiveRange(0, 1),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FadeTransition>(find.byType(FadeTransition).last)
          .opacity
          .value,
      1,
    );
  });

  testWidgets('reduced motion skips both route and surface animation', (
    tester,
  ) async {
    late PageRouteBuilder<void> route;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              route = studioModeRoute<void>(
                context: context,
                builder: (_) => const Text('Tool'),
              );
              return const StudioSurfaceTransition(
                visible: true,
                animateFirstShow: true,
                child: Text('Immediate'),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
    expect(
      find.descendant(
        of: find.byType(StudioSurfaceTransition),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(find.text('Immediate'), findsOneWidget);
  });
}

class _Probe extends StatefulWidget {
  const _Probe({required this.onMount});
  final VoidCallback onMount;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => const Text('Retained screen');
}
