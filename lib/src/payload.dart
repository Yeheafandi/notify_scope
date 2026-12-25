import 'dart:convert';

/// Local notifications carry a single string payload; we store the message
/// data as JSON in it so that taps can be routed the same way as push taps.
String encodePayload(Map<String, dynamic> data) => jsonEncode(data);

/// Tolerant decoder: null, empty or malformed input yields an empty map.
Map<String, dynamic> decodePayload(String? raw) {
  if (raw == null || raw.isEmpty) return <String, dynamic>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return decoded.map<String, dynamic>(
        (key, value) => MapEntry(key.toString(), value),
      );
    }
  } catch (_) {
    // fall through
  }
  return <String, dynamic>{};
}

int _lastIdStamp = 0;

/// Notification ids must fit in a signed 32-bit integer. Based on the clock so
/// that ids differ between app runs, but always advancing, so notifications
/// posted within the same millisecond do not replace each other.
int nextNotificationId() {
  final now = DateTime.now().millisecondsSinceEpoch;
  _lastIdStamp = now > _lastIdStamp ? now : _lastIdStamp + 1;
  return _lastIdStamp.remainder(0x7fffffff);
}
