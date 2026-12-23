import 'package:anlifecycle/anlifecycle.dart';
import 'package:cancellable/cancellable.dart';
import 'package:flutter/widgets.dart';

/// 注册一个 attach 回调，统一封装取消管理、条件过滤与同步异常上报。
///
/// - [contextPrefix]：上报 [FlutterError] 时使用的错误上下文前缀。
/// - [once]：为 `true` 时仅触发一次（命中 [test] 或 [test] 抛异常后自动取消并移除监听）；
///   为 `false` 时持续监听，直到 [cancellable] 被取消，单次 [test] 或 [callback] 抛异常不会中断后续监听。
/// - [callback]：命中条件后执行的回调。其中的同步异常会被捕获并通过 [FlutterError.reportError] 上报；
///   若传入 `async` 函数，其内部异步异常不会被此处的 `try/catch` 捕获。
/// - [add] / [remove]：向目标回调集合注册/移除监听的方法。
/// - [cancellable]：外部取消句柄；若已处于不可用状态则直接跳过注册。
///   当 [once] 为 `false` 且未传 [cancellable] 时，不会创建额外的内部 [Cancellable]。
///   使用独立的 `checkable` 并通过 `cancellable?.onCancel.then(checkable.cancel)` 绑定取消，
///   可避免弱引用产出的 [cancellable] 在等待期间因缺少反向强引用而被提前回收。
/// - [test]：可选的过滤条件；执行前与返回 `true` 后均会检查取消状态，
///   防止在 [test] 执行期间取消 [cancellable] 后仍继续调用 [callback]。
void _registerAttach<TParent, TChild>({
  required String contextPrefix,
  required bool once,
  required void Function(TParent parent, TChild child) callback,
  required void Function(void Function(TParent parent, TChild child) listener)
      add,
  required void Function(void Function(TParent parent, TChild child) listener)
      remove,
  Cancellable? cancellable,
  bool Function(TParent parent, TChild child)? test,
}) {
  if (cancellable?.isUnavailable == true) return;
  final checkable = (once || cancellable != null) ? Cancellable() : null;
  if (checkable != null) {
    cancellable?.onCancel.then(checkable.cancel);
  }
  late void Function(TParent parent, TChild child) check;

  bool isUnavailable() =>
      checkable?.isUnavailable == true || cancellable?.isUnavailable == true;

  void safeRunCallback(TParent parent, TChild child) {
    try {
      callback(parent, child);
    } catch (error, stack) {
      FlutterError.reportError(FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'an_lifecycle_cancellable',
        context: ErrorDescription('$contextPrefix run callback error'),
      ));
    }
  }

  if (test == null) {
    check = (parent, child) {
      if (isUnavailable()) return;
      if (once) checkable!.cancel();
      safeRunCallback(parent, child);
    };
  } else {
    check = (parent, child) {
      if (isUnavailable()) return;
      final bool matched;
      try {
        matched = test(parent, child);
      } catch (error, stack) {
        if (once) checkable!.cancel();
        FlutterError.reportError(FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'an_lifecycle_cancellable',
          context: ErrorDescription('$contextPrefix run test error'),
        ));
        return;
      }
      if (matched) {
        if (isUnavailable()) return;
        if (once) checkable!.cancel();
        safeRunCallback(parent, child);
      }
    };
  }

  add(check);
  checkable?.onCancel.then((_) => remove(check));
}

extension LifecycleCallbacksLauncherExt on LifecycleCallbacks {
  /// 持续监听Owner加入 触发回调，直到 [cancellable] 被取消
  ///
  /// 注意：[callback] 与 [test] 中的同步异常会被捕获并通过 [FlutterError.reportError] 上报；
  /// 若 [callback] 为 async 函数，其异步异常不会被此处的 try/catch 捕获。
  /// 若 [test] 或 [callback] 抛出异常，仅跳过当前这一次事件，后续挂载仍会继续监听。
  void repeatOnOwnerAttach(
    LifecycleOwnerAttachCallback callback, {
    Cancellable? cancellable,
    bool Function(Lifecycle? parent, LifecycleOwner childOwner)? test,
  }) {
    _registerAttach<Lifecycle?, LifecycleOwner>(
      contextPrefix: 'LifecycleCallbacks.repeatOnOwnerAttach',
      once: false,
      callback: callback,
      add: addOwnerAttachCallback,
      remove: removeOwnerAttachCallback,
      cancellable: cancellable,
      test: test,
    );
  }

