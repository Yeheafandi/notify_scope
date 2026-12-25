import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'background_action.dart';
import 'background_config.dart';
import 'channel_reconciler.dart';
import 'local_notifications.dart';
import 'message_content.dart';
import 'notice.dart';
import 'notify_action.dart';
import 'notify_channel.dart';
import 'notify_image.dart';
import 'notify_report.dart';
import 'notify_sender.dart';
import 'notify_settings.dart';
import 'notify_tap.dart';
import 'payload.dart';
import 'push_messaging.dart';
import 'scheduled_notification.dart';
import 'store.dart';
import 'topic_sync.dart';

/// Handles a tap on a notification whose data names this route.
typedef NotifyRouteHandler = void Function(NotifyTap tap);

/// Imperative access to the nearest [NotifyScope]: `NotifyScope.of(context)`.
class NotifyScopeController implements NotifySender {
  NotifyScopeController._(this._state);

  final _NotifyScopeState _state;

  /// Effective Android channel id for each logical id, available after the
  /// first reconciliation (see `NotifyScope.onChannelsReady`). Send this value
  /// as `android.notification.channel_id` for notification messages.
  Map<String, String> get channelIds =>
      Map<String, String>.unmodifiable(_state._effectiveIds);

  /// Effective channel id for [logicalId] (falls back to [logicalId]).
  String channelId(String logicalId) =>
      _state._effectiveIds[logicalId] ?? logicalId;

  /// Current FCM token, if already obtained.
  String? get token => _state._token.value;

  /// [token] for a `ValueListenableBuilder`: rebuilds when it arrives or
  /// changes.
  ValueListenable<String?> get tokenListenable => _state._token;

  /// Whether the user allows notifications; null until known. Updates after
  /// [requestPermission] and when the user returns from the settings.
  ValueListenable<bool?> get enabledListenable => _state._enabled;

  /// Asks for the Android 13+ notification permission.
  Future<bool> requestPermission() => _state._requestPermission();

  Future<bool> areNotificationsEnabled() => _state._areEnabled();

  /// Opens this app's notification settings in the system settings.
  Future<void> openSettings() => _state._openSettings();

  /// Shows a local notification on [channel] (a logical id). The [data] map
  /// travels with the notification and is routed on tap like a push.
  ///
  /// An undeclared [channel] is reported through `NotifyScope.onError` and the
  /// notification is shown on the default (first) channel.
  ///
  /// With an [image], the notification expands to show it; if it cannot be
  /// loaded the error is reported and the notification stays without it. A
  /// network image is added, silently, when its download finishes.
  /// [actions] are buttons, see [NotifyAction].
  ///
  /// Returns the notification's id, for [cancel]. Passing the [id] of a visible
  /// notification replaces it.
  ///
  /// Remote delivery to other users needs a server; this method is local only.
  @override
  Future<int> show(
    String channel, {
    required String title,
    String? body,
    Map<String, dynamic> data = const <String, dynamic>{},
    NotifyImage? image,
    List<NotifyAction> actions = const <NotifyAction>[],
    int? id,
  }) => _state._show(
    channel,
    title: title,
    body: body,
    data: data,
    image: image,
    actions: actions,
    id: id ?? nextNotificationId(),
  );

  /// Shows a notification later, even if the app is closed or the phone was
  /// restarted (some phones, such as Xiaomi's, only allow that if the user
  /// enables "Autostart"): `when: NotifyTime.daily(9)`. The other values are as in [show];
  /// images are not supported.
  ///
  /// It appears on time up to Android 11. Newer versions may delay it, usually
  /// by less than an hour, unless the app may use exact times: see
  /// [requestExactPermission]. With [exact], a missing permission is reported
  /// through `NotifyScope.onError`; the notification is scheduled anyway.
  ///
  /// The texts are saved as they are now: when the language changes, schedule
  /// again with the same [id], which replaces the earlier one.
  ///
  /// Returns the id, for [cancel]. Give a fixed [id] to anything you schedule
  /// on every start, or each start adds another one.
  @override
  Future<int> schedule(
    String channel, {
    required NotifyTime when,
    required String title,
    String? body,
    Map<String, dynamic> data = const <String, dynamic>{},
    List<NotifyAction> actions = const <NotifyAction>[],
    bool exact = false,
    int? id,
  }) => _state._schedule(
    ScheduledNotification(
      id: id ?? nextNotificationId(),
      channel: channel,
      when: when,
      title: title,
      body: body,
      data: data,
      actions: actions,
      exact: exact,
    ),
  );

  /// The notifications made with [schedule] that are still to come.
  Future<List<ScheduledNotification>> scheduled() => _state._scheduled();

  /// Asks for permission to schedule at exact times (Android 12+, opens the
  /// system settings). Your `AndroidManifest.xml` must declare
  /// `SCHEDULE_EXACT_ALARM`; Google Play only accepts it from apps that need
  /// it, such as alarms and calendars.
  Future<bool> requestExactPermission() => _state._requestExactPermission();

  /// Removes the notification with this [id], and its schedule if it was made
  /// with [schedule].
  @override
  Future<void> cancel(int id) => _state._cancel(id);

  /// Removes all of this app's notifications, pushes and scheduled ones
  /// included.
  Future<void> cancelAll() => _state._cancelAll();

