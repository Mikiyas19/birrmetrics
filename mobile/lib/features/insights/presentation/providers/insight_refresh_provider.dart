import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/features/budget/presentation/providers/budget_provider.dart';
import 'package:birrmetrics/features/categories/presentation/providers/category_providers.dart';
import 'package:birrmetrics/features/debts/presentation/providers/debt_providers.dart';
import 'package:birrmetrics/features/expenses/presentation/providers/expense_providers.dart';
import 'package:birrmetrics/features/insights/domain/engine/insight_engine.dart';
import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_context.dart';
import 'package:birrmetrics/features/insights/domain/rules/rule_registry.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_providers.dart';

final insightRefreshProvider = Provider<Future<void> Function()>((ref) {
  var isRefreshing = false;
  var refreshPending = false;

  Future<void> evaluate() async {
    await ref.read(insightRepositoryProvider).pruneExpired();

    final expenseState = ref.read(expensesProvider);
    final debtState = ref.read(debtsProvider);
    final categoryState = ref.read(categoriesProvider);
    final budgetState = ref.read(budgetProvider);

    if (categoryState is! AsyncData || budgetState is! AsyncData) return;
    if (expenseState.list is! AsyncData) return;
    if (debtState.lentDebts is! AsyncData ||
        debtState.borrowedDebts is! AsyncData) {
      return;
    }

    final budget = budgetState.value?.amountSantim ?? 0;
    if (budget > 0) {
      await ref
          .read(insightsProvider.notifier)
          .removeByRuleKey('BUDGET_NOT_SET');
    }

    final insightState = ref.read(insightsProvider);
    if (insightState is! AsyncData) return;

    final expenses = expenseState.list.value!;
    final categories = categoryState.value!;
    final existingInsights = insightState.value!;
    final activeDebts = [
      ...debtState.lentDebts.value!,
      ...debtState.borrowedDebts.value!,
    ];

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startOfMonth = DateTime(now.year, now.month, 1);
    final startOfLastMonth = DateTime(now.year, now.month - 1, 1);
    final startOf7Days = today.subtract(const Duration(days: 6));
    final startOf30Days = today.subtract(const Duration(days: 29));

    final monthExpenses = expenses
        .where((expense) =>
            !expense.expenseDate.isBefore(startOfMonth) &&
            expense.expenseDate.isBefore(now))
        .toList();
    final last7DaysExpenses = expenses
        .where((expense) =>
            !expense.expenseDate.isBefore(startOf7Days) &&
            expense.expenseDate.isBefore(now))
        .toList();
    final last30DaysExpenses = expenses
        .where((expense) =>
            !expense.expenseDate.isBefore(startOf30Days) &&
            expense.expenseDate.isBefore(now))
        .toList();
    final lastMonthExpenses = expenses
        .where((expense) =>
            !expense.expenseDate.isBefore(startOfLastMonth) &&
            expense.expenseDate.isBefore(startOfMonth) &&
            expense.expenseDate.isBefore(now))
        .toList();

    final spendByCategory = <int, int>{};
    for (final expense in monthExpenses) {
      spendByCategory[expense.categoryId] =
          (spendByCategory[expense.categoryId] ?? 0) + expense.amountSantim;
    }

    final categoryNames = <int, String>{
      for (final category in categories)
        if (category.id != null) category.id!: category.name,
    };

    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final totalSpentThisMonth = monthExpenses.fold<int>(
      0,
      (total, expense) => total + expense.amountSantim,
    );
    final context = InsightContext(
      now: now,
      monthExpenses: monthExpenses,
      last7DaysExpenses: last7DaysExpenses,
      last30DaysExpenses: last30DaysExpenses,
      lastMonthExpenses: lastMonthExpenses,
      activeDebts:
          activeDebts.where((debt) => debt.status != 'settled').toList(),
      monthlyBudgetSantim: budget,
      spendByCategory: spendByCategory,
      categoryNames: categoryNames,
      totalSpentThisMonth: totalSpentThisMonth,
      daysElapsed: now.day,
      daysInMonth: daysInMonth,
    );

    final newInsights =
        InsightEngine(existingInsights: existingInsights).evaluate(context);
    if (newInsights.isEmpty) return;

    final signatureMap = <String, String>{
      for (final rule in allInsightRules)
        rule.key: rule.getDataSignature(context),
    };
    final enriched = newInsights
        .map((insight) => Insight(
              ruleKey: insight.ruleKey,
              severity: insight.severity,
              title: insight.title,
              message: insight.message,
              payload: {
                ...(insight.payload ?? {}),
                '_sig': signatureMap[insight.ruleKey] ?? '',
              },
              isRead: insight.isRead,
              triggeredAt: insight.triggeredAt,
              expiresAt: insight.expiresAt,
            ))
        .toList();

    await ref.read(insightsProvider.notifier).addInsights(enriched);
  }

  Future<void> refresh() async {
    if (isRefreshing) {
      refreshPending = true;
      return;
    }

    isRefreshing = true;
    try {
      do {
        refreshPending = false;
        await evaluate();
      } while (refreshPending);
    } finally {
      isRefreshing = false;
    }
  }

  return refresh;
});

void requestInsightRefresh(WidgetRef ref) {
  unawaited(_refreshInsights(ref));
}

Future<void> _refreshInsights(WidgetRef ref) async {
  try {
    await ref.read(insightRefreshProvider)();
  } catch (error, stackTrace) {
    debugPrint('Could not refresh insights: $error\n$stackTrace');
  }
}
