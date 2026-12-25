package io.github.yeheafandi.notify_scope;

import android.app.Notification;
import android.app.NotificationManager;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.service.notification.StatusBarNotification;
import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;
import java.util.TimeZone;

/** What Dart cannot do itself: the phone's time zone, the app's icon, dismissing, renewing. */
public class NotifyScopePlugin implements FlutterPlugin {
  private static final String REPLIED = "notify_scope.replied";

  private MethodChannel channel;

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    Context context = binding.getApplicationContext();
    channel = new MethodChannel(binding.getBinaryMessenger(), "notify_scope");
    channel.setMethodCallHandler(
        (call, result) -> {
          if (call.method.equals("timeZone")) {
            result.success(TimeZone.getDefault().getID());
          } else if (call.method.equals("appIcon")) {
            int icon = context.getApplicationInfo().icon;
            // For example "com.example.app:mipmap/ic_launcher".
            result.success(icon == 0 ? null : context.getResources().getResourceName(icon));
          } else if (call.method.equals("dismiss")) {
            dismiss(
                context.getSystemService(NotificationManager.class),
                (int) call.arguments,
                () -> result.success(null));
          } else if (call.method.equals("renew")) {
            renew(context.getSystemService(NotificationManager.class), (int) call.arguments, false);
            result.success(null);
          } else {
            result.notImplemented();
          }
        });
  }

  /**
   * Removes a notification that was replied to. While Android shows the reply as being sent, and
   * for half a second after it was typed, it keeps a removed notification in view.
   */
  private static void dismiss(NotificationManager manager, int id, Runnable done) {
    renew(manager, id, true);
    new Handler(Looper.getMainLooper())
        .postDelayed(
            () -> {
              Notification notification = find(manager, id);
              // Without the mark, the app has shown something new with this id meanwhile.
              if (notification != null && notification.extras.getBoolean(REPLIED)) {
                manager.cancel(id);
              }
              done.run();
            },
            600);
  }

  /** Posting it again ends the progress circle Android shows after a reply. */
  private static void renew(NotificationManager manager, int id, boolean replied) {
    Notification notification = find(manager, id);
    if (notification == null) return;
    notification.flags |= Notification.FLAG_ONLY_ALERT_ONCE;
    notification.extras.putBoolean(REPLIED, replied);
    manager.notify(id, notification);
  }

  private static Notification find(NotificationManager manager, int id) {
    for (StatusBarNotification shown : manager.getActiveNotifications()) {
      if (shown.getId() == id && shown.getTag() == null) return shown.getNotification();
    }
    return null;
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    channel.setMethodCallHandler(null);
  }
}
