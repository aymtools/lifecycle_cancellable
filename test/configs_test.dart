import 'dart:async';

import 'package:an_lifecycle_cancellable/an_lifecycle_cancellable.dart';
import 'package:anlifecycle/anlifecycle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AnLifecycleCancellableSupports defaults', () {
    test('check default config values', () {
      // 验证 AnLifecycleCancellableSupports 各项配置的默认兼容值
      // 1. collectAsState 默认不允许 initial 为 null
      expect(
        AnLifecycleCancellableSupports.collectAsStateExt.initialAllowNull,
        false,
      );
      // 2. repeatLatest 默认采用延迟订阅 (lazyListen = true)
      expect(
        AnLifecycleCancellableSupports.streamToolsExt.repeatLatest.lazyListen,
        true,
      );
      // 3. bindLifecycle 当生命周期取消时默认不关闭 Stream (closeWhenCancel = false)
      expect(
        AnLifecycleCancellableSupports
            .streamLifecycleExt.bindLifecycle.closeWhenCancel,
        false,
      );
      // 4. makeLiveCancellable 默认保持强引用 (weakRef = false)
      expect(
        AnLifecycleCancellableSupports.lifecycleObserverRegistryCancellableExt
            .makeLiveCancellable.weakRef,
        false,
      );
    });
  });

  group('AnLifecycleCancellableSupports functional tests', () {
    tearDown(() {
      // 每个测试执行完毕后，重置所有全局兼容性配置回默认值，避免影响其他测试用例
      AnLifecycleCancellableSupports.collectAsStateExt.initialAllowNull = false;
      AnLifecycleCancellableSupports.streamToolsExt.repeatLatest.lazyListen =
          true;
      AnLifecycleCancellableSupports
          .streamLifecycleExt.bindLifecycle.closeWhenCancel = false;
      AnLifecycleCancellableSupports.lifecycleObserverRegistryCancellableExt
          .makeLiveCancellable.weakRef = false;
    });

    test('collectAsStateExt.initialAllowNull config controls initial null', () {
      final controller1 = StreamController<String?>();
      // 默认配置 initialAllowNull 为 false 时，传入 initial: null 会被忽略，
      // 由于流未同步发出数据，会触发断言抛出 AssertionError
      AnLifecycleCancellableSupports.collectAsStateExt.initialAllowNull = false;
      expect(
        () => controller1.stream.collectAsState(initial: null),
        throwsA(isA<AssertionError>()),
      );
      controller1.close();

      final controller2 = StreamController<String?>();
      // 当全局开启 initialAllowNull = true 时，允许将 null 作为合法的初始值，
      // 成功构建初始值为 null 的 ValueNotifier<String?>
      AnLifecycleCancellableSupports.collectAsStateExt.initialAllowNull = true;
      final notifier2 = controller2.stream.collectAsState(initial: null);
      expect(notifier2.value, isNull);
      controller2.close();
    });

    test('streamToolsExt.repeatLatest.lazyListen config controls lazy listening',
        () async {
      // 设置全局默认 lazyListen 为 false（非延迟订阅模式）
      AnLifecycleCancellableSupports.streamToolsExt.repeatLatest.lazyListen =
          false;

      final controller = StreamController<int>.broadcast();
      final stream = controller.stream.repeatLatest();

      // 在没有任何订阅者监听 repeatLatest 返回的 stream 之前，向源广播流发送数据
      controller.add(42);
      await Future.delayed(Duration.zero);

      // 随后开始订阅；因为 lazyListen=false 会立即订阅源流，42 已经被提前缓存并能立即回放
      int? received;
      final sub = stream.listen((event) {
        received = event;
      });
      await Future.delayed(Duration.zero);

      // 验证后加入的订阅者能够成功接收到之前缓存的最后一次事件
      expect(received, 42);
      await sub.cancel();
      await controller.close();
    });

    test(
        'streamLifecycleExt.bindLifecycle.closeWhenCancel config controls close on cancel',
        () async {
      // 设置全局默认 closeWhenCancel 为 true
      AnLifecycleCancellableSupports
          .streamLifecycleExt.bindLifecycle.closeWhenCancel = true;

      final owner = LifecycleOwnerMock();
      owner.lifecycleRegistry.handleLifecycleEvent(LifecycleEvent.create);

      final controller = StreamController<int>();
      final stream = controller.stream.bindLifecycle(owner);

      bool isDone = false;
      final sub = stream.listen((_) {}, onDone: () {
        isDone = true;
      });

      // 模拟生命周期进入 destroyed 状态，触发取消
      owner.lifecycleRegistry.handleLifecycleEvent(LifecycleEvent.destroy);
      await Future.delayed(Duration.zero);

      // 全局配置生效，生命周期销毁时 Stream 触发 onDone 完成流关闭
      expect(isDone, true);
      await sub.cancel();
      await controller.close();
    });

    test(
        'lifecycleObserverRegistryCancellableExt.makeLiveCancellable.weakRef config',
        () {
      // 设置全局 weakRef 为 true
      AnLifecycleCancellableSupports.lifecycleObserverRegistryCancellableExt
          .makeLiveCancellable.weakRef = true;

      final owner = LifecycleOwnerMock();
      owner.lifecycleRegistry.handleLifecycleEvent(LifecycleEvent.create);

      // 创建绑定到生命周期的 Cancellable
      final liveCancellable = owner.makeLiveCancellable();
      expect(liveCancellable.isAvailable, true);

      // 当生命周期销毁时，Cancellable 正确进入不可用状态
      owner.lifecycleRegistry.handleLifecycleEvent(LifecycleEvent.destroy);
      expect(liveCancellable.isAvailable, false);
    });
  });
}
