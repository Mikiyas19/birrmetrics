import 'package:birrmetrics/features/insights/data/repositories/insight_repository.dart';
import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:birrmetrics/features/insights/presentation/providers/insight_providers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InsightsNotifier.removeByRuleKey', () {
    test('reloads insights after removing an inactive rule result', () async {
      final repository = _FakeInsightRepository(deleteCount: 1);
      final notifier = InsightsNotifier(repository);
      await Future<void>.delayed(Duration.zero);
      final previousLoadCount = repository.loadCount;

      await notifier.removeByRuleKey('BUDGET_NOT_SET');

      expect(repository.deletedRuleKeys, ['BUDGET_NOT_SET']);
      expect(repository.loadCount, previousLoadCount + 1);
      notifier.dispose();
    });

    test('does not reload when there is no inactive result to remove',
        () async {
      final repository = _FakeInsightRepository(deleteCount: 0);
      final notifier = InsightsNotifier(repository);
      await Future<void>.delayed(Duration.zero);
      final previousLoadCount = repository.loadCount;

      await notifier.removeByRuleKey('BUDGET_NOT_SET');

      expect(repository.deletedRuleKeys, ['BUDGET_NOT_SET']);
      expect(repository.loadCount, previousLoadCount);
      notifier.dispose();
    });
  });
}

class _FakeInsightRepository extends InsightRepository {
  final int deleteCount;
  final List<String> deletedRuleKeys = [];
  int loadCount = 0;

  _FakeInsightRepository({required this.deleteCount});

  @override
  Future<int> deleteByRuleKey(String ruleKey) async {
    deletedRuleKeys.add(ruleKey);
    return deleteCount;
  }

  @override
  Future<List<Insight>> getRecentInsights({int limit = 50}) async {
    loadCount++;
    return [];
  }
}
