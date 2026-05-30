import 'package:dio/dio.dart';
import 'package:flutter_ebook_app/src/common/common.dart';

class AppDio with DioMixin implements Dio {
  AppDio._() {
    const String baseUrl = baseURL;
    options = BaseOptions(
      baseUrl: baseUrl,
      contentType: 'application/json',
      connectTimeout: const Duration(milliseconds: 30000),
      sendTimeout: const Duration(milliseconds: 30000),
      receiveTimeout: const Duration(milliseconds: 30000),
    );
    interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          return handler.next(options);
        },
        onResponse: (response, handler) {
          return handler.next(response);
        },
        onError: (DioException e, handler) async {
          return handler.next(e);
        },
      ),
    );
    httpClientAdapter = getAdapter();
  }

  static Dio getInstance() => AppDio._();
}
