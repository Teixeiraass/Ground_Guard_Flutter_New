import 'package:ground_guard_app/core/demo/demo_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:ground_guard_app/core/observability/crash_reporter.dart';
import 'package:ground_guard_app/core/push/push_notification_service.dart';
import 'package:ground_guard_app/core/observability/provider_error_observer.dart';
import 'package:ground_guard_app/core/routes/app_pages.dart';
import 'package:ground_guard_app/core/routes/app_routes.dart';
import 'package:ground_guard_app/core/routes/navigator_key.dart';
import 'package:ground_guard_app/core/theme/app_theme.dart';
import 'package:ground_guard_app/core/websocket/websocket_provider.dart';
import 'package:ground_guard_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:ground_guard_app/features/auth/presentation/providers/auth_state.dart';

void main() {
  installCrashHandling(
    body: () {
      // Configura a barra do sistema para não cortar o app
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
      );

      runApp(
        const ProviderScope(
          observers: [ProviderErrorObserver()],
          child: MyApp(),
        ),
      );
    },
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Mantém o serviço de WebSocket ativo enquanto o app estiver rodando
    ref.watch(webSocketServiceProvider);

    // Escuta o status de autenticação globalmente para redirecionar em caso de logout
    ref.listen(authProvider.select((state) => state.status), (previous, next) {
      // Every login (and a restored session) registers this phone for push.
      const loggedIn = {
        AuthStatus.authenticated,
        AuthStatus.authenticatedNoDevices,
      };
      if (loggedIn.contains(next) &&
          !loggedIn.contains(previous) &&
          !DemoMode.active) {
        ref.read(pushNotificationServiceProvider).initialize();
      }
      if (next == AuthStatus.unauthenticated) {
        navigatorKey.currentState?.pushNamedAndRemoveUntil(
          AppRoutes.login,
          (route) => false,
        );
      }
    });

    final authStatus = ref.watch(authProvider.select((state) => state.status));

    return MaterialApp(
      title: 'Ground Guard',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      initialRoute: AppRoutes.splash,
      onGenerateRoute: (settings) =>
          AppPages.generateRoute(settings, authStatus),
    );
  }
}
