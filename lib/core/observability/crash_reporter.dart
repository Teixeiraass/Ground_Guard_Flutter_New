import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// One uncaught error, as handed to a [CrashReporter].
@immutable
class CrashReport {
  final Object error;
  final StackTrace stack;

  /// Where it was caught: `flutter` (framework callbacks: build, layout,
  /// gestures), `platform` (native channels, isolate), `zone` (async code
  /// nobody awaited) or `provider` (a Riverpod provider that threw).
  final String source;

  /// False for errors the app recovered from (a provider in error state).
  final bool fatal;
  final DateTime at;

  const CrashReport({
    required this.error,
    required this.stack,
    required this.source,
    required this.fatal,
    required this.at,
  });
}

/// Where uncaught errors are sent. The app talks to this interface only, so
/// the destination (a crash service, a file, a test list) can change
/// without touching the code that catches errors.
abstract class CrashReporter {
  void record(CrashReport report);
}

/// Default destination: the debug console while developing, and a short
/// in-memory history in release.
///
/// It deliberately sends nothing over the network: error messages can carry
/// user data, and shipping them to a third party is a product decision
/// (privacy policy, consent). To use a crash service, implement
/// [CrashReporter] with its SDK and pass it to [installCrashHandling].
class LocalCrashReporter implements CrashReporter {
  LocalCrashReporter({this.capacity = 20});

  final int capacity;
  final List<CrashReport> _recent = [];

  /// Most recent reports, oldest first. Shown on a support/diagnostics
  /// screen, never uploaded.
  List<CrashReport> get recent => List.unmodifiable(_recent);

  @override
  void record(CrashReport report) {
    _recent.add(report);
    if (_recent.length > capacity) {
      _recent.removeAt(0);
    }
    if (kDebugMode) {
      debugPrint(
        'UNCAUGHT [${report.source}] ${report.error}\n${report.stack}',
      );
    }
  }
}

CrashReporter _reporter = LocalCrashReporter();

/// The reporter installed by [installCrashHandling].
CrashReporter get crashReporter => _reporter;

/// Reports an error the caller caught but could not handle.
void reportError(
  Object error,
  StackTrace stack, {
  String source = 'app',
  bool fatal = false,
}) {
  // A reporter that throws must never take the app down with it.
  try {
    _reporter.record(
      CrashReport(
        error: error,
        stack: stack,
        source: source,
        fatal: fatal,
        at: DateTime.now(),
      ),
    );
  } catch (_) {}
}

/// Routes every kind of uncaught error to [reporter] and runs [body].
///
/// Flutter has three places an error can escape to, and each needs its own
/// hook: framework callbacks ([FlutterError.onError]), the platform
/// dispatcher (native and isolate errors) and the zone (futures nobody
/// awaited). Without them a crash in a user's phone leaves no trace.
void installCrashHandling({
  required void Function() body,
  CrashReporter? reporter,
}) {
  if (reporter != null) {
    _reporter = reporter;
  }

  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();

    final presentError = FlutterError.onError;
    FlutterError.onError = (details) {
      // Keep the red screen and console dump in debug.
      presentError?.call(details);
      reportError(
        details.exception,
        details.stack ?? StackTrace.current,
        source: 'flutter',
        fatal: true,
      );
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      reportError(error, stack, source: 'platform', fatal: true);
      // Handled: don't let the engine terminate the app.
      return true;
    };

    if (kReleaseMode) {
      // A broken widget shows a neutral box instead of a grey screen
      // with the exception text (which can expose internals).
      ErrorWidget.builder = (_) => const SizedBox.shrink();
    }

    body();
  }, (error, stack) => reportError(error, stack, source: 'zone', fatal: true));
}