  /// Call it when the user signs out, so that the next person to use the phone
  /// does not get their messages: removes all notifications and replaces the
  /// FCM token.
  ///
  /// The token is replaced in the background; if that fails, for example without
  /// a connection, it is tried again, also after a restart, and pushes are not shown by this
  /// package until it succeeds. [token] is null meanwhile, then
  /// `NotifyScope.onToken` receives the new one. Topics are subscribed again,
  /// and the user's topic choices are kept.
  Future<void> signOut() => _state._signOut();

  /// The channels and optional topics with their current state, to build a
  /// notification settings page with a `ValueListenableBuilder`.
  ValueListenable<NotifySettings> get settingsListenable => _state._settings;

  /// Saves the user's choice for one of `NotifyScope.optionalTopics` and
  /// subscribes or unsubscribes as soon as there is a connection.
  Future<void> setTopicEnabled(String id, bool enabled) =>
      _state._setTopicEnabled(id, enabled);

  /// Checks the setup and explains what is missing:
  /// `debugPrint('${await context.notify.debugCheck()}');`
  Future<NotifyReport> debugCheck() => _state._debugCheck();
}

/// `context.notify` is short for `NotifyScope.of(context)`.
extension NotifyScopeContext on BuildContext {
  NotifyScopeController get notify => NotifyScope.of(this);
}

class _NotifyScopeInherited extends InheritedWidget {
  const _NotifyScopeInherited({required this.controller, required super.child});

  final NotifyScopeController controller;

  // The controller never changes, so dependants never need to rebuild.
  @override
  bool updateShouldNotify(_NotifyScopeInherited oldWidget) => false;
}

/// One widget that manages Android notifications.
///
/// Declare the values that depend on the user or language; the widget applies
/// them and re-applies them whenever they change:
///
/// * [channels]: names/descriptions update in place, behaviour changes create a
///   new versioned channel.
/// * [topics]: only the difference is subscribed / unsubscribed.
/// * [routes]: notification data -> your navigation code.
///
/// Android + FCM only in this version; on other platforms it simply builds
/// [child].
class NotifyScope extends StatefulWidget {
  const NotifyScope({
    super.key,
    required this.child,
    this.channels = const <NotifyChannel>[NotifyChannel.general],
    this.topics = const <String>[],
    this.optionalTopics = const <NotifyTopic>[],
    this.routes = const <String, NotifyRouteHandler>{},
    this.routeKey = 'route',
    this.onUnhandledTap,
    this.onAction,
    this.onToken,
    this.onChannelsReady,
    this.onError,
    this.showForegroundNotifications = true,
    this.requestPermissionOnStart = false,
    this.androidSmallIcon = '@mipmap/ic_launcher',
    this.deleteReplacedChannels = true,
    this.deleteRemovedChannels = true,
  });

  final Widget child;

  /// Logical channels. At least one; the first is the default channel.
  ///
  /// When omitted, there is a single channel called `general`. Users see channel
  /// names in the system settings, so declare your own before you release.
  final List<NotifyChannel> channels;

  /// Public FCM topics (language, country, interests). Do not put per-user
  /// topics here: send per-user messages to the token instead.
  final List<String> topics;

  /// Public topics that the user can turn off, such as offers or news. Their
  /// choices are saved on the device. Show them on your settings page with
  /// [NotifyScopeController.settingsListenable].
  ///
  /// A topic listed here follows the user's choice even if it is also in
  /// [topics].
  final List<NotifyTopic> optionalTopics;

  /// Handlers keyed by the value found under [routeKey] in the notification data.
  final Map<String, NotifyRouteHandler> routes;

  /// Key in the notification data that selects a handler in [routes].
  final String routeKey;

  /// Called for taps whose data names no known route.
  final void Function(NotifyTap tap)? onUnhandledTap;

  /// Handles the buttons that do not open the app: `NotifyAction(...,
  /// opensApp: false)` and `NotifyAction.reply`.
  ///
  /// ```dart
  /// @pragma('vm:entry-point')
  /// Future<void> onAction(NotifyTap tap, NotifySender notify) async {
  ///   if (tap.actionId == 'reply') await api.send(tap.data['chat'], tap.reply!);
  /// }
  /// ```
  ///
  /// It must be a top-level or static function with that annotation. While the
  /// app runs, also in the background, it is called inside the app. When the app
  /// is closed it runs on its own: there is no widget, and nothing that `main()`
  /// prepares, so read what you need from storage. Android may stop it after
  /// some seconds.
  final NotifyActionHandler? onAction;

  /// Called with the FCM token on start and on every refresh. Store it on your
  /// server to target this device.
  final void Function(String token)? onToken;

  /// Called after every channel reconciliation with logical id -> effective id.
  final void Function(Map<String, String> effectiveIds)? onChannelsReady;

  /// Errors from background work (channels, permission, FCM, topics...) and
  /// mistakes such as showing on an undeclared channel. Defaults to
  /// `debugPrint`.
  final void Function(Object error, StackTrace stackTrace)? onError;

  /// FCM does not show messages that arrive while the app is open. When true,
  /// the widget shows them as local notifications.
  final bool showForegroundNotifications;

  final bool requestPermissionOnStart;

  /// Drawable resource used as the small icon.
  final String androidSmallIcon;

  /// Delete the previous channel when a behaviour change creates a new version.
  /// Deleting also discards the user's customisations of the old channel.
  final bool deleteReplacedChannels;

