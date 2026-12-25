import 'package:flutter_test/flutter_test.dart';
import 'package:notify_scope/src/channel_reconciler.dart';
import 'package:notify_scope/src/notify_channel.dart';

NotifyChannel _orders(NotifyImportance importance, {String name = 'Orders'}) =>
    NotifyChannel('orders', name: name, importance: importance);

Map<String, ChannelRecord> _recordsOf(List<ChannelPlanItem> plan) => {
  for (final item in plan) item.channel.id: item.record,
};

void main() {
  group('planChannels', () {
    test('first run: effective id equals the logical id (version 1)', () {
      final plan = planChannels(
        declared: [_orders(NotifyImportance.high)],
        records: const <String, ChannelRecord>{},
      );
      expect(plan.single.effectiveId, 'orders');
      expect(plan.single.record.version, 1);
      expect(plan.single.replacedEffectiveId, isNull);
    });

    test('a new name or description keeps the same channel', () {
      var plan = planChannels(
        declared: [_orders(NotifyImportance.high, name: 'Orders')],
        records: const <String, ChannelRecord>{},
      );
      plan = planChannels(
        declared: [_orders(NotifyImportance.high, name: 'الطلبات')],
        records: _recordsOf(plan),
      );
      expect(plan.single.effectiveId, 'orders');
      expect(plan.single.replacedEffectiveId, isNull);
      expect(plan.single.channel.name, 'الطلبات');
    });

    test(
      'a behaviour change creates the next version and remembers the old id',
      () {
        var plan = planChannels(
          declared: [_orders(NotifyImportance.high)],
          records: const <String, ChannelRecord>{},
        );
        plan = planChannels(
          declared: [_orders(NotifyImportance.low)],
          records: _recordsOf(plan),
        );
        expect(plan.single.effectiveId, 'orders_v2');
        expect(plan.single.replacedEffectiveId, 'orders');

        plan = planChannels(
          declared: [_orders(NotifyImportance.high)],
          records: _recordsOf(plan),
        );
        expect(plan.single.effectiveId, 'orders_v3');
        expect(plan.single.replacedEffectiveId, 'orders_v2');
      },
    );

    test('channels are planned independently', () {
      final plan = planChannels(
        declared: const [
          NotifyChannel('orders', name: 'Orders'),
          NotifyChannel(
            'promos',
            name: 'Promos',
            importance: NotifyImportance.low,
          ),
        ],
        records: const <String, ChannelRecord>{},
      );
      expect(plan.map((item) => item.effectiveId), ['orders', 'promos']);
    });
  });

  group('fingerprint', () {
    test('ignores name and description, includes behaviour', () {
      const a = NotifyChannel('x', name: 'A', description: 'one');
      const b = NotifyChannel('x', name: 'B', description: 'two');
      const c = NotifyChannel('x', name: 'A', playSound: false);
      expect(a.fingerprint, b.fingerprint);
      expect(a.fingerprint, isNot(c.fingerprint));
    });
  });

  group('records encoding', () {
    test('round-trips', () {
      final records = <String, ChannelRecord>{
        'orders': const ChannelRecord(
          effectiveId: 'orders_v2',
          fingerprint: 'high|true||true|true',
          version: 2,
        ),
      };
      final decoded = decodeRecords(encodeRecords(records));
      expect(decoded['orders']!.effectiveId, 'orders_v2');
      expect(decoded['orders']!.version, 2);
    });

    test('records written by 0.2.0 (no "active") count as active', () {
      final decoded = decodeRecords(
        '{"promos":{"effectiveId":"promos","fingerprint":"f","version":1}}',
      );
      expect(decoded['promos']!.active, isTrue);
      expect(
        removedChannels(
          declared: [_orders(NotifyImportance.high)],
          records: decoded,
        ),
        ['promos'],
      );
      final inactive = decodeRecords(
        encodeRecords({'promos': decoded['promos']!.withActive(false)}),
      );
      expect(inactive['promos']!.active, isFalse);
    });

    test('unreadable input yields an empty map', () {
      expect(decodeRecords(null), isEmpty);
      expect(decodeRecords(''), isEmpty);
      expect(decodeRecords('not json'), isEmpty);
      expect(decodeRecords('[1,2,3]'), isEmpty);
    });
  });

  group('validation', () {
    test('rejects bad ids', () {
      expect(
        () => const NotifyChannel('has space', name: 'x').validate(),
        throwsArgumentError,
      );
      expect(
        () => const NotifyChannel('orders_v2', name: 'x').validate(),
        throwsArgumentError,
      );
      expect(
        () => const NotifyChannel('ok', name: ' ').validate(),
        throwsArgumentError,
      );
    });

    test('rejects empty and duplicate declarations', () {
      expect(() => NotifyChannel.validateAll(const []), throwsArgumentError);
      expect(
        () => NotifyChannel.validateAll(const [
          NotifyChannel('a', name: 'A'),
          NotifyChannel('a', name: 'B'),
        ]),
        throwsArgumentError,
      );
    });
  });
}
