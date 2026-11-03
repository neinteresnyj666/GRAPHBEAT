import 'package:go_router/go_router.dart';

import '../features/editor/presentation/screens/editor_screen.dart';

abstract final class AppRoutes {
  static const String editor = '/';
}

/// The app currently has a single working surface, but routing is in place so
/// project selection, settings, and exported previews can be added without
/// rewriting navigation.
final GoRouter appRouter = GoRouter(
  initialLocation: AppRoutes.editor,
  routes: <RouteBase>[
    GoRoute(
      path: AppRoutes.editor,
      name: 'editor',
      builder: (context, state) => const EditorScreen(),
    ),
  ],
);