  /// Delete a channel from the system settings when it is no longer listed in
  /// [channels]. Only channels created by `NotifyScope` are ever deleted.
  ///
  /// Android also dismisses the notifications showing on a deleted channel. Set
  /// this to false if you declare some channels only part of the time (for
  /// example while signed in) and want them to stay.
  final bool deleteRemovedChannels;

  /// The controller of the nearest [NotifyScope]. Throws when there is none.
  static NotifyScopeController of(BuildContext context) {
    final controller = maybeOf(context);
    if (controller == null) {
      throw FlutterError.fromParts(<DiagnosticsNode>[
        ErrorSummary('No NotifyScope found above this context.'),
        ErrorHint(
          'Wrap your MaterialApp in a NotifyScope. If you already did, the '
          'context belongs to the widget that creates the NotifyScope: use the '
          'context of a widget below it (or a Builder).',
        ),
        context.describeElement('The context used was'),
      ]);
    }
    return controller;
  }

  static NotifyScopeController? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<_NotifyScopeInherited>()
      ?.controller;

  /// Prepares push messages. Call it once in `main()`, before `runApp`:
  ///
  /// ```dart
  /// Future<void> main() async {
  ///   await NotifyScope.init();
  ///   runApp(const MyApp());
  /// }
  /// ```
  ///
  /// Initialises Flutter's binding and Firebase (unless you already did) and
  /// registers the background handler. Pass [options] when you use the
  /// `firebase_options.dart` generated by FlutterFire.
  ///
  /// Returns whether push is available. Never throws: without Firebase the
  /// reason is printed and local notifications keep working. Not needed at all
  /// if you only use local notifications.
  static Future<bool> init({FirebaseOptions? options}) async {
    WidgetsFlutterBinding.ensureInitialized();
    final services = NotifyScopeServices.instance;
    try {
      if (!services.push.isReady) await services.push.initialize(options);
      if (_platformSupported) services.push.registerBackgroundHandler();
      services.firebaseError = null;
      return true;
    } catch (error) {
      services.firebaseError = error;
      debugPrint(
        '[NotifyScope] Push is off, Firebase could not start: $error\n'
        '[NotifyScope] Local notifications work. To enable push, run '
        '`flutterfire configure`.',
      );
      return false;
    }
  }

  static bool get _platformSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Registers the package's background handler. [init] already does this; use
  /// it only if you initialise Firebase yourself. Call it once in `main()`,
  /// after `Firebase.initializeApp()` and before `runApp`. Does nothing (and
  /// prints a hint) when Firebase is not initialised.
  static void registerBackgroundHandler() {
    final push = NotifyScopeServices.instance.push;
    if (!push.isReady) {
      debugPrint(
        '[NotifyScope] registerBackgroundHandler() skipped: '
        'call Firebase.initializeApp() first.',
      );
      return;
    }
    push.registerBackgroundHandler();
  }

  @override
  State<NotifyScope> createState() => _NotifyScopeState();
}

class _NotifyScopeState extends State<NotifyScope> with WidgetsBindingObserver {
  final NotifyScopeServices _services = NotifyScopeServices.instance;
  late final TopicSynchronizer _topicSync = TopicSynchronizer(
    backend: _services.topics,
    store: _store,
  );
  late final NotifyScopeController _controller = NotifyScopeController._(this);

  final Map<String, String> _effectiveIds = <String, String>{};
  List<ChannelPlanItem> _plan = <ChannelPlanItem>[];
  final ValueNotifier<String?> _token = ValueNotifier<String?>(null);
  final ValueNotifier<bool?> _enabled = ValueNotifier<bool?>(null);
  final ValueNotifier<NotifySettings> _settings = ValueNotifier<NotifySettings>(
    const NotifySettings(),
  );

  /// Effective ids of the channels the user turned off.
  Set<String> _blockedChannels = const <String>{};

  /// The user's topic choices; null until loaded.
  Map<String, bool>? _topicChoices;

  /// The last topic sync did not finish; tried again when the app is reopened.
  bool _topicsIncomplete = false;

  /// See [isSignOutPending].
  bool _signOutPending = false;
  bool _replacingToken = false;

  /// Completing it ends the wait before the next attempt.
  Completer<void>? _tokenRetry;

  /// Device-local work: initialisation, channels, the cold-start tap.
  Future<void> _queue = Future<void>.value();

  /// Work that may wait for the network (token, topics). Separate, so that a
  /// slow connection never delays channels or notifications.
  Future<void> _networkQueue = Future<void>.value();

  ActionPort? _actionPort;

  bool _localInitialized = false;

  /// For `debugCheck`.
  String? _iconProblem;
  String? _actionProblem;

  /// Schedules were handed to Android again since the app started.
  bool _schedulesRestored = false;

  /// Why no channel is available yet, reported by `show`.
  (Object, StackTrace)? _setupError;

  final List<StreamSubscription<Object?>> _subscriptions =
      <StreamSubscription<Object?>>[];

  /// Notifications still being shown or waiting for their image, by id.
  /// Cancelling removes the entry and a newer notification with the same id
  /// replaces it; either way the older work stops.
  final Map<int, Object> _pendingShows = <int, Object>{};

  /// Local taps that arrive before the launch tap was looked up are held in
  /// [_earlyTap]: when Android restarts an app that is still in the recent apps,
  /// the plugin reports the same tap both as an event and as the launch tap.
  bool _launchTapChecked = false;
  LocalTap? _earlyTap;

