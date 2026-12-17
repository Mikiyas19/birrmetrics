import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:birrmetrics/core/storage/secure_storage.dart';

final appLockProvider =
    StateNotifierProvider<AppLockNotifier, AppLockState>((ref) {
  return AppLockNotifier();
});

class AppLockState {
  final bool isReady;
  final bool isEnabled;
  final bool isLocked;
  final bool isAuthenticating;
  final String? error;

  const AppLockState({
    this.isReady = false,
    this.isEnabled = false,
    this.isLocked = false,
    this.isAuthenticating = false,
    this.error,
  });

  AppLockState copyWith({
    bool? isReady,
    bool? isEnabled,
    bool? isLocked,
    bool? isAuthenticating,
    String? error,
    bool clearError = false,
  }) {
    return AppLockState(
      isReady: isReady ?? this.isReady,
      isEnabled: isEnabled ?? this.isEnabled,
      isLocked: isLocked ?? this.isLocked,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      error: clearError ? null : error ?? this.error,
    );
  }
}

class AppLockNotifier extends StateNotifier<AppLockState> {
  final LocalAuthentication _authentication = LocalAuthentication();

  AppLockNotifier() : super(const AppLockState()) {
    initialize();
  }

  Future<void> initialize() async {
    state = state.copyWith(isReady: false, clearError: true);
    try {
      final isEnabled = await SecureStorage.isAppLockEnabled();
      final hasSession = (await SecureStorage.getToken())?.isNotEmpty ?? false;
      state = AppLockState(
        isReady: true,
        isEnabled: isEnabled,
        isLocked: isEnabled && hasSession,
      );
    } catch (error) {
      state = AppLockState(isReady: false, error: error.toString());
    }
  }

  Future<bool> enable() async {
    if (!await _authentication.isDeviceSupported()) {
      throw StateError(
        'This device does not support biometrics or a secure screen lock.',
      );
    }

    state = state.copyWith(isAuthenticating: true, clearError: true);
    try {
      final authenticated = await _authenticate(
        'Confirm your identity to enable app lock',
      );
      if (!authenticated) return false;

      await SecureStorage.setAppLockEnabled(true);
      state = state.copyWith(
        isEnabled: true,
        isLocked: false,
        clearError: true,
      );
      return true;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  Future<void> disable() async {
    await SecureStorage.setAppLockEnabled(false);
    state = state.copyWith(
      isEnabled: false,
      isLocked: false,
      isAuthenticating: false,
      clearError: true,
    );
  }

  void lockNow() {
    if (state.isEnabled && !state.isAuthenticating) {
      state = state.copyWith(isLocked: true, clearError: true);
    }
  }

  void lockForBackground() {
    if (state.isEnabled && state.isReady && !state.isAuthenticating) {
      state = state.copyWith(isLocked: true, clearError: true);
    }
  }

  Future<bool> unlock() async {
    if (!state.isLocked || state.isAuthenticating) return false;

    state = state.copyWith(isAuthenticating: true, clearError: true);
    try {
      final authenticated = await _authenticate(
        'Unlock BirrMetrics to access your financial information',
      );
      if (authenticated) {
        state = state.copyWith(isLocked: false, clearError: true);
      }
      return authenticated;
    } catch (error) {
      state = state.copyWith(error: error.toString());
      rethrow;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  void releaseAfterLogout() {
    state = state.copyWith(
      isLocked: false,
      isAuthenticating: false,
      clearError: true,
    );
  }

  Future<bool> _authenticate(String reason) {
    return _authentication.authenticate(
      localizedReason: reason,
      options: const AuthenticationOptions(
        biometricOnly: false,
        stickyAuth: true,
      ),
    );
  }
}
