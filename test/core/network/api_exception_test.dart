import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/network/api_exception.dart';

ApiException _conflict(Map<String, dynamic> body) {
  final request = RequestOptions(path: '/irrigation/commands');
  return ApiException.fromDioError(
    DioException(
      requestOptions: request,
      type: DioExceptionType.badResponse,
      response: Response(requestOptions: request, statusCode: 409, data: body),
    ),
  );
}

void main() {
  test('an offline sensor is explained by its code', () {
    final e = _conflict({
      'error': 'device is offline, cannot send command',
      'code': 'device_offline',
    });
    expect(e.statusCode, 409);
    expect(e.message, contains('offline'));
    expect(e.message, isNot(contains('cannot')));
  });

  test('unlinking while irrigating asks to stop first', () {
    final e = _conflict({
      'error': 'stop the irrigation before unlinking the device',
      'code': 'irrigation_active',
    });
    expect(
      e.message,
      'Há uma irrigação ligada. Desligue-a antes de continuar.',
    );
  });

  test('known English conflicts are shown in Portuguese', () {
    expect(
      _conflict({'error': 'device is already irrigating'}).message,
      'Este sensor já está irrigando.',
    );
    expect(
      _conflict({'error': 'device already has a pending command'}).message,
      startsWith('Já existe um comando'),
    );
  });

  test('an unknown conflict keeps the server message', () {
    expect(_conflict({'error': 'something new'}).message, 'something new');
  });
}
