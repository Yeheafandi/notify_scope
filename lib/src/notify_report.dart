import 'package:flutter/foundation.dart';

/// Result of `NotifyScopeController.debugCheck()`. Print it.
@immutable
class NotifyReport {
  const NotifyReport({
    required this.supported,
    required this.notificationsEnabled,
    required this.firebaseReady,
    required this.hasToken,
    required this.channelIds,
    required this.problems,
  });

  /// False on platforms where `NotifyScope` does nothing.
  final bool supported;
  final bool notificationsEnabled;
  final bool firebaseReady;
  final bool hasToken;

  /// Logical id -> effective Android id.
  final Map<String, String> channelIds;

  /// What is wrong and how to fix it. Empty when everything works.
  final List<String> problems;

  @override
  String toString() => <String>[
    'NotifyScope report',
    '  platform supported:    ${_yesNo(supported)}',
    '  notifications enabled: ${_yesNo(notificationsEnabled)}',
    '  Firebase ready:        ${_yesNo(firebaseReady)}',
    '  FCM token received:    ${_yesNo(hasToken)}',
    '  channels:              $channelIds',
    if (problems.isEmpty) '  no problems found',
    for (final problem in problems) '  ! $problem',
  ].join('\n');

  static String _yesNo(bool value) => value ? 'yes' : 'no';
}
