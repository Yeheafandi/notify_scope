import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'notify_channel.dart';
import 'store.dart';

/// A public FCM topic that the user can turn on or off, see
/// `NotifyScope.optionalTopics`.
@immutable
class NotifyTopic {
  const NotifyTopic(
    this.id, {
    required this.name,
    this.description,
    this.enabledByDefault = true,
  });

  /// The FCM topic, e.g. `offers`.
  final String id;

  /// What your settings page shows. May change at runtime (language).
  final String name;
  final String? description;

  /// Whether it is on until the user chooses.
  final bool enabledByDefault;

  @override
  bool operator ==(Object other) =>
      other is NotifyTopic &&
      other.id == id &&
      other.name == name &&
      other.description == description &&
      other.enabledByDefault == enabledByDefault;

  @override
  int get hashCode => Object.hash(id, name, description, enabledByDefault);
}

/// What a notification settings page shows, see
/// `NotifyScopeController.settingsListenable`.
@immutable
class NotifySettings {
  const NotifySettings({
    this.channels = const <({NotifyChannel channel, bool enabled})>[],
    this.topics = const <({NotifyTopic topic, bool enabled})>[],
  });

  /// The declared channels. Only the user can turn a channel off or on, in the
  /// system settings: `NotifyScopeController.openSettings`.
  final List<({NotifyChannel channel, bool enabled})> channels;

  /// The optional topics with the user's choices. Change one with
  /// `NotifyScopeController.setTopicEnabled`.
  final List<({NotifyTopic topic, bool enabled})> topics;
}

/// The user's explicit choices, by topic id.
Future<Map<String, bool>> loadTopicChoices(NotifyStore store) async {
  final raw = await store.read(NotifyKeys.topicChoices);
  if (raw == null || raw.isEmpty) return <String, bool>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return <String, bool>{
        for (final MapEntry(:key, :value) in decoded.entries)
          if (value is bool) key.toString(): value,
      };
    }
  } on FormatException {
    // fall through
  }
  return <String, bool>{};
}

Future<void> saveTopicChoices(NotifyStore store, Map<String, bool> choices) =>
    store.write(NotifyKeys.topicChoices, jsonEncode(choices));
