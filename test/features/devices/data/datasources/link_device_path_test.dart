import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/devices/data/datasources/devices_remote_datasource.dart';

void main() {
  const controller = '7d1e4a8c-1111-4a5b-9c2d-000000000001';
  late List<RequestOptions> requests;
  late DevicesRemoteDataSourceImpl ds;

  setUp(() {
    requests = [];
    final dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/v1'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            requests.add(o);
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: <String, dynamic>{},
              ),
            );
          },
        ),
      );
    ds = DevicesRemoteDataSourceImpl(dio);
  });

  test('QR válido vira um único segmento do path', () async {
    await ds.linkDevice(
      qrToken: ' 686f6ee1906ed6ea ',
      controllerUuid: controller,
    );

    expect(requests.single.path, '/devices/link/686f6ee1906ed6ea');
    expect(requests.single.queryParameters, {'controller_uuid': controller});
  });

  for (final qr in [
    '../controller-devices/unlink/$controller',
    '../../../admin/users',
    'abc?controller_uuid=outro',
    'abc#x',
    'https://evil.example/x',
  ]) {
    test('QR malicioso "$qr" nunca vira requisição', () async {
      await expectLater(
        ds.linkDevice(qrToken: qr, controllerUuid: controller),
        throwsA(
          predicate(
            (e) => e.toString().contains('não é de um sensor Ground Guard'),
          ),
        ),
      );
      expect(requests, isEmpty);
    });
  }
}
