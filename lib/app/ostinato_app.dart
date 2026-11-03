import 'package:flutter/material.dart';

import 'router.dart';
import 'scroll_behavior.dart';
import 'theme/app_theme.dart';

class OstinatoApp extends StatelessWidget {
  const OstinatoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Ostinato',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      scrollBehavior: const AppScrollBehavior(),
      routerConfig: appRouter,
    );
  }
}
