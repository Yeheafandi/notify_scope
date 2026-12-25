import 'package:flutter/foundation.dart';

/// Where a tap came from.
enum NotifyTapSource {
  /// A notification posted locally (by the package or via `show`).
  localNotification,

  /// A push notification displayed by the system.
  remoteMessage,
}

/// Information passed to route handlers.
@immutable
class NotifyTap {
  const NotifyTap({
    required this.data,
    required this.source,
    required this.fromColdStart,
    this.actionId,
    this.notificationId,
    this.reply,
  });

  /// Message data (FCM `data` map, or the decoded local payload).
  final Map<String, dynamic> data;

  final NotifyTapSource source;

  /// True when the tap launched the app from the terminated state.
  final bool fromColdStart;

  /// The `NotifyAction.id` of the button that was pressed; null for a tap on
  /// the notification itself.
  final String? actionId;

  /// The notification's id, for example to show it again with new texts. Null
  /// for push notifications displayed by the system.
  final int? notificationId;

  /// What the user typed, for a `NotifyAction.reply` button.
  final String? reply;
}
