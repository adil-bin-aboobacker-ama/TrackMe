import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../../data/repositories/settings_repository.dart';
import 'notification_times.dart';

const String expenseReminderKey = 'notifications.expense_reminder';
const String monthlySummaryKey = 'notifications.monthly_summary';

const int expenseReminderId = 1001;
const int monthlySummaryId = 1002;

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

class NotificationService {
  NotificationService(this._settings);

  final SettingsRepository _settings;
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  Future<void> initialize() async {
    timezone_data.initializeTimeZones();
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await _notifications.initialize(settings: settings);
  }

  Future<bool> requestPermission() async {
    final android = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? true;
  }

  Future<void> reschedule() async {
    final expenseEnabled = await _settings.read(expenseReminderKey) == 'true';
    final monthlyEnabled = await _settings.read(monthlySummaryKey) == 'true';
    await _notifications.cancel(id: expenseReminderId);
    await _notifications.cancel(id: monthlySummaryId);
    if (expenseEnabled) await scheduleExpenseReminder();
    if (monthlyEnabled) await scheduleMonthlySummary();
  }

  Future<void> setExpenseReminder(bool enabled) async {
    await _settings.write(expenseReminderKey, enabled.toString());
    await _notifications.cancel(id: expenseReminderId);
    if (enabled) await scheduleExpenseReminder();
  }

  Future<void> setMonthlySummary(bool enabled) async {
    await _settings.write(monthlySummaryKey, enabled.toString());
    await _notifications.cancel(id: monthlySummaryId);
    if (enabled) await scheduleMonthlySummary();
  }

  Future<void> scheduleExpenseReminder() async {
    // Converting from device time keeps 9 PM correct in any timezone.
    final scheduled = timezone.TZDateTime.from(
      nextExpenseReminder(DateTime.now()),
      timezone.UTC,
    );
    await _notifications.zonedSchedule(
      id: expenseReminderId,
      title: 'Add today\'s expenses',
      body: 'Keep your FinTrack ledger up to date.',
      scheduledDate: scheduled,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'expense_reminder',
          'Expense reminders',
          channelDescription: 'Daily reminder to record expenses',
          importance: Importance.defaultImportance,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> scheduleMonthlySummary() async {
    final scheduled = timezone.TZDateTime.from(
      nextMonthlySummary(DateTime.now()),
      timezone.UTC,
    );
    await _notifications.zonedSchedule(
      id: monthlySummaryId,
      title: 'Monthly summary',
      body: 'View your FinTrack report.',
      scheduledDate: scheduled,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'monthly_summary',
          'Monthly summaries',
          channelDescription: 'Monthly report reminder',
          importance: Importance.defaultImportance,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}
