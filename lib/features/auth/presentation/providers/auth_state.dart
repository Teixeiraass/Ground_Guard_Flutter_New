import 'package:ground_guard_app/features/user/data/models/user_model.dart';

enum AuthStatus {
  authenticated,
  authenticatedNoDevices,
  unauthenticated,
  loading,
  error,
}

class AuthState {
  final AuthStatus status;
  final UserModel? user;
  final String? errorMessage;

  const AuthState({required this.status, this.user, this.errorMessage});

  factory AuthState.initial() {
    return const AuthState(status: AuthStatus.loading);
  }

  /// Passing null keeps the current value, so clearing needs its own flag:
  /// `errorMessage: null` used to leave the old error on screen and
  /// `user: null` kept the previous account after logout.
  AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    String? errorMessage,
    bool clearError = false,
    bool clearUser = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
