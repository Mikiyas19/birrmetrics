import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/storage/secure_storage.dart';

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, AsyncValue<ThemeMode>>((ref) {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends StateNotifier<AsyncValue<ThemeMode>> {
  ThemeModeNotifier() : super(const AsyncLoading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final savedMode = await SecureStorage.getThemeMode();
      if (savedMode == null) return ThemeMode.system;
      return ThemeMode.values.firstWhere(
        (mode) => mode.name == savedMode,
        orElse: () => throw FormatException('Unknown theme mode: $savedMode'),
      );
    });
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    try {
      await SecureStorage.saveThemeMode(mode.name);
      state = AsyncData(mode);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}
