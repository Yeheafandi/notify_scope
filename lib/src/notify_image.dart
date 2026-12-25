import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// A picture shown in a notification.
sealed class NotifyImage {
  const NotifyImage();

  /// Downloaded and added to the notification once it is visible (http or
  /// https, up to 5 MB).
  const factory NotifyImage.network(String url) = NetworkNotifyImage;

  /// An asset declared in the app's `pubspec.yaml`.
  const factory NotifyImage.asset(String name) = AssetNotifyImage;

  /// Encoded image bytes (PNG, JPEG, WebP).
  const factory NotifyImage.memory(Uint8List bytes) = MemoryNotifyImage;
}

class NetworkNotifyImage extends NotifyImage {
  const NetworkNotifyImage(this.url);
  final String url;
}

class AssetNotifyImage extends NotifyImage {
  const AssetNotifyImage(this.name);
  final String name;
}

class MemoryNotifyImage extends NotifyImage {
  const MemoryNotifyImage(this.bytes);
  final Uint8List bytes;
}

typedef NotifyImageLoader = Future<Uint8List> Function(NotifyImage image);

const int kMaxImageBytes = 5 * 1024 * 1024;

/// The notification is already visible while its image downloads.
const Duration kImageTimeout = Duration(seconds: 30);

/// Shorter: Android limits background work, and the next message waits.
const Duration kBackgroundImageTimeout = Duration(seconds: 15);

Future<Uint8List> loadNotifyImageInBackground(NotifyImage image) =>
    loadNotifyImage(image, timeout: kBackgroundImageTimeout);

Future<Uint8List> loadNotifyImage(
  NotifyImage image, {
  Duration timeout = kImageTimeout,
}) => switch (image) {
  MemoryNotifyImage(:final bytes) => Future<Uint8List>.value(bytes),
  AssetNotifyImage(:final name) =>
    rootBundle
        .load(name)
        .then(
          (data) =>
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        ),
  NetworkNotifyImage(:final url) => downloadImage(
    url,
    http.Client(),
    timeout: timeout,
  ),
};

/// Downloads [url] with [client] and closes it. The time limit covers the whole
/// download.
Future<Uint8List> downloadImage(
  String url,
  http.Client client, {
  Duration timeout = kImageTimeout,
}) async {
  try {
    return await _download(url, client).timeout(timeout);
  } finally {
    client.close(); // also aborts a download that timed out
  }
}

Future<Uint8List> _download(String url, http.Client client) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
    throw ArgumentError.value(url, 'url', 'Not an http(s) image address');
  }
  final response = await client.send(http.Request('GET', uri));
  if (response.statusCode != 200) {
    throw StateError('Image download failed (${response.statusCode}): $url');
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.stream) {
    bytes.add(chunk);
    if (bytes.length > kMaxImageBytes) {
      throw StateError('Image larger than 5 MB: $url');
    }
  }
  return bytes.takeBytes();
}
