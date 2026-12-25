import 'package:flutter/foundation.dart';

/// A button on a notification.
///
/// Pressing it opens the app and calls the same route handler as a tap on the
/// notification, with [id] in `NotifyTap.actionId`. Android shows at most three
/// buttons.
@immutable
class NotifyAction {
  const NotifyAction(this.id, this.label, {this.dismiss = true});

  /// Identifies the button in `NotifyTap.actionId`.
  final String id;

  /// User-visible text.
  final String label;

  /// Whether pressing the button removes the notification.
  final bool dismiss;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'dismiss': dismiss,
  };

  /// Null when [json] is not a usable action.
  static NotifyAction? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final label = json['label'];
    if (id is! String || id.isEmpty || label is! String || label.isEmpty) {
      return null;
    }
    return NotifyAction(id, label, dismiss: json['dismiss'] != false);
  }

  @override
  bool operator ==(Object other) =>
      other is NotifyAction &&
      other.id == id &&
      other.label == label &&
      other.dismiss == dismiss;

  @override
  int get hashCode => Object.hash(id, label, dismiss);
}
