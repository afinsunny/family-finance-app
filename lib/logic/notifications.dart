import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/dates.dart';
import '../core/format.dart';
import '../data/store.dart';
import '../models/models.dart';
import 'calc.dart';
import 'cards.dart';
import 'wealth.dart';

/// A reminder to show on the phone at [at] (local time).
class ReminderItem {
  final DateTime at;
  final String title;
  final String body;
  ReminderItem(this.at, this.title, this.body);
}

/// Pure: which reminders to schedule in the next [days] days.
/// Card bills: 3 days before and on the due date. Recurring payments and
/// money lent: on the day. All at 9 AM.
List<ReminderItem> plannedReminders(Store s, {DateTime? now, int days = 40}) {
  final c = Calc(s, now);
  final today0 = c.now;
  final end = today0.add(Duration(days: days));
  DateTime at9(DateTime d) => DateTime(d.year, d.month, d.day, 9);
  final out = <ReminderItem>[];
  void add(DateTime day, String title, String body) {
    final t = at9(day);
    if (!day.isBefore(today0) && day.isBefore(end)) out.add(ReminderItem(t, title, body));
  }

  final cc = CardCalc(s, today0);
  for (final card in s.accounts.where((a) => a.type == AccountType.card && !a.archived)) {
    final st = cc.billStatus(card);
    final due = st.statement.cycle.due;
    if (!st.isPaid) {
      add(due.subtract(const Duration(days: 3)), '${card.name} bill due in 3 days', 'Pay ${inr(st.remaining)} by ${fmtDate(due)}');
      add(due, '${card.name} bill due today', 'Pay ${inr(st.remaining)} today');
    }
    // next cycle's due date, in case the statement closes before then
    final next = cc.currentCycle(card);
    if (next.due != due) {
      add(next.due.subtract(const Duration(days: 3)), '${card.name} bill due in 3 days', 'Check the bill amount in the app');
    }
  }
  for (final u in c.upcoming(days, overdueFrom: today0)) {
    if (u.income || u.occurrence == null || u.occurrence!.paid) continue;
    add(u.date, '${u.title} due today', '${inr(u.amount)} · mark it paid in the app');
  }
  for (final l in s.lendings) {
    final st = lendingStatus(s, l);
    if (st.settled || l.dueDate == null) continue;
    add(parseDayKey(l.dueDate!), '${l.person} promised to return money today', '${inr(st.outstanding)} still to get back');
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// Schedules phone notifications and keeps them up to date when data changes.
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Timer? _debounce;
  static int _lastVersion = -1;

  static Future<void> start(Store s) async {
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
      s.addListener(() {
        _debounce?.cancel();
        _debounce = Timer(const Duration(seconds: 5), () => reschedule(s));
      });
      await reschedule(s);
    } catch (_) {
      // reminders are a nice-to-have; never block the app
    }
  }

  static Future<void> reschedule(Store s) async {
    if (!_ready || s.version == _lastVersion) return;
    _lastVersion = s.version;
    try {
      await _plugin.cancelAll();
      const details = NotificationDetails(
        android: AndroidNotificationDetails('due', 'Payment reminders',
            channelDescription: 'Card bills, recurring payments and money lent', importance: Importance.high),
      );
      final now = DateTime.now();
      var id = 1;
      for (final r in plannedReminders(s).take(60)) {
        if (!r.at.isAfter(now)) continue;
        await _plugin.zonedSchedule(
          id: id++,
          scheduledDate: tz.TZDateTime.from(r.at, tz.local),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: r.title,
          body: r.body,
        );
      }
    } catch (_) {}
  }
}
