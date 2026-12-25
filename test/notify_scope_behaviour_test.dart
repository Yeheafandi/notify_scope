import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notify_scope/notify_scope.dart';
import 'package:notify_scope/src/local_notifications.dart';
import 'package:notify_scope/src/push_messaging.dart';
import 'package:notify_scope/src/scheduled_notification.dart';
import 'package:notify_scope/src/store.dart';
import 'package:notify_scope/src/topic_sync.dart';

class _FakeLocal implements LocalNotifications {
  final List<String> channelCalls = <String>[];
  final List<({int id, String channel, String? title})> shown = [];
  void Function(LocalTap tap)? onTap;
  String? launch;
  int initFailures = 0;
  bool iconFound = true;
  LocalTap? tapDuringInit;
  Future<bool> Function() permission = () async => true;

  @override
  Future<bool> initialize({
    required String smallIcon,
    void Function(LocalTap tap)? onTap,
  }) async {
    if (initFailures > 0) {
      initFailures--;
      throw StateError('init failed');
    }
    this.onTap = onTap;
    final early = tapDuringInit;
    if (early != null) onTap?.call(early);
    return iconFound;
  }

  @override
  Future<void> createChannel(NotifyChannel channel, String effectiveId) async =>
      channelCalls.add('+$effectiveId');

  @override
  Future<void> deleteChannel(String effectiveId) async =>
      channelCalls.add('-$effectiveId');

  Set<String> blocked = {};

  @override
  Future<Set<String>> blockedChannels() async => blocked;

  @override
  Future<void> show({
    required int id,
    required String effectiveChannelId,
    required String channelName,
    required NotifyImportance importance,
    String? title,
    String? body,
    String? payload,
    Uint8List? picture,
    List<NotifyAction> actions = const [],
    bool onlyAlertOnce = false,
  }) async => shown.add((id: id, channel: effectiveChannelId, title: title));

  final Map<int, ({String channel, NotifyTime when, String zone, bool exact})>
  alarms = {};
  int handOvers = 0;
  String zone = 'Asia/Damascus';
  bool exactAllowed = true;

  @override
  Future<void> schedule({
    required int id,
    required String effectiveChannelId,
    required String channelName,
    required NotifyImportance importance,
    required NotifyTime when,
    required String timeZone,
    required bool exact,
    required String title,
    String? body,
    String? payload,
    List<NotifyAction> actions = const [],
  }) async {
    handOvers++;
    alarms[id] = (
      channel: effectiveChannelId,
      when: when,
      zone: timeZone,
      exact: exact,
    );
  }

  @override
  Future<Set<int>> pendingIds() async => alarms.keys.toSet();

  @override
  Future<String> timeZone() async => zone;

  @override
  Future<bool> canScheduleExact() async => exactAllowed;

  @override
  Future<bool> requestExact() async => exactAllowed = true;

  @override
  Future<bool> isShowing(int id, {String? title, String? body}) async => true;

  @override
  Future<void> cancel(int id) async => alarms.remove(id);

  @override
  Future<void> dismiss(int id) async {}

  @override
  Future<void> renew(int id) async {}

  @override
  Future<void> cancelAll() async => alarms.clear();

  @override
  Future<bool> requestPermission() => permission();

  @override
  Future<bool> areEnabled() async => true;

  @override
  Future<void> openSettings() async {}

  @override
  Future<LocalTap?> launchTap() async => launch == null
      ? null
      : (payload: launch, actionId: null, id: null, input: null);
}

class _FakePush implements PushMessaging {
  @override
  bool isReady = false;

  @override
  Future<void> initialize(FirebaseOptions? options) async => isReady = true;

  @override
  void registerBackgroundHandler() {}

  final StreamController<RemoteMessage> messages =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<RemoteMessage> opened =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<String> tokens = StreamController<String>.broadcast();
  Future<String?> Function() token = () async => 'token-1';
  RemoteMessage? initial;

  @override
  Stream<RemoteMessage> get onMessage => messages.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp => opened.stream;

  @override
  Stream<String> get onTokenRefresh => tokens.stream;

  @override
  Future<String?> getToken() => token();

  Future<void> Function() delete = () async {};

  @override
  Future<void> deleteToken() => delete();

  @override
  Future<RemoteMessage?> getInitialMessage() async => initial;
}

class _FakeTopics implements TopicBackend {
  final List<String> calls = <String>[];
  bool fail = false;

