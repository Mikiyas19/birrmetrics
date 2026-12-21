import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:birrmetrics/core/storage/secure_storage.dart';
import 'package:birrmetrics/features/expenses/data/repositories/expense_repository.dart';
import 'package:birrmetrics/features/debts/data/repositories/debt_repository.dart';
import 'package:birrmetrics/features/budget/data/repositories/budget_repository.dart';

class SyncService {
  final _dio = Dio(BaseOptions(
    baseUrl: dotenv.env['API_BASE_URL'] ?? 'http://10.0.2.2:8080/api/v1',
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 15),
  ));

  final _expenseRepo = ExpenseRepository();
  final _debtRepo = DebtRepository();
  final _budgetRepo = BudgetRepository();

  Future<String> fullSync() async {
    final token = await SecureStorage.getToken();
    if (token == null || token.isEmpty) throw Exception('Not authenticated');

    // 1. PUSH local changes
    final unsyncedExpenses = await _expenseRepo.getUnsyncedExpenses();
    final unsyncedDebts = await _debtRepo.getUnsyncedDebts();
    final budget = await _budgetRepo.getCurrentBudget();

    final pushCount = unsyncedExpenses.length +
        unsyncedDebts.length +
        (budget == null ? 0 : 1);

    if (pushCount > 0) {
      final formattedExpenses = unsyncedExpenses.map((expense) {
        return {
          ...expense,
          'local_id': expense['id'],
          'legacy_id': expense['legacy_server_id'],
        };
      }).toList();
      final formattedDebts = unsyncedDebts.map((d) {
        return {
          ...d,
          'local_id': d['id'],
          'legacy_id': d['legacy_server_id'],
          'is_lent': (d['is_lent'] as int) == 1,
        };
      }).toList();

      final payload = {
        'expenses': formattedExpenses,
        'debts': formattedDebts,
        if (budget != null)
          'budget': {
            'period': budget.period,
            'amount_santim': budget.amountSantim,
          },
      };

      try {
        final response = await _authorizedRequest(
          (accessToken) => _dio.post(
            '/sync/batch',
            data: payload,
            options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
          ),
        );

        final body = response.data;
        if (body is! Map<String, dynamic> ||
            body['expenses'] is! List<dynamic> ||
            body['debts'] is! List<dynamic>) {
          throw const FormatException('Invalid sync response');
        }

        final expenseSyncIds =
            _parseSyncMappings(body['expenses'] as List<dynamic>);
        final debtSyncIds = _parseSyncMappings(body['debts'] as List<dynamic>);
        if (expenseSyncIds.length != unsyncedExpenses.length ||
            unsyncedExpenses.any(
              (expense) => !expenseSyncIds.containsKey(expense['id'] as int),
            ) ||
            debtSyncIds.length != unsyncedDebts.length ||
            unsyncedDebts.any(
              (debt) => !debtSyncIds.containsKey(debt['id'] as int),
            )) {
          throw const FormatException(
              'Sync response is missing identity mappings');
        }

        await _expenseRepo.updateSyncIds(expenseSyncIds);
        await _debtRepo.updateSyncIds(debtSyncIds);
      } on DioException catch (e) {
        throw Exception('Push failed: ${e.response?.data ?? e.message}');
      }

      final expenseIds = unsyncedExpenses.map((e) => e['id'] as int).toList();
      final debtIds = unsyncedDebts.map((d) => d['id'] as int).toList();

      await _expenseRepo.markExpensesAsSynced(expenseIds);
      await _debtRepo.markDebtsAsSynced(debtIds);
    }

    // 2. PULL remote changes
    int pullCount = 0;
    try {
      final res = await _authorizedRequest(
        (accessToken) => _dio.get(
          '/sync/pull',
          queryParameters: {'since': ''},
          options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
        ),
      );

      final expenses = res.data['expenses'] as List<dynamic>? ?? [];
      final debts = res.data['debts'] as List<dynamic>? ?? [];
      final monthlyBudgetSantim = res.data['monthly_budget_santim'];
      if (monthlyBudgetSantim is! int || monthlyBudgetSantim < 0) {
        throw const FormatException('Invalid budget in sync response');
      }

      for (final e in expenses) {
        final isNew = await _expenseRepo
            .insertPulledExpense(Map<String, dynamic>.from(e));
        if (isNew) pullCount++;
      }

      for (final d in debts) {
        final isNew =
            await _debtRepo.insertPulledDebt(Map<String, dynamic>.from(d));
        if (isNew) pullCount++;
      }
      await _budgetRepo.syncCurrentBudget(monthlyBudgetSantim);
    } on DioException catch (e) {
      throw Exception('Pull failed: ${e.response?.data ?? e.message}');
    }

    return 'Pushed $pushCount, Pulled $pullCount';
  }

  Map<int, String> _parseSyncMappings(List<dynamic> mappings) {
    final result = <int, String>{};
    for (final mapping in mappings) {
      if (mapping is! Map<String, dynamic> ||
          mapping['local_id'] is! int ||
          mapping['sync_id'] is! String ||
          (mapping['sync_id'] as String).isEmpty) {
        throw const FormatException('Invalid sync identity mapping');
      }
      result[mapping['local_id'] as int] = mapping['sync_id'] as String;
    }
    return result;
  }

  Future<Response<dynamic>> _authorizedRequest(
    Future<Response<dynamic>> Function(String token) request,
  ) async {
    final token = await SecureStorage.getToken();
    if (token == null || token.isEmpty) throw Exception('Not authenticated');

    try {
      return await request(token);
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) rethrow;
    }

    final refreshToken = await SecureStorage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      throw Exception(
        'Your session expired. Sign in again to sync; unsynced data remains on this device.',
      );
    }

    late final String accessToken;
    try {
      final response = await _dio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final body = response.data;
      if (body is! Map<String, dynamic> ||
          body['access_token'] is! String ||
          (body['access_token'] as String).isEmpty) {
        throw const FormatException('Invalid token refresh response');
      }
      accessToken = body['access_token'] as String;
      await SecureStorage.saveToken(accessToken);
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        throw Exception(
          'Your session expired. Sign in again to sync; unsynced data remains on this device.',
        );
      }
      rethrow;
    }

    try {
      return await request(accessToken);
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        throw Exception(
          'Your session expired. Sign in again to sync; unsynced data remains on this device.',
        );
      }
      rethrow;
    }
  }
}
