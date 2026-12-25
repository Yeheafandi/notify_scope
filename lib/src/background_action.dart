import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'background_config.dart';
import 'background_handler.dart';
import 'local_notifications.dart';
import 'notice.dart';
import 'notify_action.dart';
import 'notify_image.dart';
import 'notify_sender.dart';
import 'notify_tap.dart';
import 'payload.dart';
import 'plugin_registrant.dart';
import 'scheduled_notification.dart';
import 'store.dart';

NotifyTap tapFromLocal(LocalTap tap, {required bool coldStart}) => NotifyTap(
  data: decodePayload(tap.payload),
  source: NotifyTapSource.localNotification,
  fromColdStart: coldStart,
  actionId: tap.actionId,
  notificationId: tap.id,
  reply: tap.input,
);

// ------------------------------------------------- handing over to the app --

const String _portName = 'notify_scope.actions';

/// How long the running app may take to accept a button press.
const Duration kAppAnswerTime = Duration(seconds: 1);

/// Receives the presses while the app runs, so that the handler sees the app's
/// own variables. Android always delivers them to a separate isolate.
class ActionPort {
  ActionPort(void Function(LocalTap tap) onTap) {
    _port.listen((message) {
      final [payload, actionId, id, input, answer, until] = message as List;
      // Too late: the background isolate has already taken over.
      if (DateTime.now().millisecondsSinceEpoch >= (until as int)) return;
      (answer as SendPort).send(true);
      onTap((
        payload: payload as String?,
        actionId: actionId as String?,
        id: id as int?,
        input: input as String?,
      ));
    });
    IsolateNameServer.removePortNameMapping(_portName);
    IsolateNameServer.registerPortWithName(_port.sendPort, _portName);
  }

  final ReceivePort _port = ReceivePort();

  void close() {
    // Unless another NotifyScope took over.
    if (IsolateNameServer.lookupPortByName(_portName) == _port.sendPort) {
      IsolateNameServer.removePortNameMapping(_portName);
    }
    _port.close();
  }
}

/// False when the app is not running or does not answer.
Future<bool> sendToApp(LocalTap tap) async {
  final app = IsolateNameServer.lookupPortByName(_portName);
  if (app == null) return false;
  final answer = ReceivePort();
  final until = DateTime.now().add(kAppAnswerTime).millisecondsSinceEpoch;
  // A list, because only basic types can go to another Flutter engine.
  app.send(<Object?>[
    tap.payload,
    tap.actionId,
    tap.id,
    tap.input,
    answer.sendPort,
    until,
  ]);
  try {
    // A little longer than the app has, so that both never handle it.
    return await answer.first.timeout(
          kAppAnswerTime + const Duration(milliseconds: 200),
        )
        as bool;
  } on TimeoutException {
    return false;
  } finally {
    answer.close();
  }
}

// ----------------------------------------------------------- the handler --

/// Why [handler] cannot be called while the app is closed, or null.
String? actionHandlerProblem(NotifyActionHandler handler) {
  final handle = PluginUtilities.getCallbackHandle(handler);
  if (handle != null && PluginUtilities.getCallbackFromHandle(handle) != null) {
    return null;
  }
  return 'onAction only works while the app is running: it must be a top-level '
      "or static function marked with @pragma('vm:entry-point').";
}

/// Remembers [handler] for the background isolate.
Future<void> saveActionHandler(
  NotifyStore store,
  NotifyActionHandler? handler,
) => store.write(
  NotifyKeys.actionHandler,
  handler == null
      ? ''
      : '${PluginUtilities.getCallbackHandle(handler)?.toRawHandle() ?? ''}',
);

Future<NotifyActionHandler?> loadActionHandler(NotifyStore store) async {
  final raw = int.tryParse(await store.read(NotifyKeys.actionHandler) ?? '');
  if (raw == null) return null;
  final handler = PluginUtilities.getCallbackFromHandle(
    CallbackHandle.fromRawHandle(raw),
  );
  return handler is NotifyActionHandler ? handler : null;
}

// -------------------------------------------------------- background isolate --

Future<void> _queue = Future<void>.value();

/// Called by Android for every button that does not open the app.
void onBackgroundTap(LocalTap tap) {
  ensurePluginsRegistered();
  const store = SharedPrefsNotifyStore();
  // One at a time: they read and write the same storage.
  _queue = _queue.then((_) async {
    try {
      if (await sendToApp(tap)) return;
      final handler = await loadActionHandler(store);
      if (handler == null) {
        debugPrint('[NotifyScope] No usable onAction for "${tap.actionId}".');
        if (tap case (
          :final int id,
          input: String _,
          payload: _,
          actionId: _,
        )) {
          await FlnLocalNotifications().renew(id);
        }
        return;
      }
      await BackgroundSender(
        tapFromLocal(tap, coldStart: false),
        local: FlnLocalNotifications(),
        store: store,
        loadImage: loadNotifyImageInBackground,
      ).run(handler);
    } catch (error, stack) {
      debugPrint('[NotifyScope] onAction failed: $error\n$stack');
    }
  });
}

/// Works from the saved channels, as there is no widget here.
class BackgroundSender extends ActionSender {
  BackgroundSender(
    super.tap, {
    required this.local,
    required this.store,
    required this.loadImage,
  });

  final LocalNotifications local;
  final NotifyStore store;
  final NotifyImageLoader loadImage;

  Future<BackgroundConfig> _config() async =>
      await BackgroundConfig.load(store) ??
      (throw StateError('NotifyScope has no channels yet.'));

  @override
  Future<void> post(
    int id,
    String channel, {
    required String title,
    required String? body,
    required Map<String, dynamic> data,
    required NotifyImage? image,
    required List<NotifyAction> actions,
    required bool quiet,
  }) async {
    final config = await _config();
    await postInBackground(
      Notice(
        id: id,
        target: config.resolve(channel)!,
        title: title,
        body: body,
        payload: encodePayload(data),
        actions: actions,
        quiet: quiet,
      ),
      image,
      smallIcon: config.smallIcon,
      local: local,
      loadImage: loadImage,
    );
  }

  @override
  Future<void> plan(ScheduledNotification notification) async {
    final target = (await _config()).resolve(notification.channel)!;
    await addSchedule(notification, target, local: local, store: store);
  }

  @override
  Future<void> dismiss(int id) => local.dismiss(id);

  @override
  Future<void> renew(int id) => local.renew(id);

  @override
  Future<void> cancel(int id) async {
    await local.cancel(id);
    final records = await loadSchedules(store);
    if (records.remove(id) != null) await saveSchedules(store, records);
  }
}
