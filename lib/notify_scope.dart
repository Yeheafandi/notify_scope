/// One widget that manages Android notifications (channels, FCM topics and tap
/// routing) and re-applies runtime values such as language or preferences.
library;

export 'src/background_handler.dart' show notifyScopeBackgroundHandler;
export 'src/notify_action.dart' show NotifyAction;
export 'src/notify_channel.dart' show NotifyChannel, NotifyImportance;
export 'src/notify_image.dart' show NotifyImage;
export 'src/notify_report.dart' show NotifyReport;
export 'src/notify_scope_widget.dart'
    show
        NotifyRouteHandler,
        NotifyScope,
        NotifyScopeContext,
        NotifyScopeController;
export 'src/notify_sender.dart' show NotifyActionHandler, NotifySender;
export 'src/notify_settings.dart' show NotifySettings, NotifyTopic;
export 'src/notify_tap.dart' show NotifyTap, NotifyTapSource;
export 'src/scheduled_notification.dart' show NotifyTime, ScheduledNotification;
