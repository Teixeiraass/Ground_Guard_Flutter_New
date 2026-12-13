import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'crash_reporter.dart';

/// Reports providers that throw. Screens show their own error state, so
/// these are not fatal, but without this nobody would know how often a
/// provider is failing in the field.
class ProviderErrorObserver extends ProviderObserver {
  const ProviderErrorObserver();

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) {
    reportError(error, stackTrace, source: 'provider');
  }
}
