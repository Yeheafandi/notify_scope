import 'package:flutter/material.dart';
import 'package:notify_scope/notify_scope.dart';

import 'notification_settings_page.dart';

/// Stage 1 (no Firebase needed): channels, local notifications, tap routing.
/// Stage 2 (after Firebase setup): token, topics, push messages.
Future<void> main() async {
  final firebaseReady = await NotifyScope.init();
  runApp(DemoApp(firebaseReady: firebaseReady));
}

class DemoApp extends StatefulWidget {
  const DemoApp({super.key, required this.firebaseReady});

  final bool firebaseReady;

  @override
  State<DemoApp> createState() => _DemoAppState();
}

class _DemoAppState extends State<DemoApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  String _lang = 'en';
  bool _loud = true;
  Map<String, String> _channelIds = const <String, String>{};
  final List<String> _log = <String>[];

  static const Map<String, Map<String, String>> _strings =
      <String, Map<String, String>>{
        'en': {
          'channel': 'Orders',
          'desc': 'Order updates',
          'title': 'Order shipped',
          'track': 'Track',
          'later': 'Later',
          'minute': 'Scheduled a minute ago',
          'daily': 'Your daily reminder',
          'offers': 'Offers',
          'offersDesc': 'Discounts and new products',
        },
        'ar': {
          'channel': 'الطلبات',
          'desc': 'تحديثات الطلبات',
          'title': 'تم شحن طلبك',
          'track': 'تتبّع',
          'later': 'لاحقًا',
          'minute': 'جُدول قبل دقيقة',
          'daily': 'تذكيرك اليومي',
          'offers': 'العروض',
          'offersDesc': 'التخفيضات والمنتجات الجديدة',
        },
      };

  void _addLog(String line) {
    if (!mounted) return;
    setState(() {
      _log.insert(0, line);
      if (_log.length > 8) _log.removeLast();
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = _strings[_lang]!;

    return NotifyScope(
      channels: [
        NotifyChannel(
          'orders',
          name: text['channel']!,
          description: text['desc'],
          importance: _loud ? NotifyImportance.high : NotifyImportance.low,
        ),
      ],
      topics: ['lang_$_lang'],
      optionalTopics: [
        NotifyTopic(
          'offers',
          name: text['offers']!,
          description: text['offersDesc'],
        ),
      ],
      routes: {
        'order': (tap) {
          _addLog(
            'tap -> order ${tap.data['id']} (button: ${tap.actionId}, '
            'cold start: ${tap.fromColdStart})',
          );
          if (tap.actionId == 'later') return;
          _navigatorKey.currentState?.pushNamed(
            '/order',
            arguments: tap.data['id']?.toString(),
          );
        },
      },
      onToken: (token) => _addLog('FCM token received'),
      onChannelsReady: (ids) {
        _channelIds = ids;
        _addLog('channels ready: $ids');
      },
      onError: (error, stack) => _addLog('ERROR: $error'),
      requestPermissionOnStart: true,
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        routes: {
          '/': (_) => _HomePage(
            lang: _lang,
            loud: _loud,
            // Not the local `text`: the navigator keeps this builder.
            text: _strings[_lang]!,
            firebaseReady: widget.firebaseReady,
            channelIds: _channelIds,
            log: _log,
            onLog: _addLog,
            onLang: (value) => setState(() => _lang = value),
            onLoud: (value) => setState(() => _loud = value),
          ),
          '/settings': (_) => Directionality(
            textDirection: _lang == 'ar'
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: NotificationSettingsPage(
              text: _lang == 'ar'
                  ? NotificationSettingsText.arabic
                  : NotificationSettingsText.english,
            ),
          ),
          '/order': (context) => _OrderPage(
            id: ModalRoute.of(context)?.settings.arguments as String?,
          ),
        },
      ),
    );
  }
}

