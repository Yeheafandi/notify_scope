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

  /// Effective ids of the channels that the user turned off.
  Future<Set<String>> blockedChannels();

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
    bool onlyAlertOnce,
  });

  /// Whether notification [id] is still in the notification shade with this
  /// text: another message may have replaced it, even from another isolate.
  Future<bool> isShowing(int id, {String? title, String? body});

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
  Future<Set<String>> blockedChannels() async => <String>{
    for (final channel
        in await _android?.getNotificationChannels() ??
            const <AndroidNotificationChannel>[])
      if (channel.importance == Importance.none) channel.id,
  };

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
    bool onlyAlertOnce = false,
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
          // Without a picture, a long body expands to its full length.
          styleInformation: bitmap != null
              ? BigPictureStyleInformation(
                  bitmap,
                  summaryText: body,
                  hideExpandedLargeIcon: true,
                )
              : body == null
              ? null
              : BigTextStyleInformation(body),
          onlyAlertOnce: onlyAlertOnce,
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
  Future<bool> isShowing(int id, {String? title, String? body}) async {
    Future<bool> check() async => (await _plugin.getActiveNotifications()).any(
      (n) => n.id == id && _sameText(n.title, title) && _sameText(n.body, body),
    );
    if (await check()) return true;
    // Android posts notifications asynchronously: one posted a moment ago may
    // not be listed yet.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return check();
  }

  /// Android cuts very long texts (at 1024 characters or more).
  static bool _sameText(String? shown, String? posted) {
    final a = shown ?? '';
    final b = posted ?? '';
    return a == b || (a.length >= 1024 && b.startsWith(a));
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
