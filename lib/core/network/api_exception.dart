import 'package:dio/dio.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, [this.statusCode]);

  factory ApiException.fromDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          "O servidor demorou demais para responder. Tente novamente.",
        );
      case DioExceptionType.badResponse:
        return _handleError(error.response?.statusCode, error.response?.data);
      case DioExceptionType.cancel:
        return ApiException("A requisição foi cancelada.");
      case DioExceptionType.connectionError:
        return ApiException(
          "Sem conexão com a internet ou servidor fora do ar.",
        );
      default:
        return ApiException(
          "Ocorreu um erro inesperado. Tente novamente mais tarde.",
        );
    }
  }

  static ApiException _handleError(int? statusCode, dynamic error) {
    // Tenta extrair a mensagem de erro que vem do seu backend (ajuste conforme seu JSON de erro)
    String message = "Algo deu errado no servidor.";

    if (error is Map) {
      message = error['message'] ?? error['error'] ?? message;
      message =
          _conflictMessages[error['code']] ??
          _conflictMessages[message] ??
          message;
    }

    switch (statusCode) {
      case 400:
        return ApiException(message, 400);
      case 401:
        return ApiException("Sessão expirada. Faça login novamente.", 401);
      case 403:
        return ApiException(
          "Você não tem permissão para realizar esta ação.",
          403,
        );
      case 404:
        return ApiException(
          _conflictMessages.containsValue(message)
              ? message
              : "Recurso não encontrado.",
          404,
        );
      case 500:
        return ApiException(
          "Erro interno no servidor. Tente em instantes.",
          500,
        );
      default:
        return ApiException(message, statusCode);
    }
  }

  /// The API answers irrigation conflicts in English (and some with a
  /// `code`); these are what the user reads instead.
  static const Map<String, String> _conflictMessages = {
    'device_offline':
        'O sensor está offline. Verifique a energia e o Wi-Fi dele.',
    'irrigation_active':
        'Há uma irrigação ligada. Desligue-a antes de continuar.',
    'device already has a pending command':
        'Já existe um comando a caminho deste sensor. Aguarde alguns segundos.',
    'device is already irrigating': 'Este sensor já está irrigando.',
    'device is not irrigating': 'Este sensor não está irrigando.',
    'device is inactive, cannot send command':
        'Este sensor está inativo e não pode receber comandos.',
    // Sharing a property.
    'invite code is invalid, expired or already used':
        'Código inválido, vencido ou já usado. Peça um novo ao dono.',
    'you already own this controller': 'Esta propriedade já é sua.',
    'this controller already has the maximum number of members':
        'Esta propriedade já tem o número máximo de pessoas (10).',
    'this controller already has the maximum number of open invites':
        'Há convites demais aguardando. Cancele algum antes de criar outro.',
    'member not found': 'Esta pessoa não tem mais acesso.',
    // WhatsApp alerts.
    'whatsapp alerts are not available':
        'Alertas por WhatsApp indisponíveis no momento.',
    'phone must be a full number with country code, e.g. +5511999998888':
        'Número inválido. Use DDD e número, ex.: (11) 99999-8888.',
    'the code is wrong or expired': 'Código errado ou vencido.',
    'confirm the number with the code first':
        'Confirme o número com o código primeiro.',
  };

  @override
  String toString() => message;
}
