import 'package:flutter/foundation.dart';

/// Android notification importance. Mirrored here so that application code
/// does not have to import `flutter_local_notifications`.
enum NotifyImportance { min, low, normal, high, max }

/// A *logical* notification channel declared by the app.
///
/// Android only lets an app change a channel's name and description after it
/// has been created; behaviour (importance, sound, vibration, badge) is frozen
/// and owned by the user. `NotifyScope` therefore:
///
/// * updates [name] / [description] in place (for example when the language
///   changes), and
/// * creates a new channel with a versioned id (`orders_v2`) when the behaviour
///   fields change. Read the real id with `NotifyScope.of(context).channelId`.
@immutable
class NotifyChannel {
  const NotifyChannel(
    this.id, {
    required this.name,
    this.description,
    this.importance = NotifyImportance.high,
    this.playSound = true,
    this.soundRawResource,
    this.enableVibration = true,
    this.showBadge = true,
  });

  /// The channel used when `NotifyScope.channels` is not given.
  static const NotifyChannel general = NotifyChannel(
    'general',
    name: 'General',
  );

  /// Stable logical id, e.g. `orders`. Letters, digits, `_`, `-`, `.` only, and
  /// it must not end with `_v<number>` (reserved for versioned channels).
  final String id;

  /// User-visible name. May change at runtime (language).
  final String name;

  /// User-visible description. May change at runtime (language).
  final String? description;

  final NotifyImportance importance;
  final bool playSound;

  /// File name (without extension) of a sound in `android/app/src/main/res/raw`.
  final String? soundRawResource;

  final bool enableVibration;
  final bool showBadge;

  /// Identifies the fields Android cannot update after creation. When it
  /// changes, a new channel version is needed. [name] and [description] are
  /// deliberately excluded.
  String get fingerprint => <Object>[
    importance.name,
    playSound,
    soundRawResource ?? '',
    enableVibration,
    showBadge,
  ].join('|');

  static final RegExp _validId = RegExp(r'^[A-Za-z0-9_.\-]+$');
  static final RegExp _versionSuffix = RegExp(r'_v\d+$');

  /// Throws [ArgumentError] when this channel is not usable.
  void validate() {
    if (!_validId.hasMatch(id)) {
      throw ArgumentError.value(
        id,
        'id',
        'Channel ids may only contain letters, digits, "_", "-" and ".".',
      );
    }
    if (_versionSuffix.hasMatch(id)) {
      throw ArgumentError.value(
        id,
        'id',
        'Channel ids must not end with "_v<number>" (reserved for versions).',
      );
    }
    if (name.trim().isEmpty) {
      throw ArgumentError.value(
        name,
        'name',
        'Channel name must not be empty.',
      );
    }
  }

  /// Validates a whole declaration: non-empty, valid, unique ids.
  static void validateAll(List<NotifyChannel> channels) {
    if (channels.isEmpty) {
      throw ArgumentError.value(
        channels,
        'channels',
        'Declare at least one channel.',
      );
    }
    final seen = <String>{};
    for (final channel in channels) {
      channel.validate();
      if (!seen.add(channel.id)) {
        throw ArgumentError.value(channel.id, 'id', 'Duplicate channel id.');
      }
    }
  }

  @override
  bool operator ==(Object other) =>
      other is NotifyChannel &&
      other.id == id &&
      other.name == name &&
      other.description == description &&
      other.importance == importance &&
      other.playSound == playSound &&
      other.soundRawResource == soundRawResource &&
      other.enableVibration == enableVibration &&
      other.showBadge == showBadge;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    importance,
    playSound,
    soundRawResource,
    enableVibration,
    showBadge,
  );
}
