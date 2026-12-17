import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/features/auth/presentation/providers/auth_provider.dart';
import 'package:birrmetrics/routing/app_routes.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _codeSent = false;
  bool _isLoading = false;
  bool _isComplete = false;
  String? _errorMessage;
  String? _notice;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _errorMessage = 'Enter your email address.');
      return;
    }

    await _runRequest(
      () => ref.read(authServiceProvider).requestPasswordReset(email),
      onSuccess: () => setState(() {
        _codeSent = true;
        _notice = 'If an account exists for that email, a reset code has been '
            'sent. The code expires in 10 minutes.';
      }),
    );
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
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
      () => ref.read(authServiceProvider).resetPassword(
            email: email,
            code: code,
            newPassword: password,
          ),
      onSuccess: () => setState(() {
        _isComplete = true;
        _notice = 'Password updated. You can now sign in.';
      }),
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
      appBar: AppBar(title: const Text('Reset password')),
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
              _isComplete ? 'Password reset complete' : 'Forgot your password?',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _isComplete
                  ? 'Sign in using your new password.'
                  : 'We’ll email you a code to securely reset your password.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            TextField(
              controller: _emailController,
              enabled: !_isComplete,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            if (_codeSent && !_isComplete) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Reset code',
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
            if (_isComplete)
              FilledButton(
                onPressed: () => context.go(AppRoutes.login),
                child: const Text('Back to sign in'),
              )
            else
              FilledButton(
                onPressed: _isLoading
                    ? null
                    : _codeSent
                        ? _resetPassword
                        : _sendCode,
                child: _isLoading
                    ? const CircularProgressIndicator()
                    : Text(_codeSent ? 'Reset password' : 'Send reset code'),
              ),
            if (_codeSent && !_isComplete)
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
