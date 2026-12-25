import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:firebase_messaging/firebase_messaging.dart';

import 'local_notifications.dart';
import 'notify_action.dart';
import 'notify_channel.dart';
import 'payload.dart';
import 'push_messaging.dart';
import 'scheduled_notification.dart';
import 'store.dart';
import 'topic_sync.dart';

/// A notification recorded by [NotifyScopeTester].
class ShownNotification {
  const ShownNotification({
    required this.id,
    required this.channelId,
    required this.title,
    required this.body,
    required this.data,
    required this.hasImage,
    required this.actions,
  });

  final int id;

  /// Effective Android channel id.
  final String channelId;
  final String? title;
  final String? body;
  final Map<String, dynamic> data;

  /// A network image is added just after the notification appears: pump once
  /// more before checking.
  final bool hasImage;
  final List<NotifyAction> actions;
}

/// Replaces the plugins behind every `NotifyScope` created after [install].
class NotifyScopeTester {
  NotifyScopeTester._(this._previous);

  /// * [firebase]: whether push is available; [token] is then the FCM token,
  ///   until `signOut()` replaces it.
  /// * [notificationsEnabled]: the initial state of the permission, and the
  ///   answer the user gives when asked.
  /// * [launchData]: data of a notification whose tap launched the app, and
  ///   [launchActionId] the button used, if any.
  static NotifyScopeTester install({
    bool firebase = false,
    String token = 'test-token',
    bool notificationsEnabled = true,
    Map<String, dynamic>? launchData,
    String? launchActionId,
  }) {
    final tester = NotifyScopeTester._(NotifyScopeServices.instance);
    tester._local
      ..enabled = notificationsEnabled
      ..launch = launchData == null
          ? null
          : (
              payload: encodePayload(launchData),
              actionId: launchActionId,
              id: null,
              input: null,
            );
    tester._push
      ..isReady = firebase
      ..token = token
      ..onTokenDeleted = tester._topics.current.clear;
    NotifyScopeServices.instance = NotifyScopeServices(
      local: tester._local,
      push: tester._push,
      topics: tester._topics,
      store: MemoryNotifyStore(),
      loadImage: (_) async => Uint8List(0),
    );
    return tester;
  }

  final NotifyScopeServices _previous;
  final _TesterLocal _local = _TesterLocal();
  final _TesterPush _push = _TesterPush();
  final _TesterTopics _topics = _TesterTopics();

  /// Restores the real plugins.
  void uninstall() => NotifyScopeServices.instance = _previous;

  /// Notifications currently showing, oldest first.
  List<ShownNotification> get shown =>
      List<ShownNotification>.unmodifiable(_local.shown);

  /// Notifications waiting for their time, made with `schedule()`.
  List<ShownNotification> get scheduled => List<ShownNotification>.unmodifiable(
    _local.waiting.values.map((entry) => entry.notification),
  );

  /// Simulates that the time of [notification], one of [scheduled], has come.
  void deliver(ShownNotification notification) {
    final entry = _local.waiting[notification.id];
    if (entry == null) {
      throw ArgumentError.value(notification.id, 'id', 'Not scheduled');
    }
    if (!entry.when.repeats) _local.waiting.remove(notification.id);
    _local.put(entry.notification);
  }

  /// Topics currently subscribed.
  Set<String> get topics => Set<String>.unmodifiable(_topics.current);

  /// Simulates a tap on [notification], or on its button [actionId]. For a
  /// `NotifyAction.reply` button, [reply] is the text the user types.
  ///
  /// `NotifyScope.onAction` is called for buttons that do not open the app: pump
  /// before checking what it did.
  void tap(ShownNotification notification, {String? actionId, String? reply}) {
    final matching = notification.actions.where((a) => a.id == actionId);
    if (actionId != null && matching.isEmpty) {
      throw ArgumentError.value(actionId, 'actionId', 'No such button');
    }
    final action = actionId == null ? null : matching.first;
    if (reply != null && action?.hint == null) {
      throw ArgumentError.value(reply, 'reply', 'Not a reply button');
    }
    final opensApp = action?.opensApp ?? true;
    final isReply = action?.hint != null;
    if (action == null || (action.dismiss && (opensApp || !isReply))) {
      _local.shown.removeWhere((shown) => shown.id == notification.id);
    }
    final onTap = opensApp
        ? _local.onTap
        : NotifyScopeServices.instance.onAction;
    onTap?.call((
      payload: encodePayload(notification.data),
      actionId: actionId,
      id: notification.id,
      input: isReply ? reply ?? '' : null,
    ));
  }

