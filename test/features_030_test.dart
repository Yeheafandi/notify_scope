import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notify_scope/notify_scope.dart';
import 'package:notify_scope/src/background_config.dart';
import 'package:notify_scope/src/background_handler.dart';
import 'package:notify_scope/src/channel_reconciler.dart';
import 'package:notify_scope/src/local_notifications.dart';
import 'package:notify_scope/src/message_content.dart';
import 'package:notify_scope/src/notify_image.dart';
import 'package:notify_scope/src/push_messaging.dart';
import 'package:notify_scope/src/store.dart';
import 'package:notify_scope/testing.dart';

const _track = NotifyAction('track', 'Track');
const _keep = NotifyAction('keep', 'Keep', dismiss: false);

void main() {
  late NotifyScopeTester notifications;
  late List<NotifyTap> taps;
  late List<String> errors;
  final original = NotifyScopeServices.instance;

  setUp(() {
    notifications = NotifyScopeTester.install();
    taps = <NotifyTap>[];
    errors = <String>[];
  });
  tearDown(() => NotifyScopeServices.instance = original);

  Future<NotifyScopeController> pumpScope(WidgetTester tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: NotifyScope(
          routes: {'order': taps.add},
          onError: (error, _) => errors.add('$error'),
          child: const Text('child'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.element(find.text('child')).notify;
  }

  void useLoader(NotifyImageLoader loader) {
    final current = NotifyScopeServices.instance;
    NotifyScopeServices.instance = NotifyScopeServices(
      local: current.local,
      push: current.push,
      topics: current.topics,
      store: current.store,
      loadImage: loader,
    );
  }

  group('ease of use', () {
    testWidgets('works without declaring channels', (tester) async {
      final notify = await pumpScope(tester);
      await notify.show('general', title: 'a');
      expect(notifications.shown.single.channelId, 'general');
      expect(errors, isEmpty);
    });

    testWidgets('of() explains a missing scope', (tester) async {
      await tester.pumpWidget(const SizedBox());
      final context = tester.element(find.byType(SizedBox));
      expect(
        () => context.notify,
        throwsA(
          isA<FlutterError>().having(
            (e) => e.toString(),
            'message',
            contains('Wrap your MaterialApp in a NotifyScope'),
          ),
        ),
      );
      expect(NotifyScope.maybeOf(context), isNull);
    });

    testWidgets('listenables follow the token and the permission', (
      tester,
    ) async {
      notifications = NotifyScopeTester.install(
        firebase: true,
        token: 'abc',
        notificationsEnabled: false,
      );
      final notify = await pumpScope(tester);
      expect(notify.tokenListenable.value, 'abc');
      expect(notify.token, 'abc');
      expect(notify.enabledListenable.value, isFalse);
      expect(await notify.requestPermission(), isFalse);
    });

    testWidgets('init reports whether push is available', (tester) async {
      expect(await NotifyScope.init(), isFalse);
      final notify = await pumpScope(tester);
      var report = await notify.debugCheck();
      expect(report.firebaseReady, isFalse);
      expect(report.problems.single, contains('Firebase could not start'));

      NotifyScopeTester.install(firebase: true);
      expect(await NotifyScope.init(), isTrue);
    });

    testWidgets('debugCheck names each problem', (tester) async {
      NotifyScopeTester.install(notificationsEnabled: false);
      final report = await (await pumpScope(tester)).debugCheck();
      expect(report.problems, hasLength(2));
      expect('$report', contains('requestPermission()'));
      expect('$report', contains('NotifyScope.init()'));

      await tester.pumpWidget(const SizedBox());
      NotifyScopeTester.install(firebase: true, token: 'secret');
      final good = await (await pumpScope(tester)).debugCheck();
      expect(good.problems, isEmpty);
      expect('$good', isNot(contains('secret')));
    });
  });

  group('cancel', () {
    testWidgets('one, then all', (tester) async {
      final notify = await pumpScope(tester);
      final first = await notify.show('general', title: 'a');
      await notify.show('general', title: 'b');
      await notify.show('general', title: 'c');

      await notify.cancel(first);
      expect(notifications.shown.map((n) => n.title), ['b', 'c']);
      await notify.cancelAll();
      expect(notifications.shown, isEmpty);
    });

    testWidgets('the same id replaces and is returned', (tester) async {
      final notify = await pumpScope(tester);
      expect(await notify.show('general', title: 'a', id: 5), 5);
      await notify.show('general', title: 'b', id: 5);
      expect(notifications.shown.single.title, 'b');
    });
  });

  group('cancel while the image loads', () {
    const image = NotifyImage.network('https://example.com/a.png');
    late List<Completer<Uint8List>> loads;
    void slowLoader() {
      loads = [];
      useLoader((_) {
        loads.add(Completer<Uint8List>());
        return loads.last.future;
      });
    }

    testWidgets('the notification is visible before its image', (tester) async {
      slowLoader();
      final notify = await pumpScope(tester);
      await notify.show('general', title: 'a', image: image);
      expect(notifications.shown.single.hasImage, isFalse);
      loads.single.complete(Uint8List(1));
      await tester.pumpAndSettle();
      expect(notifications.shown.single.hasImage, isTrue);
    });

    testWidgets('an image does not bring back a notification that is gone', (
      tester,
    ) async {
      slowLoader();
      final notify = await pumpScope(tester);
      await notify.show('general', title: 'tapped', image: image);
      await notify.show('general', title: 'one', image: image, id: 5);
      await notify.show('general', title: 'all', image: image);
      notifications.tap(notifications.shown.first);
      await notify.cancel(5);
      loads[0].complete(Uint8List(1));
      loads[1].complete(Uint8List(1));
      await tester.pumpAndSettle();
      expect(notifications.shown.single.title, 'all');

      await notify.cancelAll();
      loads[2].complete(Uint8List(1));
      await tester.pumpAndSettle();
      expect(notifications.shown, isEmpty);
    });

    testWidgets('a newer notification with the same id wins', (tester) async {
      slowLoader();
      final notify = await pumpScope(tester);
      await notify.show('general', title: 'old', image: image, id: 5);
      await notify.show('general', title: 'new', id: 5);
      loads.single.complete(Uint8List(1));
      await tester.pumpAndSettle();
      expect(notifications.shown.single.title, 'new');
    });
  });

  group('buttons', () {
    testWidgets('reach the route handler with their id', (tester) async {
      final notify = await pumpScope(tester);
      await notify.show(
        'general',
        title: 'a',
        data: {'route': 'order', 'id': '1'},
        actions: const [_track, _keep],
      );
      final shown = notifications.shown.single;

      notifications.tap(shown, actionId: 'keep');
      expect(taps.last.actionId, 'keep');
      expect(notifications.shown, hasLength(1), reason: 'dismiss: false');

      notifications.tap(shown, actionId: 'track');
      expect(taps.last.actionId, 'track');
      expect(taps.last.data['id'], '1');
      expect(notifications.shown, isEmpty);

      notifications.tap(shown);
      expect(taps.last.actionId, isNull);
    });

    testWidgets('can launch the app', (tester) async {
      NotifyScopeTester.install(
        launchData: {'route': 'order'},
        launchActionId: 'track',
      );
      await pumpScope(tester);
      expect(taps.single.fromColdStart, isTrue);
      expect(taps.single.actionId, 'track');
    });

    test('are read from push data, skipping bad entries', () {
      expect(
        decodeActions(
          '[{"id":"track","label":"Track"},{"id":"x"},3,'
          '{"id":"keep","label":"Keep","dismiss":false}]',
        ),
        const [_track, _keep],
      );
      expect(decodeActions(null), isEmpty);
      expect(decodeActions('{bad'), isEmpty);
      expect(decodeActions('{}'), isEmpty);
    });
  });

  group('images', () {
    testWidgets('an unloadable image is reported, not fatal', (tester) async {
      useLoader((_) async => throw StateError('404'));
      final notify = await pumpScope(tester);
      await notify.show(
        'general',
        title: 'a',
        image: const NotifyImage.network('https://example.com/a.png'),
      );
      await tester.pumpAndSettle();
      expect(notifications.shown.single.hasImage, isFalse);
      expect(errors.single, contains('404'));
    });

    testWidgets('foreground pushes carry image and buttons', (tester) async {
      notifications = NotifyScopeTester.install(firebase: true);
      await pumpScope(tester);
      notifications.receive({
        'title': 'a',
        'image': 'https://example.com/a.png',
        'actions': '[{"id":"track","label":"Track"}]',
      });
      await tester.pumpAndSettle();
      expect(notifications.shown.single.hasImage, isTrue);
      expect(notifications.shown.single.actions, const [_track]);
    });

    test('download: success, bad status, bad address, too large', () async {
      Future<Uint8List> get(String url, http.Response response) =>
          downloadImage(url, MockClient((_) async => response));
      const url = 'https://example.com/a.png';

      expect(await get(url, http.Response.bytes([1, 2], 200)), [1, 2]);
      await expectLater(get(url, http.Response('', 404)), throwsStateError);
      await expectLater(
        get('file:///etc/hosts', http.Response('x', 200)),
        throwsArgumentError,
      );
      await expectLater(
        get(url, http.Response.bytes(Uint8List(kMaxImageBytes + 1), 200)),
        throwsStateError,
      );
    });

    testWidgets('download gives up after the time limit', (tester) async {
      Object? error;
      unawaited(
        downloadImage(
          'https://example.com/a.png',
          MockClient((_) => Completer<http.Response>().future),
        ).then((_) {}, onError: (Object e) => error = e),
      );
      await tester.pump(kImageTimeout);
      expect(error, isA<TimeoutException>());
    });
  });

  group('server-chosen id', () {
    testWidgets('lets the app cancel and the server replace', (tester) async {
      notifications = NotifyScopeTester.install(firebase: true);
      final notify = await pumpScope(tester);
      notifications
        ..receive({'title': 'old', 'notification_id': '42'})
        ..receive({'title': 'other'});
      await tester.pumpAndSettle();
      notifications.receive({'title': 'new', 'notification_id': '42'});
      await tester.pumpAndSettle();
      expect(notifications.shown.map((n) => n.title), ['new', 'other']);

      await notify.cancel(42);
      expect(notifications.shown.single.title, 'other');
    });

    test('is ignored when it is not a 32-bit number', () {
      int? idOf(String raw) => MessageContent.from(
        RemoteMessage(data: {'title': 'a', 'notification_id': raw}),
      )!.id;
      expect(idOf('42'), 42);
      expect(idOf('order-42'), isNull);
      expect(idOf('99999999999'), isNull);
    });
  });

  testWidgets('NotifyScopeTester delivers scheduled notifications', (
    tester,
  ) async {
    final notify = await pumpScope(tester);
    await notify.schedule(
      'orders',
      when: const NotifyTime.daily(9),
      title: 'daily',
      data: const {'route': 'order'},
    );
    await notify.schedule(
      'orders',
      when: NotifyTime.at(DateTime.now().add(const Duration(days: 1))),
      title: 'once',
    );
    expect(notifications.shown, isEmpty);
    notifications.scheduled.forEach(notifications.deliver);
    expect(notifications.shown.map((n) => n.title), ['daily', 'once']);
    expect(notifications.scheduled.single.title, 'daily');
    notifications.tap(notifications.shown.first);
    expect(taps, hasLength(1));
  });

  group('background message', () {
    const message = RemoteMessage(
      data: {
        'title': 'a',
        'channel': 'orders',
        'image': 'https://example.com/a.png',
        'actions': '[{"id":"track","label":"Track"}]',
      },
    );
    final store = MemoryNotifyStore();
    setUp(
      () => const BackgroundConfig(
        defaultChannel: 'orders',
        smallIcon: 'icon',
        channels: {
          'orders': ChannelTarget(
            effectiveId: 'orders_v2',
            name: 'Orders',
            importance: NotifyImportance.high,
          ),
        },
      ).save(store),
    );

    test('shows image and buttons', () async {
      await showBackgroundMessage(
        message,
        local: NotifyScopeServices.instance.local,
        store: store,
        loadImage: (_) async => Uint8List(1),
      );
      final shown = notifications.shown.single;
      expect(shown.channelId, 'orders_v2');
      expect(shown.hasImage, isTrue);
      expect(shown.actions, const [_track]);
    });

    test('is not shown while a sign-out is unfinished', () async {
      await store.write(NotifyKeys.signOutPending, 'true');
      addTearDown(() => store.write(NotifyKeys.signOutPending, 'false'));
      await showBackgroundMessage(
        message,
        local: NotifyScopeServices.instance.local,
        store: store,
        loadImage: (_) async => Uint8List(1),
      );
      expect(notifications.shown, isEmpty);
    });

    test('is shown even when the image fails', () async {
      await showBackgroundMessage(
        message,
        local: NotifyScopeServices.instance.local,
        store: store,
        loadImage: (_) async => throw StateError('offline'),
      );
      expect(notifications.shown.single.hasImage, isFalse);
    });

    for (final sameText in [true, false]) {
      test('a late image does not undo a newer message with the same number '
          '(same text: $sameText)', () async {
        final image = Completer<Uint8List>();
        Future<void> receive(Map<String, String> data) => showBackgroundMessage(
          RemoteMessage(data: {'channel': 'orders', ...data}),
          local: NotifyScopeServices.instance.local,
          store: store,
          loadImage: (_) => image.future,
        );
        final old = receive({
          'title': 'old',
          'notification_id': '42',
          'image': 'https://example.com/a.png',
        });
        await pumpEventQueue();
        expect(notifications.shown.single.title, 'old');
        final title = sameText ? 'old' : 'new';
        await receive({'title': title, 'notification_id': '42', 'v': '2'});
        image.complete(Uint8List(1));
        await old;
        final shown = notifications.shown.single;
        expect(shown.title, title);
        expect(shown.data['v'], '2');
        expect(shown.hasImage, isFalse);
      });
    }
  });

  // What the real plugin receives, through its method channel.
  group('FlnLocalNotifications', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<MethodCall> calls;
    setUp(() {
      calls = <MethodCall>[];
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'getNotificationAppLaunchDetails') {
          return {
            'notificationLaunchedApp': true,
            'notificationResponse': {
              'notificationId': 1,
              'actionId': 'track',
              'notificationResponseType': 1,
              'payload': '{}',
            },
          };
        }
        return null;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('a missing small icon is replaced by the app icon', () async {
      const own = MethodChannel('notify_scope');
      String? appIcon = 'com.example:mipmap/ic_launcher';
      messenger.setMockMethodCallHandler(own, (_) async => appIcon);
      addTearDown(() => messenger.setMockMethodCallHandler(own, null));
      final tried = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        final icon = (call.arguments as Map)['defaultIcon'];
        tried.add(icon);
        if (icon == '@drawable/gone') {
          throw PlatformException(code: 'invalid_icon');
        }
        return true;
      });
      final local = FlnLocalNotifications();
      expect(await local.initialize(smallIcon: '@drawable/there'), isTrue);
      expect(await local.initialize(smallIcon: '@drawable/gone'), isFalse);
      expect(tried, ['@drawable/there', '@drawable/gone', appIcon]);

      appIcon = null;
      await expectLater(
        local.initialize(smallIcon: '@drawable/gone'),
        throwsA(isA<PlatformException>()),
      );
    });

    test('sends picture and buttons that open the app', () async {
      await FlnLocalNotifications().show(
        id: 1,
        effectiveChannelId: 'c',
        channelName: 'C',
        importance: NotifyImportance.high,
        title: 't',
        body: 'b',
        picture: Uint8List.fromList([1, 2]),
        actions: const [_track, _keep],
      );
      final details =
          (calls.single.arguments as Map)['platformSpecifics'] as Map;
      final style = details['styleInformation'] as Map;
      expect(style['bigPicture'], [1, 2]);
      expect(style['summaryText'], 'b');
      final actions = (details['actions'] as List).cast<Map>();
      expect(actions.map((a) => a['id']), ['track', 'keep']);
      expect(actions.map((a) => a['showsUserInterface']), [true, true]);
      expect(actions.map((a) => a['cancelNotification']), [true, false]);
    });

    test('a long body expands; a late picture does not alert again', () async {
      final local = FlnLocalNotifications();
      Future<Map> send({Uint8List? picture, bool again = false}) async {
        await local.show(
          id: 1,
          effectiveChannelId: 'c',
          channelName: 'C',
          importance: NotifyImportance.high,
          body: 'long text',
          picture: picture,
          onlyAlertOnce: again,
        );
        return (calls.last.arguments as Map)['platformSpecifics'] as Map;
      }

      final text = await send();
      expect((text['styleInformation'] as Map)['bigText'], 'long text');
      expect(text['onlyAlertOnce'], isFalse);
      final picture = await send(picture: Uint8List(1), again: true);
      expect(picture['onlyAlertOnce'], isTrue);
    });

    test('recognises its own notification by number and text', () async {
      final long = 'x' * 3000;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => [
          {'id': 1, 'title': 'new', 'body': null},
          {'id': 2, 'title': 't', 'body': long.substring(0, 1024)},
        ],
      );
      final local = FlnLocalNotifications();
      expect(await local.isShowing(1, title: 'new'), isTrue);
      expect(await local.isShowing(1, title: 'old'), isFalse);
      expect(await local.isShowing(2, title: 't', body: long), isTrue);
      expect(await local.isShowing(3, title: 'new'), isFalse);
    });

    test('cancels and reads the launching button', () async {
      final local = FlnLocalNotifications();
      await local.cancel(7);
      await local.cancelAll();
      expect(calls.map((c) => c.method), ['cancel', 'cancelAll']);
      expect((await local.launchTap())!.actionId, 'track');
    });
  });
}
