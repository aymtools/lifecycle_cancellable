import 'package:an_lifecycle_cancellable/an_lifecycle_cancellable.dart';
import 'package:anlifecycle/anlifecycle.dart';
import 'package:cancellable/cancellable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestRegistryWidget extends StatefulWidget {
  const _TestRegistryWidget({super.key});

  @override
  State<_TestRegistryWidget> createState() => _TestRegistryWidgetState();
}

class _TestRegistryWidgetState extends State<_TestRegistryWidget>
    with LifecycleRegistryStateMixin<_TestRegistryWidget> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

List<FlutterErrorDetails> _captureFlutterErrors() {
  final errors = <FlutterErrorDetails>[];
  final originalOnError = FlutterError.onError;
  FlutterError.onError = errors.add;
  addTearDown(() {
    FlutterError.onError = originalOnError;
  });
  return errors;
}

LifecycleOwnerMock _createDestroyedOwner() {
  final owner = LifecycleOwnerMock();
  owner.lifecycleRegistry.handleLifecycleEvent(LifecycleEvent.create);
  owner.lifecycleRegistry.handleLifecycleEvent(LifecycleEvent.destroy);
  return owner;
}

void main() {
  group('LifecycleCallbacks.repeatOnOwnerAttach', () {
    testWidgets('triggers repeatedly on every owner attach without test',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final cancellable = Cancellable();
      addTearDown(cancellable.cancel);
      final attached = <dynamic>[];

      LifecycleCallbacks.instance.repeatOnOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
        cancellable: cancellable,
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('first'),
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('second'),
          scope: 'second',
          child: SizedBox.shrink(),
        ),
      );

      expect(attached, ['first', 'second']);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('filters with test and triggers on every match',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final cancellable = Cancellable();
      addTearDown(cancellable.cancel);
      final attached = <dynamic>[];

      LifecycleCallbacks.instance.repeatOnOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
        cancellable: cancellable,
        test: (parent, childOwner) =>
            (childOwner.scope as String).startsWith('match'),
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('m1'),
          scope: 'match-1',
          child: SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('s1'),
          scope: 'skip-1',
          child: SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('m2'),
          scope: 'match-2',
          child: SizedBox.shrink(),
        ),
      );

      expect(attached, ['match-1', 'match-2']);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('does not trigger when cancellable is already cancelled',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      var called = false;

      LifecycleCallbacks.instance.repeatOnOwnerAttach(
        (parent, childOwner) => called = true,
        cancellable: Cancellable.cancelled(),
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      expect(called, isFalse);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('stops triggering after cancellable is cancelled',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final cancellable = Cancellable();
      final attached = <dynamic>[];

      LifecycleCallbacks.instance.repeatOnOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
        cancellable: cancellable,
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('first'),
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      cancellable.cancel();
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('second'),
          scope: 'second',
          child: SizedBox.shrink(),
        ),
      );

      expect(attached, ['first']);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('does not invoke callback if test cancels cancellable',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final cancellable = Cancellable();
      var called = false;

      LifecycleCallbacks.instance.repeatOnOwnerAttach(
        (parent, childOwner) => called = true,
        cancellable: cancellable,
        test: (parent, childOwner) {
          cancellable.cancel();
          return true;
        },
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      expect(called, isFalse);
      expect(cancellable.isUnavailable, isTrue);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('reports callback error and keeps listening', (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final cancellable = Cancellable();
      addTearDown(cancellable.cancel);
      final attached = <dynamic>[];

      LifecycleCallbacks.instance.repeatOnOwnerAttach(
        (parent, childOwner) {
          attached.add(childOwner.scope);
          if (childOwner.scope == 'first') {
            throw StateError('repeat callback boom');
          }
        },
        cancellable: cancellable,
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('first'),
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('second'),
          scope: 'second',
          child: SizedBox.shrink(),
        ),
      );

      expect(attached, ['first', 'second']);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<StateError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleCallbacks.repeatOnOwnerAttach'),
      );
    });

    testWidgets('reports test error, skips event, and keeps listening',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final cancellable = Cancellable();
      addTearDown(cancellable.cancel);
      final attached = <dynamic>[];

      LifecycleCallbacks.instance.repeatOnOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
        cancellable: cancellable,
        test: (parent, childOwner) {
          if (childOwner.scope == 'first') {
            throw ArgumentError('repeat test boom');
          }
          return true;
        },
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('first'),
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('second'),
          scope: 'second',
          child: SizedBox.shrink(),
        ),
      );

      expect(attached, ['second']);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<ArgumentError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleCallbacks.repeatOnOwnerAttach'),
      );
    });
  });

  group('LifecycleCallbacks.launchWhenNextOwnerAttach', () {
    testWidgets('triggers once on next owner attach without test',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final attached = <(Lifecycle?, LifecycleOwner)>[];
      LifecycleCallbacks.instance.launchWhenNextOwnerAttach(
        (parent, childOwner) => attached.add((parent, childOwner)),
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      expect(attached, hasLength(1));
      expect(attached.first.$1, isNull);
      expect(attached.first.$2.scope, 'first');

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('second'),
          scope: 'second',
          child: SizedBox.shrink(),
        ),
      );
      expect(attached, hasLength(1));
      expect(reportedErrors, isEmpty);
    });

    testWidgets('filters with test and triggers only on match', (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final testedScopes = <dynamic>[];
      final attached = <dynamic>[];

      LifecycleCallbacks.instance.launchWhenNextOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
        test: (parent, childOwner) {
          testedScopes.add(childOwner.scope);
          return childOwner.scope == 'target';
        },
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('skip'),
          scope: 'skip',
          child: SizedBox.shrink(),
        ),
      );
      expect(testedScopes, ['skip']);
      expect(attached, isEmpty);

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('target'),
          scope: 'target',
          child: SizedBox.shrink(),
        ),
      );
      expect(testedScopes, ['skip', 'target']);
      expect(attached, ['target']);

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('after'),
          scope: 'after',
          child: SizedBox.shrink(),
        ),
      );
      expect(testedScopes, ['skip', 'target']);
      expect(attached, ['target']);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('does not trigger when cancellable is already cancelled',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      var called = false;
      LifecycleCallbacks.instance.launchWhenNextOwnerAttach(
        (parent, childOwner) => called = true,
        cancellable: Cancellable.cancelled(),
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      expect(called, isFalse);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('does not trigger after cancellable is cancelled',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final cancellable = Cancellable();
      var called = false;

      LifecycleCallbacks.instance.launchWhenNextOwnerAttach(
        (parent, childOwner) => called = true,
        cancellable: cancellable,
      );
      cancellable.cancel();

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      expect(called, isFalse);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('does not invoke callback if test cancels cancellable',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final cancellable = Cancellable();
      var called = false;

      LifecycleCallbacks.instance.launchWhenNextOwnerAttach(
        (parent, childOwner) => called = true,
        cancellable: cancellable,
        test: (parent, childOwner) {
          cancellable.cancel();
          return true;
        },
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      expect(called, isFalse);
      expect(cancellable.isUnavailable, isTrue);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('reports callback error via FlutterError and unregisters',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      var callCount = 0;
      LifecycleCallbacks.instance.launchWhenNextOwnerAttach(
        (parent, childOwner) {
          callCount++;
          throw StateError('callback boom');
        },
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('first'),
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('second'),
          scope: 'second',
          child: SizedBox.shrink(),
        ),
      );

      expect(callCount, 1);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<StateError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleCallbacks.launchWhenNextOwnerAttach'),
      );
    });

    testWidgets('reports test error via FlutterError and unregisters',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      var testCount = 0;
      var callbackCalled = false;

      LifecycleCallbacks.instance.launchWhenNextOwnerAttach(
        (parent, childOwner) => callbackCalled = true,
        test: (parent, childOwner) {
          testCount++;
          throw ArgumentError('test boom');
        },
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('first'),
          scope: 'first',
          child: SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          key: ValueKey('second'),
          scope: 'second',
          child: SizedBox.shrink(),
        ),
      );

      expect(testCount, 1);
      expect(callbackCalled, isFalse);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<ArgumentError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleCallbacks.launchWhenNextOwnerAttach'),
      );
    });
  });

  group('LifecycleCallbacks.launchWhenNextRegistryAttach', () {
    testWidgets('triggers once on next registry attach with parent',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final attached = <(Lifecycle, ILifecycleRegistry)>[];
      LifecycleCallbacks.instance.launchWhenNextRegistryAttach(
        (parent, childRegistry) => attached.add((parent, childRegistry)),
        test: (parent, childRegistry) =>
            childRegistry is _TestRegistryWidgetState,
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'parent',
          child: _TestRegistryWidget(key: ValueKey('r1')),
        ),
      );
      expect(attached, hasLength(1));
      expect(attached.first.$2, isA<_TestRegistryWidgetState>());

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'parent',
          child: _TestRegistryWidget(key: ValueKey('r2')),
        ),
      );
      expect(attached, hasLength(1));
      expect(reportedErrors, isEmpty);
    });

    testWidgets('reports callback error and unregisters', (tester) async {
      final reportedErrors = _captureFlutterErrors();
      var callCount = 0;
      LifecycleCallbacks.instance.launchWhenNextRegistryAttach(
        (parent, childRegistry) {
          callCount++;
          throw StateError('registry callback boom');
        },
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'parent',
          child: _TestRegistryWidget(key: ValueKey('r1')),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'parent',
          child: _TestRegistryWidget(key: ValueKey('r2')),
        ),
      );

      expect(callCount, 1);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<StateError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleCallbacks.launchWhenNextRegistryAttach'),
      );
    });

    testWidgets('reports test error and unregisters', (tester) async {
      final reportedErrors = _captureFlutterErrors();
      var testCount = 0;
      var callbackCalled = false;

      LifecycleCallbacks.instance.launchWhenNextRegistryAttach(
        (parent, childRegistry) => callbackCalled = true,
        test: (parent, childRegistry) {
          testCount++;
          throw ArgumentError('registry test boom');
        },
      );

      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'parent',
          child: _TestRegistryWidget(key: ValueKey('r1')),
        ),
      );
      await tester.pumpWidget(
        const LifecycleScopeOwner(
          scope: 'parent',
          child: _TestRegistryWidget(key: ValueKey('r2')),
        ),
      );

      expect(testCount, 1);
      expect(callbackCalled, isFalse);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<ArgumentError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleCallbacks.launchWhenNextRegistryAttach'),
      );
    });
  });

  group('LifecycleOwner.repeatOnLifecycleOwnerAttach', () {
    test('throws AssertionError when owner is destroyed', () {
      final owner = _createDestroyedOwner();
      expect(owner.currentLifecycleState, LifecycleState.destroyed);

      expect(
        () => owner.repeatOnLifecycleOwnerAttach((_, __) {}),
        throwsA(isA<AssertionError>()),
      );
    });

    test(
        'returns early when cancellable is already cancelled even if destroyed',
        () {
      final owner = _createDestroyedOwner();
      expect(owner.currentLifecycleState, LifecycleState.destroyed);

      expect(
        () => owner.repeatOnLifecycleOwnerAttach(
          (_, __) {},
          cancellable: Cancellable.cancelled(),
        ),
        returnsNormally,
      );
    });

    testWidgets('triggers repeatedly only for direct child owner attach',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final parentKey = GlobalKey();
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const SizedBox.shrink(),
        ),
      );

      final parentOwner = parentKey.currentState! as LifecycleOwner;
      final cancellable = Cancellable();
      addTearDown(cancellable.cancel);
      final attached = <dynamic>[];
      parentOwner.repeatOnLifecycleOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
        cancellable: cancellable,
      );

      // Attach an unrelated sibling owner — should NOT trigger.
      await tester.pumpWidget(
        Column(
          children: [
            LifecycleScopeOwner(
              key: parentKey,
              scope: 'parent',
              child: const SizedBox.shrink(),
            ),
            const LifecycleScopeOwner(
              key: ValueKey('sibling'),
              scope: 'sibling',
              child: SizedBox.shrink(),
            ),
          ],
        ),
      );
      expect(attached, isEmpty);

      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child1'),
            scope: 'child1',
            child: SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child2'),
            scope: 'child2',
            child: SizedBox.shrink(),
          ),
        ),
      );
      expect(attached, ['child1', 'child2']);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('stops triggering after cancellable is cancelled',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final parentKey = GlobalKey();
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const SizedBox.shrink(),
        ),
      );

      final parentOwner = parentKey.currentState! as LifecycleOwner;
      final cancellable = Cancellable();
      final attached = <dynamic>[];
      parentOwner.repeatOnLifecycleOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
        cancellable: cancellable,
      );

      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child1'),
            scope: 'child1',
            child: SizedBox.shrink(),
          ),
        ),
      );
      cancellable.cancel();
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child2'),
            scope: 'child2',
            child: SizedBox.shrink(),
          ),
        ),
      );
      expect(attached, ['child1']);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('reports callback error and keeps listening', (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final parentKey = GlobalKey();
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const SizedBox.shrink(),
        ),
      );

      final parentOwner = parentKey.currentState! as LifecycleOwner;
      final cancellable = Cancellable();
      addTearDown(cancellable.cancel);
      final attached = <dynamic>[];
      parentOwner.repeatOnLifecycleOwnerAttach(
        (parent, childOwner) {
          attached.add(childOwner.scope);
          if (childOwner.scope == 'child1') {
            throw StateError('owner repeat callback boom');
          }
        },
        cancellable: cancellable,
      );

      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child1'),
            scope: 'child1',
            child: SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child2'),
            scope: 'child2',
            child: SizedBox.shrink(),
          ),
        ),
      );

      expect(attached, ['child1', 'child2']);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<StateError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleOwner.repeatOnLifecycleOwnerAttach'),
      );
    });

    testWidgets('reports test error, skips event, and keeps listening',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final parentKey = GlobalKey();
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const SizedBox.shrink(),
        ),
      );

      final parentOwner = parentKey.currentState! as LifecycleOwner;
      final cancellable = Cancellable();
      addTearDown(cancellable.cancel);
      final attached = <dynamic>[];
      parentOwner.repeatOnLifecycleOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
        cancellable: cancellable,
        test: (parent, childOwner) {
          if (childOwner.scope == 'child1') {
            throw ArgumentError('owner repeat test boom');
          }
          return true;
        },
      );

      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child1'),
            scope: 'child1',
            child: SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child2'),
            scope: 'child2',
            child: SizedBox.shrink(),
          ),
        ),
      );

      expect(attached, ['child2']);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<ArgumentError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleOwner.repeatOnLifecycleOwnerAttach'),
      );
    });
  });

  group('LifecycleOwner.launchWhenNextLifecycleOwnerAttach', () {
    test('throws AssertionError when owner is destroyed', () {
      final owner = _createDestroyedOwner();
      expect(owner.currentLifecycleState, LifecycleState.destroyed);

      expect(
        () => owner.launchWhenNextLifecycleOwnerAttach((_, __) {}),
        throwsA(isA<AssertionError>()),
      );
    });

    test(
        'returns early when cancellable is already cancelled even if destroyed',
        () {
      final owner = _createDestroyedOwner();
      expect(owner.currentLifecycleState, LifecycleState.destroyed);

      expect(
        () => owner.launchWhenNextLifecycleOwnerAttach(
          (_, __) {},
          cancellable: Cancellable.cancelled(),
        ),
        returnsNormally,
      );
    });

    testWidgets('triggers once only for direct child owner attach',
        (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final parentKey = GlobalKey();
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const SizedBox.shrink(),
        ),
      );

      final parentOwner = parentKey.currentState! as LifecycleOwner;
      final attached = <dynamic>[];
      parentOwner.launchWhenNextLifecycleOwnerAttach(
        (parent, childOwner) => attached.add(childOwner.scope),
      );

      // Attach an unrelated sibling owner — should NOT trigger.
      await tester.pumpWidget(
        Column(
          children: [
            LifecycleScopeOwner(
              key: parentKey,
              scope: 'parent',
              child: const SizedBox.shrink(),
            ),
            const LifecycleScopeOwner(
              key: ValueKey('sibling'),
              scope: 'sibling',
              child: SizedBox.shrink(),
            ),
          ],
        ),
      );
      expect(attached, isEmpty);

      // Attach first child owner under parent — triggers once.
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child1'),
            scope: 'child1',
            child: SizedBox.shrink(),
          ),
        ),
      );
      expect(attached, ['child1']);

      // Attach second child owner — should NOT trigger again.
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child2'),
            scope: 'child2',
            child: SizedBox.shrink(),
          ),
        ),
      );
      expect(attached, ['child1']);
      expect(reportedErrors, isEmpty);
    });

    testWidgets('reports callback error and unregisters', (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final parentKey = GlobalKey();
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const SizedBox.shrink(),
        ),
      );

      final parentOwner = parentKey.currentState! as LifecycleOwner;
      var callCount = 0;
      parentOwner.launchWhenNextLifecycleOwnerAttach(
        (parent, childOwner) {
          callCount++;
          throw StateError('owner callback boom');
        },
      );

      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child1'),
            scope: 'child1',
            child: SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child2'),
            scope: 'child2',
            child: SizedBox.shrink(),
          ),
        ),
      );

      expect(callCount, 1);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<StateError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleOwner.launchWhenNextLifecycleOwnerAttach'),
      );
    });

    testWidgets('reports test error and unregisters', (tester) async {
      final reportedErrors = _captureFlutterErrors();
      final parentKey = GlobalKey();
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const SizedBox.shrink(),
        ),
      );

      final parentOwner = parentKey.currentState! as LifecycleOwner;
      var testCount = 0;
      var callbackCalled = false;
      parentOwner.launchWhenNextLifecycleOwnerAttach(
        (parent, childOwner) => callbackCalled = true,
        test: (parent, childOwner) {
          testCount++;
          throw ArgumentError('owner test boom');
        },
      );

      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child1'),
            scope: 'child1',
            child: SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpWidget(
        LifecycleScopeOwner(
          key: parentKey,
          scope: 'parent',
          child: const LifecycleScopeOwner(
            key: ValueKey('child2'),
            scope: 'child2',
            child: SizedBox.shrink(),
          ),
        ),
      );

      expect(testCount, 1);
      expect(callbackCalled, isFalse);
      expect(reportedErrors, hasLength(1));
      expect(reportedErrors.first.exception, isA<ArgumentError>());
      expect(reportedErrors.first.library, 'an_lifecycle_cancellable');
      expect(
        reportedErrors.first.context?.toDescription(),
        contains('LifecycleOwner.launchWhenNextLifecycleOwnerAttach'),
      );
    });
  });
}
