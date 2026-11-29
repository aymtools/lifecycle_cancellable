import 'dart:async';

import 'package:an_lifecycle_cancellable/an_lifecycle_cancellable.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StreamDoneTimeoutExt', () {
    test('.timeoutDone()', () {
      final stream = Stream<int>.fromIterable([1, 2, 3]);
      expect(stream.timeoutDone(const Duration(seconds: 1)),
          emitsInOrder([1, 2, 3, emitsDone]));
    });

    test('.timeoutDone() with delay', () async {
      final stream =
          Stream<int>.periodic(const Duration(milliseconds: 500), (x) => x)
              .take(3);
      expect(stream.timeoutDone(const Duration(milliseconds: 800)),
          emitsInOrder([0, emitsDone]));
    });

    test('.timeoutDone() with no events', () async {
      const stream = Stream<int>.empty();
      expect(stream.timeoutDone(const Duration(seconds: 1)), emitsDone);
    });

    test('.timeoutDone() with error', () async {
      final stream = Stream<int>.fromIterable([1, 2, 3]).map((e) {
        if (e == 2) throw Exception('Test error');
        return e;
      });
      expect(
          stream.timeoutDone(const Duration(seconds: 1)),
          emitsInOrder([
            1,
            emitsError(isA<Exception>()),
            emitsDone,
          ]));
    });

    test('.timeoutDone() with never ending stream', () async {
      final stream = Stream<int>.periodic(const Duration(seconds: 1), (x) => x);
      expect(stream.timeoutDone(const Duration(milliseconds: 500)), emitsDone);
    });

    // test('.timeoutDone() with cancel', () async {
    //   final streamController = StreamController<int>();
    //   final stream = streamController.stream.timeoutDone(const Duration(seconds: 1));
    //   final subscription = stream.listen(expectAsync1((event) {
    //     expect(event, 1);
    //   }, count: 1), onDone: expectAsync0(() {}, count: 1));
    //
    //   streamController.add(1);
    //   await Future.delayed(const Duration(milliseconds: 500));
    //    subscription.cancel();
    //    streamController.close();
    // });

    test('.timeoutDone() onTimeout', () {
      final stream = Stream<int>.periodic(const Duration(seconds: 1), (x) => x);
      final steam2 =
          stream.timeoutDone(const Duration(seconds: 1), onTimeout: (sink) {
        sink.add(100);
        sink.close();
      });
      expect(steam2, emitsInOrder([0, 100, emitsDone]));
    });

    test('.timeoutDone() onTimeout error', () {
      final stream = Stream<int>.periodic(const Duration(seconds: 1), (x) => x);
      final steam2 =
          stream.timeoutDone(const Duration(seconds: 1), onTimeout: (sink) {
        sink.addError('error');
      });
      expect(steam2, emitsInOrder([0, emitsError('error'), emitsDone]));
    });
  });

  group('StreamToolsExt', () {
    test('.onData()', () async {
      final stream = Stream<int>.fromIterable([1, 2, 3]);
      final list = <int>[];
      await stream.onData((event) {
        list.add(event);
      }).drain();

      expect(list, [1, 2, 3]);
    });

    test('.onData() with error', () async {
      final stream = Stream<int>.fromIterable([1, 2, 3]).map((e) {
        if (e == 2) throw Exception('Test error');
        return e;
      });
      final list = <int>[];
      final errors = <Object>[];
      await stream.onData((event) {
        list.add(event);
      }).handleError((error) {
        errors.add(error);
      }).drain();

      expect(list, [1, 3]);
      expect(errors.length, 1);
      expect(errors.first, isA<Exception>());
    });

    test('.onData() with cancel', () async {
      final streamController = StreamController<int>();
      final list = <int>[];
      final stream = streamController.stream.onData((event) {
        list.add(event);
      });
      final subscription = stream.listen((_) {});

      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 500));
      subscription.cancel();
      await Future.delayed(const Duration(milliseconds: 500));
      streamController.add(2);
      streamController.close();
      expect(list, [1]);
    });

    test('.repeatLatest()', () async {
      final streamController = StreamController<int>();
      final stream = streamController.stream.repeatLatest();

      final list = <int>[];
      final subscription = stream.listen((event) {
        list.add(event);
      });

      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 500));
      streamController.add(2);
      await Future.delayed(Duration.zero);

      final list2 = <int>[];
      final subscription2 = stream.listen((event) {
        list2.add(event);
      });

      await Future.delayed(const Duration(milliseconds: 500));
      streamController.add(3);
      await Future.delayed(Duration.zero);

      final list3 = <int>[];
      final subscription3 = stream.listen((event) {
        list3.add(event);
      });

      await Future.delayed(const Duration(milliseconds: 500));
      await subscription.cancel();
      await subscription2.cancel();
      await subscription3.cancel();
      streamController.close();

      expect(list, [1, 2, 3]);
      expect(list2, [2, 3]);
      expect(list3, [3]);
    });
    test('.repeatLatest() and err', () async {
      final streamController = StreamController<int>.broadcast();
      final stream = streamController.stream.repeatLatest();

      final list = <Object>[];
      final subscription = stream.listen((event) => list.add(event),
          onError: (error) => list.add(error));
      streamController.add(1);
      await Future.delayed(Duration.zero);
      streamController.addError('error1');
      await Future.delayed(Duration.zero);
      streamController.add(2);
      await Future.delayed(Duration.zero);
      streamController.addError('error2');
      await Future.delayed(Duration.zero);
      subscription.cancel();

      final list2 = <Object>[];
      final subscription2 =
          stream.listen((event) => list2.add(event), onError: list2.add);

      subscription2.cancel();
      streamController.close();

      expect(list, [1, 'error1', 2, 'error2']);
      expect(list2, []);
    });

    test('.repeatLatest() with no events', () async {
      final streamController = StreamController<int>();
      final stream = streamController.stream.repeatLatest();

      final list = <int>[];
      final subscription = stream.listen((event) {
        list.add(event);
      });

      await Future.delayed(const Duration(milliseconds: 500));

      final list2 = <int>[];
      final subscription2 = stream.listen((event) {
        list2.add(event);
      });

      await Future.delayed(const Duration(milliseconds: 500));

      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();

      expect(list, []);
      expect(list2, []);
    });

    test('.repeatLatest() with broadcast', () async {
      final streamController = StreamController<int>.broadcast();
      final stream = streamController.stream.repeatLatest();

      final list = <int>[];
      final subscription = stream.listen((event) => list.add(event));

      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 500));
      streamController.add(2);
      await Future.delayed(Duration.zero);
      final list2 = <int>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(const Duration(milliseconds: 500));
      streamController.add(3);
      await Future.delayed(Duration.zero);

      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();

      expect(list, [1, 2, 3]);
      expect(list2, [2, 3]);
    });

    test('.repeatLatest() with broadcast and no events', () async {
      final streamController = StreamController<int>.broadcast();
      final stream = streamController.stream.repeatLatest();

      final list = <int>[];
      final subscription = stream.listen((event) => list.add(event));

      await Future.delayed(const Duration(milliseconds: 500));
      final list2 = <int>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(const Duration(milliseconds: 500));

      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();

      expect(list, []);
      expect(list2, []);
    });

    test('.repeatLatest() has repeatTimeout', () async {
      final streamController = StreamController<int>();
      final stream = streamController.stream
          .repeatLatest(repeatTimeout: const Duration(milliseconds: 100));
      final list = <int>[];
      final subscription = stream.listen((event) => list.add(event));
      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 50));
      streamController.add(2);
      await Future.delayed(const Duration(milliseconds: 150));
      final list2 = <int>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(const Duration(milliseconds: 50));
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, 2, 3]);
      expect(list2, [3]);
    });

    test('.repeatLatest() has repeatTimeout, onTimeout', () async {
      final streamController = StreamController<int>.broadcast();
      final stream = streamController.stream.repeatLatest(
          repeatTimeout: const Duration(milliseconds: 100), onTimeout: 100);
      final list = <int>[];
      final subscription = stream.listen((event) => list.add(event));
      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 50));
      streamController.add(2);
      await Future.delayed(const Duration(milliseconds: 150));
      final list2 = <int>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(const Duration(milliseconds: 50));
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, 2, 3]);
      expect(list2, [100, 3]);
    });

    test('.repeatLatest() has repeatTimeout, onRepeatTimeout', () async {
      final streamController = StreamController<int>.broadcast();
      final stream = streamController.stream.repeatLatest(
          repeatTimeout: const Duration(milliseconds: 100),
          onRepeatTimeout: () => 100);
      final list = <int>[];
      final subscription = stream.listen((event) => list.add(event));
      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 50));
      streamController.add(2);
      await Future.delayed(const Duration(milliseconds: 150));
      final list2 = <int>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(const Duration(milliseconds: 50));
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, 2, 3]);
      expect(list2, [100, 3]);
    });

    test('.repeatLatest() has repeatError=false', () async {
      final streamController = StreamController<int>.broadcast();
      final stream = streamController.stream.repeatLatest(repeatError: false);

      final list = <Object>[];
      final subscription = stream.listen((event) => list.add(event),
          onError: (error) => list.add(error));
      streamController.add(1);
      await Future.delayed(Duration.zero);
      streamController.addError('error1');
      await Future.delayed(Duration.zero);
      final list2 = <Object>[];
      final subscription2 = stream.listen((event) => list2.add(event),
          onError: (error) => list2.add(error));

      streamController.add(2);
      await Future.delayed(Duration.zero);
      streamController.addError('error2');
      await Future.delayed(Duration.zero);
      subscription.cancel();
      subscription2.cancel();
      streamController.close();

      expect(list, [1, 'error1', 2, 'error2']);
      expect(list2, [1, 2, 'error2']);
    });

    test('.repeatLatest() has repeatError=true', () async {
      final streamController = StreamController<int>.broadcast();
      final stream = streamController.stream.repeatLatest(repeatError: true);

      final list = <Object>[];
      final subscription = stream.listen((event) => list.add(event),
          onError: (error) => list.add(error));
      streamController.add(1);
      await Future.delayed(Duration.zero);
      streamController.addError('error1');
      await Future.delayed(Duration.zero);
      final list2 = <Object>[];
      final subscription2 = stream.listen((event) => list2.add(event),
          onError: (error) => list2.add(error));

      streamController.add(2);
      await Future.delayed(Duration.zero);
      streamController.addError('error2');
      await Future.delayed(Duration.zero);
      subscription.cancel();
      subscription2.cancel();
      streamController.close();

      expect(list, [1, 'error1', 2, 'error2']);
      expect(list2, ['error1', 2, 'error2']);
    });

    test('.repeatLatest() has repeatError=true repeatTimeout', () async {
      final streamController = StreamController<int>();
      final stream = streamController.stream.repeatLatest(
          repeatTimeout: const Duration(milliseconds: 100), repeatError: true);
      final list = <Object>[];
      final subscription = stream.listen(list.add, onError: list.add);
      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 50));
      streamController.addError('error1');
      await Future.delayed(const Duration(milliseconds: 150));
      final list2 = <int>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(const Duration(milliseconds: 50));
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, 'error1', 3]);
      expect(list2, [3], reason: 'timeOut error=null');
    });

    test('.repeatLatest() nullable', () async {
      final streamController = StreamController<int?>();
      final stream = streamController.stream.repeatLatest();
      final list = <int?>[];
      final subscription = stream.listen(list.add);
      streamController.add(1);
      await Future.delayed(Duration.zero);
      streamController.add(null);
      await Future.delayed(Duration.zero);
      final list2 = <int?>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(Duration.zero);
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, null, 3]);
      expect(list2, [null, 3]);
    });

    test('.repeatLatest() nullable has repeatTimeout', () async {
      final streamController = StreamController<int?>();
      final stream = streamController.stream
          .repeatLatest(repeatTimeout: Duration(milliseconds: 100));
      final list = <int?>[];
      final subscription = stream.listen(list.add);
      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 50));
      streamController.add(null);
      await Future.delayed(const Duration(milliseconds: 150));
      final list2 = <int?>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(Duration.zero);
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, null, 3]);
      expect(list2, [3]);
    });

    test('.repeatLatest() nullable has repeatTimeout onTimeout', () async {
      final streamController = StreamController<int?>();
      final stream = streamController.stream.repeatLatest(
          repeatTimeout: Duration(milliseconds: 100), onTimeout: 0);
      final list = <int?>[];
      final subscription = stream.listen(list.add);
      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 50));
      streamController.add(null);
      await Future.delayed(const Duration(milliseconds: 150));
      final list2 = <int?>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(Duration.zero);
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, null, 3]);
      expect(list2, [0, 3]);
    });

    test('.repeatLatest() nullable has repeatTimeout onRepeatTimeout',
        () async {
      final streamController = StreamController<int?>();
      final stream = streamController.stream.repeatLatest(
          repeatTimeout: Duration(milliseconds: 100), onRepeatTimeout: () => 0);
      final list = <int?>[];
      final subscription = stream.listen(list.add);
      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 50));
      streamController.add(null);
      await Future.delayed(const Duration(milliseconds: 150));
      final list2 = <int?>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(Duration.zero);
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, null, 3]);
      expect(list2, [0, 3]);
    });

    test('.repeatLatest() nullable has repeatTimeout onRepeatTimeout',
        () async {
      final streamController = StreamController<int?>();
      final stream = streamController.stream.repeatLatest(
          repeatTimeout: Duration(milliseconds: 100),
          onRepeatTimeout: () => null);
      final list = <int?>[];
      final subscription = stream.listen(list.add);
      streamController.add(1);
      await Future.delayed(const Duration(milliseconds: 50));
      streamController.add(2);
      await Future.delayed(const Duration(milliseconds: 150));
      final list2 = <int?>[];
      final subscription2 = stream.listen((event) => list2.add(event));
      await Future.delayed(Duration.zero);
      streamController.add(3);
      await Future.delayed(Duration.zero);
      await subscription.cancel();
      await subscription2.cancel();
      streamController.close();
      expect(list, [1, 2, 3]);
      expect(list2, [null, 3]);
    });

    test('.repeatLatest() with lazyListen=false starts listening immediately',
        () async {
      final streamController = StreamController<int>.broadcast();
      // 配置 lazyListen: false，非延迟监听模式
      final stream = streamController.stream.repeatLatest(lazyListen: false);

      // 在任何订阅者监听 stream 之前向广播流发射事件
      streamController.add(99);
      await Future.delayed(Duration.zero);

      // 后续开始监听，由于已提前订阅源流并缓存了最新值，能立即收到 99
      final list = <int>[];
      final subscription = stream.listen(list.add);
      await Future.delayed(Duration.zero);

      await subscription.cancel();
      await streamController.close();

      expect(list, [99]);
    });

    test('.repeatLatest() with lazyListen=true (default) ignores prior events',
        () async {
      final streamController = StreamController<int>.broadcast();
      // 默认 lazyListen: true，延迟监听模式
      final stream = streamController.stream.repeatLatest(lazyListen: true);

      // 在没有订阅者时发射事件，将被丢弃不会被缓存
      streamController.add(99);
      await Future.delayed(Duration.zero);

      final list = <int>[];
      final subscription = stream.listen(list.add);
      await Future.delayed(Duration.zero);

      // 订阅之后发射的事件正常被接收
      streamController.add(100);
      await Future.delayed(Duration.zero);

      await subscription.cancel();
      await streamController.close();

      // 验证未监听到订阅前发射的 99，仅收到订阅后的 100
      expect(list, [100]);
    });
  });
}
