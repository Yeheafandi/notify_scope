import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';

import 'notify_action.dart';
import 'notify_image.dart';

/// What a push message asks to display. Shared by the foreground listener and
/// the background handler so both read messages the same way.
class MessageContent {
  const MessageContent({
    required this.title,
    required this.body,
    required this.channel,
    required this.image,
    required this.actions,
    required this.data,
  });

  final String? title;
  final String? body;

  /// Requested channel (logical or effective id).
  final String? channel;
  final NotifyImage? image;
  final List<NotifyAction> actions;
  final Map<String, dynamic> data;

  /// Null when the message has nothing to display.
  static MessageContent? from(RemoteMessage message) {
    final data = Map<String, dynamic>.from(message.data);
    final notification = message.notification;
    final title = notification?.title ?? data['title']?.toString();
    final body = notification?.body ?? data['body']?.toString();
    if ((title ?? '').isEmpty && (body ?? '').isEmpty) return null;

    final imageUrl =
        notification?.android?.imageUrl ?? data['image']?.toString() ?? '';
    return MessageContent(
      title: title,
      body: body,
      channel: notification?.android?.channelId ?? data['channel']?.toString(),
      image: imageUrl.isEmpty ? null : NotifyImage.network(imageUrl),
      actions: decodeActions(data['actions']),
      data: data,
    );
  }
}

/// FCM data values are strings, so buttons arrive as a JSON list:
/// `[{"id":"track","label":"Track"}]`. Unusable entries are skipped.
List<NotifyAction> decodeActions(Object? raw) {
  try {
    final decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is! List) return const <NotifyAction>[];
    return <NotifyAction>[
      for (final entry in decoded) ?NotifyAction.tryFromJson(entry),
    ];
  } on FormatException {
    return const <NotifyAction>[];
  }
}
