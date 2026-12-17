import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/features/auth/presentation/providers/auth_provider.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _codeSent = false;
  bool _isLoading = false;
  String? _errorMessage;
  String? _notice;

  @override
  void dispose() {
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    await _runRequest(
      () => ref.read(authServiceProvider).requestPasswordChangeCode(),
      onSuccess: () => setState(() {
        _codeSent = true;
        _notice = 'A confirmation code has been sent to your email.';
      }),
    );
  }

  Future<void> _changePassword() async {
    final code = _codeController.text.trim();
    final password = _passwordController.text;
    if (code.length != 6 ||
        password.length < 6 ||
        password != _confirmPasswordController.text) {
      setState(() {
        _errorMessage = password != _confirmPasswordController.text
            ? 'The passwords do not match.'
            : 'Enter the 6-digit code and a password of at least 6 characters.';
      });
      return;
    }

    await _runRequest(
      () => ref.read(authServiceProvider).changePassword(
            code: code,
            newPassword: password,
          ),
      onSuccess: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password updated successfully.')),
        );
        Navigator.of(context).pop();
      },
    );
  }

  Future<void> _runRequest(
    Future<void> Function() request, {
    required VoidCallback onSuccess,
  }) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _notice = null;
    });
    try {
      await request();
      if (mounted) onSuccess();
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = error.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Icon(
              Icons.lock_reset,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Secure your account',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'We’ll send a confirmation code to your verified email address. It expires in 10 minutes.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (_codeSent) ...[
              const SizedBox(height: AppSpacing.xl),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Confirmation code',
                  prefixIcon: Icon(Icons.password_outlined),
                  counterText: '',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New password (at least 6 characters)',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _confirmPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm new password',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _errorMessage!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            if (_notice != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(_notice!, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: _isLoading
                  ? null
                  : _codeSent
                      ? _changePassword
                      : _sendCode,
              child: _isLoading
                  ? const CircularProgressIndicator()
                  : Text(_codeSent ? 'Update password' : 'Email me a code'),
            ),
            if (_codeSent)
              TextButton(
                onPressed: _isLoading ? null : _sendCode,
                child: const Text('Resend code'),
              ),
          ],
        ),
      ),
    );
  }
}
