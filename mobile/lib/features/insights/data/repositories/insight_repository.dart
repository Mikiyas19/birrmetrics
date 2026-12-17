import 'dart:convert';
import 'package:birrmetrics/core/storage/app_database.dart';
import 'package:birrmetrics/features/insights/domain/entities/insight.dart';
import 'package:sqflite/sqflite.dart';

class InsightRepository {
  Future<Database> get _db async => await AppDatabase.instance;

  Future<int> insertInsight(Insight insight) async {
    final db = await _db;
    final values = {
      'user_id': 1,
      'rule_key': insight.ruleKey,
      'severity': insight.severity.name,
      'title': insight.title,
      'message': insight.message,
      'payload_json':
          insight.payload != null ? jsonEncode(insight.payload) : null,
      'is_read': insight.isRead ? 1 : 0,
      'triggered_at': insight.triggeredAt.toIso8601String(),
      'expires_at': insight.expiresAt?.toIso8601String(),
    };

    return db.transaction((transaction) async {
      final existing = await transaction.query(
        'insights',
        columns: ['id'],
        where: 'user_id = ? AND rule_key = ?',
        whereArgs: [1, insight.ruleKey],
        orderBy: 'triggered_at DESC, id DESC',
      );

      late final int insightId;
      if (existing.isEmpty) {
        insightId = await transaction.insert('insights', values);
      } else {
        insightId = existing.first['id'] as int;
        await transaction.update(
          'insights',
          values,
          where: 'id = ?',
          whereArgs: [insightId],
        );
        await transaction.delete(
          'insights',
          where: 'user_id = ? AND rule_key = ? AND id != ?',
          whereArgs: [1, insight.ruleKey, insightId],
        );
      }

      return insightId;
    });
  }

  Future<List<Insight>> getRecentInsights({int limit = 50}) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();

    final maps = await db.rawQuery(
      '''
      SELECT insight.*
      FROM insights AS insight
      WHERE insight.user_id = ?
        AND (insight.expires_at IS NULL OR insight.expires_at > ?)
        AND insight.rule_key NOT IN (
          'FIRST_EXPENSE',
          'NEW_CATEGORY_USED',
          'MONTH_START',
          'NO_SPEND_DAY'
        )
        AND NOT EXISTS (
          SELECT 1
          FROM insights AS newer
          WHERE newer.user_id = insight.user_id
            AND newer.rule_key = insight.rule_key
            AND (
              newer.triggered_at > insight.triggered_at
              OR (
                newer.triggered_at = insight.triggered_at
                AND newer.id > insight.id
              )
            )
        )
      ORDER BY insight.triggered_at DESC, insight.id DESC
      LIMIT ?
      ''',
      [1, now, limit],
    );

    return maps
        .map((map) => Insight(
              id: map['id'] as int?,
              ruleKey: map['rule_key'] as String,
              severity: InsightSeverity.values.firstWhere(
                (s) => s.name == map['severity'],
                orElse: () => InsightSeverity.info,
              ),
              title: map['title'] as String,
              message: map['message'] as String,
              payload: map['payload_json'] != null
                  ? jsonDecode(map['payload_json'] as String)
                      as Map<String, dynamic>
                  : null,
              isRead: (map['is_read'] as int) == 1,
              triggeredAt: DateTime.parse(map['triggered_at'] as String),
              expiresAt: map['expires_at'] != null
                  ? DateTime.parse(map['expires_at'] as String)
                  : null,
            ))
        .toList();
  }

  Future<void> markAsRead(int insightId) async {
    final db = await _db;
    await db.update(
      'insights',
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [insightId],
    );
  }

  Future<void> pruneExpired() async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.delete(
      'insights',
      where:
          '(expires_at IS NOT NULL AND expires_at <= ?) OR rule_key IN (?, ?, ?, ?)',
      whereArgs: [
        now,
        'FIRST_EXPENSE',
        'NEW_CATEGORY_USED',
        'MONTH_START',
        'NO_SPEND_DAY',
      ],
    );
  }

  Future<void> deleteInsight(int insightId) async {
    final db = await _db;
    await db.delete(
      'insights',
      where: 'id = ?',
      whereArgs: [insightId],
    );
  }

  Future<int> deleteByRuleKey(String ruleKey) async {
    final db = await _db;
    return db.delete(
      'insights',
      where: 'user_id = ? AND rule_key = ?',
      whereArgs: [1, ruleKey],
    );
  }

  Future<void> clearAll() async {
    final db = await _db;
    await db.delete('insights', where: 'user_id = ?', whereArgs: [1]);
  }
}
