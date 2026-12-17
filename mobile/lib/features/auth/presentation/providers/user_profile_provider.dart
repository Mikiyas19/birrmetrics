import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/storage/secure_storage.dart';
import 'package:birrmetrics/features/auth/domain/entities/user_profile.dart';
import 'package:birrmetrics/features/auth/presentation/providers/auth_provider.dart';

final currentUserProvider = FutureProvider<UserProfile?>((ref) async {
  ref.watch(authStateProvider);

  final name = await SecureStorage.getUserName();
  final email = await SecureStorage.getUserEmail();
  if (name != null &&
      name.trim().isNotEmpty &&
      email != null &&
      email.isNotEmpty) {
    return UserProfile(name: name, email: email);
  }

  if (!await ref.read(authServiceProvider).hasToken()) return null;

  await ref.read(authServiceProvider).refreshUserProfile();
  final refreshedName = await SecureStorage.getUserName();
  final refreshedEmail = await SecureStorage.getUserEmail();
  if (refreshedName == null ||
      refreshedName.trim().isEmpty ||
      refreshedEmail == null ||
      refreshedEmail.isEmpty) {
    throw StateError('The account profile is incomplete');
  }

  return UserProfile(name: refreshedName, email: refreshedEmail);
});

final dashboardGreetingProvider = FutureProvider<String>((ref) async {
  final user = await ref.watch(currentUserProvider.future);
  if (user == null) return 'Welcome to BirrMetrics';

  final isFirstVisit = await SecureStorage.markDashboardVisited(user.email);
  return '${isFirstVisit ? 'Welcome' : 'Welcome back'}, ${user.name}';
});
