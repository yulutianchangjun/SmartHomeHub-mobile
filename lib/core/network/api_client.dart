import 'package:dio/dio.dart';

import '../error/app_exception.dart';
import 'server_url.dart';

/// Thin Dio adapter around the `/api/v1` envelope.
///
/// Every successful response is `{success, code, message, data, ...}`. This
/// layer returns the `data` payload or throws a typed [ApiException], so no
/// widget or controller ever sees raw HTTP envelopes.
class ApiClient {
  ApiClient({required this.serverUrl, this.token, Dio? dio})
    : _dio = dio ?? Dio() {
    _dio.options = BaseOptions(
      baseUrl: apiBaseFor(serverUrl),
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 15),
      validateStatus: (_) => true,
      headers: const {'Accept': 'application/json'},
    );
  }

  final String serverUrl;
  final String? token;
  final Dio _dio;

  Options _options([String? method]) => Options(
    method: method,
    headers: {
      'Content-Type': 'application/json',
      if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
    },
  );

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _request('GET', path, query: query);

  Future<dynamic> post(String path, {Object? body}) =>
      _request('POST', path, body: body);

  Future<dynamic> put(String path, {Object? body}) =>
      _request('PUT', path, body: body);

  Future<dynamic> patch(String path, {Object? body}) =>
      _request('PATCH', path, body: body);

  Future<dynamic> delete(String path, {Map<String, dynamic>? query}) =>
      _request('DELETE', path, query: query);

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    final cleanQuery = <String, dynamic>{};
    query?.forEach((key, value) {
      if (value != null) cleanQuery[key] = value;
    });
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: cleanQuery.isEmpty ? null : cleanQuery,
        options: _options(method),
      );
      final decoded = response.data;
      if (decoded is Map && decoded['success'] == true) {
        return decoded['data'];
      }
      if (decoded is Map) {
        final status = response.statusCode ?? 0;
        final code =
            decoded['code']?.toString() ??
            (status == 401 ? 'UNAUTHORIZED' : 'HTTP_$status');
        final message = decoded['message']?.toString() ?? '';
        final details = decoded['data'] ?? decoded['errors'];
        final exception = ApiException(
          code: code,
          message: message,
          statusCode: status,
          details: details,
        );
        if (status == 401) {
          // Preserve the server code when it is informative, but never lose
          // the 401 status on a generic response.
          throw ApiException(
            code: code == 'HTTP_401' ? 'AUTH_TOKEN_INVALID' : code,
            message: message,
            statusCode: status,
            details: details,
          );
        }
        throw exception;
      }
      throw const ApiException(
        code: 'BAD_RESPONSE',
        message: '服务器返回格式异常',
        statusCode: 0,
      );
    } on DioException catch (e) {
      final type = e.type;
      if (type == DioExceptionType.connectionTimeout ||
          type == DioExceptionType.sendTimeout ||
          type == DioExceptionType.receiveTimeout) {
        throw const NetworkException('请求超时，请检查服务器地址与网络', cause: null);
      }
      throw NetworkException('无法连接服务器，请检查地址与网络', cause: e);
    }
  }
}
