import 'dart:typed_data';

import 'channel_reconciler.dart';
import 'local_notifications.dart';
import 'notify_action.dart';

/// A notification ready to be posted. Kept so that it can be posted again, with
/// its picture, once a download finishes.
class Notice {
  const Notice({
    required this.id,
    required this.target,
    required this.title,
    required this.body,
    required this.payload,
    required this.actions,
    this.quiet = false,
  });

  final int id;
  final ChannelTarget target;
  final String? title;
  final String? body;
  final String payload;
  final List<NotifyAction> actions;

  /// Do not alert again if the notification is still showing.
  final bool quiet;

  Future<void> post(LocalNotifications local, {Uint8List? picture}) =>
      _show(local, picture: picture);

  /// Adds [picture] without alerting the user a second time. Does nothing when
  /// the notification is gone (tapped, dismissed, cancelled or replaced), so
  /// that it does not come back, nor when [isCurrent] is false.
  Future<void> addPicture(
    LocalNotifications local,
    Uint8List picture, {
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return;
    final showing = await local.isShowing(id, title: title, body: body);
    if (showing && isCurrent()) {
      await _show(local, picture: picture, onlyAlertOnce: true);
    }
  }

  Future<void> _show(
    LocalNotifications local, {
    Uint8List? picture,
    bool onlyAlertOnce = false,
  }) => local.show(
    id: id,
    effectiveChannelId: target.effectiveId,
    channelName: target.name,
    importance: target.importance,
    title: title,
    body: body,
    payload: payload,
    picture: picture,
    actions: actions,
    onlyAlertOnce: onlyAlertOnce || quiet,
  );
}
