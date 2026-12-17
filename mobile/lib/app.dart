import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/security/app_lock_gate.dart';
import 'package:birrmetrics/core/theme/app_theme.dart';
import 'package:birrmetrics/core/theme/theme_mode_provider.dart';
import 'package:birrmetrics/routing/app_router.dart';

class BirrMetricsApp extends ConsumerWidget {
  const BirrMetricsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider).maybeWhen(
          data: (mode) => mode,
          orElse: () => ThemeMode.system,
        );

    return MaterialApp.router(
      title: 'BirrMetrics',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) => AppLockGate(
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}