import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'notify_action.dart';
import 'store.dart';

/// When a scheduled notification appears, see `NotifyScopeController.schedule`.
@immutable
class NotifyTime {
  /// Once, at [time].
  const NotifyTime.at(DateTime time)
    : date = time,
      weekday = null,
      hour = 0,
      minute = 0;

  /// Every day at [hour]:[minute] (24-hour clock, the phone's time zone).
  const NotifyTime.daily(this.hour, [this.minute = 0])
    : date = null,
      weekday = null;

  /// Every week, for example `NotifyTime.weekly(DateTime.friday, 18, 30)`.
  const NotifyTime.weekly(int this.weekday, this.hour, [this.minute = 0])
    : date = null;

  /// The moment, for [NotifyTime.at]; otherwise null.
  final DateTime? date;

  /// [DateTime.monday] to [DateTime.sunday], for [NotifyTime.weekly].
  final int? weekday;
  final int hour;
  final int minute;

  bool get repeats => date == null;

  /// Throws [ArgumentError] when this time can never come.
  void validate(DateTime now) {
    final date = this.date;
    if (date != null && !date.isAfter(now)) {
      throw ArgumentError.value(date, 'when', 'Must be in the future');
    }
    RangeError.checkValueInInterval(hour, 0, 23, 'hour');
    RangeError.checkValueInInterval(minute, 0, 59, 'minute');
    RangeError.checkValueInInterval(weekday ?? 1, 1, 7, 'weekday');
  }

  /// The first time after [now]; for a single date, that date even if past.
  DateTime next(DateTime now) =>
      date ?? _days(now, 1).firstWhere((time) => time.isAfter(now));

  /// The last time up to [now]. Only for repeating times.
  DateTime previous(DateTime now) =>
      _days(now, -1).firstWhere((time) => !time.isAfter(now));

  Iterable<DateTime> _days(DateTime now, int step) =>
      Iterable<DateTime>.generate(
        9,
        (i) => DateTime(now.year, now.month, now.day + i * step, hour, minute),
      ).where((time) => weekday == null || time.weekday == weekday);

  Map<String, Object?> toJson() => <String, Object?>{
    'date': date?.millisecondsSinceEpoch,
    'weekday': weekday,
    'hour': hour,
    'minute': minute,
  };

  static NotifyTime fromJson(Map<String, dynamic> json) {
    final date = json['date'] as int?;
    if (date != null) {
      return NotifyTime.at(DateTime.fromMillisecondsSinceEpoch(date));
    }
    final weekday = json['weekday'] as int?;
    final hour = json['hour'] as int;
    final minute = json['minute'] as int;
    return weekday == null
        ? NotifyTime.daily(hour, minute)
        : NotifyTime.weekly(weekday, hour, minute);
  }

  @override
  bool operator ==(Object other) =>
      other is NotifyTime &&
      other.date == date &&
      other.weekday == weekday &&
      other.hour == hour &&
      other.minute == minute;

  @override
  int get hashCode => Object.hash(date, weekday, hour, minute);
}

/// A notification that is waiting for its time, see
/// `NotifyScopeController.scheduled`.
@immutable
class ScheduledNotification {
  const ScheduledNotification({
    required this.id,
    required this.channel,
    required this.when,
    required this.title,
    required this.body,
    required this.data,
    required this.actions,
    required this.exact,
  });

  final int id;

  /// Logical channel id.
  final String channel;
  final NotifyTime when;
  final String title;
  final String? body;
  final Map<String, dynamic> data;
  final List<NotifyAction> actions;
  final bool exact;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'channel': channel,
    'when': when.toJson(),
    'title': title,
    'body': body,
    'data': data,
    'actions': <Object?>[for (final action in actions) action.toJson()],
    'exact': exact,
  };

  static ScheduledNotification fromJson(Map<String, dynamic> json) =>
      ScheduledNotification(
        id: json['id'] as int,
        channel: json['channel'] as String,
        when: NotifyTime.fromJson(json['when'] as Map<String, dynamic>),
        title: json['title'] as String,
        body: json['body'] as String?,
        data: json['data'] as Map<String, dynamic>,
        actions: <NotifyAction>[
          for (final action in json['actions'] as List)
            ?NotifyAction.tryFromJson(action),
        ],
        exact: json['exact'] as bool,
      );
}

/// A schedule and what it was handed to Android with ([setup]: channel version,
/// time zone, precision). When that changes it must be handed over again.
typedef ScheduleRecord = ({ScheduledNotification notification, String setup});

Future<Map<int, ScheduleRecord>> loadSchedules(NotifyStore store) async {
  final records = <int, ScheduleRecord>{};
  final raw = await store.read(NotifyKeys.schedules);
  if (raw == null || raw.isEmpty) return records;
  try {
    for (final entry in jsonDecode(raw) as List) {
      final json = entry as Map<String, dynamic>;
      final notification = ScheduledNotification.fromJson(json);
      records[notification.id] = (
        notification: notification,
        setup: json['setup'] as String,
      );
    }
  } catch (error) {
    debugPrint('[NotifyScope] Unreadable schedule skipped: $error');
  }
  return records;
}

Future<void> saveSchedules(
  NotifyStore store,
  Map<int, ScheduleRecord> records,
) => store.write(
  NotifyKeys.schedules,
  jsonEncode(<Object?>[
    for (final record in records.values)
      <String, Object?>{...record.notification.toJson(), 'setup': record.setup},
  ]),
);
