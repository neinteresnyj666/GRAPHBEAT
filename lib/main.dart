import 'app/widgets/studio_brand.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import 'app/ostinato_app.dart';
import 'app/theme/app_theme.dart';
import 'features/editor/presentation/controllers/editor_controller.dart';
import 'features/projects/presentation/project_actions.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BrowserContextMenu.disableContextMenu();
  runApp(const _Startup());
}

class _Startup extends StatefulWidget {
  const _Startup();
  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  ProviderContainer? container;
  late Future<void> ready = restore();

  /// Открывает SQLite до редактора: ошибка не должна молча создавать пустую сессию.
  Future<void> restore() async {
    final next = ProviderContainer();
    try {
      final repository = next.read(projectRepositoryProvider);
      final projects = await repository.listProjects();
      if (projects.isNotEmpty) {
        final saved = await repository.loadRevision(projects.first.id);
        next.read(editorControllerProvider.notifier).openPattern(saved.pattern);
        next
            .read(savedPatternProvider.notifier)
            .mark(saved.pattern, saved.revision);
      }
      if (!mounted) {
        next.dispose();
        return;
      }
      container = next;
    } catch (_) {
      next.dispose();
      rethrow;
    }
  }

  @override
  void dispose() {
    container?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: ready,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError) {
        return UncontrolledProviderScope(
          container: container!,
          child: const OstinatoApp(),
        );
      }
      return MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: snapshot.hasError
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not open the local project library.'),
                        const SizedBox(height: 12),
                        SelectableText(
                          '${snapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => setState(() => ready = restore()),
                          child: const Text('Retry'),
                        ),
                      ],
                    )
                  : const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StudioBrand(),
                        SizedBox(height: 24),
                        CircularProgressIndicator(strokeWidth: 2),
                        SizedBox(height: 16),
                        Text('Opening your studio…'),
                      ],
                    ),
            ),
          ),
        ),
      );
    },
  );
}
