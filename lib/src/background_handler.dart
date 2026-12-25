import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'background_config.dart';
import 'local_notifications.dart';
import 'message_content.dart';
import 'notify_image.dart';
import 'payload.dart';
import 'plugin_registrant.dart';
import 'store.dart';

/// FCM background handler registered by `NotifyScope.init`.
///
/// It must stay a top-level function annotated with `vm:entry-point`: it runs in
/// its own isolate, possibly while the app is terminated.
///
/// Behaviour:
/// * messages that carry a `notification` block are displayed by the system
///   (on the channel named in `android.notification.channel_id`), so nothing
///   is done here;
/// * data-only messages are displayed locally from `data.title`, `data.body`,
///   `data.image` and `data.actions` on the channel named in `data.channel`
///   (logical or effective id), using the snapshot persisted by `NotifyScope`.
@pragma('vm:entry-point')
Future<void> notifyScopeBackgroundHandler(RemoteMessage message) async {
  if (message.notification != null) return;
  if (MessageContent.from(message) == null) return;

  ensurePluginsRegistered();
  await showBackgroundMessage(
    message,
    local: FlnLocalNotifications(),
    store: const SharedPrefsNotifyStore(),
    loadImage: loadNotifyImage,
  );
}

/// The part of [notifyScopeBackgroundHandler] that can run in tests.
Future<void> showBackgroundMessage(
  RemoteMessage message, {
  required LocalNotifications local,
  required NotifyStore store,
  required NotifyImageLoader loadImage,
}) async {
  final content = MessageContent.from(message);
  if (content == null) return;

  final config = await BackgroundConfig.load(store);
  if (config == null) return; // The app never ran NotifyScope on this device.
  final target = config.resolve(content.channel);
  if (target == null) return;

  Uint8List? picture;
  final image = content.image;
  if (image != null) {
    try {
      picture = await loadImage(image);
    } catch (error) {
      // Better a notification without its picture than none.
      debugPrint('[NotifyScope] Notification shown without its image: $error');
    }
  }

  await local.initialize(smallIcon: config.smallIcon);
  await local.show(
    id: nextNotificationId(),
    effectiveChannelId: target.effectiveId,
    channelName: target.name,
    importance: target.importance,
    title: content.title,
    body: content.body,
    payload: encodePayload(content.data),
    picture: picture,
    actions: content.actions,
  );
}
