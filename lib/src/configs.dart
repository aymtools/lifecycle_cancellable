/// A当前工程中需要的旧版本兼容性配置中心
class AnLifecycleCancellableSupports {
  AnLifecycleCancellableSupports._();

  /// 是否允许 initial 为 null
  static final CollectAsStateExtSupport collectAsStateExt =
      CollectAsStateExtSupport._();

  static final StreamToolsExtSupport streamToolsExt = StreamToolsExtSupport._();

  static final StreamLifecycleExtSupport streamLifecycleExt =
      StreamLifecycleExtSupport._();

  static final LifecycleObserverRegistryCancellableExtSupport
      lifecycleObserverRegistryCancellableExt =
      LifecycleObserverRegistryCancellableExtSupport._();
}

class CollectAsStateExtSupport {
  CollectAsStateExtSupport._();

  bool initialAllowNull = false;
}

class StreamToolsExtSupport {
  StreamToolsExtSupport._();

  final StreamToolsExtSupportRepeatLatest repeatLatest =
      StreamToolsExtSupportRepeatLatest._();
}

class StreamToolsExtSupportRepeatLatest {
  StreamToolsExtSupportRepeatLatest._();

  bool lazyListen = true;
}

class StreamLifecycleExtSupport {
  StreamLifecycleExtSupport._();

  final StreamLifecycleExtSupportBindLifecycle bindLifecycle =
      StreamLifecycleExtSupportBindLifecycle._();
}

class StreamLifecycleExtSupportBindLifecycle {
  StreamLifecycleExtSupportBindLifecycle._();

  bool closeWhenCancel = false;
}

class LifecycleObserverRegistryCancellableExtSupport {
  LifecycleObserverRegistryCancellableExtSupport._();

  final LifecycleObserverRegistryCancellableExtSupportMakeLiveCancellable
      makeLiveCancellable =
      LifecycleObserverRegistryCancellableExtSupportMakeLiveCancellable._();
}

class LifecycleObserverRegistryCancellableExtSupportMakeLiveCancellable {
  LifecycleObserverRegistryCancellableExtSupportMakeLiveCancellable._();

  bool weakRef = false;
}
