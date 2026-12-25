import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notify_scope/notify_scope.dart';
import 'package:notify_scope/src/local_notifications.dart';
import 'package:notify_scope/src/scheduled_notification.dart';
import 'package:notify_scope/src/store.dart';

void main() {
  // A Friday.
  final now = DateTime(2026, 12, 25, 12);

  group('NotifyTime', () {
    test('finds the next and the previous time', () {
      const morning = NotifyTime.daily(9);
      expect(morning.next(now), DateTime(2026, 12, 26, 9));
      expect(morning.previous(now), DateTime(2026, 12, 25, 9));
      const evening = NotifyTime.daily(18, 30);
      expect(evening.next(now), DateTime(2026, 12, 25, 18, 30));
      expect(evening.previous(now), DateTime(2026, 12, 24, 18, 30));

      const friday = NotifyTime.weekly(DateTime.friday, 9);
      expect(friday.next(now), DateTime(2027, 1, 1, 9));
      expect(friday.previous(now), DateTime(2026, 12, 25, 9));
      const lateFriday = NotifyTime.weekly(DateTime.friday, 18);
      expect(lateFriday.next(now), DateTime(2026, 12, 25, 18));
      expect(lateFriday.previous(now), DateTime(2026, 12, 18, 18));
    });

    test('rejects impossible times', () {
      for (final time in [
        NotifyTime.at(now),
        const NotifyTime.daily(24),
        const NotifyTime.daily(9, 60),
        const NotifyTime.weekly(0, 9),
      ]) {
        expect(() => time.validate(now), throwsArgumentError);
      }
      const NotifyTime.weekly(7, 23, 59).validate(now);
    });
  });

  test('schedules survive storage; damaged ones are skipped', () async {
    final store = MemoryNotifyStore();
    final notification = ScheduledNotification(
      id: 5,
      channel: 'orders',
      when: const NotifyTime.weekly(1, 9, 5),
      title: 'مرحبا',
      body: null,
      data: const {'route': 'order', 'n': 3},
      actions: const [NotifyAction('a', 'A', dismiss: false)],
      exact: true,
    );
    await saveSchedules(store, {5: (notification: notification, setup: 's')});
    final (notification: loaded, :setup) = (await loadSchedules(store))[5]!;
    expect(setup, 's');
    expect(loaded.toJson(), notification.toJson());
    expect(loaded.when, notification.when);

    await store.write(NotifyKeys.schedules, '[{"id":1}]');
    expect(await loadSchedules(store), isEmpty);
  });

  // What the real plugin receives, through its method channel.
  test('FlnLocalNotifications sends the zone, time and repetition', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<Map> send(NotifyTime when, {bool exact = false}) async {
      await FlnLocalNotifications().schedule(
        id: 1,
        effectiveChannelId: 'orders_v2',
        channelName: 'Orders',
        importance: NotifyImportance.high,
        when: when,
        timeZone: 'Asia/Damascus',
        exact: exact,
        title: 't',
      );
      return calls.last.arguments as Map;
    }

    final date = DateTime.now().add(const Duration(days: 400));
    final once = await send(NotifyTime.at(date), exact: true);
    expect(once['timeZoneName'], 'Etc/UTC');
    expect(
      DateTime.parse(
        '${once['scheduledDateTime']}Z',
      ).difference(date).inSeconds,
      0,
    );
    expect(once.containsKey('matchDateTimeComponents'), isFalse);
    final details = once['platformSpecifics'] as Map;
    expect(details['channelId'], 'orders_v2');
    expect(details['scheduleMode'], 'exactAllowWhileIdle');

    final daily = await send(const NotifyTime.daily(9, 5));
    expect(daily['timeZoneName'], 'Asia/Damascus');
    expect(daily['scheduledDateTime'], contains('T09:05:00'));
    expect(daily['matchDateTimeComponents'], DateTimeComponents.time.index);
    expect(
      (daily['platformSpecifics'] as Map)['scheduleMode'],
      'inexactAllowWhileIdle',
    );
    final weekly = await send(const NotifyTime.weekly(DateTime.monday, 9));
    expect(
      weekly['matchDateTimeComponents'],
      DateTimeComponents.dayOfWeekAndTime.index,
    );
  });
}
