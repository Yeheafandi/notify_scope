import 'package:flutter_test/flutter_test.dart';
import 'package:notify_scope/src/background_config.dart';
import 'package:notify_scope/src/channel_reconciler.dart';
import 'package:notify_scope/src/notify_channel.dart';
import 'package:notify_scope/src/payload.dart';
import 'package:notify_scope/src/store.dart';

void main() {
  group('payload', () {
    test('round-trips a map', () {
      final decoded = decodePayload(
        encodePayload({'route': 'order', 'id': 42}),
      );
      expect(decoded['route'], 'order');
      expect(decoded['id'], 42);
    });

    test('bad input yields an empty map', () {
      expect(decodePayload(null), isEmpty);
      expect(decodePayload(''), isEmpty);
      expect(decodePayload('oops'), isEmpty);
      expect(decodePayload('[1]'), isEmpty);
    });

    test('notification ids fit in 32 bits', () {
      final id = nextNotificationId();
      expect(id, inInclusiveRange(0, 0x7fffffff));
    });

    test('notification ids created together are all different', () {
      final ids = List<int>.generate(100, (_) => nextNotificationId());
      expect(ids.toSet(), hasLength(100));
    });
  });

  group('BackgroundConfig', () {
    const config = BackgroundConfig(
      defaultChannel: 'orders',
      smallIcon: '@mipmap/ic_launcher',
      channels: {
        'orders': ChannelTarget(
          effectiveId: 'orders_v2',
          name: 'الطلبات',
          importance: NotifyImportance.low,
        ),
        'promos': ChannelTarget(
          effectiveId: 'promos',
          name: 'Promos',
          importance: NotifyImportance.normal,
        ),
      },
    );

    test(
      'resolves by logical id, by effective id, and falls back to default',
      () {
        expect(config.resolve('promos')!.effectiveId, 'promos');
        expect(config.resolve('orders_v2')!.name, 'الطلبات');
        expect(config.resolve(null)!.effectiveId, 'orders_v2');
        expect(config.resolve('unknown')!.effectiveId, 'orders_v2');
      },
    );

    test('survives a save / load cycle through the store', () async {
      final store = MemoryNotifyStore();
      await config.save(store);
      final loaded = await BackgroundConfig.load(store);
      expect(loaded, isNotNull);
      expect(loaded!.defaultChannel, 'orders');
      expect(loaded.channels['orders']!.importance, NotifyImportance.low);
      expect(loaded.channels['orders']!.name, 'الطلبات');
    });

    test('load returns null for missing or corrupt data', () async {
      final store = MemoryNotifyStore();
      expect(await BackgroundConfig.load(store), isNull);
      store.values[NotifyKeys.backgroundConfig] = '{bad json';
      expect(await BackgroundConfig.load(store), isNull);
    });
  });
}
