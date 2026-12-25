// ALL calls into `flutter_local_notifications` live in this file.
//
// Written against flutter_local_notifications 22.3 / 23.0 (named parameters for
// `initialize` and `show`; `deleteNotificationChannel` takes `channelId:`).
// If a signature differs in your version, this is the only file to adjust.

import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notify_action.dart';
import 'notify_channel.dart';

/// A tap on a local notification or on one of its buttons.
typedef LocalTap = ({String? payload, String? actionId});

/// What `NotifyScope` needs from the local-notification layer.
abstract class LocalNotifications {
  Future<void> initialize({
    required String smallIcon,
    void Function(LocalTap tap)? onTap,
  });

  Future<void> createChannel(NotifyChannel channel, String effectiveId);

  Future<void> deleteChannel(String effectiveId);

  Future<void> show({
    required int id,
    required String effectiveChannelId,
    required String channelName,
    required NotifyImportance importance,
    String? title,
    String? body,
    String? payload,
    Uint8List? picture,
    List<NotifyAction> actions,
  });

  Future<void> cancel(int id);

  Future<void> cancelAll();

  Future<bool> requestPermission();

  Future<bool> areEnabled();

  /// Opens the system settings page for this app's notifications.
  Future<void> openSettings();

  /// The tap that launched the app, if any.
  Future<LocalTap?> launchTap();
}

extension on NotifyImportance {
  Importance toFln() => switch (this) {
    NotifyImportance.min => Importance.min,
    NotifyImportance.low => Importance.low,
    NotifyImportance.normal => Importance.defaultImportance,
    NotifyImportance.high => Importance.high,
    NotifyImportance.max => Importance.max,
  };

  /// Only used by Android 7.1 and lower (channels do not exist there).
  Priority toPriority() => switch (this) {
    NotifyImportance.min => Priority.min,
    NotifyImportance.low => Priority.low,
    NotifyImportance.normal => Priority.defaultPriority,
    NotifyImportance.high => Priority.high,
    NotifyImportance.max => Priority.max,
  };
}

class FlnLocalNotifications implements LocalNotifications {
  FlnLocalNotifications([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> initialize({
    required String smallIcon,
    void Function(LocalTap tap)? onTap,
  }) async {
    await _plugin.initialize(
      settings: InitializationSettings(
        android: AndroidInitializationSettings(smallIcon),
      ),
      onDidReceiveNotificationResponse: onTap == null
          ? null
          : (NotificationResponse response) => onTap(_toTap(response)),
    );
  }

  static LocalTap _toTap(NotificationResponse response) =>
      (payload: response.payload, actionId: response.actionId);

  @override
  Future<void> createChannel(NotifyChannel channel, String effectiveId) async {
    final sound = channel.soundRawResource;
    await _android?.createNotificationChannel(
      AndroidNotificationChannel(
        effectiveId,
        channel.name,
        description: channel.description,
        importance: channel.importance.toFln(),
        playSound: channel.playSound,
        sound: sound == null
            ? null
            : RawResourceAndroidNotificationSound(sound),
        enableVibration: channel.enableVibration,
        showBadge: channel.showBadge,
      ),
    );
  }

  @override
  Future<void> deleteChannel(String effectiveId) async {
    await _android?.deleteNotificationChannel(channelId: effectiveId);
  }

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
    List<NotifyAction> actions = const <NotifyAction>[],
  }) async {
    final bitmap = picture == null ? null : ByteArrayAndroidBitmap(picture);
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          effectiveChannelId,
          channelName,
          importance: importance.toFln(),
          priority: importance.toPriority(),
          // A thumbnail when collapsed, the whole picture when expanded.
          largeIcon: bitmap,
          styleInformation: bitmap == null
              ? null
              : BigPictureStyleInformation(
                  bitmap,
                  summaryText: body,
                  hideExpandedLargeIcon: true,
                ),
          actions: <AndroidNotificationAction>[
            for (final action in actions)
              AndroidNotificationAction(
                action.id,
                action.label,
                cancelNotification: action.dismiss,
                // Opens the app. Other buttons would need a receiver in the
                // app's AndroidManifest.xml.
                showsUserInterface: true,
              ),
          ],
        ),
      ),
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<bool> requestPermission() async =>
      (await _android?.requestNotificationsPermission()) ?? false;

  @override
  Future<bool> areEnabled() async =>
      (await _android?.areNotificationsEnabled()) ?? false;

  @override
  Future<void> openSettings() async {
    await _android?.openAppNotificationSettings();
  }

  @override
  Future<LocalTap?> launchTap() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    final response = details.notificationResponse;
    return response == null ? null : _toTap(response);
  }
}
