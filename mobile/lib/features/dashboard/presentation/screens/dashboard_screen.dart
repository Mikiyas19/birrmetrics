import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/core/utils/money_formatter.dart';
import 'package:birrmetrics/features/auth/presentation/providers/user_profile_provider.dart';
import 'package:birrmetrics/features/budget/presentation/widgets/budget_progress_card.dart';
import 'package:birrmetrics/features/categories/presentation/providers/category_providers.dart';
import 'package:birrmetrics/features/dashboard/presentation/widgets/recent_expenses_list.dart';
import 'package:birrmetrics/features/dashboard/presentation/widgets/spending_pie_chart.dart'; // NEW
import 'package:birrmetrics/features/debts/presentation/providers/debt_providers.dart';
import 'package:birrmetrics/features/expenses/presentation/providers/expense_providers.dart';
import 'package:birrmetrics/features/expenses/presentation/screens/add_expense_sheet.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_providers.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_refresh_provider.dart';
import 'package:birrmetrics/features/insights/presentation/widgets/insight_feed.dart';
import 'package:birrmetrics/features/reminders/presentation/screens/reminders_screen.dart';
import 'package:birrmetrics/features/sync/presentation/providers/sync_provider.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) requestInsightRefresh(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final expenseState = ref.watch(expensesProvider);
    final insightsAsync = ref.watch(insightsProvider);

    ref.listen(expensesProvider, (previous, next) {
      if (next.list is AsyncData && previous?.list != next.list) {
        requestInsightRefresh(ref);
      }
    });
    ref.listen(debtsProvider, (previous, next) {
      if (next.allDebts is AsyncData && previous?.allDebts != next.allDebts) {
        requestInsightRefresh(ref);
      }
    });
    ref.listen(categoriesProvider, (previous, next) {
      if (next is AsyncData && previous != next) {
        requestInsightRefresh(ref);
      }
    });
    ref.listen(insightsProvider, (previous, next) {
      if (next is AsyncData && previous != next) {
        requestInsightRefresh(ref);
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          Consumer(
            builder: (context, ref, _) {
              final syncState = ref.watch(syncStateProvider);
              return IconButton(
                icon: syncState.isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync),
                onPressed: syncState.isLoading
                    ? null
                    : () async {
                        await ref.read(syncStateProvider.notifier).syncNow();
                        final state = ref.read(syncStateProvider);
                        if (context.mounted) {
                          state.whenOrNull(
                            data: (msg) {
                              if (msg != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(msg)),
                                );
                              }
                            },
                            error: (e, _) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(e.toString())),
                              );
                            },
                          );
                        }
                      },
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RemindersScreen()),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            builder: (_) => const AddExpenseSheet(),
          );
        },
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(
            left: AppSpacing.md,
            right: AppSpacing.md,
            top: AppSpacing.md,
            bottom: 120,
          ),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: ref.watch(dashboardGreetingProvider).when(
                      data: (greeting) => Row(
                        children: [
                          CircleAvatar(
                            backgroundColor:
                                Theme.of(context).colorScheme.primaryContainer,
                            child: Icon(
                              Icons.waving_hand_outlined,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  greeting,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Here is your financial snapshot.',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      loading: () => const LinearProgressIndicator(),
                      error: (error, _) => const Text(
                        'Could not load your profile. Check your connection or sign in again.',
                      ),
                    ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            insightsAsync.when(
              data: (insights) => InsightFeed(insights: insights),
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            const BudgetProgressCard(),
            const SizedBox(height: AppSpacing.lg),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total Spent This Month',
                        style: Theme.of(context).textTheme.bodyLarge),
                    expenseState.total.when(
                      data: (santim) => Text(
                        MoneyFormatter.formatSantim(santim),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      loading: () => const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      error: (err, _) => const Text('Error'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // NEW: THE PIE CHART
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: expenseState.list.when(
                  data: (expenses) {
                    final now = DateTime.now();
                    final startOfMonth = DateTime(now.year, now.month, 1);
                    final monthExpenses = expenses
                        .where((e) => !e.expenseDate.isBefore(startOfMonth))
                        .toList();
                    return SpendingPieChart(expenses: monthExpenses);
                  },
                  loading: () => const SizedBox(
                    height: 200,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => Text('Error: $err'),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            Text('Recent Transactions',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            expenseState.list.when(
              data: (expenses) =>
                  RecentExpensesList(expenses: expenses, shrinkWrap: true),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Text('Error: $err'),
            ),
          ],
        ),
      ),
    );
  }
}
