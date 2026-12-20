import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/auth/presentation/providers/auth_state.dart';

void main() {
  test('copyWith keeps the error unless asked to clear it', () {
    const state = AuthState(status: AuthStatus.error, errorMessage: 'falhou');

    expect(state.copyWith(status: AuthStatus.loading).errorMessage, 'falhou');
    expect(
      state.copyWith(status: AuthStatus.loading, clearError: true).errorMessage,
      isNull,
    );
  });

  test('clearUser removes the user on logout', () {
    const state = AuthState(status: AuthStatus.authenticated);
    final out = state.copyWith(
      status: AuthStatus.unauthenticated,
      clearUser: true,
    );
    expect(out.user, isNull);
    expect(out.status, AuthStatus.unauthenticated);
  });
}
