import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'background_handler.dart';
import 'firebase_topic_backend.dart';
import 'local_notifications.dart';
import 'notify_image.dart';
import 'store.dart';
import 'topic_sync.dart';

/// What `NotifyScope` needs from the push layer.
abstract class PushMessaging {
  /// Whether push can be used at all (Firebase is initialised).
  bool get isReady;

  /// Initialises Firebase; [options] may be null when the platform provides
  /// them (`google-services.json`).
  Future<void> initialize(FirebaseOptions? options);

  void registerBackgroundHandler();

  /// Messages that arrive while the app is open.
  Stream<RemoteMessage> get onMessage;

  /// Taps on system-displayed messages while the app is in the background.
  Stream<RemoteMessage> get onMessageOpenedApp;

  Stream<String> get onTokenRefresh;

  Future<String?> getToken();

  /// Messages sent to the current token are no longer delivered.
  Future<void> deleteToken();

  /// The message whose tap launched the app, if any.
  Future<RemoteMessage?> getInitialMessage();
}

class FirebasePushMessaging implements PushMessaging {
  @override
  bool get isReady => Firebase.apps.isNotEmpty;

  @override
  Future<void> initialize(FirebaseOptions? options) =>
      Firebase.initializeApp(options: options);

  @override
  void registerBackgroundHandler() =>
      FirebaseMessaging.onBackgroundMessage(notifyScopeBackgroundHandler);

  @override
  Stream<RemoteMessage> get onMessage => FirebaseMessaging.onMessage;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp;

  // firebase_messaging 17 deprecates the classic token in favour of register()
  // / onRegistered (Firebase Installation ID). It still works with the HTTP v1
  // API, so it is kept on purpose.
  @override
  Stream<String> get onTokenRefresh =>
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh;

  @override
  Future<String?> getToken() =>
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.getToken();

  @override
  Future<void> deleteToken() =>
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.deleteToken();

  @override
  Future<RemoteMessage?> getInitialMessage() =>
      FirebaseMessaging.instance.getInitialMessage();
}

/// Everything `NotifyScope` uses to reach the outside world. Internal: tests
/// replace [instance] with fakes.
class NotifyScopeServices {
  NotifyScopeServices({
    required this.local,
    required this.push,
    required this.topics,
    required this.store,
    this.loadImage = loadNotifyImage,
  });

  static NotifyScopeServices instance = NotifyScopeServices(
    local: FlnLocalNotifications(),
    push: FirebasePushMessaging(),
    topics: FirebaseTopicBackend(),
    store: const SharedPrefsNotifyStore(),
  );

  final LocalNotifications local;
  final PushMessaging push;
  final TopicBackend topics;
  final NotifyStore store;
  final NotifyImageLoader loadImage;

  /// Why `NotifyScope.init` could not start Firebase, for `debugCheck`.
  Object? firebaseError;

  /// A cold-start tap must be delivered once per process, even if the scope is
  /// rebuilt from scratch.
  bool coldStartConsumed = false;

  /// Set by `NotifyScope`, for the tester: a press that does not open the app.
  void Function(LocalTap tap)? onAction;
}