  /// 等待下一次Owner加入 触发回调
  ///
  /// 注意：[callback] 与 [test] 中的同步异常会被捕获并通过 [FlutterError.reportError] 上报；
  /// 若 [callback] 为 async 函数，其异步异常不会被此处的 try/catch 捕获。
  /// 若 [test] 抛出异常，监听会被自动取消。
  void launchWhenNextOwnerAttach(
    LifecycleOwnerAttachCallback callback, {
    Cancellable? cancellable,
    bool Function(Lifecycle? parent, LifecycleOwner childOwner)? test,
  }) {
    _registerAttach<Lifecycle?, LifecycleOwner>(
      contextPrefix: 'LifecycleCallbacks.launchWhenNextOwnerAttach',
      once: true,
      callback: callback,
      add: addOwnerAttachCallback,
      remove: removeOwnerAttachCallback,
      cancellable: cancellable,
      test: test,
    );
  }

  /// 等待下一次Registry加入 触发回调
  ///
  /// 注意：[callback] 与 [test] 中的同步异常会被捕获并通过 [FlutterError.reportError] 上报；
  /// 若 [callback] 为 async 函数，其异步异常不会被此处的 try/catch 捕获。
  /// 若 [test] 抛出异常，监听会被自动取消。
  void launchWhenNextRegistryAttach(
    LifecycleRegistryAttachCallback callback, {
    Cancellable? cancellable,
    bool Function(Lifecycle parent, ILifecycleRegistry childRegistry)? test,
  }) {
    _registerAttach<Lifecycle, ILifecycleRegistry>(
      contextPrefix: 'LifecycleCallbacks.launchWhenNextRegistryAttach',
      once: true,
      callback: callback,
      add: addRegistryAttachCallback,
      remove: removeRegistryAttachCallback,
      cancellable: cancellable,
      test: test,
    );
  }
}

extension LifecycleOwnerLifecycleCallbackLauncherExt on LifecycleOwner {
  /// 持续监听Owner加入 触发回调，直到 [cancellable] 被取消
  ///
  /// 注意：[callback] 与 [test] 中的同步异常会被捕获并通过 [FlutterError.reportError] 上报；
  /// 若 [callback] 为 async 函数，其异步异常不会被此处的 try/catch 捕获。
  /// 若 [test] 或 [callback] 抛出异常，仅跳过当前这一次事件，后续挂载仍会继续监听。
  void repeatOnLifecycleOwnerAttach(
    LifecycleOwnerAttachCallback callback, {
    Cancellable? cancellable,
    bool Function(Lifecycle? parent, LifecycleOwner childOwner)? test,
  }) {
    if (cancellable?.isUnavailable == true) return;
    assert(currentLifecycleState > LifecycleState.destroyed,
        'Must add after the LifecycleState.destroyed.');
    if (currentLifecycleState == LifecycleState.destroyed) return;
    _registerAttach<Lifecycle?, LifecycleOwner>(
      contextPrefix: 'LifecycleOwner.repeatOnLifecycleOwnerAttach',
      once: false,
      callback: callback,
      add: addOwnerAttachCallback,
      remove: removeOwnerAttachCallback,
      cancellable: cancellable,
      test: test,
    );
  }

  /// 等待下一次Owner加入 触发回调
  ///
  /// 注意：[callback] 与 [test] 中的同步异常会被捕获并通过 [FlutterError.reportError] 上报；
  /// 若 [callback] 为 async 函数，其异步异常不会被此处的 try/catch 捕获。
  /// 若 [test] 抛出异常，监听会被自动取消。
  void launchWhenNextLifecycleOwnerAttach(
    LifecycleOwnerAttachCallback callback, {
    Cancellable? cancellable,
    bool Function(Lifecycle? parent, LifecycleOwner childOwner)? test,
  }) {
    if (cancellable?.isUnavailable == true) return;
    assert(currentLifecycleState > LifecycleState.destroyed,
        'Must add after the LifecycleState.destroyed.');
    if (currentLifecycleState == LifecycleState.destroyed) return;
    _registerAttach<Lifecycle?, LifecycleOwner>(
      contextPrefix: 'LifecycleOwner.launchWhenNextLifecycleOwnerAttach',
      once: true,
      callback: callback,
      add: addOwnerAttachCallback,
      remove: removeOwnerAttachCallback,
      cancellable: cancellable,
      test: test,
    );
  }
}
