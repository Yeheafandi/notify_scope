package io.github.yeheafandi.notify_scope;

import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;
import java.util.TimeZone;

/** Tells Dart the name of the phone's time zone, which Dart cannot read itself. */
public class NotifyScopePlugin implements FlutterPlugin {
  private MethodChannel channel;

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    channel = new MethodChannel(binding.getBinaryMessenger(), "notify_scope");
    channel.setMethodCallHandler(
        (call, result) -> {
          if (call.method.equals("timeZone")) {
            result.success(TimeZone.getDefault().getID());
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
