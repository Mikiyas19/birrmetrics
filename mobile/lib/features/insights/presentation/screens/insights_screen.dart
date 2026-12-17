import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/core/utils/money_formatter.dart';
import 'package:birrmetrics/features/dashboard/presentation/widgets/spending_pie_chart.dart';
import 'package:birrmetrics/features/debts/domain/entities/debt.dart';
import 'package:birrmetrics/features/debts/presentation/providers/debt_providers.dart';
import 'package:birrmetrics/features/expenses/domain/entities/expense.dart';
import 'package:birrmetrics/features/expenses/presentation/providers/expense_providers.dart';
import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_providers.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_refresh_provider.dart';
import 'package:birrmetrics/features/insights/presentation/widgets/insight_feed.dart';

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) requestInsightRefresh(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final expensesState = ref.watch(expensesProvider);
    final debtsState = ref.watch(debtsProvider);
    final insightsState = ref.watch(insightsProvider);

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
    ref.listen(insightsProvider, (previous, next) {
      if (next is AsyncData && previous != next) {
        requestInsightRefresh(ref);
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: SafeArea(
        child: expensesState.list.when(
          data: (expenses) => debtsState.allDebts.when(
            data: (debts) => _InsightsContent(
              expenses: expenses,
              debts: debts,
              insightsState: insightsState,
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                _LoadError(message: 'Could not load debts: $error'),
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) =>
              _LoadError(message: 'Could not load expenses: $error'),
        ),
      ),
    );
  }
}

class _InsightsContent extends StatelessWidget {
  final List<Expense> expenses;
  final List<Debt> debts;
  final AsyncValue<List<Insight>> insightsState;

  const _InsightsContent({
    required this.expenses,
    required this.debts,
    required this.insightsState,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final monthExpenses = expenses
        .where((expense) => !expense.expenseDate.isBefore(monthStart))
        .toList();
    final spentThisMonth = monthExpenses.fold<int>(
      0,
      (total, expense) => total + expense.amountSantim,
    );
    final activeDebts = debts.where((debt) => debt.status != 'settled');
    final owedToYou = activeDebts
        .where((debt) => debt.isLent)
        .fold<int>(0, (total, debt) => total + debt.remainingSantim);
    final youOwe = activeDebts
        .where((debt) => !debt.isLent)
        .fold<int>(0, (total, debt) => total + debt.remainingSantim);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        120,
      ),
      children: [
        Text(
          'A clearer picture of your finances.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        _FinancialSummary(
          spentThisMonth: spentThisMonth,
          owedToYou: owedToYou,
          youOwe: youOwe,
        ),
        const SizedBox(height: AppSpacing.lg),
        _MonthlySpendingChart(expenses: expenses),
        const SizedBox(height: AppSpacing.lg),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: SpendingPieChart(expenses: monthExpenses),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        insightsState.when(
          data: (insights) => insights.isEmpty
              ? const _NoInsights()
              : InsightFeed(insights: insights, maxItems: insights.length),
          loading: () => const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => _LoadError(
            message: 'Could not load insights: $error',
          ),
        ),
      ],
    );
  }
}

class _FinancialSummary extends StatelessWidget {
  final int spentThisMonth;
  final int owedToYou;
  final int youOwe;

  const _FinancialSummary({
    required this.spentThisMonth,
    required this.owedToYou,
    required this.youOwe,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('At a glance', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            _SummaryRow(
              icon: Icons.trending_down,
              label: 'Spent this month',
              amount: spentThisMonth,
              color: Theme.of(context).colorScheme.primary,
            ),
            const Divider(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: _DebtBalance(
                    label: 'Owed to you',
                    amount: owedToYou,
                    icon: Icons.south_west,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _DebtBalance(
                    label: 'You owe',
                    amount: youOwe,
                    icon: Icons.north_east,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final int amount;
  final Color color;

  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.amount,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyLarge)),
        Text(
          MoneyFormatter.formatSantim(amount),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
      ],
    );
  }
}

class _DebtBalance extends StatelessWidget {
  final String label;
  final int amount;
  final IconData icon;
  final Color color;

  const _DebtBalance({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: AppSpacing.xs),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            MoneyFormatter.formatSantim(amount),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
          ),
        ],
      ),
    );
  }
}

class _MonthlySpendingChart extends StatelessWidget {
  final List<Expense> expenses;

  const _MonthlySpendingChart({required this.expenses});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthStarts = List.generate(
      6,
      (index) => DateTime(now.year, now.month - 5 + index, 1),
    );
    final totals = monthStarts.map((start) {
      final end = DateTime(start.year, start.month + 1, 1);
      return expenses
          .where(
            (expense) =>
                !expense.expenseDate.isBefore(start) &&
                expense.expenseDate.isBefore(end),
          )
          .fold<int>(0, (total, expense) => total + expense.amountSantim)
          .toDouble();
    }).toList();
    final maxAmount = totals.fold<double>(0, math.max);
    final barColor = Theme.of(context).colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Spending trend',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Monthly spending over the last six months',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            if (maxAmount == 0)
              const _ChartEmptyState(
                message: 'Add expenses to see your spending trend.',
              )
            else
              SizedBox(
                height: 220,
                child: BarChart(
                  BarChartData(
                    maxY: maxAmount * 1.2,
                    minY: 0,
                    barGroups: List.generate(
                      monthStarts.length,
                      (index) => BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: totals[index],
                            color: barColor,
                            width: 18,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                    ),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      getDrawingHorizontalLine: (value) => FlLine(
                        color: Theme.of(context).dividerColor,
                        strokeWidth: 1,
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 52,
                          getTitlesWidget: (value, meta) => SideTitleWidget(
                            axisSide: meta.axisSide,
                            child: Text(
                              _compactAmount(value),
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (index < 0 || index >= monthStarts.length) {
                              return const SizedBox.shrink();
                            }
                            return SideTitleWidget(
                              axisSide: meta.axisSide,
                              child: Text(
                                DateFormat('MMM').format(monthStarts[index]),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _compactAmount(double amountSantim) {
    return NumberFormat.compactCurrency(
      symbol: 'ETB ',
      decimalDigits: 0,
    ).format(amountSantim / 100);
  }
}

class _ChartEmptyState extends StatelessWidget {
  final String message;

  const _ChartEmptyState({required this.message});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 140,
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }
}

class _NoInsights extends StatelessWidget {
  const _NoInsights();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Icon(
              Icons.auto_awesome_outlined,
              size: 36,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text('Your insights are on the way',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'As you track expenses and debts, helpful patterns and '
              'recommendations will appear here.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  final String message;

  const _LoadError({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}
