import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notify_scope/notify_scope.dart';

void main() {
  testWidgets('builds its child and exposes a controller (non-Android no-op)', (
    tester,
  ) async {
    // flutter_test defaults to Android; the widget would then try to reach the
    // real plugins. Pretend to be iOS so we only exercise the widget shell.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: NotifyScope(
            channels: [NotifyChannel('orders', name: 'Orders')],
            child: Text('hello'),
          ),
        ),
      );

      expect(find.text('hello'), findsOneWidget);

      final controller = NotifyScope.of(tester.element(find.text('hello')));
      expect(controller.channelId('orders'), 'orders');
      expect(await controller.areNotificationsEnabled(), isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
