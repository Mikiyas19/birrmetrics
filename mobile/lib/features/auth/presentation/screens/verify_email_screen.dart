import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/features/auth/presentation/providers/auth_provider.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  final String initialEmail;

  const VerifyEmailScreen({super.key, this.initialEmail = ''});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  late final TextEditingController _emailController;
  final _codeController = TextEditingController();
  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorMessage;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final email = _emailController.text.trim();
    final code = _codeController.text.trim();
    if (email.isEmpty || code.length != 6) {
      setState(() => _errorMessage = 'Enter your email and the 6-digit code.');
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
      _notice = null;
    });
    try {
      await ref.read(authStateProvider.notifier).verifyEmail(email, code);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = _cleanError(error));
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _resend() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _errorMessage = 'Enter your email address first.');
      return;
    }

    setState(() {
      _isResending = true;
      _errorMessage = null;
      _notice = null;
    });
    try {
      await ref.read(authServiceProvider).resendVerificationCode(email);
      if (mounted) {
        setState(() {
          _notice = 'If the account needs verification, a code has been sent.';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _errorMessage = _cleanError(error));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Verify email')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Icon(
              Icons.mark_email_read_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Confirm your email address',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Enter the 6-digit code sent to your inbox. It expires in 10 minutes.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Verification code',
                prefixIcon: Icon(Icons.password_outlined),
                counterText: '',
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _errorMessage!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            if (_notice != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _notice!,
                style: TextStyle(color: theme.colorScheme.primary),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: _isVerifying ? null : _verify,
              child: _isVerifying
                  ? const CircularProgressIndicator()
                  : const Text('Verify and continue'),
            ),
            TextButton(
              onPressed: _isResending ? null : _resend,
              child: _isResending
                  ? const Text('Sending code…')
                  : const Text('Resend code'),
            ),
          ],
        ),
      ),
    );
  }
}

String _cleanError(Object error) =>
    error.toString().replaceFirst('Exception: ', '');
