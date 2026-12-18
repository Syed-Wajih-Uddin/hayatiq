import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'config.dart';
import 'mini_json.dart';
import 'storage.dart';

class ApiException implements Exception {
  final String message;
  final String? code;
  final int? status;
  final Map<String, dynamic>? data;
  ApiException(this.message, {this.code, this.status, this.data});
  @override
  String toString() => message;
}

class Api {
  Api._();
  static final Api I = Api._();

  /// Called when the refresh token is no longer valid (user must sign in again).
  void Function()? onSessionExpired;

  late final Dio dio = _build();
  Future<bool>? _inflight;

  Dio _build() {
    final d = Dio(
      BaseOptions(
        baseUrl: AppConfig.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 120),
        headers: {'Accept': 'application/json'},
      ),
    );
    d.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final t = await TokenStore.getAccess();
          if (t != null) options.headers['Authorization'] = 'Bearer $t';
          handler.next(options);
        },
        onError: (e, handler) async {
          final res = e.response;
          String? code;
          if (res?.data is Map) code = (res!.data as Map)['code']?.toString();
          final retried = e.requestOptions.extra['retried'] == true;
          final isAuthCall = e.requestOptions.path.startsWith('/auth/');
          if (res?.statusCode == 401 &&
              !retried &&
              !isAuthCall &&
              (code == 'TOKEN_EXPIRED' || code == 'NO_TOKEN')) {
            final ok = await _refresh();
            if (ok) {
              final o = e.requestOptions;
              o.extra['retried'] = true;
              o.headers['Authorization'] =
                  'Bearer ${await TokenStore.getAccess()}';
              try {
                final r = await d.fetch(o);
                return handler.resolve(r);
              } on DioException catch (e2) {
                return handler.next(e2);
              }
            } else {
              onSessionExpired?.call();
            }
          }
          handler.next(e);
        },
      ),
    );
    return d;
  }

  Future<bool> _refresh() {
    return _inflight ??= _doRefresh().whenComplete(() => _inflight = null);
  }

  Future<bool> _doRefresh() async {
    final rt = await TokenStore.getRefresh();
    if (rt == null) return false;
    try {
      final r = await Dio(
        BaseOptions(
          baseUrl: AppConfig.baseUrl,
          connectTimeout: const Duration(seconds: 15),
        ),
      ).post('/auth/refresh', data: {'refreshToken': rt});
      await TokenStore.save(
        r.data['accessToken'] as String,
        r.data['refreshToken'] as String,
      );
      return true;
    } catch (_) {
      await TokenStore.clear();
      return false;
    }
  }

  ApiException toException(DioException e) {
    final d = e.response?.data;
    if (d is Map && d['message'] != null) {
      return ApiException(
        d['message'].toString(),
        code: d['code']?.toString(),
        status: e.response?.statusCode,
        data: Map<String, dynamic>.from(d),
      );
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.connectionError) {
      return ApiException(
        'Cannot reach the server. Check Wi-Fi and that the backend is running.',
        code: 'NETWORK',
      );
    }
    if (e.type == DioExceptionType.receiveTimeout) {
      return ApiException(
        'The server took too long to respond.',
        code: 'TIMEOUT',
      );
    }
    return ApiException(
      'Something went wrong (${e.response?.statusCode ?? e.type.name}).',
    );
  }

  Future<Map<String, dynamic>> _wrap(
    Future<Response<dynamic>> Function() f,
  ) async {
    try {
      final r = await f();
      if (r.data is Map) return Map<String, dynamic>.from(r.data as Map);
      return {'data': r.data};
    } on DioException catch (e) {
      throw toException(e);
    }
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) => _wrap(() => dio.get(path, queryParameters: query));
  Future<Map<String, dynamic>> post(String path, [Object? data]) =>
      _wrap(() => dio.post(path, data: data));
  Future<Map<String, dynamic>> put(String path, [Object? data]) =>
      _wrap(() => dio.put(path, data: data));
  Future<Map<String, dynamic>> patch(String path, [Object? data]) =>
      _wrap(() => dio.patch(path, data: data));
  Future<Map<String, dynamic>> delete(String path, [Object? data]) =>
      _wrap(() => dio.delete(path, data: data));

  /// Uploads one file (multipart field name "file"). Refreshes the token first because a
  /// multipart body cannot be re-sent automatically after a token refresh.
  Future<Map<String, dynamic>> upload(
    String path,
    String filePath,
    String mime, {
    Map<String, String>? fields,
  }) async {
    try {
      await get('/auth/me');
    } catch (_) {}
    final name = filePath.split(RegExp(r'[\\/]')).last;
    final form = FormData.fromMap({
      ...?fields,
      'file': await MultipartFile.fromFile(
        filePath,
        filename: name,
        contentType: DioMediaType.parse(mime),
      ),
    });
    return _wrap(() => dio.post(path, data: form));
  }

  /// Downloads a protected file (images, heatmaps) with the login token.
  Future<Uint8List> getBytes(String url) async {
    final full = url.startsWith('http') ? url : '${AppConfig.origin}$url';
    try {
      final r = await dio.get<List<int>>(
        full,
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(r.data ?? <int>[]);
    } on DioException catch (e) {
      throw toException(e);
    }
  }

  /// POST that returns newline-delimited JSON events (AI assistant, report explanation...).
  Stream<Map<String, dynamic>> postStream(String path, Object body) async* {
    Response<ResponseBody> r;
    try {
      r = await dio.post<ResponseBody>(
        path,
        data: body,
        options: Options(responseType: ResponseType.stream),
      );
    } on DioException catch (e) {
      // error bodies of a streaming request arrive as a stream too: read them so the user sees the real message
      final body = e.response?.data;
      if (body is ResponseBody) {
        try {
          final text = await body.stream
              .cast<List<int>>()
              .transform(utf8.decoder)
              .join();
          final m = parseJson(text);
          if (m is Map && m['message'] != null) {
            throw ApiException(
              m['message'].toString(),
              code: m['code']?.toString(),
              status: e.response?.statusCode,
              data: Map<String, dynamic>.from(m),
            );
          }
        } on FormatException {
          // not JSON: fall through to the generic message
        }
      }
      throw toException(e);
    }
    final lines = r.data!.stream
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (line.trim().isEmpty) continue;
      yield Map<String, dynamic>.from(parseJson(line) as Map);
    }
  }
}
