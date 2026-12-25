// ALL calls into `flutter_local_notifications` live in this file.
//
// Written against flutter_local_notifications 22.3 / 23.0 (named parameters for
// `initialize` and `show`; `deleteNotificationChannel` takes `channelId:`).
// If a signature differs in your version, this is the only file to adjust.

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'background_action.dart';
import 'notify_action.dart';
import 'notify_channel.dart';
import 'scheduled_notification.dart';

/// A tap on a local notification or on one of its buttons.
typedef LocalTap = ({
  String? payload,
  String? actionId,
  int? id,

  /// The text typed by the user.
  String? input,
});

/// Android starts here, in an isolate of its own, for buttons that do not open
/// the app.
@pragma('vm:entry-point')
void notifyScopeActionEntry(NotificationResponse response) =>
    onBackgroundTap(FlnLocalNotifications._toTap(response));

/// What `NotifyScope` needs from the local-notification layer.
abstract class LocalNotifications {
  /// Returns false when the app has no resource named [smallIcon]; the app's
  /// own icon is used instead.
  Future<bool> initialize({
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

  /// Shows the notification later. A schedule with the same [id] is replaced.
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
    List<NotifyAction> actions,
  });

  /// Ids of the scheduled notifications that Android has not shown yet.
  Future<Set<int>> pendingIds();

  /// The phone's time zone, e.g. `Asia/Damascus`.
  Future<String> timeZone();

  Future<bool> canScheduleExact();

  Future<bool> requestExact();

  /// Whether notification [id] is still in the notification shade with this
  /// text: another message may have replaced it, even from another isolate.
  Future<bool> isShowing(int id, {String? title, String? body});

  /// Removes the notification and its schedule.
  /// Removes the notification and its alarm.
  Future<void> cancel(int id);

  /// Removes a notification that was replied to, but not its schedule: a
  /// repeating one comes again.
  Future<void> dismiss(int id);

  /// Shows a visible notification again, silently, so that it stops waiting for
  /// a reply to be sent.
  Future<void> renew(int id);

  /// Removes all notifications and schedules.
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
  Future<bool> initialize({
    required String smallIcon,
    void Function(LocalTap tap)? onTap,
  }) async {
    Future<void> start(String icon) => _plugin.initialize(
      settings: InitializationSettings(
        android: AndroidInitializationSettings(icon),
      ),
      onDidReceiveNotificationResponse: onTap == null
          ? null
          : (NotificationResponse response) => onTap(_toTap(response)),
      onDidReceiveBackgroundNotificationResponse: onTap == null
          ? null
          : notifyScopeActionEntry,
    );
    try {
      await start(smallIcon);
      return true;
    } on PlatformException catch (error) {
      if (error.code != 'invalid_icon') rethrow;
      // Without this, one missing icon would stop every notification.
      final appIcon = await _channel.invokeMethod<String>('appIcon');
      if (appIcon == null) rethrow;
      await start(appIcon);
      return false;
    }
  }

  static LocalTap _toTap(NotificationResponse response) => (
    payload: response.payload,
    actionId: response.actionId,
    id: response.id,
    input: response.input,
  );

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
  }) => _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: _details(
      effectiveChannelId: effectiveChannelId,
      channelName: channelName,
      importance: importance,
      body: body,
      picture: picture,
      actions: actions,
      onlyAlertOnce: onlyAlertOnce,
    ),
    payload: payload,
  );

  static NotificationDetails _details({
    required String effectiveChannelId,
    required String channelName,
    required NotifyImportance importance,
    required String? body,
    required List<NotifyAction> actions,
    Uint8List? picture,
    bool onlyAlertOnce = false,
  }) {
    final bitmap = picture == null ? null : ByteArrayAndroidBitmap(picture);
    return NotificationDetails(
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
              // After a reply, the package removes it when the text was handled.
              cancelNotification:
                  action.dismiss && (action.hint == null || action.opensApp),
              showsUserInterface: action.opensApp,
              inputs: <AndroidNotificationActionInput>[
                if (action.hint case final hint?)
                  AndroidNotificationActionInput(label: hint),
              ],
            ),
        ],
      ),
    );
  }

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
    List<NotifyAction> actions = const <NotifyAction>[],
  }) => _plugin.zonedSchedule(
    id: id,
    title: title,
    body: body,
    scheduledDate: _zoned(when, timeZone),
    notificationDetails: _details(
      effectiveChannelId: effectiveChannelId,
      channelName: channelName,
      importance: importance,
      body: body,
      actions: actions,
    ),
    androidScheduleMode: exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle,
    payload: payload,
    matchDateTimeComponents: !when.repeats
        ? null
        : when.weekday == null
        ? DateTimeComponents.time
        : DateTimeComponents.dayOfWeekAndTime,
  );

  /// The plugin passes on only the zone's name and the local time; Android
  /// itself applies daylight saving when it repeats. So the current offset is
  /// enough here, and the package's large time zone database is not needed.
  static tz.TZDateTime _zoned(NotifyTime when, String timeZone) {
    final date = when.date;
    if (date != null) return tz.TZDateTime.from(date, tz.UTC);
    final next = when.next(DateTime.now());
    final zone = tz.TimeZone(
      next.timeZoneOffset,
      isDst: false,
      abbreviation: next.timeZoneName,
    );
    return tz.TZDateTime.from(
      next,
      tz.Location(timeZone, const <int>[], const <int>[], <tz.TimeZone>[zone]),
    );
  }

  @override
  Future<Set<int>> pendingIds() async => <int>{
    for (final request in await _plugin.pendingNotificationRequests())
      request.id,
  };

  @override
  Future<String> timeZone() async =>
      await _channel.invokeMethod<String>('timeZone') ?? 'UTC';

  static const MethodChannel _channel = MethodChannel('notify_scope');

  @override
  Future<void> dismiss(int id) => _channel.invokeMethod<void>('dismiss', id);

  @override
  Future<void> renew(int id) => _channel.invokeMethod<void>('renew', id);

  @override
  Future<bool> canScheduleExact() async =>
      (await _android?.canScheduleExactNotifications()) ?? false;

  @override
  Future<bool> requestExact() async =>
      (await _android?.requestExactAlarmsPermission()) ?? false;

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
