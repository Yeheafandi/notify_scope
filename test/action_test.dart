import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notify_scope/notify_scope.dart';
import 'package:notify_scope/src/background_action.dart';
import 'package:notify_scope/src/background_config.dart';
import 'package:notify_scope/src/background_handler.dart';
import 'package:notify_scope/src/channel_reconciler.dart';
import 'package:notify_scope/src/local_notifications.dart';
import 'package:notify_scope/src/push_messaging.dart';
import 'package:notify_scope/src/scheduled_notification.dart';
import 'package:notify_scope/src/store.dart';
import 'package:notify_scope/testing.dart';

const _done = NotifyAction('done', 'Done', opensApp: false);
const _keep = NotifyAction('keep', 'K', opensApp: false, dismiss: false);
const _reply = NotifyAction.reply('reply', 'Reply', hint: 'Message');

final List<NotifyTap> _pressed = [];
Future<void> Function(NotifyTap tap, NotifySender notify)? _then;

@pragma('vm:entry-point')
Future<void> _onAction(NotifyTap tap, NotifySender notify) async {
  _pressed.add(tap);
  await _then?.call(tap, notify);
}

@pragma('vm:entry-point')
void _otherHandler(NotifyTap tap, NotifySender notify) {}

void main() {
  late NotifyScopeTester notifications;
  late List<String> errors;
  final opened = <NotifyTap>[];
  setUp(() {
    notifications = NotifyScopeTester.install();
    errors = [];
    opened.clear();
    _pressed.clear();
    _then = null;
  });
  tearDown(() => notifications.uninstall());

  Future<NotifyScopeController> pumpScope(
    WidgetTester tester, {
    NotifyActionHandler? onAction = _onAction,
  }) async {
    await tester.pumpWidget(
      NotifyScope(
        routes: {'r': opened.add},
        onAction: onAction,
        onError: (error, _) => errors.add('$error'),
        child: const SizedBox(),
      ),
    );
    await tester.pump();
    return tester.element(find.byType(SizedBox)).notify;
  }

  group('inside the app', () {
    testWidgets('a button calls onAction and not the route', (tester) async {
      final notify = await pumpScope(tester);
      await notify.show(
        'general',
        title: 'a',
        id: 5,
        data: {'route': 'r'},
        actions: const [_done, _keep],
      );
      notifications.tap(notifications.shown.single, actionId: 'keep');
      expect(notifications.shown, hasLength(1));
      notifications.tap(notifications.shown.single, actionId: 'done');
      await tester.pump();
      expect(notifications.shown, isEmpty);
      expect(opened, isEmpty);
      expect(_pressed.map((tap) => tap.actionId), ['keep', 'done']);
      final tap = _pressed.last;
      expect(tap.notificationId, 5);
      expect(tap.data, {'route': 'r'});
      expect(tap.reply, isNull);
      expect(errors, isEmpty);
    });

    testWidgets('a reply disappears once it is handled', (tester) async {
      final notify = await pumpScope(tester);
      final sent = Completer<void>();
      _then = (_, _) => sent.future;
      await notify.show('general', title: 'a', actions: const [_reply]);
      notifications.tap(
        notifications.shown.single,
        actionId: 'reply',
        reply: 'مرحبا',
      );
      await tester.pump();
      expect(_pressed.single.reply, 'مرحبا');
      expect(notifications.shown, hasLength(1));
      sent.complete();
      await tester.pump();
      expect(notifications.shown, isEmpty);
    });

    testWidgets('a reply stays when shown again or when it failed', (
      tester,
    ) async {
      final notify = await pumpScope(tester);
      _then = (tap, notify) async {
        await notify.show('general', id: tap.notificationId, title: 'sent');
      };
      await notify.show('general', title: 'a', actions: const [_reply]);
      notifications.tap(notifications.shown.single, actionId: 'reply');
      await tester.pump();
      expect(notifications.shown.single.title, 'sent');

      _then = (_, _) => throw StateError('no connection');
      await notify.cancelAll();
      await notify.show('general', title: 'b', actions: const [_reply]);
      notifications.tap(notifications.shown.single, actionId: 'reply');
      await tester.pump();
      expect(notifications.shown.single.title, 'b');
      expect(errors.single, contains('no connection'));
    });

    testWidgets('the handler can schedule and cancel', (tester) async {
      final notify = await pumpScope(tester);
      _then = (tap, notify) async {
        final id = await notify.schedule(
          'general',
          when: const NotifyTime.daily(9),
          title: 'later',
        );
        if (tap.actionId == 'keep') await notify.cancel(id);
      };
      await notify.show('general', title: 'a', actions: const [_done, _keep]);
      notifications.tap(notifications.shown.single, actionId: 'keep');
      await tester.pump();
      expect(await notify.scheduled(), isEmpty);
      notifications.tap(notifications.shown.single, actionId: 'done');
      await tester.pump();
      expect((await notify.scheduled()).single.title, 'later');
    });

    testWidgets('without onAction the button opens the app', (tester) async {
      final notify = await pumpScope(tester, onAction: null);
      await notify.show(
        'general',
        title: 'a',
        data: {'route': 'r'},
        actions: const [_done],
      );
      expect(errors.single, contains('onAction'));
      notifications.tap(notifications.shown.single, actionId: 'done');
      expect(opened.single.actionId, 'done');

      await notify.schedule(
        'general',
        when: const NotifyTime.daily(9),
        title: 'b',
        actions: const [_reply],
      );
      expect(notifications.scheduled.single.actions.single.opensApp, isTrue);
      expect((await notify.scheduled()).single.actions.single, _reply);
    });

    testWidgets('remembers the handler; a closure is reported', (tester) async {
      await pumpScope(tester);
      final store = NotifyScopeServices.instance.store;
      expect(await loadActionHandler(store), _onAction);
      await pumpScope(tester, onAction: _otherHandler);
      expect(await loadActionHandler(store), _otherHandler);
      expect(errors, isEmpty);

      final notify = await pumpScope(tester, onAction: (_, _) {});
      expect(await loadActionHandler(store), isNull);
      expect(errors.single, contains('top-level'));
      expect('${await notify.debugCheck()}', contains('top-level'));
      await pumpScope(tester, onAction: null);
      expect(await loadActionHandler(store), isNull);
    });

    testWidgets('the tester rejects a reply to a plain button', (tester) async {
      final notify = await pumpScope(tester);
      await notify.show('general', title: 'a', actions: const [_done]);
      expect(
        () => notifications.tap(
          notifications.shown.single,
          actionId: 'done',
          reply: 'x',
        ),
        throwsArgumentError,
      );
    });
  });

  group('handing over to the app', () {
    const tap = (payload: '{"a":1}', actionId: 'x', id: 7, input: 'hi');

    test('delivers to the newest open port', () async {
      final first = <LocalTap>[];
      final second = <LocalTap>[];
      final old = ActionPort(first.add);
      final port = ActionPort(second.add);
      old.close(); // must not unregister the newer one
      expect(await sendToApp(tap), isTrue);
      expect(first, isEmpty);
      expect(second, [tap]);
      port.close();
      expect(await sendToApp(tap), isFalse);
    });
  });

  group('app closed', () {
    late LocalNotifications local;
    late MemoryNotifyStore store;
    setUp(() async {
      local = NotifyScopeServices.instance.local;
      store = MemoryNotifyStore();
      await const BackgroundConfig(
        defaultChannel: 'chat',
        smallIcon: 'icon',
        channels: {
          'chat': ChannelTarget(
            effectiveId: 'chat_v2',
            name: 'Chat',
            importance: NotifyImportance.high,
          ),
        },
      ).save(store);
    });

    BackgroundSender sender({String? reply}) => BackgroundSender(
      NotifyTap(
        data: const {},
        source: NotifyTapSource.localNotification,
        fromColdStart: false,
        notificationId: 1,
        reply: reply,
      ),
      local: local,
      store: store,
      loadImage: (_) async => Uint8List(1),
    );

    test('shows, schedules and cancels without a widget', () async {
      late int id;
      await sender().run((_, notify) async {
        await notify.show(
          'chat',
          title: 'a',
          image: const NotifyImage.asset('a.png'),
        );
        id = await notify.schedule(
          'chat',
          when: const NotifyTime.daily(9),
          title: 'later',
        );
      });
      expect(notifications.shown.single.channelId, 'chat_v2');
      expect(notifications.shown.single.hasImage, isTrue);
      expect(notifications.scheduled.single.title, 'later');
      expect((await loadSchedules(store)).keys, [id]);
      await sender().cancel(id);
      expect(notifications.scheduled, isEmpty);
      expect(await loadSchedules(store), isEmpty);
    });

    test('removing a reply keeps its repeating schedule', () async {
      await sender().schedule(
        'chat',
        id: 1,
        when: const NotifyTime.daily(9),
        title: 'daily',
      );
      notifications.deliver(notifications.scheduled.single);
      await sender(reply: 'ok').run((_, _) {});
      expect(notifications.shown, isEmpty);
      expect(notifications.scheduled, hasLength(1));
    });

    test('a failed reply can be tried again', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('notify_scope');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add('${call.method} ${call.arguments}');
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      local = FlnLocalNotifications();
      await expectLater(
        sender(reply: 'hi').run((_, _) => throw StateError('offline')),
        throwsStateError,
      );
      await expectLater(
        sender().run((_, _) => throw StateError('no text field')),
        throwsStateError,
      );
      await sender(reply: 'hi').run((_, _) {});
      expect(calls, ['renew 1', 'dismiss 1']);
    });

    test('a push button opens the app until there is a handler', () async {
      const message = RemoteMessage(
        data: {
          'title': 'a',
          'notification_id': '3',
          'actions':
              '[{"id":"r","label":"R","hint":"Message"},'
              '{"id":"d","label":"D","opensApp":false}]',
        },
      );
      Future<List<NotifyAction>> receive() async {
        await showBackgroundMessage(
          message,
          local: local,
          store: store,
          loadImage: (_) async => Uint8List(1),
        );
        return notifications.shown.single.actions;
      }

      expect((await receive()).map((a) => a.opensApp), [true, true]);
      await store.write(NotifyKeys.actionHandler, '1');
      final actions = await receive();
      expect(actions.map((a) => a.opensApp), [false, false]);
      expect(actions.first.hint, 'Message');
    });
  });

  test('the plugin gets the text field and who handles the button', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final local = FlnLocalNotifications();
    await local.initialize(smallIcon: 'icon', onTap: (_) {});
    expect((calls.single.arguments as Map)['callback_handle'], isNotNull);
    await local.show(
      id: 1,
      effectiveChannelId: 'c',
      channelName: 'C',
      importance: NotifyImportance.high,
      title: 't',
      actions: [_done, _keep, _reply, _reply.openingApp()],
    );
    final actions =
        (((calls.last.arguments as Map)['platformSpecifics'] as Map)['actions']
                as List)
            .cast<Map>();
    expect(actions.map((a) => a['showsUserInterface']), [
      false,
      false,
      false,
      true,
    ]);
    // The text field must stay until the reply is handled.
    expect(actions.map((a) => a['cancelNotification']), [
      true,
      false,
      false,
      true,
    ]);
    expect((actions[0]['inputs'] as List), isEmpty);
    expect(((actions[2]['inputs'] as List).single as Map)['label'], 'Message');
  });
}
