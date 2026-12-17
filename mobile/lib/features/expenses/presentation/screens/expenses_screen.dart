import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/core/utils/money_formatter.dart';
import 'package:birrmetrics/features/categories/presentation/providers/category_providers.dart';
import 'package:birrmetrics/features/dashboard/presentation/widgets/recent_expenses_list.dart';
import 'package:birrmetrics/features/expenses/domain/entities/expense.dart';
import 'package:birrmetrics/features/expenses/presentation/providers/expense_providers.dart';
import 'package:birrmetrics/features/expenses/presentation/screens/add_expense_sheet.dart';

enum _ExpenseFilter { thisMonth, allTime }

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  _ExpenseFilter _filter = _ExpenseFilter.thisMonth;
  int? _selectedCategoryId;

  Future<void> _addExpense() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const AddExpenseSheet(),
    );
  }

  List<Expense> _filterExpenses(
    List<Expense> expenses, {
    required int? categoryId,
  }) {
    Iterable<Expense> timeFiltered = expenses;
    if (_filter == _ExpenseFilter.thisMonth) {
      final now = DateTime.now();
      final startOfMonth = DateTime(now.year, now.month, 1);
      final startOfNextMonth = DateTime(now.year, now.month + 1, 1);
      timeFiltered = expenses.where(
        (expense) =>
            !expense.expenseDate.isBefore(startOfMonth) &&
            expense.expenseDate.isBefore(startOfNextMonth),
      );
    }

    return timeFiltered
        .where(
            (expense) => categoryId == null || expense.categoryId == categoryId)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final expensesState = ref.watch(expensesProvider);
    final categoriesState = ref.watch(categoriesProvider);
    final theme = Theme.of(context);
    final categories = categoriesState.valueOrNull ?? [];
    final categoryIds =
        categories.map((category) => category.id).whereType<int>().toSet();
    final selectedCategoryId =
        categoryIds.contains(_selectedCategoryId) ? _selectedCategoryId : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Expenses'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addExpense,
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      body: SafeArea(
        child: expensesState.list.when(
          data: (expenses) {
            final filteredExpenses = _filterExpenses(
              expenses,
              categoryId: selectedCategoryId,
            );
            final now = DateTime.now();
            final startOfMonth = DateTime(now.year, now.month, 1);
            final thisMonthExpenses = expenses
                .where((expense) => !expense.expenseDate.isBefore(startOfMonth))
                .toList();
            final monthTotal = thisMonthExpenses.fold<int>(
              0,
              (total, expense) => total + expense.amountSantim,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'A clear view of where your money goes.',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Row(
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Spent this month',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      MoneyFormatter.formatSantim(monthTotal),
                                      style:
                                          theme.textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${thisMonthExpenses.length} ${thisMonthExpenses.length == 1 ? 'transaction' : 'transactions'}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SegmentedButton<_ExpenseFilter>(
                        segments: const [
                          ButtonSegment(
                            value: _ExpenseFilter.thisMonth,
                            label: Text('This month'),
                            icon: Icon(Icons.calendar_month),
                          ),
                          ButtonSegment(
                            value: _ExpenseFilter.allTime,
                            label: Text('All time'),
                            icon: Icon(Icons.history),
                          ),
                        ],
                        selected: {_filter},
                        onSelectionChanged: (selection) {
                          setState(() => _filter = selection.first);
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      categoriesState.when(
                        data: (categories) => DropdownButtonFormField<String>(
                          initialValue: selectedCategoryId?.toString() ?? 'all',
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            prefixIcon: Icon(Icons.filter_list),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'all',
                              child: Text('All categories'),
                            ),
                            for (final category in categories)
                              if (category.id != null)
                                DropdownMenuItem(
                                  value: category.id.toString(),
                                  child: Text(category.name),
                                ),
                          ],
                          onChanged: (value) {
                            setState(() {
                              _selectedCategoryId =
                                  value == null || value == 'all'
                                      ? null
                                      : int.tryParse(value);
                            });
                          },
                        ),
                        loading: () => const LinearProgressIndicator(),
                        error: (error, _) => Text(
                          'Could not load categories: $error',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child:
                      Text('Transactions', style: theme.textTheme.titleLarge),
                ),
                const SizedBox(height: AppSpacing.xs),
                Expanded(
                  child: filteredExpenses.isEmpty
                      ? _EmptyExpenses(
                          hasExpenses: expenses.isNotEmpty,
                          isThisMonthFilter:
                              _filter == _ExpenseFilter.thisMonth,
                          hasCategoryFilter: selectedCategoryId != null,
                          onClearCategoryFilter: () {
                            setState(() => _selectedCategoryId = null);
                          },
                          onAddExpense: _addExpense,
                        )
                      : RecentExpensesList(
                          expenses: filteredExpenses,
                        ),
                ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text('Could not load expenses: $error'),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyExpenses extends StatelessWidget {
  final bool hasExpenses;
  final bool isThisMonthFilter;
  final bool hasCategoryFilter;
  final VoidCallback onClearCategoryFilter;
  final VoidCallback onAddExpense;

  const _EmptyExpenses({
    required this.hasExpenses,
    required this.isThisMonthFilter,
    required this.hasCategoryFilter,
    required this.onClearCategoryFilter,
    required this.onAddExpense,
  });

  @override
  Widget build(BuildContext context) {
    final title = hasCategoryFilter
        ? 'No matching expenses'
        : hasExpenses && isThisMonthFilter
            ? 'No expenses for this month'
            : 'Your expense history starts here';
    final message = hasCategoryFilter
        ? 'Try another category or clear the category filter.'
        : hasExpenses && isThisMonthFilter
            ? 'Switch to All time to browse older transactions.'
            : 'Add your first expense to start tracking your spending.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(message, textAlign: TextAlign.center),
            if (hasCategoryFilter) ...[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: onClearCategoryFilter,
                icon: const Icon(Icons.filter_alt_off),
                label: const Text('Clear category filter'),
              ),
            ] else if (!hasExpenses) ...[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: onAddExpense,
                icon: const Icon(Icons.add),
                label: const Text('Add your first expense'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