  NotifyTap? _pendingColdStartTap;
  bool _firstFrameDone = false;

  LocalNotifications get _local => _services.local;
  NotifyStore get _store => _services.store;

  bool get _supported => NotifyScope._platformSupported;

  /// Push features need an initialised Firebase app; channels, local
  /// notifications and tap routing do not.
  bool get _firebaseReady => _services.push.isReady;

  @override
  void initState() {
    super.initState();
    if (!_supported) {
      debugPrint(
        '[NotifyScope] Android only in this version; doing nothing here.',
      );
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _firstFrameDone = true;
      _flushPendingTap();
    });
    _services.onAction = _onAction;
    _actionPort = ActionPort(_onAction);
    _boot();
  }

  @override
  void didUpdateWidget(NotifyScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_supported) return;
    if (oldWidget.onAction != widget.onAction) _enqueue(_saveActionHandler);
    if (!listEquals(oldWidget.channels, widget.channels)) {
      _enqueue(_reconcileChannels);
      _enqueue(_refreshSettings);
    }
    final optionalChanged = !listEquals(
      oldWidget.optionalTopics,
      widget.optionalTopics,
    );
    if (optionalChanged) _enqueue(_refreshSettings);
    if (optionalChanged ||
        !setEquals(oldWidget.topics.toSet(), widget.topics.toSet())) {
      _enqueueNetwork(_syncTopics);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      // Android may keep the process without the app: do not take presses then.
      _actionPort?.close();
      _actionPort = null;
    }
    if (state != AppLifecycleState.resumed) return;
    _actionPort ??= ActionPort(_onAction);
    // The user may be coming back from the notification settings.
    unawaited(_guard(_refreshEnabled));
    _enqueue(_refreshSettings);
    _enqueue(_restoreSchedules); // the time zone may have changed
    if (_listening) _retryNetworkWork();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _actionPort?.close();
    _retryTokenNow();
    _token.dispose();
    _enabled.dispose();
    _settings.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- queue --

  /// Work runs one task at a time so rapid prop changes never interleave.
  void _enqueue(Future<void> Function() task) =>
      _queue = _runAfter(_queue, task);

  void _enqueueNetwork(Future<void> Function() task) =>
      _networkQueue = _runAfter(_networkQueue, task);

  Future<void> _runAfter(Future<void> previous, Future<void> Function() task) =>
      previous.then((_) async {
        if (!mounted) return;
        await _guard(task);
      });

  /// Like [_enqueue], for work whose result or error belongs to the caller.
  Future<T> _inQueue<T>(Future<T> Function() task) {
    final result = _queue.then((_) => task());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _guard(Future<void> Function() step) async {
    try {
      await step();
    } catch (error, stack) {
      _reportError(error, stack);
    }
  }

  void _reportError(Object error, StackTrace stack) {
    final handler = widget.onError;
    if (handler == null) {
      debugPrint('[NotifyScope] $error\n$stack');
      return;
    }
    try {
      handler(error, stack);
    } catch (handlerError, handlerStack) {
      // A throwing handler must not stop the queues.
      debugPrint('[NotifyScope] onError threw $handlerError\n$handlerStack');
      debugPrint('[NotifyScope] while reporting $error\n$stack');
    }
  }

  // ----------------------------------------------------------------- boot --

  /// Order matters: whatever the user is waiting for comes first. The tap that
  /// opened the app must not wait for the permission dialog or the network.
  void _boot() {
    _enqueue(_saveActionHandler);
    _enqueue(_reconcileChannels);
    _enqueue(_collectColdStartTap);
    _enqueue(_refreshSettings);
    _enqueue(() async {
      if (_firebaseReady) {
        await _guard(() async {
          // Not overwritten: signOut() may already have been called.
          if (await isSignOutPending(_store)) _signOutPending = true;
        });
        if (!mounted) return;
        _listenToMessaging();
        if (_signOutPending) {
          unawaited(_guard(_replaceToken));
        } else {
          _enqueueNetwork(_loadToken);
        }
        _enqueueNetwork(_syncTopics);
      } else {
        debugPrint(
          '[NotifyScope] Firebase is not initialised: push messages, topics '
          'and the FCM token are disabled. Channels, local notifications and '
          'tap routing work. To enable push, call NotifyScope.init() before '
          'runApp().',
        );
      }
      if (widget.requestPermissionOnStart) {
        // Not awaited: the dialog stays open until the user answers.
        unawaited(_guard(_requestPermission));
      } else {
        unawaited(_guard(_refreshEnabled));
      }
    });
  }

  // ------------------------------------------------------------- channels --

  Future<void> _reconcileChannels() async {
    try {
      await _ensureLocalInitialized();
      await _applyChannels();
      _setupError = null;
    } catch (error, stack) {
      // With an earlier plan in place, keep working with it.
      if (_plan.isEmpty) _setupError = (error, stack);
      rethrow;
    }
    await _guard(_restoreSchedules);
    if (mounted) {
      widget.onChannelsReady?.call(Map<String, String>.of(_effectiveIds));
    }
  }

  Future<void> _ensureLocalInitialized() async {
    if (_localInitialized) return;
    final iconFound = await _local.initialize(
      smallIcon: widget.androidSmallIcon,
      onTap: _onLocalTap,
    );
    _localInitialized = true;
    if (!iconFound) {
      final problem = _iconProblem =
          'There is no icon "${widget.androidSmallIcon}" in this build, so '
          "notifications use the app's icon. Release builds remove icons that "
          'only Dart code names: see "Android setup" in the README.';
      _reportError(StateError(problem), StackTrace.current);
    }
  }

  Future<void> _applyChannels() async {
    final declared = List<NotifyChannel>.of(widget.channels);
    NotifyChannel.validateAll(declared);

    final records = decodeRecords(await _store.read(NotifyKeys.channelRecords));
    final plan = planChannels(declared: declared, records: records);

    for (final item in plan) {
      // Re-creating an existing channel is a no-op for behaviour, but updates
      // the name and description (the only fields Android allows to change).
      await _local.createChannel(item.channel, item.effectiveId);
    }
    if (widget.deleteReplacedChannels) {
      for (final item in plan) {
        final old = item.replacedEffectiveId;
        if (old != null) await _local.deleteChannel(old);
      }
    }
    final removed = widget.deleteRemovedChannels
        ? removedChannels(declared: declared, records: records)
        : const <String>[];
    for (final id in removed) {
      await _local.deleteChannel(records[id]!.effectiveId);
    }

    _plan = plan;
    _effectiveIds
      ..clear()
      ..addEntries(
        plan.map(
          (item) => MapEntry<String, String>(item.channel.id, item.effectiveId),
        ),
      );

    // Keep records of channels that are no longer declared, so they are not
    // mistaken for brand-new channels if they come back.
    final merged = <String, ChannelRecord>{
      ...records,
      for (final id in removed) id: records[id]!.withActive(false),
      for (final item in plan) item.channel.id: item.record,
    };
    await _store.write(NotifyKeys.channelRecords, encodeRecords(merged));

    await BackgroundConfig(
      defaultChannel: plan.first.channel.id,
      smallIcon: widget.androidSmallIcon,
      channels: <String, ChannelTarget>{
        for (final item in plan) item.channel.id: item.toTarget(),
      },
    ).save(_store);
  }

  /// Accepts a logical id or an effective id; null when it is not declared.
  ChannelTarget? _findChannel(String? requested) {
    for (final item in _plan) {
      if (item.channel.id == requested || item.effectiveId == requested) {
        return item.toTarget();
      }
    }
    return null;
  }

  ChannelTarget? get _defaultChannel =>
      _plan.isEmpty ? null : _plan.first.toTarget();

  // ------------------------------------------------------------- schedules --

  Future<int> _schedule(ScheduledNotification notification) async {
    if (!_supported) {
      debugPrint(
        '[NotifyScope] schedule() ignored: Android only in this version.',
      );
      return notification.id;
    }
    notification.when.validate(DateTime.now()); // before waiting
    _checkActions(notification.actions);
    await _inQueue(() async {
      final exact = await addSchedule(
        notification,
        _requireChannel(notification.channel),
        local: _local,
        store: _store,
        hasHandler: _hasHandler,
      );
      if (notification.exact && !exact) {
        _reportError(
          StateError(
            'Exact times are not allowed: notification ${notification.id} is '
            'scheduled approximately. See requestExactPermission().',
          ),
          StackTrace.current,
        );
      }
    });
    return notification.id;
  }

  static bool _isOver(ScheduledNotification notification, Set<int> pending) {
    final date = notification.when.date;
    return date != null &&
        !date.isAfter(DateTime.now()) &&
        !pending.contains(notification.id);
  }

  /// Hands schedules to Android again when their channel, the time zone or the
  /// precision changed, and once per start: "Force stop" removes the alarms
  /// without telling the app.
  Future<void> _restoreSchedules() async {
    final records = await loadSchedules(_store);
    final first = !_schedulesRestored;
    _schedulesRestored = true;
    if (records.isEmpty) return;
    final pending = await _local.pendingIds();
    var changed = false;
    for (final (:notification, setup: oldSetup) in records.values.toList()) {
      final id = notification.id;
      if (_isOver(notification, pending)) {
        records.remove(id);
        changed = true;
        continue;
      }
      final target = _findChannel(notification.channel) ?? _defaultChannel;
      if (target == null) return;
      final setup = await scheduleSetup(_local, target);
      if ('$setup' == oldSetup) {
        // Android may still be about to show the last one, a little late.
        // Scheduling again now would skip it.
        final now = DateTime.now();
        final maybeLate =
            notification.when.repeats &&
            pending.contains(id) &&
            now.difference(notification.when.previous(now)) <
                Duration(minutes: setup.exact ? 1 : 60);
        if (maybeLate) _schedulesRestored = false; // at the next occasion
        if (!first || maybeLate) continue;
      }
      await handOver(
        _local,
        notification,
        target,
        setup,
        hasHandler: _hasHandler,
      );
      records[id] = (notification: notification, setup: '$setup');
      changed = true;
    }
    if (changed) await saveSchedules(_store, records);
  }

  Future<List<ScheduledNotification>> _scheduled() async {
    if (!_supported) return const <ScheduledNotification>[];
    return _inQueue(() async {
      final records = await loadSchedules(_store);
      final pending = await _local.pendingIds();
      return <ScheduledNotification>[
        for (final record in records.values)
          if (!_isOver(record.notification, pending)) record.notification,
      ];
    });
  }

  /// Forgets schedules, all of them when [id] is null. In the queue, so that a
  /// `schedule` called just before is removed too.
  Future<void> _forgetSchedules([int? id]) => _inQueue(() async {
    final records = await loadSchedules(_store);
    final removed = id == null
        ? records.keys.toList()
        : <int>[if (records.containsKey(id)) id];
    if (removed.isEmpty) return;
    for (final id in removed) {
      await _local.cancel(id);
      records.remove(id);
    }
    await saveSchedules(_store, records);
  });

  Future<bool> _requestExactPermission() async {
    if (!_supported) return false;
    final granted = await _local.requestExact();
    _enqueue(_restoreSchedules);
    return granted;
  }

  // ---------------------------------------------------------------- topics --

  Future<Map<String, bool>> _loadTopicChoices() async {
    final loaded = _topicChoices ?? await loadTopicChoices(_store);
    return _topicChoices ??= loaded;
  }

  bool _isTopicEnabled(NotifyTopic topic) =>
      _topicChoices?[topic.id] ?? topic.enabledByDefault;

  Future<void> _refreshSettings() async {
    await _loadTopicChoices();
    try {
      _blockedChannels = await _local.blockedChannels();
    } finally {
      _publishSettings();
    }
  }

  void _publishSettings() {
    if (!mounted) return;
    _settings.value = NotifySettings(
      channels: <({NotifyChannel channel, bool enabled})>[
        for (final item in _plan)
          (
            channel: item.channel,
            enabled: !_blockedChannels.contains(item.effectiveId),
          ),
      ],
      topics: <({NotifyTopic topic, bool enabled})>[
        for (final topic in widget.optionalTopics)
          (topic: topic, enabled: _isTopicEnabled(topic)),
      ],
    );
  }

  Future<void> _setTopicEnabled(String id, bool enabled) async {
    if (!_supported) return;
    if (!widget.optionalTopics.any((topic) => topic.id == id)) {
      throw ArgumentError.value(
        id,
        'id',
        'Not declared in NotifyScope.optionalTopics',
      );
    }
    final choices = await _loadTopicChoices();
    choices[id] = enabled;
    _publishSettings();
    await saveTopicChoices(_store, choices);
    _enqueueNetwork(_syncTopics);
  }

  Future<void> _syncTopics() async {
    if (!_firebaseReady) return;
    _topicsIncomplete = true;
    // If this fails nothing is subscribed: the user may have turned it off.
    await _loadTopicChoices();
    final desired = widget.topics.toSet();
    for (final topic in widget.optionalTopics) {
      _isTopicEnabled(topic) ? desired.add(topic.id) : desired.remove(topic.id);
    }
    final result = await _topicSync.sync(desired, token: _token.value);
    _topicsIncomplete = result.failed.isNotEmpty;
    if (result.failed.isNotEmpty) {
      _reportError(
        StateError(
          'Topic sync failed for: ${result.failed.join(', ')}. '
          'They will be retried when the app is reopened.',
        ),
        StackTrace.current,
      );
    }
  }

  // ------------------------------------------------------------- messaging --

  bool get _listening => _subscriptions.isNotEmpty;

  void _listenToMessaging() {
    final push = _services.push;
    _subscriptions.add(push.onMessage.listen(_onForegroundMessage));
    _subscriptions.add(
      push.onMessageOpenedApp.listen(
        (message) => _dispatchTap(
          NotifyTap(
            data: Map<String, dynamic>.from(message.data),
            source: NotifyTapSource.remoteMessage,
            fromColdStart: false,
          ),
        ),
      ),
    );
    _subscriptions.add(
      push.onTokenRefresh.listen((token) {
        _onToken(token);
        _enqueueNetwork(_syncTopics);
      }),
    );
  }

  Future<void> _loadToken() async {
    final token = await _services.push.getToken();
    if (token != null) _onToken(token);
  }

  /// Work that failed earlier, usually because there was no connection.
  void _retryNetworkWork() {
    if (_signOutPending) {
      _retryTokenNow();
      unawaited(_guard(_replaceToken));
      return;
    }
    if (_token.value == null) {
      _enqueueNetwork(() async {
        if (_token.value == null) await _loadToken();
      });
    }
    if (_topicsIncomplete) {
      _enqueueNetwork(() async {
        if (_topicsIncomplete) await _syncTopics();
      });
    }
  }

  Future<void> _signOut() async {
    if (!_supported) return;
    final ready = _firebaseReady;
    if (ready) {
      _signOutPending = true;
      _token.value = null;
    }
    // Remembered, in case the app is closed before the token is replaced or
    // Firebase could not start this time.
    await _guard(() => _store.write(NotifyKeys.signOutPending, 'true'));
    if (ready) unawaited(_guard(_replaceToken));
    await _cancelAll();
  }

  /// Google Play services sometimes refuse for a few minutes, even online, so
  /// this goes on for about five before leaving it to the next reopening.
  /// Returns false when the widget was removed meanwhile.
  Future<bool> _deleteToken() async {
    for (var seconds = 5; mounted; seconds *= 2) {
      try {
        await _services.push.deleteToken();
        return true;
      } catch (_) {
        if (seconds > 160) rethrow;
      }
      if (!mounted) break;
      final wait = _tokenRetry = Completer<void>();
      final timer = Timer(Duration(seconds: seconds), _retryTokenNow);
      await wait.future;
      timer.cancel();
    }
    return false;
  }

  void _retryTokenNow() {
    _tokenRetry?.complete();
    _tokenRetry = null;
  }

  /// Does not use the network queue: a slow topic must not hold it back.
  Future<void> _replaceToken() async {
    if (_replacingToken) return;
    _replacingToken = true;
    try {
      if (!await _deleteToken()) return;
      _signOutPending = false;
      await _store.write(NotifyKeys.signOutPending, 'false');
    } finally {
      _replacingToken = false;
    }
    if (!mounted) return;
    await _loadToken();
    _enqueueNetwork(_syncTopics); // the new token has no subscriptions
  }

  void _onToken(String token) {
    // While signing out, this can only be the token about to be deleted. A new
    // token is reported twice: by getToken and by onTokenRefresh.
    if (!mounted || _signOutPending || token == _token.value) return;
    _token.value = token;
    final callback = widget.onToken;
    if (callback == null) return;
    try {
      callback(token);
    } catch (error, stack) {
      _reportError(error, stack);
    }
  }

  Future<void> _onForegroundMessage(RemoteMessage message) async {
    if (!widget.showForegroundNotifications || _signOutPending) return;
    final content = MessageContent.from(message);
    if (content == null) return;

    await _guard(() async {
      final id = content.id ?? nextNotificationId();
      await _post(id, content.image, () {
        final target = _findChannel(content.channel) ?? _defaultChannel;
        if (target == null) return null;
        return Notice(
          id: id,
          target: target,
          title: content.title,
          body: content.body,
          payload: encodePayload(content.data),
          actions: usableActions(content.actions, hasHandler: _hasHandler),
        );
      });
    });
  }

  /// Shows the notification that [build] describes. A network image must not
  /// hold it back: it is added when the download finishes.
  Future<void> _post(
    int id,
    NotifyImage? image,
    Notice? Function() build,
  ) async {
    final ticket = _pendingShows[id] = Object();
    final slow = image is NetworkNotifyImage;
    var waitingForPicture = false;
    try {
      final picture = slow ? null : await _loadPicture(image);
      await _queue; // pending channel changes apply to this notification
      if (!identical(_pendingShows[id], ticket)) return;
      final notice = build();
      if (notice == null) return;
      await notice.post(_local, picture: picture);
      if (slow) {
        waitingForPicture = true;
        unawaited(_addPicture(notice, image, ticket));
      }
    } finally {
      if (!waitingForPicture) _finish(id, ticket);
    }
  }

  Future<void> _addPicture(
    Notice notice,
    NotifyImage image,
    Object ticket,
  ) async {
    final picture = await _loadPicture(image);
    if (picture != null) {
      await _guard(
        () => notice.addPicture(
          _local,
          picture,
          isCurrent: () => identical(_pendingShows[notice.id], ticket),
        ),
      );
    }
    _finish(notice.id, ticket);
  }

  void _finish(int id, Object ticket) {
    if (identical(_pendingShows[id], ticket)) _pendingShows.remove(id);
  }

  /// Null when there is no image or it cannot be loaded (reported): the
  /// notification matters more than its picture.
  Future<Uint8List?> _loadPicture(NotifyImage? image) async {
    if (image == null) return null;
    try {
      return await _services.loadImage(image);
    } catch (error, stack) {
      _reportError(error, stack);
      return null;
    }
  }

  // ---------------------------------------- buttons that do not open the app --

  bool get _hasHandler => widget.onAction != null;

  Future<void> _saveActionHandler() async {
    final handler = widget.onAction;
    await saveActionHandler(_store, handler);
    final problem = _actionProblem = handler == null
        ? null
        : actionHandlerProblem(handler);
    if (problem != null) _reportError(StateError(problem), StackTrace.current);
  }

  void _checkActions(List<NotifyAction> actions) {
    if (_hasHandler || actions.every((action) => action.opensApp)) return;
    _reportError(
      StateError(
        'A button that does not open the app needs NotifyScope.onAction. '
        'Until then it opens the app.',
      ),
      StackTrace.current,
    );
  }

  void _onAction(LocalTap tap) {
    if (!mounted) return;
    final handler = widget.onAction;
    if (handler == null) return _onLocalTap(tap);
    unawaited(
      _guard(
        () => _ScopeSender(
          tapFromLocal(tap, coldStart: false),
          this,
        ).run(handler),
      ),
    );
  }

  // ------------------------------------------------------------- tap routing --

  void _onLocalTap(LocalTap tap) {
    if (_launchTapChecked) {
      _dispatchTap(tapFromLocal(tap, coldStart: false));
    } else {
      _earlyTap = tap;
    }
  }

  Future<void> _collectColdStartTap() async {
    final firstInProcess = !_services.coldStartConsumed;
    _services.coldStartConsumed = true;
    try {
      if (firstInProcess) await _findLaunchTap();
    } finally {
      _launchTapChecked = true;
      final early = _earlyTap;
      _earlyTap = null;
      if (early != null) {
        // The most recent tap, and the same one as the launch tap if any.
        _pendingColdStartTap = tapFromLocal(early, coldStart: firstInProcess);
      }
      _flushPendingTap();
    }
  }

  Future<void> _findLaunchTap() async {
    RemoteMessage? initial;
    if (_firebaseReady) {
      await _guard(() async {
        initial = await _services.push.getInitialMessage();
      });
    }
    final message = initial;
    if (message != null) {
      _pendingColdStartTap = NotifyTap(
        data: Map<String, dynamic>.from(message.data),
        source: NotifyTapSource.remoteMessage,
        fromColdStart: true,
      );
    } else {
      final tap = await _local.launchTap();
      if (tap != null) {
        _pendingColdStartTap = tapFromLocal(tap, coldStart: true);
      }
    }
  }

  /// A cold-start tap is held until the first frame so your router/navigator
  /// exists when the handler runs.
  void _flushPendingTap() {
    final tap = _pendingColdStartTap;
    if (tap == null || !_firstFrameDone || !mounted) return;
    _pendingColdStartTap = null;
    _dispatchTap(tap);
  }

  void _dispatchTap(NotifyTap tap) {
    if (!mounted) return;
    final name = tap.data[widget.routeKey]?.toString();
    final handler = name == null ? null : widget.routes[name];
    try {
      if (handler != null) {
        handler(tap);
      } else {
        widget.onUnhandledTap?.call(tap);
      }
    } catch (error, stack) {
      _reportError(error, stack);
    }
  }

  // ------------------------------------------------------- controller impl --

  Future<bool> _requestPermission() async {
    if (!_supported) return false;
    final granted = await _local.requestPermission();
    await _guard(_refreshEnabled);
    return granted;
  }

  Future<void> _refreshEnabled() async {
    final enabled = await _local.areEnabled();
    if (mounted) _enabled.value = enabled;
  }

  Future<void> _cancel(int id) async {
    if (!_supported) return;
    _pendingShows.remove(id);
    await _local.cancel(id);
    await _forgetSchedules(id);
  }

  Future<void> _cancelAll() async {
    if (!_supported) return;
    _pendingShows.clear();
    await _local.cancelAll();
    await _forgetSchedules();
  }

  Future<NotifyReport> _debugCheck() async {
    await _queue;
    final enabled = await _areEnabled();
    final firebaseError = _services.firebaseError;
    return NotifyReport(
      supported: _supported,
      notificationsEnabled: enabled,
      firebaseReady: _supported && _firebaseReady,
      hasToken: _token.value != null,
      channelIds: Map<String, String>.of(_effectiveIds),
      problems: <String>[
        if (!_supported)
          'NotifyScope only works on Android in this version.'
        else ...<String>[
          if (_setupError case (final error, _)?)
            'Channels could not be set up: $error',
          ?_iconProblem,
          ?_actionProblem,
          if (!enabled)
            'Notifications are blocked. Call requestPermission(); if the user '
                'already refused, openSettings().',
          if (!_firebaseReady)
            firebaseError == null
                ? 'Push is off: call NotifyScope.init() before runApp().'
                : 'Push is off, Firebase could not start: $firebaseError',
          if (_firebaseReady && _token.value == null)
            'No FCM token yet. Check the internet connection and that the '
                'device has Google Play services.',
        ],
      ],
    );
  }

  Future<bool> _areEnabled() async {
    if (!_supported) return false;
    return _local.areEnabled();
  }

  Future<void> _openSettings() async {
    if (!_supported) return;
    await _local.openSettings();
  }

  Future<int> _show(
    String channel, {
    required String title,
    required Map<String, dynamic> data,
    required List<NotifyAction> actions,
    required int id,
    String? body,
    NotifyImage? image,
    bool quiet = false,
  }) async {
    if (!_supported) {
      debugPrint('[NotifyScope] show() ignored: Android only in this version.');
      return id;
    }
    _checkActions(actions);
    await _post(
      id,
      image,
      () => Notice(
        id: id,
        target: _requireChannel(channel),
        title: title,
        body: body,
        payload: encodePayload(data),
        actions: usableActions(actions, hasHandler: _hasHandler),
        quiet: quiet,
      ),
    );
    return id;
  }

  /// The channel for `show`: reports an undeclared [channel] and falls back to
  /// the default one. Throws when there is none at all.
  ChannelTarget _requireChannel(String channel) {
    final declared = _findChannel(channel);
    final target = declared ?? _defaultChannel;
    if (target == null) {
      final setupError = _setupError;
      if (setupError != null) {
        Error.throwWithStackTrace(setupError.$1, setupError.$2);
      }
      throw StateError('NotifyScope has no channels yet.');
    }
    if (declared == null) {
      _reportError(
        ArgumentError.value(
          channel,
          'channel',
          'Not declared in NotifyScope.channels (declared: '
              '${_effectiveIds.keys.join(', ')}). Shown on the default channel',
        ),
        StackTrace.current,
      );
    }
    return target;
  }

  @override
  Widget build(BuildContext context) =>
      _NotifyScopeInherited(controller: _controller, child: widget.child);
}

/// For handlers called inside the app.
class _ScopeSender extends ActionSender {
  _ScopeSender(super.tap, this._state);

  final _NotifyScopeState _state;

  @override
  Future<void> post(
    int id,
    String channel, {
    required String title,
    required String? body,
    required Map<String, dynamic> data,
    required NotifyImage? image,
    required List<NotifyAction> actions,
    required bool quiet,
  }) => _state._show(
    channel,
    title: title,
    body: body,
    data: data,
    image: image,
    actions: actions,
    id: id,
    quiet: quiet,
  );

  @override
  Future<void> plan(ScheduledNotification notification) =>
      _state._schedule(notification);

  @override
  Future<void> dismiss(int id) => _state._local.dismiss(id);

  @override
  Future<void> renew(int id) => _state._local.renew(id);

  @override
  Future<void> cancel(int id) => _state._cancel(id);
}
