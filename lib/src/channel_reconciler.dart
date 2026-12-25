import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'notify_channel.dart';

/// What the package remembers about one logical channel between app runs.
@immutable
class ChannelRecord {
  const ChannelRecord({
    required this.effectiveId,
    required this.fingerprint,
    required this.version,
    this.active = true,
  });

  /// The id registered with Android (`orders`, `orders_v2`, ...).
  final String effectiveId;

  /// Behaviour fingerprint the channel was created with.
  final String fingerprint;

  final int version;

  /// False once the channel was deleted because the app stopped declaring it.
  /// The record is kept so the version history survives if it comes back.
  final bool active;

  ChannelRecord withActive(bool value) => ChannelRecord(
    effectiveId: effectiveId,
    fingerprint: fingerprint,
    version: version,
    active: value,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'effectiveId': effectiveId,
    'fingerprint': fingerprint,
    'version': version,
    'active': active,
  };

  static ChannelRecord? tryFromJson(Map<String, dynamic> json) {
    final id = json['effectiveId'];
    final fingerprint = json['fingerprint'];
    final version = json['version'];
    if (id is String && fingerprint is String && version is int) {
      return ChannelRecord(
        effectiveId: id,
        fingerprint: fingerprint,
        version: version,
        active: json['active'] != false, // absent in records written by 0.2.0
      );
    }
    return null;
  }
}

/// Everything needed to post a notification on a channel (also used by the
/// background isolate, which cannot see the widget tree).
@immutable
class ChannelTarget {
  const ChannelTarget({
    required this.effectiveId,
    required this.name,
    required this.importance,
  });

  final String effectiveId;
  final String name;
  final NotifyImportance importance;

  Map<String, Object?> toJson() => <String, Object?>{
    'effectiveId': effectiveId,
    'name': name,
    'importance': importance.name,
  };

  static ChannelTarget? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['effectiveId'];
    final name = json['name'];
    final importance = json['importance'];
    if (id is! String || name is! String || importance is! String) return null;
    return ChannelTarget(
      effectiveId: id,
      name: name,
      importance: NotifyImportance.values.firstWhere(
        (value) => value.name == importance,
        orElse: () => NotifyImportance.high,
      ),
    );
  }
}

/// The outcome of reconciling one declared channel with what is stored.
@immutable
class ChannelPlanItem {
  const ChannelPlanItem({
    required this.channel,
    required this.record,
    this.replacedEffectiveId,
  });

  final NotifyChannel channel;

  /// Record to persist once the plan is applied.
  final ChannelRecord record;

  /// Effective id of the previous version, when behaviour changed.
  final String? replacedEffectiveId;

  String get effectiveId => record.effectiveId;

  ChannelTarget toTarget() => ChannelTarget(
    effectiveId: effectiveId,
    name: channel.name,
    importance: channel.importance,
  );
}

/// Pure planning step (no I/O), so it can be unit-tested.
///
/// * no record yet            -> version 1, effective id == logical id
/// * same behaviour           -> keep the effective id (name may still change)
/// * behaviour changed        -> next version (`<id>_v<n>`), remember the old id
///
/// Limitation: if the app already created a channel with the same id *before*
/// adopting NotifyScope, its real behaviour is unknown. Give such a channel a
/// new logical id.
List<ChannelPlanItem> planChannels({
  required List<NotifyChannel> declared,
  required Map<String, ChannelRecord> records,
}) {
  final plan = <ChannelPlanItem>[];
  for (final channel in declared) {
    final previous = records[channel.id];
    if (previous == null) {
      plan.add(
        ChannelPlanItem(
          channel: channel,
          record: ChannelRecord(
            effectiveId: channel.id,
            fingerprint: channel.fingerprint,
            version: 1,
          ),
        ),
      );
    } else if (previous.fingerprint == channel.fingerprint) {
      plan.add(
        ChannelPlanItem(channel: channel, record: previous.withActive(true)),
      );
    } else {
      final version = previous.version + 1;
      plan.add(
        ChannelPlanItem(
          channel: channel,
          record: ChannelRecord(
            effectiveId: '${channel.id}_v$version',
            fingerprint: channel.fingerprint,
            version: version,
          ),
          replacedEffectiveId: previous.effectiveId,
        ),
      );
    }
  }
  return plan;
}

/// Logical ids that still exist on the device but are no longer declared.
List<String> removedChannels({
  required List<NotifyChannel> declared,
  required Map<String, ChannelRecord> records,
}) {
  final ids = declared.map((channel) => channel.id).toSet();
  return <String>[
    for (final entry in records.entries)
      if (entry.value.active && !ids.contains(entry.key)) entry.key,
  ];
}

String encodeRecords(Map<String, ChannelRecord> records) =>
    jsonEncode(records.map((key, value) => MapEntry(key, value.toJson())));

/// Tolerant decoder: anything unreadable yields an empty map.
Map<String, ChannelRecord> decodeRecords(String? raw) {
  if (raw == null || raw.isEmpty) return <String, ChannelRecord>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return <String, ChannelRecord>{};
    final records = <String, ChannelRecord>{};
    decoded.forEach((key, value) {
      if (value is Map) {
        final record = ChannelRecord.tryFromJson(
          Map<String, dynamic>.from(value),
        );
        if (record != null) records[key.toString()] = record;
      }
    });
    return records;
  } catch (_) {
    return <String, ChannelRecord>{};
  }
}
