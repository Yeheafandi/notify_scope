## 0.6.0

- **Buttons that do not open the app:** `NotifyAction('taken', 'Taken', opensApp: false)`
  calls the new `NotifyScope.onAction`, also when the app is closed.
- **Replies typed in the notification:** `NotifyAction.reply('reply', 'Reply')`; the text
  arrives in `NotifyTap.reply`.
- The handler gets a `NotifySender` to show, schedule or cancel notifications without a
  `context`. `NotifyTap.notificationId` tells which notification was used.
- Pushes: `"opensApp": false` and `"hint"` (a text field) in `data.actions`.
- `debugCheck()` reports an `onAction` that cannot work while the app is closed.
- `NotifyScopeTester.tap()`: `reply`.
- No manifest changes needed.

## 0.5.1

- **Fixed: no notifications in release builds with an own `androidSmallIcon`.** Android's
  build removes icons that only Dart code names, and every notification then failed. Icons
  named `ic_notif...` or `ic_stat...` are now kept, and if an icon is missing anyway, the
  app's icon is used and `onError` and `debugCheck()` report it.
- Pictures of four example apps; their code is on GitHub in `showcase/`.

## 0.5.0

- **`schedule()`** shows a notification later: once (`NotifyTime.at`), every day
  (`NotifyTime.daily`) or every week (`NotifyTime.weekly`), also when the app is closed or
  the phone was restarted (Xiaomi phones: if the user allows "Autostart" for the app).
  `scheduled()` lists what is waiting.
- Schedules follow changes of the channel and of the phone's time zone.
- On time up to Android 11; `requestExactPermission()` for apps that need precise times on
  newer versions, where Android may otherwise delay them, usually by less than an hour.
- No manifest changes needed: the package now has a small Android part that declares what
  scheduling needs. It adds the `RECEIVE_BOOT_COMPLETED` permission to your app.
- `cancel()`, `cancelAll()` and `signOut()` also remove scheduled notifications.
- `NotifyScopeTester`: `scheduled` and `deliver()`.

## 0.4.0

- **`signOut()`** removes all notifications and replaces the FCM token, so that messages
  for the previous user no longer arrive. Without a connection it is tried again later.
- **`optionalTopics`**: topics the user can turn on or off with `setTopicEnabled()`. Their
  choices are saved on the device.
- **`settingsListenable`**: the channels and optional topics with their current state, for
  a settings page. The example has one ready to copy.
- The FCM token and failed topic changes are tried again when the app is reopened.
- `onToken` is no longer called twice with the same token.

## 0.3.1

- A notification with a network image appears immediately; the image is added silently
  when its download finishes. Before, a slow connection delayed it by up to 10 seconds.
- A long `body` expands to its full length.
- Pushes can carry `data.notification_id`, so that the app can `cancel()` them and the
  server can replace them.

## 0.3.0

- **Images:** `show(image: NotifyImage.network(...))`, `.asset`, `.memory`; pushes use
  `data.image`.
- **Buttons:** `show(actions: [NotifyAction('track', 'Track')])`; pushes use
  `data.actions`. The pressed button arrives in `NotifyTap.actionId`.
- **Cancel:** `show()` returns the notification's id; added `cancel(id)` and `cancelAll()`.
- **`NotifyScope.init()`** replaces the start-up code in `main()`. The old way still works.
- `channels` is optional: without it there is one channel, `general`.
- `context.notify` is short for `NotifyScope.of(context)`.
- `tokenListenable` and `enabledListenable` rebuild your UI when the token or the
  permission changes.
- `debugCheck()` reports what is missing in the setup and how to fix it.
- `NotifyScope.of()` explains how to fix a missing `NotifyScope`, in release builds too.
- New library `package:notify_scope/testing.dart` to test an app's notifications.
- **Fix:** a tap that restarts an app still listed in the recent apps is no longer
  handled twice.
- Shorter README; details moved to `doc/`.
- The example builds with Flutter 3.50.

## 0.2.1

- **Fix:** the tap that opened the app is routed right away; it no longer waits for the
  permission dialog, the FCM token or the topic subscriptions.
- **Fix:** a slow or missing connection no longer delays channel changes.
- **Fix:** notifications posted in the same millisecond no longer replace each other.
- **Fix:** `show()` works again once an invalid channel declaration is corrected.
- **Fix:** topics are subscribed again when the FCM token changes, including after a
  backup is restored on another device.
- **Fix:** an exception thrown by `onError` no longer stops later work.
- **Changed:** a channel that is no longer declared is deleted from the system settings.
  Set `deleteRemovedChannels: false` to keep the previous behaviour.
- **Changed:** `show()` on an undeclared channel is reported through `onError`; the
  notification still appears, on the default channel.
- **Changed:** running without Firebase prints a hint instead of calling `onError`.
- The published example includes its `android` folder and builds without a Firebase
  configuration.

## 0.2.0

- **Fix:** `deleteNotificationChannel` is called with its named `channelId:` parameter.
- **Works without Firebase:** channels, local notifications and tap routing run even
  when `Firebase.initializeApp()` was not called; push features are skipped with one
  clear message through `onError`. `registerBackgroundHandler()` becomes a safe no-op.
- Background handler calls `DartPluginRegistrant.ensureInitialized()`.
- Target versions pinned to a consistent set: `firebase_messaging ^17.1.0`,
  `firebase_core ^5.1.0`, `flutter_local_notifications ^22.3.3` (needs only
  Flutter's default `compileSdk` 36). Requires Flutter 3.44+.
- Added `openSettings()` and `requestPermission()` to the controller.
- Example app rewritten to run in two stages (without / with Firebase) and to show
  a log and the last errors on screen.

## 0.1.0

- Initial skeleton: `NotifyScope`, declarative channels, FCM topic sync, tap routing.
