import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:birrmetrics/core/theme/app_colors.dart';
import 'package:birrmetrics/core/security/app_lock_provider.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/core/theme/theme_mode_provider.dart';
import 'package:birrmetrics/features/auth/presentation/providers/auth_provider.dart';
import 'package:birrmetrics/features/auth/presentation/providers/user_profile_provider.dart';
import 'package:birrmetrics/routing/app_routes.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isLoggingOut = false;
  bool _isDeletingAccount = false;

  Future<void> _setAppLockEnabled(bool enabled) async {
    try {
      if (enabled) {
        final authenticated = await ref.read(appLockProvider.notifier).enable();
        if (!authenticated && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Authentication was cancelled. App lock is off.'),
            ),
          );
        }
      } else {
        await ref.read(appLockProvider.notifier).disable();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update app lock: $error')),
        );
      }
    }
  }

  Future<void> _selectTheme(ThemeMode mode) async {
    try {
      await ref.read(themeModeProvider.notifier).setThemeMode(mode);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Could not save appearance preference: $error')),
        );
      }
    }
  }

  Future<void> _logOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You will be signed out and all local financial data, including '
          'budgets and reminders, will be removed from this device. Any data '
          'that has not synced will be permanently lost. Synced data remains '
          'in your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log out'),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not log out: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account permanently?'),
        content: const Text(
          'This permanently deletes your account and all synced financial data '
          'from the server, as well as all local data on this device. This '
          'cannot be undone. Any unsynced data will also be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor:
                  Theme.of(dialogContext).colorScheme.surfaceContainerHighest,
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isDeletingAccount = true);
    try {
      await ref.read(authServiceProvider).requestAccountDeletionCode();
      if (!mounted) return;

      final code = await _promptForDeletionCode();
      if (code == null || !mounted) return;

      await ref.read(authStateProvider.notifier).deleteAccount(code);
      if (mounted) context.go(AppRoutes.login);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete account: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isDeletingAccount = false);
    }
  }

  Future<String?> _promptForDeletionCode() {
    final codeController = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Confirm account deletion'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter the 6-digit code sent to your email. It expires in 10 minutes.',
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: codeController,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Confirmation code',
                  counterText: '',
                ),
                onChanged: (_) => setDialogState(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error,
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
              ),
              onPressed: codeController.text.length == 6
                  ? () => Navigator.pop(dialogContext, codeController.text)
                  : null,
              child: const Text('Delete permanently'),
            ),
          ],
        ),
      ),
    ).whenComplete(codeController.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appLock = ref.watch(appLockProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xl,
        ),
        children: [
          Text('Account', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          _AccountCard(
            onRetry: () => ref.invalidate(currentUserProvider),
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: ListTile(
              leading: const Icon(Icons.lock_reset),
              title: const Text('Change password'),
              subtitle: const Text(
                'Confirm the change using a code sent to your email',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.changePassword),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Privacy', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Column(
              children: [
                if (!appLock.isReady)
                  ListTile(
                    leading: const Icon(Icons.fingerprint),
                    title: Text(
                      appLock.error == null
                          ? 'App lock'
                          : 'App lock unavailable',
                    ),
                    subtitle:
                        appLock.error == null ? null : Text(appLock.error!),
                    trailing: appLock.error == null
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : IconButton(
                            onPressed: () =>
                                ref.read(appLockProvider.notifier).initialize(),
                            icon: const Icon(Icons.refresh),
                          ),
                  )
                else
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint),
                    title: const Text('App lock'),
                    subtitle: Text(
                      appLock.isEnabled
                          ? 'Lock BirrMetrics when you leave the app.'
                          : 'Use biometrics or your device screen lock.',
                    ),
                    value: appLock.isEnabled,
                    onChanged:
                        appLock.isAuthenticating ? null : _setAppLockEnabled,
                  ),
                if (appLock.isEnabled)
                  ListTile(
                    leading: const Icon(Icons.lock_outline),
                    title: const Text('Lock now'),
                    subtitle: const Text('Require authentication to continue'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => ref.read(appLockProvider.notifier).lockNow(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Appearance', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Theme', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Choose how BirrMetrics looks on this device.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ref.watch(themeModeProvider).when(
                        data: (mode) => SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('System'),
                              icon: Icon(Icons.settings_suggest_outlined),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: Icon(Icons.light_mode_outlined),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: Icon(Icons.dark_mode_outlined),
                            ),
                          ],
                          selected: {mode},
                          onSelectionChanged: (selection) =>
                              _selectTheme(selection.first),
                        ),
                        loading: () => const Center(
                          child: CircularProgressIndicator(),
                        ),
                        error: (error, _) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                'Could not load appearance preference: $error'),
                            TextButton(
                              onPressed: () =>
                                  ref.read(themeModeProvider.notifier).load(),
                              child: const Text('Try again'),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Session', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.logout,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    'Log out',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  subtitle: const Text(
                    'Remove this account’s local data from the device',
                  ),
                  trailing: _isLoggingOut
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _isLoggingOut || _isDeletingAccount ? null : _logOut,
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_forever_outlined,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    'Delete account',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  subtitle: const Text(
                    'Permanently delete your account and synced data',
                  ),
                  trailing: _isDeletingAccount
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _isLoggingOut || _isDeletingAccount
                      ? null
                      : _deleteAccount,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  final VoidCallback onRetry;

  const _AccountCard({required this.onRetry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: ref.watch(currentUserProvider).when(
              data: (user) {
                if (user == null) {
                  return const Text('No signed-in account was found.');
                }

                final initials = user.name
                    .trim()
                    .split(RegExp(r'\s+'))
                    .where((part) => part.isNotEmpty)
                    .take(2)
                    .map((part) => part[0].toUpperCase())
                    .join();

                return Row(
                  children: [
                    _ProfileAvatar(
                      initials: initials.isEmpty ? '?' : initials,
                      name: user.name,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name, style: theme.textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(user.email, style: theme.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ],
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(),
              ),
              error: (error, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Could not load account details. Check your connection or sign in again.',
                  ),
                  TextButton(
                      onPressed: onRetry, child: const Text('Try again')),
                ],
              ),
            ),
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  final String initials;
  final String name;

  const _ProfileAvatar({required this.initials, required this.name});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.accentFor(context);

    return Semantics(
      label: '$name profile',
      child: Tooltip(
        message: name,
        child: Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: theme.colorScheme.primary,
            border: Border.all(
              color: theme.colorScheme.surface,
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.22),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                initials,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onPrimary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.colorScheme.surface,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 12,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
