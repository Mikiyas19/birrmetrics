import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/notifications/notification_service.dart';
import 'package:birrmetrics/core/security/app_lock_provider.dart';
import 'package:birrmetrics/features/auth/data/auth_service.dart';
import 'package:birrmetrics/core/storage/app_database.dart';
import 'package:birrmetrics/core/storage/secure_storage.dart';
import 'package:birrmetrics/features/budget/presentation/providers/budget_provider.dart';
import 'package:birrmetrics/features/categories/presentation/providers/category_providers.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_providers.dart';
import 'package:birrmetrics/features/reminders/presentation/providers/reminder_providers.dart';
import 'package:birrmetrics/features/sync/presentation/providers/sync_provider.dart';
import 'package:birrmetrics/features/expenses/presentation/providers/expense_providers.dart';
import 'package:birrmetrics/features/debts/presentation/providers/debt_providers.dart';

final authServiceProvider = Provider((ref) => AuthService());

final authStateProvider =
    StateNotifierProvider<AuthNotifier, AsyncValue<bool>>((ref) {
  return AuthNotifier(ref.watch(authServiceProvider), ref);
});

class AuthNotifier extends StateNotifier<AsyncValue<bool>> {
  final AuthService _service;
  final Ref _ref;

  AuthNotifier(this._service, this._ref) : super(const AsyncLoading()) {
    checkAuth();
  }

  Future<void> checkAuth() async {
    final hasToken = await _service.hasToken();
    state = AsyncData(hasToken);
  }

  Future<void> login(String email, String password) async {
    state = const AsyncLoading();
    try {
      await _service.login(email: email, password: password);
      await _syncAfterAuthentication();
      _ref.read(expensesProvider.notifier).loadAll();
      _ref.read(debtsProvider.notifier).loadDebts();
      state = const AsyncData(true);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> register(String name, String email, String password) async {
    state = const AsyncLoading();
    try {
      await _service.register(email: email, password: password, fullName: name);
      state = const AsyncData(false);
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> verifyEmail(String email, String code) async {
    state = const AsyncLoading();
    try {
      await _service.verifyEmail(email: email, code: code);
      await _syncAfterAuthentication();
      _ref.read(expensesProvider.notifier).loadAll();
      _ref.read(debtsProvider.notifier).loadDebts();
      state = const AsyncData(true);
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> logout() async {
    await NotificationService().cancelAll();
    await AppDatabase.wipeAllData();

    await _service.logout();
    await SecureStorage.deleteUserProfile();

    _ref.invalidate(expensesProvider);
    _ref.invalidate(debtsProvider);
    _ref.invalidate(budgetProvider);
    _ref.invalidate(categoriesProvider);
    _ref.invalidate(insightsProvider);
    _ref.invalidate(remindersProvider);
    _ref.invalidate(syncStateProvider);
    _ref.read(appLockProvider.notifier).releaseAfterLogout();

    state = const AsyncData(false);
  }

  Future<void> _syncAfterAuthentication() async {
    await _ref.read(syncStateProvider.notifier).syncNow();
  }

  Future<void> deleteAccount(String code) async {
    await _service.deleteAccount(code: code);
    await logout();
  }
}