class _HomePage extends StatelessWidget {
  const _HomePage({
    required this.lang,
    required this.loud,
    required this.text,
    required this.firebaseReady,
    required this.channelIds,
    required this.log,
    required this.onLog,
    required this.onLang,
    required this.onLoud,
  });

  final String lang;
  final bool loud;
  final Map<String, String> text;
  final bool firebaseReady;
  final Map<String, String> channelIds;
  final List<String> log;
  final ValueChanged<String> onLog;
  final ValueChanged<String> onLang;
  final ValueChanged<bool> onLoud;

  @override
  Widget build(BuildContext context) {
    final notify = context.notify;
    final title = text['title']!;
    const data = {'route': 'order', 'id': '42'};

    return Directionality(
      textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: const Text('notify_scope demo')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'en', label: Text('English')),
                ButtonSegment(value: 'ar', label: Text('العربية')),
              ],
              selected: {lang},
              onSelectionChanged: (selection) => onLang(selection.first),
            ),
            SwitchListTile(
              title: const Text('Loud channel'),
              subtitle: const Text(
                'changes behaviour -> a new channel version',
              ),
              value: loud,
              onChanged: onLoud,
            ),
            const Divider(),
            Text(
              firebaseReady
                  ? 'Firebase: ready'
                  : 'Firebase: NOT configured (stage 1: local only)',
            ),
            const SizedBox(height: 8),
            Text('Channel ids: $channelIds'),
            const SizedBox(height: 8),
            ValueListenableBuilder(
              valueListenable: notify.enabledListenable,
              builder: (_, enabled, _) =>
                  Text('Notifications allowed: ${enabled ?? '...'}'),
            ),
            const SizedBox(height: 8),
            ValueListenableBuilder(
              valueListenable: notify.tokenListenable,
              builder: (_, token, _) =>
                  SelectableText('FCM token: ${token ?? '(none)'}'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () =>
                  notify.show('orders', title: title, body: '#42', data: data),
              child: const Text('Show local notification'),
            ),
            FilledButton.tonal(
              onPressed: () => notify.show(
                'orders',
                title: title,
                body: '#42',
                data: data,
                image: const NotifyImage.asset('assets/parcel.png'),
                actions: [
                  NotifyAction('track', text['track']!),
                  NotifyAction('later', text['later']!),
                ],
              ),
              child: const Text('Show with image and buttons'),
            ),
            FilledButton.tonal(
              onPressed: () async {
                await notify.schedule(
                  'orders',
                  when: NotifyTime.at(
                    DateTime.now().add(const Duration(minutes: 1)),
                  ),
                  title: title,
                  body: text['minute'],
                  data: data,
                );
                onLog('waiting: ${(await notify.scheduled()).length}');
              },
              child: const Text('Remind me in a minute'),
            ),
            FilledButton.tonal(
              onPressed: () async {
                final time = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.now(),
                );
                if (time == null) return;
                await notify.schedule(
                  'orders',
                  id: 1, // choosing another time replaces the reminder
                  when: NotifyTime.daily(time.hour, time.minute),
                  title: title,
                  body: text['daily'],
                  data: data,
                );
                onLog('waiting: ${(await notify.scheduled()).length}');
              },
              child: const Text('Remind me every day...'),
            ),
            OutlinedButton(
              onPressed: notify.cancelAll,
              child: const Text('Cancel all notifications'),
            ),
            OutlinedButton(
              onPressed: () async => onLog('${await notify.debugCheck()}'),
              child: const Text('Check setup'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pushNamed(context, '/settings'),
              child: const Text('Notification settings page'),
            ),
            OutlinedButton(
              onPressed: () async {
                await notify.signOut();
                onLog('signed out');
              },
              child: const Text('Sign out'),
            ),
            const Divider(),
            const Text('Log (newest first):'),
            for (final line in log) Text('• $line'),
          ],
        ),
      ),
    );
  }
}

class _OrderPage extends StatelessWidget {
  const _OrderPage({required this.id});

  final String? id;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Order')),
    body: Center(child: Text('Order #${id ?? '?'}')),
  );
}
