import 'package:flutter_test/flutter_test.dart';
import 'package:notify_scope/src/store.dart';
import 'package:notify_scope/src/topic_sync.dart';

class _FakeBackend implements TopicBackend {
  _FakeBackend({this.subscribeFailures = 0});

  final List<String> calls = <String>[];
  int subscribeFailures;

  @override
  Future<void> subscribe(String topic) async {
    calls.add('+$topic');
    if (subscribeFailures > 0) {
      subscribeFailures--;
      throw Exception('429 too many requests');
    }
  }

  @override
  Future<void> unsubscribe(String topic) async {
    calls.add('-$topic');
  }
}

void main() {
  group('diffTopics / validateTopics', () {
    test('computes the difference', () {
      final diff = diffTopics(desired: {'a', 'b'}, applied: {'b', 'c'});
      expect(diff.toSubscribe, {'a'});
      expect(diff.toUnsubscribe, {'c'});
    });

    test('rejects invalid names and too many topics', () {
      expect(() => validateTopics(['ok-name_1.2~3%']), returnsNormally);
      expect(() => validateTopics(['has space']), throwsArgumentError);
      expect(() => validateTopics(['a/b']), throwsArgumentError);
      expect(
        () => validateTopics(
          List<String>.generate(kMaxTopicsPerInstance + 1, (i) => 't$i'),
        ),
        throwsArgumentError,
      );
    });
  });

  group('TopicSynchronizer', () {
    test('applies only the difference and persists it', () async {
      final backend = _FakeBackend();
      final store = MemoryNotifyStore();
      final sync = TopicSynchronizer(
        backend: backend,
        store: store,
        delay: (_) async {},
      );

      await sync.sync({'lang_ar', 'country_sy'});
      expect(backend.calls, containsAll(['+lang_ar', '+country_sy']));

      backend.calls.clear();
      await sync.sync({'lang_ar', 'country_sy'});
      expect(backend.calls, isEmpty, reason: 'nothing changed, nothing sent');

      await sync.sync({'lang_en', 'country_sy'});
      expect(backend.calls, ['-lang_ar', '+lang_en']);
    });

    test('another token subscribes everything again', () async {
      final backend = _FakeBackend();
      final store = MemoryNotifyStore();
      final sync = TopicSynchronizer(backend: backend, store: store);

      await sync.sync({'a', 'b'}, token: 'one');
      backend.calls.clear();
      await sync.sync({'a', 'b'}, token: 'one');
      expect(backend.calls, isEmpty);
      await sync.sync({'a', 'b'});
      expect(backend.calls, isEmpty, reason: 'unknown token: trust the store');

      await sync.sync({'a', 'c'}, token: 'two');
      expect(backend.calls, ['-b', '+a', '+c']);
      expect(store.values.values, isNot(contains('two')));
    });

    test('retries with exponential back-off', () async {
      final backend = _FakeBackend(subscribeFailures: 2);
      final delays = <Duration>[];
      final sync = TopicSynchronizer(
        backend: backend,
        store: MemoryNotifyStore(),
        delay: (d) async => delays.add(d),
      );

      final result = await sync.sync({'news'});
      expect(result.failed, isEmpty);
      expect(result.subscribed, {'news'});
      expect(delays, [const Duration(seconds: 1), const Duration(seconds: 2)]);
    });

    test('a topic that keeps failing is not recorded as applied', () async {
      final backend = _FakeBackend(subscribeFailures: 100);
      final store = MemoryNotifyStore();
      final sync = TopicSynchronizer(
        backend: backend,
        store: store,
        maxAttempts: 2,
        delay: (_) async {},
      );

      final first = await sync.sync({'news'});
      expect(first.failed, {'news'});

      backend
        ..subscribeFailures = 0
        ..calls.clear();
      final second = await sync.sync({'news'});
      expect(second.subscribed, {'news'});
      expect(backend.calls, ['+news'], reason: 'retried on the next sync');
    });
  });
}
