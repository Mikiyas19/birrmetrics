import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:birrmetrics/features/insights/domain/rules/budget_rules.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BudgetExceededRule', () {
    final rule = BudgetExceededRule();

    test('does not report an overrun when spending exactly reaches the limit',
        () {
      final insights = rule.evaluate(_context(spentSantim: 30000));

      expect(insights, isEmpty);
    });

    test('reports an overrun only after spending passes the limit', () {
      final insights = rule.evaluate(_context(spentSantim: 30001));

      expect(insights, hasLength(1));
      expect(insights.single.severity, InsightSeverity.critical);
      expect(insights.single.message, contains('ETB 0.01'));
    });
  });
}

InsightContext _context({required int spentSantim}) {
  final now = DateTime(2026, 12, 15);
  return InsightContext(
    now: now,
    monthExpenses: const [],
    last7DaysExpenses: const [],
    last30DaysExpenses: const [],
    lastMonthExpenses: const [],
    activeDebts: const [],
    monthlyBudgetSantim: 30000,
    spendByCategory: const {},
    categoryNames: const {},
    totalSpentThisMonth: spentSantim,
    daysElapsed: now.day,
    daysInMonth: 31,
  );
}
