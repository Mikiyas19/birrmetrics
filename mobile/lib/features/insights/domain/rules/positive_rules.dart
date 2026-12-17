import 'package:birrmetrics/core/utils/money_formatter.dart';
import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_context.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_rule.dart';

class SpendStreakRule extends InsightRule {
  @override
  String get key => 'SPEND_STREAK';

  @override
  String get dedupeWindow => 'once_per_week';

  @override
  Duration? get expiresIn => const Duration(days: 1);

  @override
  String getDataSignature(InsightContext context) =>
      '${_noSpendStreak(context)}';

  @override
  List<Insight> evaluate(InsightContext context) {
    if (context.last30DaysExpenses.isEmpty) return [];
    final streak = _noSpendStreak(context);
    if (streak < 3) return [];
    return [
      Insight(
        ruleKey: key,
        severity: InsightSeverity.info,
        title: '$streak-day no-spend streak 🔥',
        message: 'You haven\'t logged any expenses for $streak days. Keep the streak going!',
        triggeredAt: DateTime.now(),
      ),
    ];
  }
}

class SavingsOpportunityRule extends InsightRule {
  @override
  String get key => 'SAVINGS_OPPORTUNITY';

  @override
  String? get displayGroup => 'spending_mix';

  @override
  int get displayPriority => 15;

  @override
  String get dedupeWindow => 'once_per_month';

  @override
  Duration? get expiresIn => const Duration(days: 7);

  // Signature includes total spent so it re-fires when spending grows
  @override
  String getDataSignature(InsightContext context) {
    final categorySpending = context.spendByCategory.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return categorySpending
        .map((entry) => '${entry.key}:${entry.value}')
        .join(',');
  }

  @override
  List<Insight> evaluate(InsightContext context) {
    // NEW: Require at least 7 active days AND at least 500 ETB spent
    if (!context.hasEnoughData(minDays: 7, minSpentSantim: 50000)) return [];
    if (context.spendByCategory.isEmpty) return [];

    final top = context.spendByCategory.entries.reduce(
          (a, b) => a.value > b.value ? a : b,
    );
    final savings = (top.value * 0.2).round();
    if (savings < 5000) return []; // at least 50 ETB savings
    final catName = context.categoryNames[top.key] ?? 'Unknown';
    return [
      Insight(
        ruleKey: key,
        severity: InsightSeverity.info,
        title: 'Savings opportunity',
        message: 'If you cut $catName spending by 20%, you\'d save ${MoneyFormatter.formatSantim(savings)} this month.',
        triggeredAt: DateTime.now(),
      ),
    ];
  }
}

int _noSpendStreak(InsightContext context) {
  final daysWithSpend = context.last30DaysExpenses
      .map((expense) => DateTime(
            expense.expenseDate.year,
            expense.expenseDate.month,
            expense.expenseDate.day,
          ))
      .toSet();
  var streak = 0;
  for (var daysAgo = 0; daysAgo < 30; daysAgo++) {
    final day = DateTime(
      context.now.year,
      context.now.month,
      context.now.day - daysAgo,
    );
    if (daysWithSpend.contains(day)) break;
    streak++;
  }
  return streak;
}
