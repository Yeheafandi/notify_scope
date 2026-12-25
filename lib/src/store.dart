import 'package:shared_preferences/shared_preferences.dart';

/// Keys used by the package.
abstract final class NotifyKeys {
  static const String channelRecords = 'notify_scope.channel_records';
  static const String appliedTopics = 'notify_scope.applied_topics';
  static const String topicsInstance = 'notify_scope.topics_instance';
  static const String backgroundConfig = 'notify_scope.background_config';
}

/// Tiny key/value seam so the logic can be tested without plugins.
abstract class NotifyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

/// Default store. Reloads before reading so that the background isolate sees
/// values written by the main isolate.
class SharedPrefsNotifyStore implements NotifyStore {
  const SharedPrefsNotifyStore();

  @override
  Future<String?> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getString(key);
  }

  @override
  Future<void> write(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }
}

/// In-memory store for tests.
class MemoryNotifyStore implements NotifyStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}
