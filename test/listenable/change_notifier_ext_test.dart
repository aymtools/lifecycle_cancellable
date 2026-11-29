import 'package:an_lifecycle_cancellable/an_lifecycle_cancellable.dart';
import 'package:cancellable/cancellable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestChangeNotifier extends ChangeNotifier {
  bool isDisposed = false;

  @override
  void dispose() {
    isDisposed = true;
    super.dispose();
  }
}

void main() {
  group('ChangeNotifierCancellableV2', () {
    test('bindCancellable disposes on cancel', () {
      final notifier = _TestChangeNotifier();
      final cancellable = Cancellable();

      // 将 ChangeNotifier 绑定到 Cancellable
      notifier.bindCancellable(cancellable);
      expect(cancellable.isAvailable, true);
      expect(notifier.isDisposed, false);

      // 当 Cancellable 被取消时，自动触发 notifier.dispose()
      cancellable.cancel();
      expect(cancellable.isAvailable, false);
      // 验证已被正常调用 dispose
      expect(notifier.isDisposed, true);
    });

    test(
        'bindCancellable with already unavailable cancellable disposes immediately',
        () {
      final notifier = _TestChangeNotifier();
      // 创建一个初始已处于取消状态的 Cancellable
      final cancellable = Cancellable.cancelled();

      // 绑定已取消的 Cancellable，应当立刻同步触发 dispose()
      notifier.bindCancellable(cancellable);
      expect(notifier.isDisposed, true);
    });

    test('bindCancellable throws assertion error when binding twice', () {
      final notifier = ValueNotifier<int>(0);
      final c1 = Cancellable();
      final c2 = Cancellable();

      // 第一次绑定成功
      notifier.bindCancellable(c1);

      // 同一个 ChangeNotifier 重复绑定时，断言防重生效，抛出 AssertionError
      expect(
        () => notifier.bindCancellable(c2),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('SingleListenerManager via addListener', () {
    test('single listener callback and cancellable cancellation', () {
      final notifier = ValueNotifier<int>(0);
      final c1 = Cancellable();
      int callCount = 0;

      // 使用 addCSingleListener 注册与 Cancellable 关联的单一监听回调
      notifier.addCSingleListener(c1, () {
        callCount++;
      });

      // 状态变更，回调正常被执行一次
      notifier.value = 1;
      expect(callCount, 1);

      // 当关联的 Cancellable 取消后，该监听器自动被注销
      c1.cancel();
      notifier.value = 2;
      // 验证取消后再次变更值不会再触发回调
      expect(callCount, 1);
    });
  });

  group('ValueNotifierCancellable firstWhereValue', () {
    test('returns immediately if initial value matches', () async {
      final notifier = ValueNotifier<int>(10);
      // 当当前值已经满足匹配条件时，立即以同步 Future 完成并返回当前值
      final result = await notifier.firstWhereValue((v) => v == 10);
      expect(result, 10);
    });

    test('completes when value changes to match condition', () async {
      final notifier = ValueNotifier<int>(0);
      final future = notifier.firstWhereValue((v) => v == 5);

      // 值变更但尚未满足条件，Future 保持挂起
      notifier.value = 3;
      await Future.delayed(Duration.zero);
      expect(notifier.value, 3);

      // 值更新为 5 满足条件，Future 正确完成并返回 5
      notifier.value = 5;
      final result = await future;
      expect(result, 5);
    });

    test(
        'cancels and emits error when cancellable cancelled with emitCancelledException',
        () async {
      final notifier = ValueNotifier<int>(0);
      final cancellable = Cancellable();

      // 配置 emitCancelledException: true，在取消时作为异常完成
      final future = notifier.firstWhereValue(
        (v) => v == 100,
        cancellable: cancellable,
        emitCancelledException: true,
      );

      final expectation =
          expectLater(future, throwsA(isA<CancelledException>()));
      // 外部取消 cancellable
      cancellable.cancel('test cancel');
      await expectation;
    });

    test('completes with error if test predicate throws', () async {
      final notifier = ValueNotifier<int>(0);
      // 当谓词函数在执行时抛出异常
      final future = notifier.firstWhereValue((v) {
        if (v == 1) throw Exception('predicate failed');
        return false;
      });

      final expectation = expectLater(future, throwsException);
      notifier.value = 1;
      // 验证内部捕获该异常并在 Future 中正确抛出
      await expectation;
    });

    test(
        'returns already cancelled error when cancellable is unavailable at entry',
        () async {
      final notifier = ValueNotifier<int>(0);
      final cancellable = Cancellable.cancelled('cancelled beforehand');

      // 传入入参时就已取消的 cancellable，且开启 emitCancelledException
      final future = notifier.firstWhereValue(
        (v) => v == 10,
        cancellable: cancellable,
        emitCancelledException: true,
      );

      // 直接以已取消异常报错完成
      expect(future, throwsA(isA<CancelledException>()));
    });
  });
}
