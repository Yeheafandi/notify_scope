import 'package:flutter/foundation.dart';

/// A button on a notification.
///
/// Pressing it opens the app and calls the same route handler as a tap on the
/// notification, with [id] in `NotifyTap.actionId`. With [opensApp] false, or
/// with [NotifyAction.reply], the app stays closed and `NotifyScope.onAction`
/// is called instead. Android shows at most three buttons.
@immutable
class NotifyAction {
  const NotifyAction(
    this.id,
    this.label, {
    this.dismiss = true,
    this.opensApp = true,
  }) : hint = null;

  /// A button that lets the user type an answer in the notification.
  /// `NotifyScope.onAction` receives the text in `NotifyTap.reply`; afterwards
  /// the notification is removed, unless the handler showed it again with the
  /// same id. [hint] is the text in the empty field.
  const NotifyAction.reply(this.id, this.label, {String this.hint = ''})
    : dismiss = true,
      opensApp = false;

  const NotifyAction._(
    this.id,
    this.label, {
    required this.dismiss,
    required this.opensApp,
    required this.hint,
  });

  /// Identifies the button in `NotifyTap.actionId`.
  final String id;

  /// User-visible text.
  final String label;

  /// Whether pressing the button removes the notification.
  final bool dismiss;

  /// Whether pressing the button opens the app.
  final bool opensApp;

  /// The hint of the text field; null for buttons without one.
  final String? hint;

  /// The same button, opening the app: what is shown when there is no
  /// `NotifyScope.onAction` to call.
  NotifyAction openingApp() =>
      NotifyAction._(id, label, dismiss: dismiss, opensApp: true, hint: hint);

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'dismiss': dismiss,
    'opensApp': opensApp,
    'hint': hint,
  };

  /// Null when [json] is not a usable action.
  static NotifyAction? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final label = json['label'];
    if (id is! String || id.isEmpty || label is! String || label.isEmpty) {
      return null;
    }
    final hint = json['hint'];
    if (hint is String) return NotifyAction.reply(id, label, hint: hint);
    return NotifyAction(
      id,
      label,
      dismiss: json['dismiss'] != false,
      opensApp: json['opensApp'] != false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NotifyAction &&
      other.id == id &&
      other.label == label &&
      other.dismiss == dismiss &&
      other.opensApp == opensApp &&
      other.hint == hint;

  @override
  int get hashCode => Object.hash(id, label, dismiss, opensApp, hint);
}

/// Without a handler, every button has to open the app.
List<NotifyAction> usableActions(
  List<NotifyAction> actions, {
  required bool hasHandler,
}) => hasHandler
    ? actions
    : <NotifyAction>[
        for (final action in actions)
          action.opensApp ? action : action.openingApp(),
      ];
