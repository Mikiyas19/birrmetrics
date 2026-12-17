import 'package:birrmetrics/core/storage/app_database.dart';
import 'package:birrmetrics/features/expenses/data/models/expense_model.dart';
import 'package:birrmetrics/features/expenses/domain/entities/expense.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class ExpenseRepository {
  Future<Database> get _db async => await AppDatabase.instance;

  Future<int> addExpense(Expense expense) async {
    final db = await _db;
    final model = ExpenseModel(
      userId: expense.userId,
      categoryId: expense.categoryId,
      amountSantim: expense.amountSantim,
      expenseDate: expense.expenseDate,
      description: expense.description,
      notes: expense.notes,
      isSynced: expense.isSynced,
      syncStatus: expense.syncStatus,
      clientUpdatedAt: expense.clientUpdatedAt,
      createdAt: expense.createdAt,
    );
    return await db.insert('expenses', model.toMap());
  }

  Future<List<Expense>> getAllExpenses() async {
    final db = await _db;

    final maps = await db.rawQuery('''
      SELECT e.*, c.name as category_name, c.icon as category_icon
      FROM expenses e
      JOIN categories c ON e.category_id = c.id
      WHERE e.deleted_at IS NULL
      ORDER BY e.expense_date DESC
    ''');

    return maps.map((map) {
      return Expense(
        id: map['id'] as int?,
        userId: map['user_id'] as int?,
        categoryId: map['category_id'] as int,
        amountSantim: map['amount_santim'] as int,
        expenseDate: DateTime.parse(map['expense_date'] as String),
        description: map['description'] as String?,
        notes: map['notes'] as String?,
        isSynced: (map['is_synced'] as int) == 1,
        syncStatus: map['sync_status'] as String,
        clientUpdatedAt: DateTime.parse(map['client_updated_at'] as String),
        deletedAt: map['deleted_at'] != null
            ? DateTime.parse(map['deleted_at'] as String)
            : null,
        createdAt: DateTime.parse(map['created_at'] as String),
        categoryName: map['category_name'] as String?,
        categoryIcon: map['category_icon'] as String?,
      );
    }).toList();
  }

  Future<int> getTotalSpentThisMonth() async {
    final db = await _db;
    final now = DateTime.now();
    final startOfMonth = DateTime(now.year, now.month, 1).toIso8601String();

    final result = await db.rawQuery(
      'SELECT SUM(amount_santim) as total FROM expenses WHERE expense_date >= ? AND deleted_at IS NULL',
      [startOfMonth],
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<void> updateExpense(Expense expense) async {
    final db = await _db;
    await db.update(
      'expenses',
      {
        'category_id': expense.categoryId,
        'amount_santim': expense.amountSantim,
        'expense_date': expense.expenseDate.toIso8601String(),
        'description': expense.description,
        'client_updated_at': DateTime.now().toIso8601String(),
        'is_synced': 0,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [expense.id],
    );
  }

  Future<void> deleteExpense(int expenseId) async {
    final db = await _db;
    await db.update(
      'expenses',
      {
        'deleted_at': DateTime.now().toIso8601String(),
        'client_updated_at': DateTime.now().toIso8601String(),
        'is_synced': 0,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [expenseId],
    );
  }

  Future<List<Map<String, dynamic>>> getUnsyncedExpenses() async {
    final db = await _db;
    final missingIds = await db.query(
      'expenses',
      columns: ['id'],
      where: 'sync_id IS NULL',
    );
    for (final row in missingIds) {
      await db.update(
        'expenses',
        {'sync_id': const Uuid().v4()},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }

    return db.rawQuery('''
      SELECT e.*, c.name AS category_name, c.icon AS category_icon,
             c.color AS category_color
      FROM expenses e
      JOIN categories c ON c.id = e.category_id
      WHERE e.is_synced = 0
      ORDER BY e.created_at ASC
    ''');
  }

  Future<void> markExpensesAsSynced(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await _db;
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      'UPDATE expenses SET is_synced = 1, sync_status = ?, legacy_server_id = NULL WHERE id IN ($placeholders)',
      ['synced', ...ids],
    );
  }

  Future<void> updateSyncIds(Map<int, String> syncIds) async {
    final db = await _db;
    await db.transaction((transaction) async {
      for (final entry in syncIds.entries) {
        await transaction.update(
          'expenses',
          {'sync_id': entry.value},
          where: 'id = ?',
          whereArgs: [entry.key],
        );
      }
    });
  }

  Future<bool> insertPulledExpense(Map<String, dynamic> data) async {
    final db = await _db;

    final syncId = data['sync_id'];
    if (syncId is! String || syncId.isEmpty) {
      throw const FormatException('Pulled expense is missing its sync ID');
    }
    final categoryId = await _getLocalCategoryId(db, data);
    final existing = await db.query(
      'expenses',
      where: 'sync_id = ?',
      whereArgs: [syncId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      if ((existing.first['is_synced'] as int) == 0) return false;
      await db.update(
        'expenses',
        _pulledExpenseValues(data, categoryId),
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
      return false;
    }

    await db.insert('expenses', {
      'sync_id': syncId,
      ..._pulledExpenseValues(data, categoryId),
    });
    return true;
  }

  Future<int> _getLocalCategoryId(
    Database db,
    Map<String, dynamic> data,
  ) async {
    final name = data['category_name'];
    if (name is! String || name.isEmpty) {
      throw const FormatException('Pulled expense is missing its category');
    }

    final existing = await db.query(
      'categories',
      where: 'name = ?',
      whereArgs: [name],
      orderBy: 'is_system DESC',
      limit: 1,
    );
    if (existing.isNotEmpty) return existing.first['id'] as int;

    return db.insert('categories', {
      'user_id': 1,
      'name': name,
      'icon': data['category_icon'] ?? '🏷️',
      'color': data['category_color'],
      'is_system': 0,
      'is_deletable': 1,
    });
  }

  Map<String, dynamic> _pulledExpenseValues(
    Map<String, dynamic> data,
    int categoryId,
  ) {
    return {
      'user_id': 1,
      'category_id': categoryId,
      'amount_santim': data['amount_santim'],
      'expense_date': data['expense_date'],
      'description': data['description'],
      'notes': data['notes'],
      'is_synced': 1,
      'sync_status': 'synced',
      'client_updated_at':
          data['client_updated_at'] ?? DateTime.now().toIso8601String(),
      'created_at': data['created_at'] ?? DateTime.now().toIso8601String(),
      'deleted_at': data['deleted_at'],
    };
  }
}
