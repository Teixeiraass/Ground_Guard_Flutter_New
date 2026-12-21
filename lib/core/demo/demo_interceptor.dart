import 'package:dio/dio.dart';

import 'demo_backend.dart';

/// In demonstration mode, answers every request from [DemoBackend] instead
/// of the network. Installed first, so the auth interceptor (tokens,
/// refresh, forced logout) never sees a demo request.
class DemoInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final backend = DemoMode.backend;
    if (backend == null) {
      handler.next(options);
      return;
    }

    final reply = backend.handle(
      options.method.toUpperCase(),
      options.path,
      query: options.queryParameters,
      body: options.data,
    );
    final response = Response<dynamic>(
      requestOptions: options,
      statusCode: reply.statusCode,
      data: reply.data,
    );

    if (reply.statusCode >= 400) {
      handler.reject(
        DioException.badResponse(
          statusCode: reply.statusCode,
          requestOptions: options,
          response: response,
        ),
      );
      return;
    }
    handler.resolve(response);
  }
}
