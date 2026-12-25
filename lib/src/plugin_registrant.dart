import 'dart:ui' show DartPluginRegistrant;

/// Makes sure Dart-side plugin registration (flutter_local_notifications,
/// shared_preferences) has run inside a background isolate. Idempotent.
void ensurePluginsRegistered() => DartPluginRegistrant.ensureInitialized();
