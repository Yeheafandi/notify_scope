# Sending push messages

**Data-only (recommended)** works in every app state and lets the app pick the channel:

```json
{
  "message": {
    "token": "<device token>",
    "data": { "title": "Order shipped", "body": "#42", "channel": "orders", "route": "order", "id": "42" },
    "android": { "priority": "high" }
  }
}
```

Optional keys (FCM only carries strings, so the buttons are JSON text):

| Key | Value |
|---|---|
| `image` | Address of a picture (http or https, up to 5 MB). Added once it is downloaded |
| `notification_id` | A number you choose, such as `"42"`. The app can remove the notification with `cancel(42)`, and a later message with the same number replaces it |
| `actions` | `"[{\"id\":\"track\",\"label\":\"Track\"}]"`; add `\"dismiss\":false` to keep the notification after the press, `\"opensApp\":false` to call `NotifyScope.onAction` instead of opening the app, or `\"hint\":\"Message\"` for a text field whose text `onAction` receives |

`data.channel` may be the logical id (`orders`) or the effective id.

**Notification messages**: when the app is in the background the *system* shows them, without `data.image` or `data.actions`, on
the channel named in `android.notification.channel_id`; send the **effective** id
(`NotifyScope.of(context).channelId('orders')`, also reported by `onChannelsReady`).

Sending to other users needs a server (for example Cloud Functions). Never ship a
sending credential inside the app.
