import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/features/budget/data/repositories/budget_repository.dart';
import 'package:birrmetrics/features/budget/domain/entities/budget.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_data_revision_provider.dart';

final budgetRepositoryProvider = Provider((ref) => BudgetRepository());

/// Manages the current month's budget state.
class BudgetNotifier extends StateNotifier<AsyncValue<Budget?>> {
  final BudgetRepository _repo;
  final Ref _ref;

  BudgetNotifier(this._repo, this._ref) : super(const AsyncLoading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _repo.getCurrentBudget());
  }

  Future<void> setBudget(int amountSantim) async {
    final budget = await _repo.setCurrentBudget(amountSantim);
    state = AsyncData(budget);
    _ref.read(insightDataRevisionProvider.notifier).state++;
  }

  Future<void> clearBudget() async {
    await _repo.clearCurrentBudget();
    await load();
    _ref.read(insightDataRevisionProvider.notifier).state++;
  }
}

final budgetProvider =
    StateNotifierProvider<BudgetNotifier, AsyncValue<Budget?>>((ref) {
  return BudgetNotifier(ref.watch(budgetRepositoryProvider), ref);
});

/// Convenience provider: just the amount in santim (0 if no budget).
/// Used by the insight engine and dashboard.
final monthlyBudgetProvider = Provider<int>((ref) {
  final budgetAsync = ref.watch(budgetProvider);
  return budgetAsync.maybeWhen(
    data: (budget) => budget?.amountSantim ?? 0,
    orElse: () => 0,
  );
});
