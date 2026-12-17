import 'package:birrmetrics/features/insights/domain/engine/insight_engine.dart';
import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_context.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_rule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InsightEngine', () {
    test('deduplicates within the calendar day, not an elapsed-hour window',
        () {
      final now = DateTime(2026, 3, 5, 23, 55);
      final rule = _TestInsightRule(key: 'DAILY', dedupeWindow: 'once_per_day');
      final engine = InsightEngine(
        rules: [rule],
        existingInsights: [
          _existingInsight('DAILY', DateTime(2026, 3, 5, 1)),
        ],
      );

      expect(engine.evaluate(_context(now)), isEmpty);
    });

    test('re-evaluates an insight when its data signature changes', () {
      final now = DateTime(2026, 3, 5, 23, 55);
      final rule = _TestInsightRule(
        key: 'DAILY',
        dedupeWindow: 'once_per_day',
        signature: 'updated',
      );
      final engine = InsightEngine(
        rules: [rule],
        existingInsights: [
          _existingInsight(
            'DAILY',
            DateTime(2026, 3, 5, 1),
            payload: const {'_sig': 'previous'},
          ),
        ],
      );

      expect(engine.evaluate(_context(now)), hasLength(1));
    });

    test('keeps only the highest-priority insight in a display group', () {
      final engine = InsightEngine(
        rules: [
          _TestInsightRule(
            key: 'LOW',
            displayGroup: 'budget',
            displayPriority: 10,
          ),
          _TestInsightRule(
            key: 'HIGH',
            displayGroup: 'budget',
            displayPriority: 20,
          ),
        ],
        existingInsights: const [],
      );

      final insights = engine.evaluate(_context(DateTime(2026, 3, 5)));

      expect(insights.map((insight) => insight.ruleKey), ['HIGH']);
    });
  });
}

InsightContext _context(DateTime now) {
  return InsightContext(
    now: now,
    monthExpenses: const [],
    last7DaysExpenses: const [],
    last30DaysExpenses: const [],
    lastMonthExpenses: const [],
    activeDebts: const [],
    monthlyBudgetSantim: 0,
    spendByCategory: const {},
    categoryNames: const {},
    totalSpentThisMonth: 0,
    daysElapsed: now.day,
    daysInMonth: DateTime(now.year, now.month + 1, 0).day,
  );
}

Insight _existingInsight(
  String ruleKey,
  DateTime triggeredAt, {
  Map<String, dynamic>? payload,
}) {
  return Insight(
    ruleKey: ruleKey,
    severity: InsightSeverity.info,
    title: ruleKey,
    message: ruleKey,
    triggeredAt: triggeredAt,
    payload: payload,
  );
}

class _TestInsightRule extends InsightRule {
  @override
  final String key;

  @override
  final String? displayGroup;

  @override
  final int displayPriority;

  @override
  final String dedupeWindow;

  final String signature;

  _TestInsightRule({
    required this.key,
    this.displayGroup,
    this.displayPriority = 0,
    this.dedupeWindow = 'once_per_day',
    this.signature = '',
  });

  @override
  String getDataSignature(InsightContext context) => signature;

  @override
  List<Insight> evaluate(InsightContext context) => [
        Insight(
          ruleKey: key,
          severity: InsightSeverity.info,
          title: key,
          message: key,
          triggeredAt: context.now,
        ),
      ];
}
