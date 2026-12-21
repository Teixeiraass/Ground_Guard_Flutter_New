import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';

/// State of the user's WhatsApp number for critical alerts.
class WhatsappChannel {
  /// False while the server has no WhatsApp provider: the app hides it.
  final bool available;
  final String? phone;
  final bool verified;
  final bool enabled;
  final bool codePending;

  const WhatsappChannel({
    required this.available,
    this.phone,
    this.verified = false,
    this.enabled = false,
    this.codePending = false,
  });

  factory WhatsappChannel.fromJson(Map<String, dynamic> json) =>
      WhatsappChannel(
        available: json['available'] == true,
        phone: json['phone'] as String?,
        verified: json['verified'] == true,
        enabled: json['enabled'] == true,
        codePending: json['code_pending'] == true,
      );
}

class WhatsappChannelApi {
  final Dio _dio;
  static const _path = '/notification-channels/whatsapp';

  WhatsappChannelApi(this._dio);

  Future<WhatsappChannel> _call(Future<Response> Function() request) async {
    try {
      final res = await request();
      return WhatsappChannel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<WhatsappChannel> status() => _call(() => _dio.get(_path));

  Future<WhatsappChannel> sendCode(String phone) =>
      _call(() => _dio.put(_path, data: {'phone': phone}));

  Future<WhatsappChannel> confirm(String code) =>
      _call(() => _dio.post('$_path/verify', data: {'code': code.trim()}));

  Future<WhatsappChannel> setEnabled(bool enabled) =>
      _call(() => _dio.patch(_path, data: {'enabled': enabled}));

  Future<void> remove() async {
    try {
      await _dio.delete(_path);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}

final whatsappChannelApiProvider = Provider<WhatsappChannelApi>(
  (ref) => WhatsappChannelApi(ref.watch(dioProvider)),
);

final whatsappChannelProvider = FutureProvider.autoDispose<WhatsappChannel>(
  (ref) => ref.watch(whatsappChannelApiProvider).status(),
);
