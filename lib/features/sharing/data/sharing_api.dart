import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';

/// Roles on a shared property, as the API names them.
class PropertyRole {
  static const owner = 'OWNER';
  static const operator = 'OPERATOR';
  static const viewer = 'VIEWER';

  static String label(String? role) {
    switch (role) {
      case operator:
        return 'Operador';
      case viewer:
        return 'Visualizador';
      default:
        return 'Dono';
    }
  }

  static String describe(String role) {
    return role == operator
        ? 'Vê tudo, liga a irrigação, cria agendamentos e muda as configurações.'
        : 'Só acompanha: vê sensores, histórico e estatísticas.';
  }
}

class PropertyMember {
  final String userUuid;
  final String fullName;
  final String email;
  final String role;
  final DateTime? since;

  const PropertyMember({
    required this.userUuid,
    required this.fullName,
    required this.email,
    required this.role,
    this.since,
  });

  factory PropertyMember.fromJson(Map<String, dynamic> json) => PropertyMember(
    userUuid: (json['user_uuid'] ?? '').toString(),
    fullName: (json['full_name'] ?? '').toString(),
    email: (json['email'] ?? '').toString(),
    role: (json['role'] ?? PropertyRole.viewer).toString(),
    since: DateTime.tryParse((json['created_at'] ?? '').toString()),
  );
}

class PropertyInvite {
  final String uuid;
  final String role;
  final DateTime? expiresAt;

  /// Only known right after the invite is created.
  final String? code;

  const PropertyInvite({
    required this.uuid,
    required this.role,
    this.expiresAt,
    this.code,
  });

  factory PropertyInvite.fromJson(Map<String, dynamic> json) => PropertyInvite(
    uuid: (json['uuid'] ?? '').toString(),
    role: (json['role'] ?? PropertyRole.viewer).toString(),
    expiresAt: DateTime.tryParse((json['expires_at'] ?? '').toString()),
    code: json['code'] as String?,
  );
}

class SharingApi {
  final Dio _dio;

  SharingApi(this._dio);

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<List<PropertyMember>> members(String controllerUuid) => _call(
    () async {
      final res = await _dio.get('/controller-devices/$controllerUuid/members');
      return ((res.data as List?) ?? [])
          .map((m) => PropertyMember.fromJson(m as Map<String, dynamic>))
          .toList();
    },
  );

  Future<List<PropertyInvite>> invites(String controllerUuid) => _call(
    () async {
      final res = await _dio.get('/controller-devices/$controllerUuid/invites');
      return ((res.data as List?) ?? [])
          .map((m) => PropertyInvite.fromJson(m as Map<String, dynamic>))
          .toList();
    },
  );

  Future<PropertyInvite> createInvite(String controllerUuid, String role) =>
      _call(() async {
        final res = await _dio.post(
          '/controller-devices/$controllerUuid/invites',
          data: {'role': role},
        );
        return PropertyInvite.fromJson(res.data as Map<String, dynamic>);
      });

  Future<void> revokeInvite(String controllerUuid, String inviteUuid) => _call(
    () =>
        _dio.delete('/controller-devices/$controllerUuid/invites/$inviteUuid'),
  );

  Future<void> updateRole(
    String controllerUuid,
    String userUuid,
    String role,
  ) => _call(
    () => _dio.put(
      '/controller-devices/$controllerUuid/members/$userUuid',
      data: {'role': role},
    ),
  );

  Future<void> removeMember(String controllerUuid, String userUuid) => _call(
    () => _dio.delete('/controller-devices/$controllerUuid/members/$userUuid'),
  );

  Future<void> leave(String controllerUuid) => _call(
    () => _dio.delete('/controller-devices/$controllerUuid/membership'),
  );

  /// Joins the property the code was made for. Returns its name.
  Future<String> accept(String code) => _call(() async {
    final res = await _dio.post(
      '/controller-invites/accept',
      data: {'code': code.trim()},
    );
    return ((res.data as Map?)?['name'] ?? 'Propriedade').toString();
  });
}

final sharingApiProvider = Provider<SharingApi>(
  (ref) => SharingApi(ref.watch(dioProvider)),
);

class PropertySharing {
  final List<PropertyMember> members;
  final List<PropertyInvite> invites;

  const PropertySharing({required this.members, required this.invites});
}

final propertySharingProvider = FutureProvider.autoDispose
    .family<PropertySharing, String>((ref, controllerUuid) async {
      final api = ref.watch(sharingApiProvider);
      final results = await Future.wait([
        api.members(controllerUuid),
        api.invites(controllerUuid),
      ]);
      return PropertySharing(
        members: results[0] as List<PropertyMember>,
        invites: results[1] as List<PropertyInvite>,
      );
    });
