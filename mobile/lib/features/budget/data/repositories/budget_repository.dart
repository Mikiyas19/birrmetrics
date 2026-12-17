import 'package:birrmetrics/core/storage/app_database.dart';
import 'package:birrmetrics/features/budget/domain/entities/budget.dart';
import 'package:sqflite/sqflite.dart';

class BudgetRepository {
  Future<Database> get _db async => await AppDatabase.instance;

  /// Fetches the budget for the current month.
  /// Returns null if none is set.
  Future<Budget?> getCurrentBudget() async {
    final db = await _db;
    final period = Budget.currentPeriod();
    final maps = await db.query(
      'budgets',
      where: 'user_id = ? AND period = ?',
      whereArgs: [1, period],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return _fromMap(maps.first);
  }

  /// Inserts or updates the budget for the current month.
  Future<Budget> setCurrentBudget(int amountSantim) async {
    if (amountSantim <= 0) {
      throw ArgumentError.value(
        amountSantim,
        'amountSantim',
        'Budget amount must be positive',
      );
    }

    return _saveCurrentBudget(amountSantim);
  }

  /// Applies a budget received from sync. Zero represents a cleared budget.
  Future<Budget> syncCurrentBudget(int amountSantim) async {
    if (amountSantim < 0) {
      throw ArgumentError.value(
        amountSantim,
        'amountSantim',
        'Budget amount cannot be negative',
      );
    }

    return _saveCurrentBudget(amountSantim);
  }

  Future<Budget> _saveCurrentBudget(int amountSantim) async {
    final db = await _db;
    final period = Budget.currentPeriod();
    final now = DateTime.now().toIso8601String();

    return db.transaction((transaction) async {
      final existing = await transaction.query(
        'budgets',
        where: 'user_id = ? AND period = ?',
        whereArgs: [1, period],
        limit: 1,
      );
      if (existing.isEmpty) {
        await transaction.insert('budgets', {
          'user_id': 1,
          'period': period,
          'amount_santim': amountSantim,
          'created_at': now,
          'updated_at': now,
        });
      } else {
        await transaction.update(
          'budgets',
          {'amount_santim': amountSantim, 'updated_at': now},
          where: 'user_id = ? AND period = ?',
          whereArgs: [1, period],
        );
      }

      final saved = await transaction.query(
        'budgets',
        where: 'user_id = ? AND period = ?',
        whereArgs: [1, period],
        limit: 1,
      );
      if (saved.isEmpty) {
        throw StateError('Budget was not found after saving.');
      }

      final budget = _fromMap(saved.first);
      if (budget.amountSantim != amountSantim) {
        throw StateError(
          'Saved budget amount does not match the requested amount.',
        );
      }
      return budget;
    });
  }

  /// Clears the budget for the current month.
  Future<void> clearCurrentBudget() async {
    // Keep a zero row so the cleared budget is pushed during the next sync.
    await syncCurrentBudget(0);
  }

  Budget _fromMap(Map<String, dynamic> map) {
    return Budget(
      id: map['id'] as int?,
      userId: map['user_id'] as int,
      period: map['period'] as String,
      amountSantim: map['amount_santim'] as int,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}
