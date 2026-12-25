import 'dart:async';

import 'notify_action.dart';
import 'notify_image.dart';
import 'notify_tap.dart';
import 'payload.dart';
import 'scheduled_notification.dart';

/// What `NotifyScope.onAction` can use, in the app as well as in the background
/// where there is no `context.notify`. The methods work as in
/// `NotifyScopeController`.
abstract interface class NotifySender {
  /// Showing the notification whose button was pressed again, with its id,
  /// replaces it without a second alert if it is still there.
  Future<int> show(
    String channel, {
    required String title,
    String? body,
    Map<String, dynamic> data,
    NotifyImage? image,
    List<NotifyAction> actions,
    int? id,
  });

  Future<int> schedule(
    String channel, {
    required NotifyTime when,
    required String title,
    String? body,
    Map<String, dynamic> data,
    List<NotifyAction> actions,
    bool exact,
    int? id,
  });

  Future<void> cancel(int id);
}

/// Handles a button that does not open the app, see `NotifyScope.onAction`.
typedef NotifyActionHandler =
    FutureOr<void> Function(NotifyTap tap, NotifySender notify);

/// The sender passed to one call of the handler.
abstract class ActionSender implements NotifySender {
  ActionSender(this.tap);

  final NotifyTap tap;
  bool _shownAgain = false;

  Future<void> post(
    int id,
    String channel, {
    required String title,
    required String? body,
    required Map<String, dynamic> data,
    required NotifyImage? image,
    required List<NotifyAction> actions,
    required bool quiet,
  });

  Future<void> plan(ScheduledNotification notification);

  /// Removes the notification from view, but not its schedule.
  Future<void> dismiss(int id);

  /// Shows the same notification again, silently, if it is still there.
  Future<void> renew(int id);

  /// Runs [handler]. If it fails, a notification that was replied to stays and
  /// takes another reply. Android would otherwise show it as sending forever.
  Future<void> run(NotifyActionHandler handler) async {
    final id = tap.reply == null ? null : tap.notificationId;
    try {
      await handler(tap, this);
    } catch (_) {
      if (id != null && !_shownAgain) await renew(id);
      rethrow;
    }
    if (id != null && !_shownAgain) await dismiss(id);
  }

  @override
  Future<int> show(
    String channel, {
    required String title,
    String? body,
    Map<String, dynamic> data = const <String, dynamic>{},
    NotifyImage? image,
    List<NotifyAction> actions = const <NotifyAction>[],
    int? id,
  }) async {
    final again = id != null && id == tap.notificationId;
    if (again) _shownAgain = true;
    final used = id ?? nextNotificationId();
    await post(
      used,
      channel,
      title: title,
      body: body,
      data: data,
      image: image,
      actions: actions,
      quiet: again,
    );
    return used;
  }

  @override
  Future<int> schedule(
    String channel, {
    required NotifyTime when,
    required String title,
    String? body,
    Map<String, dynamic> data = const <String, dynamic>{},
    List<NotifyAction> actions = const <NotifyAction>[],
    bool exact = false,
    int? id,
  }) async {
    final used = id ?? nextNotificationId();
    await plan(
      ScheduledNotification(
        id: used,
        channel: channel,
        when: when,
        title: title,
        body: body,
        data: data,
        actions: actions,
        exact: exact,
      ),
    );
    return used;
  }
}
