import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'channel_reconciler.dart';
import 'store.dart';

/// Snapshot of the runtime values the background isolate needs.
///
/// The FCM background handler runs in its own isolate and cannot see the
/// widget tree, so `NotifyScope` persists this snapshot after every channel
/// reconciliation and the handler reads it back.
@immutable
class BackgroundConfig {
  const BackgroundConfig({
    required this.defaultChannel,
    required this.smallIcon,
    required this.channels,
  });

  /// Logical id of the channel used when a message names none.
  final String defaultChannel;

  final String smallIcon;

  /// Targets keyed by logical channel id.
  final Map<String, ChannelTarget> channels;

  /// Resolves a logical id, an effective id, or falls back to the default.
  ChannelTarget? resolve(String? requested) {
    if (requested != null) {
      final byLogical = channels[requested];
      if (byLogical != null) return byLogical;
      for (final target in channels.values) {
        if (target.effectiveId == requested) return target;
      }
    }
    return channels[defaultChannel] ??
        (channels.isEmpty ? null : channels.values.first);
  }

  String toJsonString() => jsonEncode(<String, Object?>{
    'defaultChannel': defaultChannel,
    'smallIcon': smallIcon,
    'channels': channels.map((key, value) => MapEntry(key, value.toJson())),
  });

  Future<void> save(NotifyStore store) =>
      store.write(NotifyKeys.backgroundConfig, toJsonString());

  /// Returns null when nothing usable has been stored yet.
  static Future<BackgroundConfig?> load(NotifyStore store) async {
    final raw = await store.read(NotifyKeys.backgroundConfig);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final defaultChannel = decoded['defaultChannel'];
      final smallIcon = decoded['smallIcon'];
      final channelsJson = decoded['channels'];
      if (defaultChannel is! String ||
          smallIcon is! String ||
          channelsJson is! Map) {
        return null;
      }
      final channels = <String, ChannelTarget>{};
      channelsJson.forEach((key, value) {
        final target = ChannelTarget.tryFromJson(value);
        if (target != null) channels[key.toString()] = target;
      });
      if (channels.isEmpty) return null;
      return BackgroundConfig(
        defaultChannel: defaultChannel,
        smallIcon: smallIcon,
        channels: channels,
      );
    } catch (_) {
      return null;
    }
  }
}
