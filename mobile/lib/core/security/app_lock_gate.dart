import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:birrmetrics/core/security/app_lock_provider.dart';
import 'package:birrmetrics/features/auth/presentation/providers/auth_provider.dart';
import 'package:birrmetrics/routing/app_routes.dart';

class AppLockGate extends ConsumerStatefulWidget {
  final Widget child;

  const AppLockGate({super.key, required this.child});

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      ref.read(appLockProvider.notifier).lockForBackground();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lockState = ref.watch(appLockProvider);
    final isAuthenticated = ref.watch(authStateProvider).valueOrNull ?? false;

    if (!lockState.isReady) {
      return _LockInitializationScreen(
        error: lockState.error,
        onRetry: () => ref.read(appLockProvider.notifier).initialize(),
      );
    }

    if (isAuthenticated && lockState.isLocked) {
      return const _LockedAppScreen();
    }

    return widget.child;
  }
}

class _LockInitializationScreen extends StatelessWidget {
  final String? error;
  final VoidCallback onRetry;

  const _LockInitializationScreen({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: error == null
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline, size: 48),
                      const SizedBox(height: 16),
                      Text(
                        'BirrMetrics could not verify the app lock state.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: onRetry,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _LockedAppScreen extends ConsumerStatefulWidget {
  const _LockedAppScreen();

  @override
  ConsumerState<_LockedAppScreen> createState() => _LockedAppScreenState();
}

class _LockedAppScreenState extends ConsumerState<_LockedAppScreen> {
  bool _isLoggingOut = false;
  String? _errorMessage;

  Future<void> _unlock() async {
    setState(() => _errorMessage = null);
    try {
      final authenticated = await ref.read(appLockProvider.notifier).unlock();
      if (!authenticated && mounted) {
        setState(() => _errorMessage = 'Authentication was cancelled.');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not authenticate: $error');
      }
    }
  }

  Future<void> _logOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out and erase local data?'),
        content: const Text(
          'This removes all financial data stored on this device, including '
          'unsynced changes. Synced data remains in your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log out and erase'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isLoggingOut = true);
    try {
      await ref.read(authStateProvider.notifier).logout();
      if (mounted) context.go(AppRoutes.login);
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not log out safely: $error';
          _isLoggingOut = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lockState = ref.watch(appLockProvider);

    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 56,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'BirrMetrics is locked',
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Authenticate with your fingerprint, face, or device '
                    'screen lock to view your financial information.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: lockState.isAuthenticating ? null : _unlock,
                    icon: lockState.isAuthenticating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.fingerprint),
                    label: Text(
                      lockState.isAuthenticating
                          ? 'Authenticating...'
                          : 'Unlock BirrMetrics',
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 20),
                  TextButton(
                    onPressed: _isLoggingOut ? null : _logOut,
                    child: Text(
                      _isLoggingOut
                          ? 'Erasing local data...'
                          : 'Log out and erase local data',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
