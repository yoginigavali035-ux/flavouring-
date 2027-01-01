import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';

class ApiService {
  static final Dio _dio = Dio(BaseOptions(
    baseUrl: ApiConstants.baseUrl,
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 30),
    headers: {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    },
  ));

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('nutra_token');
    if (token != null) {
      setToken(token);
    }
  }

  static void setToken(String? token) {
    if (token != null && token.isNotEmpty) {
      _dio.options.headers['Authorization'] = 'Bearer $token';
    } else {
      _dio.options.headers.remove('Authorization');
    }
  }

  static Future<Response> get(String endpoint, {Map<String, dynamic>? queryParams}) async {
    try {
      return await _dio.get(endpoint, queryParameters: queryParams);
    } catch (e) {
      rethrow;
    }
  }

  /// Downloads a raw binary response (e.g. a server-generated PDF).
  /// Uses a longer timeout since PDF generation can take 60-120 s.
  static Future<Response<List<int>>> download(String endpoint,
      {Map<String, dynamic>? queryParams,
      Duration receiveTimeout = const Duration(seconds: 120)}) async {
    try {
      return await _dio.get<List<int>>(
        endpoint,
        queryParameters: queryParams,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: receiveTimeout,
          // Override Accept so server doesn't return a JSON error payload
          headers: {'Accept': 'application/pdf, application/octet-stream, */*'},
        ),
      );
    } catch (e) {
      rethrow;
    }
  }

  static Future<Response> post(String endpoint, {dynamic data}) async {
    try {
      return await _dio.post(endpoint, data: data);
    } catch (e) {
      rethrow;
    }
  }

  /// Upload multipart/form-data (photos etc.).
  /// Do NOT set contentType manually — Dio sets it with the correct boundary automatically.
  static Future<Response> postFormData(
    String endpoint, {
    required FormData formData,
    ProgressCallback? onSendProgress,
  }) async {
    try {
      return await _dio.post(endpoint, data: formData, onSendProgress: onSendProgress);
    } catch (e) {
      rethrow;
    }
  }

  static Future<Response> putFormData(String endpoint, {required FormData formData}) async {
    try {
      return await _dio.put(endpoint, data: formData);
    } catch (e) {
      rethrow;
    }
  }

  static Future<Response> put(String endpoint, {dynamic data}) async {
    try {
      return await _dio.put(endpoint, data: data);
    } catch (e) {
      rethrow;
    }
  }

  static Future<Response> delete(String endpoint, {dynamic data}) async {
    try {
      return await _dio.delete(endpoint, data: data);
    } catch (e) {
      rethrow;
    }
  }

  static Future<Response> patch(String endpoint, {dynamic data}) async {
    try {
      return await _dio.patch(endpoint, data: data);
    } catch (e) {
      rethrow;
    }
  }
}
