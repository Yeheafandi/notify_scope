import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'store.dart';

/// FCM allows at most this many topics per app instance.
const int kMaxTopicsPerInstance = 2000;

// Topic name rule used by FCM: letters, digits and "-_.~%".
// Verify against the current FCM documentation before publishing.
final RegExp _topicPattern = RegExp(r'^[a-zA-Z0-9_.~%\-]+$');

/// Throws [ArgumentError] for invalid names or too many topics.
void validateTopics(Iterable<String> topics) {
  final unique = topics.toSet();
  if (unique.length > kMaxTopicsPerInstance) {
    throw ArgumentError.value(
      unique.length,
      'topics',
      'FCM allows at most $kMaxTopicsPerInstance topics per app instance.',
    );
  }
  for (final topic in unique) {
    if (!_topicPattern.hasMatch(topic)) {
      throw ArgumentError.value(
        topic,
        'topics',
        'Invalid FCM topic name. Allowed characters: letters, digits, "-_.~%".',
      );
    }
  }
}

@immutable
class TopicDiff {
  const TopicDiff({required this.toSubscribe, required this.toUnsubscribe});

  final Set<String> toSubscribe;
  final Set<String> toUnsubscribe;

  bool get isEmpty => toSubscribe.isEmpty && toUnsubscribe.isEmpty;
}

TopicDiff diffTopics({
  required Set<String> desired,
  required Set<String> applied,
}) => TopicDiff(
  toSubscribe: desired.difference(applied),
  toUnsubscribe: applied.difference(desired),
);

/// Subscribes / unsubscribes. The default implementation talks to FCM.
abstract class TopicBackend {
  Future<void> subscribe(String topic);
  Future<void> unsubscribe(String topic);
}

@immutable
class TopicSyncResult {
  const TopicSyncResult({
    required this.subscribed,
    required this.unsubscribed,
    required this.failed,
  });

  final Set<String> subscribed;
  final Set<String> unsubscribed;

  /// Topics that still failed after all retries. They are *not* recorded as
  /// applied, so the next sync tries them again.
  final Set<String> failed;
}

/// Short, stable (across app runs) fingerprint of an FCM token, so the token
/// itself does not have to be stored. FNV-1a, 32 bits.
String tokenFingerprint(String token) {
  var hash = 0x811c9dc5;
  for (final unit in token.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16);
}

/// Applies only the difference between the desired topics and the last applied
/// set (persisted), with exponential back-off, because FCM rate-limits
/// subscription changes and answers 429 when exceeded.
class TopicSynchronizer {
  TopicSynchronizer({
    required this.backend,
    required this.store,
    this.maxAttempts = 4,
    this.baseDelay = const Duration(seconds: 1),
    Future<void> Function(Duration)? delay,
  }) : _delay = delay ?? ((Duration d) => Future<void>.delayed(d));

  final TopicBackend backend;
  final NotifyStore store;
  final int maxAttempts;
  final Duration baseDelay;
  final Future<void> Function(Duration) _delay;

  /// [token] is the current FCM token, when known. Subscriptions belong to the
  /// app instance behind it, so when it differs from the one used last time (a
  /// refresh, or a backup restored on another device) the stored set cannot be
  /// trusted and every desired topic is subscribed again.
  Future<TopicSyncResult> sync(Set<String> desired, {String? token}) async {
    validateTopics(desired);
    final applied = await _loadApplied();
    final instance = token == null ? null : tokenFingerprint(token);
    final instanceChanged =
        instance != null &&
        instance != await store.read(NotifyKeys.topicsInstance);
    final stale = instanceChanged
        ? applied.intersection(desired)
        : const <String>{};
    final current = applied.difference(stale);
    final diff = diffTopics(desired: desired, applied: current);

    final subscribed = <String>{};
    final unsubscribed = <String>{};
    final failed = <String>{};

    // Unsubscribe first so we never exceed the per-instance topic limit.
    for (final topic in diff.toUnsubscribe) {
      if (await _attempt(() => backend.unsubscribe(topic))) {
        current.remove(topic);
        unsubscribed.add(topic);
      } else {
        failed.add(topic);
      }
    }
    for (final topic in diff.toSubscribe) {
      if (await _attempt(() => backend.subscribe(topic))) {
        current.add(topic);
        subscribed.add(topic);
      } else {
        failed.add(topic);
      }
    }

    await store.write(
      NotifyKeys.appliedTopics,
      jsonEncode(current.toList()..sort()),
    );
    if (instanceChanged) {
      await store.write(NotifyKeys.topicsInstance, instance);
    }
    return TopicSyncResult(
      subscribed: subscribed,
      unsubscribed: unsubscribed,
      failed: failed,
    );
  }

  Future<Set<String>> _loadApplied() async {
    final raw = await store.read(NotifyKeys.appliedTopics);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.whereType<String>().toSet();
    } catch (_) {
      // fall through
    }
    return <String>{};
  }

  Future<bool> _attempt(Future<void> Function() action) async {
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        await action();
        return true;
      } catch (_) {
        if (attempt == maxAttempts - 1) return false;
        await _delay(baseDelay * (1 << attempt));
      }
    }
    return false;
  }
}