  /// Simulates a data-only push that arrives while the app is open. Needs
  /// `install(firebase: true)`.
  void receive(Map<String, String> data) {
    if (!_push.isReady) {
      throw StateError('Use NotifyScopeTester.install(firebase: true).');
    }
    _push.messages.add(RemoteMessage(data: data));
  }
}

class _TesterLocal implements LocalNotifications {
  final List<ShownNotification> shown = <ShownNotification>[];
  void Function(LocalTap tap)? onTap;
  LocalTap? launch;
  bool enabled = true;

  @override
  Future<bool> initialize({
    required String smallIcon,
    void Function(LocalTap tap)? onTap,
  }) async {
    this.onTap = onTap;
    return true;
  }

  @override
  Future<void> createChannel(NotifyChannel channel, String effectiveId) async {}

  @override
  Future<void> deleteChannel(String effectiveId) async =>
      shown.removeWhere((n) => n.channelId == effectiveId);

  @override
  Future<Set<String>> blockedChannels() async => const <String>{};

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
    final notification = ShownNotification(
      id: id,
      channelId: effectiveChannelId,
      title: title,
      body: body,
      data: decodePayload(payload),
      hasImage: picture != null,
      actions: actions,
    );
    put(notification);
  }

  void put(ShownNotification notification) {
    final index = shown.indexWhere((n) => n.id == notification.id);
    if (index < 0) {
      shown.add(notification);
    } else {
      shown[index] = notification;
    }
  }

  final Map<int, ({ShownNotification notification, NotifyTime when})> waiting =
      <int, ({ShownNotification notification, NotifyTime when})>{};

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
  }) async => waiting[id] = (
    notification: ShownNotification(
      id: id,
      channelId: effectiveChannelId,
      title: title,
      body: body,
      data: decodePayload(payload),
      hasImage: false,
      actions: actions,
    ),
    when: when,
  );

  @override
  Future<Set<int>> pendingIds() async => waiting.keys.toSet();

  @override
  Future<String> timeZone() async => 'UTC';

  @override
  Future<bool> canScheduleExact() async => true;

  @override
  Future<bool> requestExact() async => true;

  @override
  Future<bool> isShowing(int id, {String? title, String? body}) async =>
      shown.any((n) => n.id == id && n.title == title && n.body == body);

  @override
  Future<void> cancel(int id) async {
    shown.removeWhere((n) => n.id == id);
    waiting.remove(id);
  }

  @override
  Future<void> dismiss(int id) async => shown.removeWhere((n) => n.id == id);

  @override
  Future<void> renew(int id) async {}

  @override
  Future<void> cancelAll() async {
    shown.clear();
    waiting.clear();
  }

  @override
  Future<bool> requestPermission() async => enabled;

  @override
  Future<bool> areEnabled() async => enabled;

  @override
  Future<void> openSettings() async {}

  @override
  Future<LocalTap?> launchTap() async => launch;
}

class _TesterPush implements PushMessaging {
  @override
  bool isReady = false;
  String token = '';
  void Function() onTokenDeleted = () {};
  final StreamController<RemoteMessage> messages =
      StreamController<RemoteMessage>.broadcast();

  @override
  Future<void> initialize(FirebaseOptions? options) async {
    if (!isReady) throw StateError('NotifyScopeTester: firebase is false');
  }

  @override
  void registerBackgroundHandler() {}

  @override
  Stream<RemoteMessage> get onMessage => messages.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      const Stream<RemoteMessage>.empty();

  @override
  Stream<String> get onTokenRefresh => const Stream<String>.empty();

  @override
  Future<String?> getToken() async => token;

  /// Like FCM: a new token, without the subscriptions of the old one.
  @override
  Future<void> deleteToken() async {
    token = '$token-new';
    onTokenDeleted();
  }

  @override
  Future<RemoteMessage?> getInitialMessage() async => null;
}

class _TesterTopics implements TopicBackend {
  final Set<String> current = <String>{};

  @override
  Future<void> subscribe(String topic) async => current.add(topic);

  @override
  Future<void> unsubscribe(String topic) async => current.remove(topic);
}
