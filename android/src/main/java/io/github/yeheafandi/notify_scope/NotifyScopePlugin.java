package io.github.yeheafandi.notify_scope;

import android.content.Context;
import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;
import java.util.TimeZone;

/** Tells Dart what it cannot read itself: the phone's time zone and the app's icon. */
public class NotifyScopePlugin implements FlutterPlugin {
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
          } else {
            result.notImplemented();
          }
        });
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    channel.setMethodCallHandler(null);
  }
}
