import 'package:firebase_messaging/firebase_messaging.dart';

import 'topic_sync.dart';

/// [TopicBackend] backed by Firebase Cloud Messaging.
///
/// `subscribeToTopic` / `unsubscribeFromTopic` are not supported on web.
class FirebaseTopicBackend implements TopicBackend {
  @override
  Future<void> subscribe(String topic) =>
      FirebaseMessaging.instance.subscribeToTopic(topic);

  @override
  Future<void> unsubscribe(String topic) =>
      FirebaseMessaging.instance.unsubscribeFromTopic(topic);
}
