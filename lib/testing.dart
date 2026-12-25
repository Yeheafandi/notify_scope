/// Test your app's notifications without a device, plugins or Firebase.
///
/// ```dart
/// late NotifyScopeTester notifications;
/// setUp(() => notifications = NotifyScopeTester.install());
/// tearDown(() => notifications.uninstall());
///
/// testWidgets('buying shows a notification that opens the order', (t) async {
///   await t.pumpWidget(const MyApp());
///   await t.tap(find.text('Buy'));
///   await t.pumpAndSettle();
///   expect(notifications.shown.single.title, 'Order placed');
///
///   notifications.tap(notifications.shown.single);
///   await t.pumpAndSettle();
///   expect(find.byType(OrderPage), findsOneWidget);
/// });
/// ```
library;

export 'src/notify_scope_tester.dart' show NotifyScopeTester, ShownNotification;
