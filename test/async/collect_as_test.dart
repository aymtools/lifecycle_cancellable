import 'dart:async';

import 'package:an_lifecycle_cancellable/an_lifecycle_cancellable.dart';
import 'package:cancellable/cancellable.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StreamToolsCollectAsStateExt', () {
    test('collectAsState with initial value', () async {
      final controller = StreamController<int>();
      // 传入非空初始值 0，验证 ValueNotifier 初始值为 0
      final notifier = controller.stream.collectAsState(initial: 0);
      expect(notifier.value, 0);

      // Stream 发射新数据 1，验证 ValueNotifier 自动更新为 1
      controller.add(1);
      await Future.delayed(Duration.zero);
      expect(notifier.value, 1);

      // Stream 发射新数据 2，验证 ValueNotifier 再次更新为 2
      controller.add(2);
      await Future.delayed(Duration.zero);
      expect(notifier.value, 2);

      await controller.close();
    });

    test('collectAsState without initial value requires sync event or throws',
        () async {
      final controller = StreamController<int>();
      // 当未提供初始值且 Stream 尚未同步发射数据时，会触发断言异常
      expect(
        () => controller.stream.collectAsState(),
        throwsA(isA<AssertionError>()),
      );
      await controller.close();
    });

    test('collectAsState with initialAllowNull parameter', () async {
      final controller1 = StreamController<String?>();
      // 当 initial 为 null 且 initialAllowNull 为 false 时，不认可 null 作为初始值，触发断言
      expect(
        () => controller1.stream
            .collectAsState(initial: null, initialAllowNull: false),
        throwsA(isA<AssertionError>()),
      );
      await controller1.close();

      final controller2 = StreamController<String?>();
      // 当 initialAllowNull 为 true 时，允许可空类型将 null 作为初始值
      final notifier = controller2.stream
          .collectAsState(initial: null, initialAllowNull: true);
      expect(notifier.value, isNull);

      // 后续流发出新字符串后，能够正常从 null 状态更新为新数据
      controller2.add('hello');
      await Future.delayed(Duration.zero);
      expect(notifier.value, 'hello');

      await controller2.close();
    });

    test('collectAsState with onError', () async {
      final controller = StreamController<int>();
      // 配置 onError 回调，当发生异常时降级返回默认值 -1
      final notifier = controller.stream.collectAsState(
        initial: 0,
        onError: (error, stack) => -1,
      );

      // 向流中添加异常，验证 onError 生效并更新状态为 -1
      controller.addError(Exception('fail'));
      await Future.delayed(Duration.zero);
      expect(notifier.value, -1);

      await controller.close();
    });

    test('collectAsState with cancellable', () async {
      final controller = StreamController<int>();
      final cancellable = Cancellable();
      final notifier = controller.stream.collectAsState(
        initial: 0,
        cancellable: cancellable,
      );

      // 取消前正常接收流更新
      controller.add(1);
      await Future.delayed(Duration.zero);
      expect(notifier.value, 1);

      // 触发 cancellable 取消
      cancellable.cancel();
      await Future.delayed(Duration.zero);

      // 再次发送数据 2，此时流订阅已取消，ValueNotifier 的值保持为 1 不变
      controller.add(2);
      await Future.delayed(Duration.zero);
      expect(notifier.value, 1);

      await controller.close();
    });
  });

  group('FutureToolsCollectAsStateExt', () {
    test('collectAsState with initial value', () async {
      final completer = Completer<String>();
      // 传入 initial: 'loading'，验证异步完成前的初始状态
      final notifier = completer.future.collectAsState(initial: 'loading');
      expect(notifier.value, 'loading');

      // 异步操作完成，验证状态更新为 'done'
      completer.complete('done');
      await Future.delayed(Duration.zero);
      expect(notifier.value, 'done');
    });

    test('collectAsState with initialAllowNull', () async {
      final completer = Completer<String?>();
      // 显式指定 initialAllowNull: true，允许以 null 作为初始状态
      final notifier = completer.future
          .collectAsState(initial: null, initialAllowNull: true);
      expect(notifier.value, isNull);

      // 异步完成，更新状态为 'result'
      completer.complete('result');
      await Future.delayed(Duration.zero);
      expect(notifier.value, 'result');
    });

    test('collectAsState with onError', () async {
      final completer = Completer<int>();
      // 配置 onError 回调处理 Future 产生的错误
      final notifier = completer.future.collectAsState(
        initial: 0,
        onError: (e, s) => -99,
      );

      // Future 抛出错误，验证 onError 回调的值被写入状态
      completer.completeError(Exception('error'));
      await Future.delayed(Duration.zero);
      expect(notifier.value, -99);
    });

    test('collectAsState with cancellable stops notifications after cancel',
        () async {
      final completer = Completer<int>();
      final cancellable = Cancellable();
      final notifier = completer.future.collectAsState(
        initial: 0,
        cancellable: cancellable,
      );

      // 注册监听器用于检测是否收到更新通知
      int listenerCalls = 0;
      notifier.addListener(() => listenerCalls++);

      expect(notifier.value, 0);

      // 触发取消
      cancellable.cancel();
      await Future.delayed(Duration.zero);

      // Future 在取消后才完成，验证监听器不会收到多余的通知
      completer.complete(100);
      await Future.delayed(Duration.zero);

      expect(listenerCalls, 0);
    });
  });
}
