# How it works

## How each runtime value behaves

| Value | What Android allows | What the widget does |
|---|---|---|
| Channel **name / description** | Can change after creation | Re-registers the channel in place (language change) |
| Channel **importance, sound, vibration, badge** | Frozen after creation; the user owns them | Creates a versioned channel (`orders_v2`) and deletes the old one (`deleteReplacedChannels`) |
| **Removed channels** | Stay in the system settings until deleted | Deletes channels you no longer declare (`deleteRemovedChannels`) |
| **Topics** | FCM: max 2000 per instance, rate limited (429), not on web | Diffs against the last applied set (persisted), sends only the difference, retries with back-off; subscribes again when the token changes |
| **Optional topics** | Same as topics | Saves the user's choice on the device, subscribes to the ones that are on |
| **Schedules** | Alarms keep the channel and time zone they were made with, and are lost on "Force stop" | Remembers them; hands them to Android again on start and when the channel version or time zone changes |
| **Sign-out** | The FCM token belongs to the app, not to a user | Deletes the token and gets a new one; until that succeeds, pushes handled by this package are not shown |
| **Routes** | n/a | Maps `data[routeKey]` to your handler for foreground, background and cold-start taps |

Topics are for **public segments**. Messages for one user must target their token.

## Why the background handler needs persistence

The FCM background handler runs in its own isolate and cannot see your widget tree.
After every reconciliation the widget stores a small snapshot (effective channel ids,
names, importance, default channel, small icon) in `SharedPreferences`; the handler
reads it back to display data-only messages.

## Buttons that do not open the app

Android delivers these presses to a separate Dart isolate, even while the app is open. That
isolate first offers the press to the running app, which has one second to accept it, so your
handler sees the app's own variables. If there is no app, the isolate finds your `onAction`
through a saved reference (the reason for `@pragma('vm:entry-point')`) and calls it with a
sender that uses the snapshot described above. Presses are handled one at a time.

## What has been verified

- Every call into `flutter_local_notifications` 22.3.3, `firebase_messaging`
  17.1.0, `firebase_core` and `shared_preferences` was compiled by the Dart analyzer against
  the **real sources** of Flutter stable and those packages (package, tests and example),
  with the `flutter_lints` rules: no errors or warnings.
- Unit tests (channel planning, topic diff/retry, payloads, background config) and widget
  tests with fake plugins (start-up order, cold-start taps, channel changes, token refresh,
  foreground and background messages, images, buttons, cancelling, error recovery,
  no-Firebase mode) pass.
- The example builds as a debug APK with and without a Firebase configuration.
- On a phone (Xiaomi, Android 11): upgrading from an older version, language and behaviour
  changes, images from an asset and from the network, `cancelAll()`, and taps with the app
  open and with its process ended (buttons with the app closed: by sending their intent).
- On the same phone with real FCM messages: data-only messages with image and buttons with
  the app open, in the background and with its process ended; notification messages and
  their taps; moving from one topic to another when the language changes.
- Also with real messages, and a picture that takes 8 seconds to load: the text appears
  first and the picture is added later (app open, process ended); a notification that was
  swiped away, cancelled or replaced meanwhile does not come back.
- Also with real messages: turning an optional topic off stops its messages; after
  `signOut()` the old token is refused (`UNREGISTERED`), the new one works, topics are
  subscribed again and the user's choices are kept. Google Play services refused the
  deletion for a few minutes at first; it was then completed on a later attempt.
- The example's settings page, in English and Arabic, follows the system switch when the
  user turns the app's notifications off and on again.
- Scheduling (Android 11): a single notification appeared 61 seconds after being scheduled
  for a minute later, with the app's process ended, and its tap opened the right page. A
  daily one appeared within 1 second and set itself for the next day. Schedules came back
  after an app update and after "Force stop" and reopening, and moved to a new channel
  version.
- After a restart, with "Autostart" allowed on that phone (MIUI 13), both schedules came back
  without opening the app; the one whose time had passed meanwhile appeared at once. With
  "Autostart" off, they were missing until the app was opened.
- Buttons that do not open the app and replies (same phone, release builds), with the app open
  and with its process ended: the press was saved, scheduled a new reminder or updated the
  notification, and the app stayed closed. A reply whose handler failed could be sent again;
  after one that worked, the notification was gone.
- Without "Autostart", that phone kept the closed app in Android's "rare" group: a second
  reminder within the hour waited until the app was opened.
- **Not verified here:** buttons and replies that do not open the app when they come from an FCM message (only in tests), weekly schedules on a phone (only in tests), scheduling on Android 12 and later, turning off a single channel on a phone (only in tests), the Android 13+ permission dialog and other manufacturers' phones.
  Use the checklist in `SETUP_AR.md` on a real device.
