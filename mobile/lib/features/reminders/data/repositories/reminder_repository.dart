import 'package:birrmetrics/core/notifications/notification_service.dart';
import 'package:birrmetrics/core/storage/app_database.dart';
import 'package:birrmetrics/features/reminders/domain/entities/reminder.dart';
import 'package:sqflite/sqflite.dart';

class ReminderRepository {
  Future<Database> get _db async => await AppDatabase.instance;
  final _notif = NotificationService();

  Future<int> addReminder(Reminder reminder) async {
    final db = await _db;
    final id = await db.insert('reminders', {
      'user_id': reminder.userId,
      'debt_id': reminder.debtId,
      'title': reminder.title,
      'body': reminder.body,
      'next_trigger_at': reminder.nextTriggerAt.toIso8601String(),
      'recurrence': reminder.recurrence,
      'is_active': reminder.isActive ? 1 : 0,
    });

    try {
      await _notif.scheduleReminder(
        id: id,
        title: reminder.title,
        body: reminder.body,
        scheduledAt: reminder.nextTriggerAt,
        recurrence: reminder.recurrence,
      );
    } catch (error, stackTrace) {
      await db.delete('reminders', where: 'id = ?', whereArgs: [id]);
      Error.throwWithStackTrace(error, stackTrace);
    }

    return id;
  }

  // NEW: Update an existing reminder
  Future<void> updateReminder(Reminder reminder) async {
    final db = await _db;
    final existing = await db.query(
      'reminders',
      where: 'id = ?',
      whereArgs: [reminder.id],
      limit: 1,
    );
    if (existing.isEmpty) {
      throw StateError('The reminder no longer exists.');
    }

    final previous = _reminderFromMap(existing.first);

    try {
      if (reminder.isActive) {
        await _notif.scheduleReminder(
          id: reminder.id!,
          title: reminder.title,
          body: reminder.body,
          scheduledAt: reminder.nextTriggerAt,
          recurrence: reminder.recurrence,
        );
      } else {
        await _notif.cancel(reminder.id!);
      }

      final updatedCount = await db.update(
        'reminders',
        {
          'title': reminder.title,
          'body': reminder.body,
          'debt_id': reminder.debtId,
          'next_trigger_at': reminder.nextTriggerAt.toIso8601String(),
          'recurrence': reminder.recurrence,
          'is_active': reminder.isActive ? 1 : 0,
        },
        where: 'id = ?',
        whereArgs: [reminder.id],
      );
      if (updatedCount != 1) {
        throw StateError('The reminder could not be updated.');
      }
    } catch (error, stackTrace) {
      try {
        if (previous.isActive) {
          await _notif.scheduleReminder(
            id: previous.id!,
            title: previous.title,
            body: previous.body,
            scheduledAt: previous.nextTriggerAt,
            recurrence: previous.recurrence,
          );
        } else {
          await _notif.cancel(previous.id!);
        }
      } catch (restoreError) {
        throw StateError(
          'The reminder update failed ($error), and its previous alert could '
          'not be restored ($restoreError).',
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<List<Reminder>> getActiveReminders() async {
    final db = await _db;
    final maps = await db.query(
      'reminders',
      where: 'user_id = ? AND is_active = 1',
      whereArgs: [1],
      orderBy: 'next_trigger_at ASC',
    );
    return maps
        .map((map) => Reminder(
              id: map['id'] as int?,
              userId: map['user_id'] as int,
              debtId: map['debt_id'] as int?,
              title: map['title'] as String,
              body: map['body'] as String?,
              nextTriggerAt: DateTime.parse(map['next_trigger_at'] as String),
              recurrence: map['recurrence'] as String,
              isActive: (map['is_active'] as int) == 1,
              lastTriggeredAt: map['last_triggered_at'] != null
                  ? DateTime.parse(map['last_triggered_at'] as String)
                  : null,
            ))
        .toList();
  }

  Future<void> deleteReminder(int id) async {
    final db = await _db;
    await _notif.cancel(id);
    await db.delete('reminders', where: 'id = ?', whereArgs: [id]);
  }

  Reminder _reminderFromMap(Map<String, Object?> map) {
    return Reminder(
      id: map['id'] as int,
      userId: map['user_id'] as int,
      debtId: map['debt_id'] as int?,
      title: map['title'] as String,
      body: map['body'] as String?,
      nextTriggerAt: DateTime.parse(map['next_trigger_at'] as String),
      recurrence: map['recurrence'] as String,
      isActive: (map['is_active'] as int) == 1,
      lastTriggeredAt: map['last_triggered_at'] != null
          ? DateTime.parse(map['last_triggered_at'] as String)
          : null,
    );
  }
}