  @override
  Future<void> subscribe(String topic) async {
    calls.add('+$topic');
    if (fail) throw Exception('offline');
  }

  @override
  Future<void> unsubscribe(String topic) async => calls.add('-$topic');
}

const _orders = NotifyChannel('orders', name: 'Orders');
const _promos = NotifyChannel('promos', name: 'Promos');
const _quietOrders = NotifyChannel(
  'orders',
  name: 'Orders',
  importance: NotifyImportance.low,
);

void main() {
  late _FakeLocal local;
  late _FakePush push;
  late _FakeTopics topics;
  late List<NotifyTap> taps;
  late List<String> errors;
  final original = NotifyScopeServices.instance;

  setUp(() {
    local = _FakeLocal();
    push = _FakePush();
    topics = _FakeTopics();
    taps = <NotifyTap>[];
    errors = <String>[];
    NotifyScopeServices.instance = NotifyScopeServices(
      local: local,
      push: push,
      topics: topics,
      store: MemoryNotifyStore(),
    );
  });
  tearDown(() => NotifyScopeServices.instance = original);

  Future<void> pumpScope(
    WidgetTester tester, {
    List<NotifyChannel> channels = const [_orders],
    List<String> topicNames = const [],
    List<NotifyTopic> optionalTopics = const [],
    bool askPermission = false,
    bool deleteRemoved = true,
    void Function(Object, StackTrace)? onError,
    void Function(String)? onToken,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: NotifyScope(
          channels: channels,
          topics: topicNames,
          optionalTopics: optionalTopics,
          routes: {'order': taps.add},
          requestPermissionOnStart: askPermission,
          deleteRemovedChannels: deleteRemoved,
          onToken: onToken,
          onError: onError ?? (error, _) => errors.add('$error'),
          child: const Text('child'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  NotifyScopeController controller(WidgetTester tester) =>
      NotifyScope.of(tester.element(find.text('child')));

  group('cold-start tap', () {
    testWidgets('does not wait for the permission dialog', (tester) async {
      final dialog = Completer<bool>();
      local
        ..launch = '{"route":"order","id":"42"}'
        ..permission = () => dialog.future;
      await pumpScope(tester, askPermission: true);

      expect(dialog.isCompleted, isFalse);
      expect(taps.single.data['id'], '42');
      expect(taps.single.fromColdStart, isTrue);
    });

    testWidgets('does not wait for the token', (tester) async {
      push
        ..isReady = true
        ..initial = const RemoteMessage(data: {'route': 'order', 'id': '7'})
        ..token = () => Completer<String?>().future;
      await pumpScope(tester);

      expect(taps.single.data['id'], '7');
      expect(taps.single.source, NotifyTapSource.remoteMessage);
    });

    testWidgets('is delivered even when the channels are invalid', (
      tester,
    ) async {
      local.launch = '{"route":"order"}';
      await pumpScope(tester, channels: const [NotifyChannel('x', name: '')]);
      expect(errors, hasLength(1));
      expect(taps, hasLength(1));
    });

    testWidgets('reported as an event and as the launch tap: handled once', (
      tester,
    ) async {
      const payload = '{"route":"order","id":"42"}';
      local
        ..launch = payload
        ..tapDuringInit = (
          payload: payload,
          actionId: null,
          id: null,
          input: null,
        );
      await pumpScope(tester);
      expect(taps, hasLength(1));
      expect(taps.single.fromColdStart, isTrue);

      local.onTap!((payload: payload, actionId: null, id: null, input: null));
      expect(taps, hasLength(2), reason: 'later taps are separate');
      expect(taps.last.fromColdStart, isFalse);
    });

    testWidgets('is delivered only once per process', (tester) async {
      local.launch = '{"route":"order"}';
      await pumpScope(tester);
      await tester.pumpWidget(const SizedBox());
      await pumpScope(tester);
      expect(taps, hasLength(1));
    });
  });

  group('network work', () {
    testWidgets('a pending token does not delay channel changes', (
      tester,
    ) async {
      push
        ..isReady = true
        ..token = () => Completer<String?>().future;
      await pumpScope(tester);
      await pumpScope(tester, channels: const [_quietOrders]);
      expect(controller(tester).channelId('orders'), 'orders_v2');
    });

    testWidgets('failing topics do not delay channel changes', (tester) async {
      push.isReady = true;
      topics.fail = true;
      await pumpScope(tester, topicNames: ['news']);
      await pumpScope(
        tester,
        channels: const [_quietOrders],
        topicNames: ['news'],
      );
      expect(controller(tester).channelId('orders'), 'orders_v2');
      expect(errors, isEmpty, reason: 'topics are still being retried');

      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 4));
      expect(errors.single, contains('news'));
    });

    testWidgets('a refreshed token subscribes the topics again', (
      tester,
    ) async {
      push.isReady = true;
      final tokens = <String>[];
      await pumpScope(tester, topicNames: ['news'], onToken: tokens.add);
      expect(topics.calls, ['+news']);

      push.tokens.add('token-2');
      await tester.pumpAndSettle();
      expect(tokens, ['token-1', 'token-2']);
      expect(topics.calls, ['+news', '+news']);
    });

    testWidgets('foreground messages are shown on the requested channel', (
      tester,
    ) async {
      push.isReady = true;
      await pumpScope(tester, channels: const [_orders, _promos]);
      push.messages
        ..add(const RemoteMessage(data: {'title': 'a', 'channel': 'promos'}))
        ..add(const RemoteMessage(data: {'title': 'b'}));
      await tester.pumpAndSettle();
      expect(local.shown.map((n) => n.channel), ['promos', 'orders']);
      expect(local.shown.map((n) => n.id).toSet(), hasLength(2));
    });

    testWidgets('nothing is listened to after dispose', (tester) async {
      push.isReady = true;
      await pumpScope(tester);
      expect(push.messages.hasListener, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(push.messages.hasListener, isFalse);
      expect(push.opened.hasListener, isFalse);
      expect(push.tokens.hasListener, isFalse);
    });
  });

  group('show', () {
    testWidgets('works once an invalid declaration is fixed', (tester) async {
      await pumpScope(
        tester,
        channels: const [NotifyChannel('orders', name: '')],
      );
      await expectLater(
        controller(tester).show('orders', title: 'a'),
        throwsArgumentError,
      );

      await pumpScope(tester);
      await controller(tester).show('orders', title: 'b');
      expect(local.shown.single.title, 'b');
    });

    testWidgets('recovers when the first initialisation failed', (
      tester,
    ) async {
      local.initFailures = 1;
      await pumpScope(tester);
      expect(errors.single, contains('init failed'));

      await pumpScope(tester, channels: const [_orders, _promos]);
      await controller(tester).show('orders', title: 'a');
      expect(local.shown, hasLength(1));
      expect(local.onTap, isNotNull);
    });

    testWidgets('a missing icon is reported once; notifications still work', (
      tester,
    ) async {
      local.iconFound = false;
      await pumpScope(tester);
      await pumpScope(tester, channels: const [_orders, _promos]);
      await controller(tester).show('orders', title: 'a');
      expect(local.shown, hasLength(1));
      expect(errors.single, contains('@mipmap/ic_launcher'));
      final report = await controller(tester).debugCheck();
      expect('$report', contains('There is no icon'));
    });

    testWidgets('reports an undeclared channel and uses the default', (
      tester,
    ) async {
      await pumpScope(tester, channels: const [_orders, _promos]);
      await controller(tester).show('ordrs', title: 'a');
      expect(local.shown.single.channel, 'orders');
      expect(errors.single, contains('ordrs'));
      expect(errors.single, contains('orders, promos'));
    });
  });

  group('channels', () {
    testWidgets('a removed channel is deleted once and can come back', (
      tester,
    ) async {
      await pumpScope(tester, channels: const [_orders, _promos]);
      local.channelCalls.clear();

      await pumpScope(tester);
      expect(local.channelCalls, ['+orders', '-promos']);
      local.channelCalls.clear();

      await pumpScope(tester, channels: const [_quietOrders]);
      expect(local.channelCalls, ['+orders_v2', '-orders']);
      local.channelCalls.clear();

      await pumpScope(tester, channels: const [_quietOrders, _promos]);
      expect(local.channelCalls, ['+orders_v2', '+promos']);
      local.channelCalls.clear();

      await pumpScope(tester, channels: const [_quietOrders]);
      expect(local.channelCalls, ['+orders_v2', '-promos']);
    });

    testWidgets('deleteRemovedChannels: false keeps them', (tester) async {
      await pumpScope(
        tester,
        channels: const [_orders, _promos],
        deleteRemoved: false,
      );
      await pumpScope(tester, deleteRemoved: false);
      expect(local.channelCalls, isNot(contains('-promos')));
    });
  });

  group('sign out', () {
    late List<String> tokens;
    var next = 1;
    setUp(() {
      tokens = <String>[];
      next = 1;
      push
        ..isReady = true
        ..token = (() async => 'token-$next')
        ..delete = (() async => next++);
    });
    const message = RemoteMessage(data: {'title': 'x'});

    testWidgets('replaces the token and subscribes again', (tester) async {
      await pumpScope(tester, topicNames: ['a'], onToken: tokens.add);
      await controller(tester).signOut();
      await tester.pumpAndSettle();
      push.tokens.add('token-2'); // Firebase also reports it here
      await tester.pumpAndSettle();
      expect(tokens, ['token-1', 'token-2']);
      expect(controller(tester).token, 'token-2');
      expect(topics.calls, ['+a', '+a']);

      push.messages.add(message);
      await tester.pumpAndSettle();
      expect(local.shown, hasLength(1));
    });

    testWidgets('keeps trying while the app is open', (tester) async {
      final online = push.delete;
      var failures = 2;
      push.delete = () =>
          failures-- > 0 ? throw StateError('unavailable') : online();
      await pumpScope(tester, onToken: tokens.add);
      await controller(tester).signOut();
      await tester.pump(const Duration(seconds: 5));
      expect(tokens, ['token-1']);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(tokens, ['token-1', 'token-2']);
      expect(errors, isEmpty);
    });

    testWidgets('offline: hides messages and retries on reopening', (
      tester,
    ) async {
      final online = push.delete;
      push.delete = () async => throw StateError('offline');
      await pumpScope(tester, onToken: tokens.add);
      await controller(tester).signOut();
      push.messages.add(message);
      await tester.pumpAndSettle();
      expect(controller(tester).token, isNull);
      expect(local.shown, isEmpty);

      push.delete = online;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle(); // without waiting for the next attempt
      expect(tokens, ['token-1', 'token-2']);
    });

    testWidgets('gives up after a while and reports it', (tester) async {
      push.delete = () async => throw StateError('offline');
      await pumpScope(tester);
      await controller(tester).signOut();
      for (var i = 0; i < 7; i++) {
        await tester.pump(const Duration(seconds: 160));
      }
      expect(errors.single, contains('offline'));
    });

    testWidgets('is finished after a restart', (tester) async {
      final online = push.delete;
      push.delete = () => Completer<void>().future;
      await pumpScope(tester, onToken: tokens.add);
      await controller(tester).signOut();
      await tester.pumpWidget(const SizedBox());

      push.delete = online;
      await pumpScope(tester, onToken: tokens.add);
      expect(tokens, ['token-1', 'token-2']);
      expect(
        await isSignOutPending(NotifyScopeServices.instance.store),
        isFalse,
      );
    });
  });

  group('settings', () {
    const offers = NotifyTopic('offers', name: 'Offers');
    const news = NotifyTopic('news', name: 'News', enabledByDefault: false);

    testWidgets('topics follow the saved choices', (tester) async {
      push.isReady = true;
      await pumpScope(tester, optionalTopics: const [offers, news]);
      expect(topics.calls, ['+offers']);

      await controller(tester).setTopicEnabled('offers', false);
      await controller(tester).setTopicEnabled('news', true);
      await tester.pumpAndSettle();
      expect(topics.calls, ['+offers', '-offers', '+news']);

      await tester.pumpWidget(const SizedBox());
      await pumpScope(tester, optionalTopics: const [offers, news]);
      expect(topics.calls, hasLength(3));
      final shown = controller(tester).settingsListenable.value.topics;
      expect(shown.map((t) => t.enabled), [false, true]);
      await expectLater(
        controller(tester).setTopicEnabled('typo', true),
        throwsArgumentError,
      );
    });

    testWidgets('lists blocked channels and new names', (tester) async {
      local.blocked = {'promos'};
      await pumpScope(tester, channels: const [_orders, _promos]);
      final settings = controller(tester).settingsListenable;
      expect(settings.value.channels.map((c) => c.enabled), [true, false]);

      await pumpScope(
        tester,
        channels: const [NotifyChannel('orders', name: 'الطلبات')],
      );
      expect(settings.value.channels.single.channel.name, 'الطلبات');
    });
  });

  group('schedule', () {
    // Far from now, so that the test does not depend on the time of day.
    final daily = NotifyTime.daily((DateTime.now().hour + 12) % 24);
    final tomorrow = NotifyTime.at(DateTime.now().add(const Duration(days: 1)));
    Future<void> restart(
      WidgetTester tester, {
      List<NotifyChannel> channels = const [_orders],
    }) async {
      await tester.pumpWidget(const SizedBox());
      await pumpScope(tester, channels: channels);
    }

    testWidgets('is listed until cancelled', (tester) async {
      await pumpScope(tester);
      final notify = controller(tester);
      final id = await notify.schedule('orders', when: daily, title: 'a');
      await notify.schedule('orders', when: tomorrow, title: 'b', id: 7);
      await notify.schedule('orders', when: daily, title: 'c', id: 7);
      expect((await notify.scheduled()).map((s) => s.title), ['a', 'c']);
      expect(local.alarms[7]!.zone, 'Asia/Damascus');

      await notify.cancel(id);
      expect((await notify.scheduled()).single.id, 7);
      // Cancelled right after being scheduled, without waiting.
      final pending = notify.schedule('orders', when: daily, title: 'd', id: 8);
      await notify.cancel(8);
      await pending;
      expect(local.alarms.keys, [7]);
      await notify.signOut();
      expect(await notify.scheduled(), isEmpty);
      expect(local.alarms, isEmpty);

      await expectLater(
        notify.schedule(
          'orders',
          when: NotifyTime.at(DateTime(2020)),
          title: 'x',
        ),
        throwsArgumentError,
      );
    });

    testWidgets('moves to the new channel version and time zone', (
      tester,
    ) async {
      await pumpScope(tester);
      await controller(
        tester,
      ).schedule('orders', when: daily, title: 'a', id: 1);
      await pumpScope(tester, channels: const [_quietOrders]);
      expect(local.alarms[1]!.channel, 'orders_v2');
      final before = local.handOvers;
      await pumpScope(tester, channels: const [_quietOrders, _promos]);
      expect(local.handOvers, before);

      local.zone = 'Europe/Berlin';
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(local.alarms[1]!.zone, 'Europe/Berlin');
    });

    testWidgets('is restored after a force stop', (tester) async {
      await pumpScope(tester);
      await controller(
        tester,
      ).schedule('orders', when: tomorrow, title: 'a', id: 1);
      local.alarms.clear();
      await restart(tester);
      expect(local.alarms.keys, [1]);
    });

    testWidgets('a past one is shown if still waiting, else forgotten', (
      tester,
    ) async {
      ScheduleRecord past(int id) => (
        notification: ScheduledNotification(
          id: id,
          channel: 'orders',
          when: NotifyTime.at(DateTime(2020)),
          title: 'x',
          body: null,
          data: const {},
          actions: const [],
          exact: false,
        ),
        setup: '',
      );
      await saveSchedules(NotifyScopeServices.instance.store, {
        1: past(1),
        2: past(2),
      });
      local.alarms[1] = (channel: '', when: daily, zone: '', exact: false);
      await pumpScope(tester);
      expect(local.alarms.keys, [1]);
      expect(local.alarms[1]!.when.date!.year, greaterThan(2020));
      expect((await loadSchedules(NotifyScopeServices.instance.store)).keys, [
        1,
      ]);
    });

    testWidgets('a repeating one that may be late is left alone', (
      tester,
    ) async {
      local.exactAllowed = false;
      await pumpScope(tester);
      final now = DateTime.now();
      await controller(tester).schedule(
        'orders',
        when: NotifyTime.daily(now.hour, now.minute),
        title: 'a',
      );
      await restart(tester);
      expect(local.handOvers, 1);
    });

    testWidgets('exact needs permission', (tester) async {
      local.exactAllowed = false;
      await pumpScope(tester);
      final notify = controller(tester);
      await notify.schedule(
        'orders',
        when: daily,
        title: 'a',
        id: 1,
        exact: true,
      );
      expect(errors.single, contains('requestExactPermission'));
      expect(local.alarms[1]!.exact, isFalse);
      expect(await notify.requestExactPermission(), isTrue);
      await tester.pumpAndSettle();
      expect(local.alarms[1]!.exact, isTrue);
    });
  });

  group('errors', () {
    testWidgets('a missing Firebase is not an error', (tester) async {
      await pumpScope(tester);
      expect(errors, isEmpty);
    });

    testWidgets('a throwing onError does not stop later work', (tester) async {
      void broken(Object error, StackTrace stack) => throw StateError('oops');
      await pumpScope(
        tester,
        channels: const [NotifyChannel('orders', name: '')],
        onError: broken,
      );
      await pumpScope(tester, onError: broken);
      expect(controller(tester).channelIds, {'orders': 'orders'});
    });
  });
}
