import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/features/expenses/data/repositories/expense_repository.dart';
import 'package:birrmetrics/features/expenses/domain/entities/expense.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_data_revision_provider.dart';

final expenseRepositoryProvider = Provider((ref) => ExpenseRepository());

class ExpensesState {
  final AsyncValue<List<Expense>> list;
  final AsyncValue<int> total;

  ExpensesState({required this.list, required this.total});
}

class ExpensesNotifier extends StateNotifier<ExpensesState> {
  final ExpenseRepository _repo;
  final Ref _ref;

  ExpensesNotifier(this._repo, this._ref)
      : super(ExpensesState(
            list: const AsyncLoading(), total: const AsyncLoading())) {
    loadAll();
  }

  Future<void> loadAll() async {
    state = ExpensesState(list: const AsyncLoading(), total: state.total);
    final expenses = await _repo.getAllExpenses();
    final total = await _repo.getTotalSpentThisMonth();
    state = ExpensesState(list: AsyncData(expenses), total: AsyncData(total));
  }

  Future<void> addExpense(Expense expense) async {
    await _repo.addExpense(expense);
    await loadAll();
    _notifyInsightDataChanged();
  }

  Future<void> updateExpense(Expense expense) async {
    await _repo.updateExpense(expense);
    await loadAll();
    _notifyInsightDataChanged();
  }

  Future<void> deleteExpense(int expenseId) async {
    await _repo.deleteExpense(expenseId);
    await loadAll();
    _notifyInsightDataChanged();
  }

  void _notifyInsightDataChanged() {
    _ref.read(insightDataRevisionProvider.notifier).state++;
  }
}

final expensesProvider =
    StateNotifierProvider<ExpensesNotifier, ExpensesState>((ref) {
  return ExpensesNotifier(ref.watch(expenseRepositoryProvider), ref);
});
