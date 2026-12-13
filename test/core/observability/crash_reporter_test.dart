import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/observability/crash_reporter.dart';
import 'package:ground_guard_app/core/observability/provider_error_observer.dart';

class _Collecting implements CrashReporter {
  final reports = <CrashReport>[];
  @override
  void record(CrashReport report) => reports.add(report);
}

class _Throwing implements CrashReporter {
  @override
  void record(CrashReport report) => throw StateError('reporter is broken');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late void Function(FlutterErrorDetails)? previousFlutterHandler;
  late bool Function(Object, StackTrace)? previousPlatformHandler;

  setUp(() {
    previousFlutterHandler = FlutterError.onError;
    previousPlatformHandler = PlatformDispatcher.instance.onError;
  });

  tearDown(() {
    FlutterError.onError = previousFlutterHandler;
    PlatformDispatcher.instance.onError = previousPlatformHandler;
  });

  test('framework errors reach the reporter', () {
    final reporter = _Collecting();
    installCrashHandling(reporter: reporter, body: () {});
    // Silence the default console dump for this simulated error.
    final installed = FlutterError.onError!;
    FlutterError.onError = (details) {
      FlutterError.presentError = (_) {};
      installed(details);
    };

    FlutterError.onError!(
      FlutterErrorDetails(
        exception: StateError('build failed'),
        stack: StackTrace.current,
      ),
    );

    expect(reporter.reports, hasLength(1));
    expect(reporter.reports.single.source, 'flutter');
    expect(reporter.reports.single.fatal, isTrue);
    expect(reporter.reports.single.error, isStateError);
  });

  test('platform errors reach the reporter and are marked handled', () {
    final reporter = _Collecting();
    installCrashHandling(reporter: reporter, body: () {});

    final handled = PlatformDispatcher.instance.onError!(
      Exception('channel failed'),
      StackTrace.current,
    );

    expect(handled, isTrue, reason: 'the engine must not terminate the app');
    expect(reporter.reports.single.source, 'platform');
  });

  test('errors in futures nobody awaited reach the reporter', () async {
    final reporter = _Collecting();
    final seen = Completer<void>();

    installCrashHandling(
      reporter: _Forwarding(reporter, seen),
      body: () {
        Future<void>.delayed(Duration.zero, () => throw StateError('lost'));
      },
    );

    await seen.future.timeout(const Duration(seconds: 2));
    expect(reporter.reports.single.source, 'zone');
  });

  test('a reporter that throws never propagates', () {
    installCrashHandling(reporter: _Throwing(), body: () {});
    expect(
      () => reportError(StateError('x'), StackTrace.current),
      returnsNormally,
    );
  });

  test('failing providers are reported as non-fatal', () {
    final reporter = _Collecting();
    installCrashHandling(reporter: reporter, body: () {});

    final failing = Provider<int>((ref) => throw StateError('api down'));
    final container = ProviderContainer(
      observers: const [ProviderErrorObserver()],
    );
    addTearDown(container.dispose);

    expect(() => container.read(failing), throwsStateError);
    expect(reporter.reports.single.source, 'provider');
    expect(reporter.reports.single.fatal, isFalse);
  });

  test('the local reporter keeps a bounded history and uploads nothing', () {
    final local = LocalCrashReporter(capacity: 3);
    for (var i = 0; i < 10; i++) {
      local.record(
        CrashReport(
          error: 'e$i',
          stack: StackTrace.empty,
          source: 'app',
          fatal: false,
          at: DateTime(2026),
        ),
      );
    }
    expect(local.recent.map((r) => r.error), ['e7', 'e8', 'e9']);
  });
}

class _Forwarding implements CrashReporter {
  _Forwarding(this.inner, this.seen);
  final CrashReporter inner;
  final Completer<void> seen;

  @override
  void record(CrashReport report) {
    inner.record(report);
    if (!seen.isCompleted) seen.complete();
  }
}
