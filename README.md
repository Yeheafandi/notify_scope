# notify_scope

[![CI](https://github.com/Yeheafandi/notify_scope/actions/workflows/ci.yml/badge.svg)](https://github.com/Yeheafandi/notify_scope/actions/workflows/ci.yml)

One widget that manages **Android** notifications: channels, push topics, images,
buttons and taps. You declare what you want; it re-applies it when the language or the
user's preferences change.

## Quick start

1. Add the package: `flutter pub add notify_scope`
2. Enable desugaring in Gradle ([two lines, below](#android-setup)).
3. Wrap your app:

```dart
import 'package:flutter/material.dart';
import 'package:notify_scope/notify_scope.dart';

void main() => runApp(
  const NotifyScope(
    requestPermissionOnStart: true,
    child: MaterialApp(home: HomePage()),
  ),
);

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => context.notify.show('general', title: 'Hello!'),
        child: const Text('Notify me'),
      ),
    ),
  );
}
```

That is all for local notifications. Something not working? Run
`debugPrint('${await context.notify.debugCheck()}');` and it tells you what is missing.

## Push messages (Firebase)

Run `flutterfire configure`, then add one line to `main()`:

```dart
Future<void> main() async {
  await NotifyScope.init();   // Firebase + background messages
  runApp(const MyApp());
}
```

What to send from your server: [`doc/server_messages.md`](doc/server_messages.md).

## Channels, topics and routes

```dart
NotifyScope(
  channels: [
    NotifyChannel(
      'orders',
      name: l10n.ordersChannelName,             // follows the language
      importance: prefs.loud ? NotifyImportance.high : NotifyImportance.low,
    ),
  ],
  topics: ['lang_$lang', 'country_$country'],    // public segments only
  routes: {
    'order': (tap) => router.go('/orders/${tap.data['id']}'),
  },
  onToken: (token) => api.saveToken(token),      // for messages to one user
  child: MaterialApp.router(routerConfig: router),
)
```

## Images, buttons, cancelling

```dart
final id = await context.notify.show(
  'orders',
  title: 'Order shipped',
  body: '#42',
  data: {'route': 'order', 'id': '42'},          // opens the 'order' route on tap
  image: const NotifyImage.network('https://example.com/box.jpg'),
  actions: const [NotifyAction('track', 'Track')],
);

await context.notify.cancel(id);
await context.notify.cancelAll();
```

A button calls the same route handler, with its id:

```dart
'order': (tap) => router.go(
  tap.actionId == 'track' ? '/track/${tap.data['id']}' : '/orders/${tap.data['id']}',
),
```

## Settings page

Let users turn some topics off. Their choices are saved and applied for you:

```dart
NotifyScope(
  optionalTopics: [NotifyTopic('offers', name: l10n.offers)],
  ...
)

ValueListenableBuilder(
  valueListenable: context.notify.settingsListenable,
  builder: (context, settings, _) => Column(children: [
    for (final (:topic, :enabled) in settings.topics)
      SwitchListTile(
        title: Text(topic.name),
        value: enabled,
        onChanged: (on) => context.notify.setTopicEnabled(topic.id, on),
      ),
  ]),
)
```

A complete page to copy, with channels and the permission:
[`notification_settings_page.dart`](https://github.com/Yeheafandi/notify_scope/blob/main/example/lib/notification_settings_page.dart).

## Signing in and out

```dart
// After signing in: onToken may have run before there was a user.
final token = context.notify.token;
if (token != null) await api.saveToken(token);

// When signing out: clears the notifications and replaces the token, so the next
// person to use the phone does not get this user's messages.
await context.notify.signOut();
```

## More on `context.notify`

| Call | Use |
|---|---|
| `requestPermission()` | Ask for the Android 13+ permission |
| `openSettings()` | Open the app's notification settings |
| `enabledListenable` | Rebuild when the user allows or blocks notifications |
| `tokenListenable` | Rebuild when the FCM token arrives |
| `channelId('orders')` | The real Android channel id, for your server |
| `debugCheck()` | Report what is missing in the setup |

## Testing your app

```dart
import 'package:notify_scope/testing.dart';

final notifications = NotifyScopeTester.install();   // no device or Firebase needed
// ... pump your app and press "Buy" ...
expect(notifications.shown.single.title, 'Order placed');
notifications.tap(notifications.shown.single);       // runs your route handler
notifications.uninstall();
```

## Requirements

- Flutter **3.44 or newer** (Dart 3.12+). Android only in this version.
- Android SDK Platform 36 (Flutter's default `compileSdk`).

## Android setup

Flutter's current template already uses Java 17 and `compileSdk = flutter.compileSdkVersion`
(36), which is what `flutter_local_notifications` 22.x needs. You only have to enable
**core library desugaring** in `android/app/build.gradle.kts`:

```kotlin
android {
    compileOptions {
        isCoreLibraryDesugaringEnabled = true      // add this line
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {                                      // add this block (end of file)
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
```

Using `flutter_local_notifications` 23.x instead? It needs `compileSdk = 37`
(and AGP 9.1.1+, which current Flutter already enforces). This package pins `^22.3.3`
on purpose so that a fresh project builds without touching `compileSdk`.

Firebase: run `flutterfire configure` (it needs the Firebase CLI) or add
`google-services.json` and the `com.google.gms.google-services` Gradle plugin manually.

The default small icon is your launcher icon, which most devices draw as a plain square.
Add a white-on-transparent drawable and pass `androidSmallIcon: '@drawable/ic_notify'`.

## Limitations (0.4.0)

- Android + FCM only. On other platforms the widget just builds its child.
- Switching a behaviour setting back and forth creates a new channel each time
  (`orders_v2`, `orders_v3`, ...) and discards the user's customisations of the
  replaced channel. Use sparingly, or set `deleteReplacedChannels: false`.
- A channel id that your app created *before* adopting NotifyScope has unknown
  behaviour; give it a new logical id. Logical ids must not end with `_v<number>`.
- Deleting a channel also dismisses its visible notifications. If you declare a channel
  only part of the time, set `deleteRemovedChannels: false`.
- Local notifications only; no remote sending. No scheduling or Live Updates.
- Pressing a button always opens the app; there is no background action or text reply.
- `cancel(id)` works for notifications from `show()` and for data-only pushes that carry a
  `notification_id`. Other pushes can only be removed together, with `cancelAll()`.
- Uses the classic FCM token (`getToken` / `onTokenRefresh`), which `firebase_messaging`
  17 marks deprecated in favour of `register()` / `onRegistered`; it still works with the
  HTTP v1 API.
- `package:flutter/material.dart` in the example is reported as deprecated by Flutter 3.50
  (info only).

## More

- [How it works, and what has been verified](doc/how_it_works.md)
- [Sending push messages](doc/server_messages.md)
- [Full setup and troubleshooting, in Arabic](SETUP_AR.md)
