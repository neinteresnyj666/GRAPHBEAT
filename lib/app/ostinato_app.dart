import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'router.dart';
import 'scroll_behavior.dart';
import 'theme/app_theme.dart';

class OstinatoApp extends StatefulWidget {
  const OstinatoApp({super.key});

  @override
  State<OstinatoApp> createState() => _OstinatoAppState();
}

class _OstinatoAppState extends State<OstinatoApp> {
  final GoRouter _router = createAppRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Ostinato',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      scrollBehavior: const AppScrollBehavior(),
      routerConfig: _router,
    );
  }
}
