import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        debugPrint('Notification tapped: ${response.payload}');
      },
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      // Create the channel explicitly with sound enabled
      const channel = AndroidNotificationChannel(
        'birrmetrics_reminders',
        'Reminders',
        description: 'Notifications for your reminders',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );
      await androidPlugin.createNotificationChannel(channel);
    }

    _initialized = true;
  }

  Future<void> scheduleReminder({
    required int id,
    required String title,
    String? body,
    required DateTime scheduledAt,
    String recurrence = 'none',
  }) async {
    if (!_initialized) await init();

    if (!scheduledAt.isAfter(DateTime.now())) {
      throw const ReminderNotificationException(
        'Choose a reminder time in the future.',
      );
    }

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      final notificationsAllowed =
          await androidPlugin.requestNotificationsPermission();
      if (notificationsAllowed == false) {
        throw const ReminderNotificationException(
          'Allow notifications in system settings to receive reminders.',
        );
      }

      final exactAlarmsAllowed =
          await androidPlugin.requestExactAlarmsPermission();
      if (exactAlarmsAllowed == false) {
        throw const ReminderNotificationException(
          'Allow exact alarms in system settings to receive reminders on time.',
        );
      }
    }

    final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (iosPlugin != null) {
      final notificationsAllowed = await iosPlugin.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      if (notificationsAllowed == false) {
        throw const ReminderNotificationException(
          'Allow notifications in system settings to receive reminders.',
        );
      }
    }

    if (!scheduledAt.isAfter(DateTime.now())) {
      throw const ReminderNotificationException(
        'The reminder time passed while requesting permission. Choose a later time.',
      );
    }

    const androidDetails = AndroidNotificationDetails(
      'birrmetrics_reminders',
      'Reminders',
      channelDescription: 'Notifications for your reminders',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      playSound: true,
      enableVibration: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body ?? '',
        tz.TZDateTime.from(scheduledAt, tz.local),
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: _recurrenceToMatch(recurrence),
      );
    } on PlatformException catch (error, stackTrace) {
      debugPrint('Failed to schedule notification $id: $error');
      Error.throwWithStackTrace(
        const ReminderNotificationException(
          'The alert could not be scheduled. Check notification and alarm permissions, then try again.',
        ),
        stackTrace,
      );
    }
    debugPrint('Scheduled notification $id for $scheduledAt ($recurrence)');
  }

  DateTimeComponents? _recurrenceToMatch(String recurrence) {
    switch (recurrence) {
      case 'daily':
        return DateTimeComponents.time;
      case 'weekly':
        return DateTimeComponents.dayOfWeekAndTime;
      case 'monthly':
        return DateTimeComponents.dayOfMonthAndTime;
      default:
        return null;
    }
  }

  Future<void> cancel(int id) async {
    await _plugin.cancel(id);
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}

class ReminderNotificationException implements Exception {
  final String message;

  const ReminderNotificationException(this.message);

  @override
  String toString() => message;
}
