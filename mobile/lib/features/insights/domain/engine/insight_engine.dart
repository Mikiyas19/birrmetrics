import 'package:flutter/foundation.dart';
import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_context.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_rule.dart';
import 'package:birrmetrics/features/insights/domain/rules/rule_registry.dart';

class InsightEngine {
  final List<InsightRule> _rules;
  final List<Insight> _existingInsights;

  InsightEngine({
    List<InsightRule>? rules,
    required List<Insight> existingInsights,
  })  : _rules = rules ?? allInsightRules,
        _existingInsights = existingInsights;

  List<Insight> evaluate(InsightContext context) {
    final candidates = <_InsightCandidate>[];

    for (final rule in _rules) {
      try {
        final ruleInsights = rule.evaluate(context);
        for (final insight in ruleInsights) {
          if (_shouldFire(insight, rule, context)) {
            final withExpiry = Insight(
              id: insight.id,
              ruleKey: insight.ruleKey,
              severity: insight.severity,
              title: insight.title,
              message: insight.message,
              payload: insight.payload,
              isRead: false,
              triggeredAt: context.now,
              expiresAt: rule.expiresIn != null
                  ? context.now.add(rule.expiresIn!)
                  : null,
            );
            candidates.add(_InsightCandidate(withExpiry, rule));
          }
        }
      } catch (e, st) {
        debugPrint('Rule ${rule.key} failed: $e\n$st');
      }
    }

    final selectedGroups = <String, _InsightCandidate>{};
    final ungrouped = <Insight>[];
    for (final candidate in candidates) {
      final group = candidate.rule.displayGroup;
      if (group == null) {
        ungrouped.add(candidate.insight);
        continue;
      }

      final selected = selectedGroups[group];
      if (selected == null || _hasHigherPriority(candidate, selected)) {
        selectedGroups[group] = candidate;
      }
    }

    return [
      ...ungrouped,
      ...selectedGroups.values.map((candidate) => candidate.insight),
    ];
  }

  bool _shouldFire(Insight insight, InsightRule rule, InsightContext context) {
    final now = context.now;
    final currentSignature = rule.getDataSignature(context);
    final matching = _existingInsights
        .where(
          (existing) =>
              existing.ruleKey == insight.ruleKey &&
              (existing.expiresAt == null ||
                  existing.expiresAt!.isAfter(context.now)),
        )
        .toList()
      ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));
    if (matching.isEmpty) return true;

    final latest = matching.first;
    final existingSignature = latest.payload?['_sig'] as String? ?? '';
    if (currentSignature.isNotEmpty &&
        currentSignature != existingSignature) {
      return true;
    }

    switch (rule.dedupeWindow) {
      case 'once_per_day':
        return !_sameDate(latest.triggeredAt, now);
      case 'once_per_week':
        return !_sameWeek(latest.triggeredAt, now);
      case 'once_per_month':
        return latest.triggeredAt.year != now.year ||
            latest.triggeredAt.month != now.month;
      case 'always':
        return false;
      default:
        return !_sameDate(latest.triggeredAt, now);
    }
  }

  bool _hasHigherPriority(
    _InsightCandidate candidate,
    _InsightCandidate selected,
  ) {
    if (candidate.rule.displayPriority != selected.rule.displayPriority) {
      return candidate.rule.displayPriority > selected.rule.displayPriority;
    }

    final candidateSeverity = _severityRank(candidate.insight.severity);
    final selectedSeverity = _severityRank(selected.insight.severity);
    if (candidateSeverity != selectedSeverity) {
      return candidateSeverity > selectedSeverity;
    }

    return candidate.insight.ruleKey.compareTo(selected.insight.ruleKey) < 0;
  }

  int _severityRank(InsightSeverity severity) {
    switch (severity) {
      case InsightSeverity.info:
        return 0;
      case InsightSeverity.warning:
        return 1;
      case InsightSeverity.critical:
        return 2;
    }
  }

  bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _sameWeek(DateTime a, DateTime b) {
    DateTime weekStart(DateTime date) =>
        DateTime(date.year, date.month, date.day - date.weekday + 1);
    return weekStart(a) == weekStart(b);
  }
}

class _InsightCandidate {
  final Insight insight;
  final InsightRule rule;

  const _InsightCandidate(this.insight, this.rule);
}
