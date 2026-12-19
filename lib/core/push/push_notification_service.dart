import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/alerts/presentation/providers/notifications_provider.dart';
import '../routes/app_routes.dart';
import '../routes/navigator_key.dart';

/// Registra o device para push notifications (FCM) e mantém o token
/// atualizado no backend.
///
/// It starts Firebase itself. That needs a real Firebase project
/// (google-services.json / GoogleService-Info.plist from the Firebase
/// console, not the Google Sign-In OAuth files in the project today); until
/// then initialize() just does nothing.
class PushNotificationService {
  final Ref _ref;

  PushNotificationService(this._ref);

  /// The token this install registered for the current account, if any.
  String? _registeredToken;

  /// Firebase is started once; null until the first attempt.
  static Future<bool>? _firebaseReady;
  bool _listening = false;

  /// Starts Firebase if it isn't yet. False when the app has no Firebase
  /// project configured (the build still runs, just without push).
  static Future<bool> _ensureFirebase() {
    return _firebaseReady ??= () async {
      try {
        if (Firebase.apps.isEmpty) await Firebase.initializeApp();
        return true;
      } catch (e) {
        debugPrint('Push desativado: Firebase não configurado ($e)');
        return false;
      }
    }();
  }

  /// Called after every login (and when an existing session is restored).
  /// Never throws: push is a bonus, not something that may block the app.
  Future<void> initialize() async {
    if (kIsWeb || !await _ensureFirebase()) return;
    try {
      await _setUp();
    } catch (e) {
      debugPrint('Falha ao configurar push: $e');
    }
  }

  Future<void> _setUp() async {
    final messaging = FirebaseMessaging.instance;

    await messaging.requestPermission(alert: true, badge: true, sound: true);

    final token = await messaging.getToken();
    if (token != null) {
      await _registerToken(token);
    }

    // One set of listeners per app run, however many logins happen.
    if (_listening) return;
    _listening = true;
    messaging.onTokenRefresh.listen((token) {
      if (_registeredToken != null) _registerToken(token);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((_) {
      navigatorKey.currentState?.pushNamed(AppRoutes.notifications);
    });
  }

  Future<void> _registerToken(String token) async {
    try {
      final platform = Platform.isIOS ? 'ios' : 'android';
      await _ref
          .read(notificationsRepositoryProvider)
          .registerPushToken(token, platform);
      _registeredToken = token;
    } catch (e) {
      debugPrint('Falha ao registrar push token: $e');
    }
  }

  /// Called on logout, while the session can still authenticate: removes
  /// this device's token from the account, so the next person to use the
  /// phone doesn't receive the previous user's notifications. Does nothing
  /// when push was never set up on this install.
  Future<void> unregister() async {
    final token = _registeredToken;
    if (token == null) return;
    _registeredToken = null;
    try {
      await _ref
          .read(notificationsRepositoryProvider)
          .unregisterPushToken(token);
    } catch (e) {
      debugPrint('Falha ao remover push token: ${e.runtimeType}');
    }
  }
}

final pushNotificationServiceProvider = Provider<PushNotificationService>(
  (ref) => PushNotificationService(ref),
);
