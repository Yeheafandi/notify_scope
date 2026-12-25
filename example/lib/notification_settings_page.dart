import 'package:flutter/material.dart';
import 'package:notify_scope/notify_scope.dart';

/// A notification settings page. Copy it into your app and restyle it freely.
class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key, required this.text});

  final NotificationSettingsText text;

  Future<void> _allow(NotifyScopeController notify) async {
    // Android stops showing the dialog once the user has refused it.
    if (!await notify.requestPermission()) await notify.openSettings();
  }

  @override
  Widget build(BuildContext context) {
    final notify = context.notify;
    return Scaffold(
      appBar: AppBar(title: Text(text.title)),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          notify.settingsListenable,
          notify.enabledListenable,
        ]),
        builder: (context, _) {
          final settings = notify.settingsListenable.value;
          final allowed = notify.enabledListenable.value ?? true;
          return ListView(
            children: [
              if (!allowed)
                ListTile(
                  leading: const Icon(Icons.notifications_off),
                  title: Text(text.blocked),
                  trailing: FilledButton(
                    onPressed: () => _allow(notify),
                    child: Text(text.allow),
                  ),
                ),
              for (final (:topic, :enabled) in settings.topics)
                SwitchListTile(
                  title: Text(topic.name),
                  subtitle: switch (topic.description) {
                    final description? => Text(description),
                    null => null,
                  },
                  value: enabled,
                  onChanged: allowed
                      ? (value) => notify.setTopicEnabled(topic.id, value)
                      : null,
                ),
              const Divider(),
              // Android lets only the user change these, in its own settings.
              for (final (:channel, :enabled) in settings.channels)
                ListTile(
                  title: Text(channel.name),
                  subtitle: Text(allowed && enabled ? text.on : text.off),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: notify.openSettings,
                ),
            ],
          );
        },
      ),
    );
  }
}

class NotificationSettingsText {
  const NotificationSettingsText({
    required this.title,
    required this.blocked,
    required this.allow,
    required this.on,
    required this.off,
  });

  static const english = NotificationSettingsText(
    title: 'Notification settings',
    blocked: 'Notifications are off',
    allow: 'Turn on',
    on: 'On',
    off: 'Off',
  );

  static const arabic = NotificationSettingsText(
    title: 'إعدادات الإشعارات',
    blocked: 'الإشعارات متوقفة',
    allow: 'تشغيل',
    on: 'مفعّلة',
    off: 'متوقفة',
  );

  final String title;
  final String blocked;
  final String allow;
  final String on;
  final String off;
}
