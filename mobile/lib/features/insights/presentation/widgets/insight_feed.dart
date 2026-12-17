import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:birrmetrics/core/theme/app_colors.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:birrmetrics/features/insights/domain/rules/insight_rule.dart';
import 'package:birrmetrics/features/insights/domain/rules/rule_registry.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_providers.dart';

class InsightFeed extends ConsumerWidget {
  final List<Insight> insights;
  final int maxItems;

  const InsightFeed({
    super.key,
    required this.insights,
    this.maxItems = 3,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visibleInsights = _deduplicateInsights(insights);
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: visibleInsights.isEmpty
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Insights for you',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.auto_awesome,
                          size: 18,
                          color: AppColors.accentFor(context),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () {
                        ref.read(insightsProvider.notifier).clearAll();
                      },
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                ...visibleInsights.take(maxItems).map((insight) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _InsightCard(insight: insight),
                    )),
                const SizedBox(height: AppSpacing.md),
              ],
            ),
    );
  }

  List<Insight> _deduplicateInsights(List<Insight> insights) {
    final now = DateTime.now();
    final activeInsights = insights
        .where((insight) =>
            insight.expiresAt == null || insight.expiresAt!.isAfter(now))
        .toList();
    final rulesByKey = <String, InsightRule>{
      for (final rule in allInsightRules) rule.key: rule,
    };
    final preferredByGroup = <String, Insight>{};

    for (final insight in activeInsights) {
      final group = rulesByKey[insight.ruleKey]?.displayGroup;
      if (group == null) continue;

      final current = preferredByGroup[group];
      final rule = rulesByKey[insight.ruleKey]!;
      final currentRule = current == null ? null : rulesByKey[current.ruleKey];
      if (current == null ||
          rule.displayPriority > currentRule!.displayPriority ||
          (rule.displayPriority == currentRule.displayPriority &&
              _severityRank(insight.severity) >
                  _severityRank(current.severity)) ||
          (rule.displayPriority == currentRule.displayPriority &&
              insight.severity == current.severity &&
              insight.triggeredAt.isAfter(current.triggeredAt))) {
        preferredByGroup[group] = insight;
      }
    }

    final sorted = activeInsights
      ..sort((a, b) {
        final severityOrder =
            _severityRank(b.severity).compareTo(_severityRank(a.severity));
        if (severityOrder != 0) return severityOrder;
        return b.triggeredAt.compareTo(a.triggeredAt);
      });

    final seenRuleKeys = <String>{};
    final seenTitles = <String>{};
    final seenGroups = <String>{};
    final result = <Insight>[];

    for (final insight in sorted) {
      final group = rulesByKey[insight.ruleKey]?.displayGroup;
      if (group != null &&
          (preferredByGroup[group] != insight || !seenGroups.add(group))) {
        continue;
      }
      if (!seenRuleKeys.add(insight.ruleKey)) continue;

      final normalizedTitle = insight.title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
          .trim();
      if (normalizedTitle.isNotEmpty && !seenTitles.add(normalizedTitle)) {
        continue;
      }
      result.add(insight);
    }

    return result;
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
}

class _InsightCard extends StatelessWidget {
  final Insight insight;

  const _InsightCard({required this.insight});

  @override
  Widget build(BuildContext context) {
    Color bgColor;
    Color iconColor;
    IconData icon;

    switch (insight.severity) {
      case InsightSeverity.critical:
        bgColor = AppColors.dangerFor(context).withValues(alpha: 0.1);
        iconColor = AppColors.dangerFor(context);
        icon = Icons.warning_amber_rounded;
        break;
      case InsightSeverity.warning:
        bgColor = AppColors.warningFor(context).withValues(alpha: 0.1);
        iconColor = AppColors.warningFor(context);
        icon = Icons.lightbulb_outline;
        break;
      case InsightSeverity.info:
        bgColor = Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.1);
        iconColor = Theme.of(context).colorScheme.tertiary;
        icon = Icons.info_outline;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: iconColor.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  insight.title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: iconColor,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  insight.message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.darkText
                            : AppColors.textPrimary,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
