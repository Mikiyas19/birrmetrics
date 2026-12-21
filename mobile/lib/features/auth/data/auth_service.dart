import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:birrmetrics/core/storage/secure_storage.dart';

class EmailNotVerifiedException implements Exception {
  const EmailNotVerifiedException();
}

class AuthService {
  static const _defaultTimeout = Duration(seconds: 60);
  static final _requestTimeout = _configuredTimeout();

  final Dio _dio = Dio(BaseOptions(
    baseUrl: dotenv.env['API_BASE_URL'] ?? 'http://10.0.2.2:8080/api/v1',
    connectTimeout: _requestTimeout,
    receiveTimeout: _requestTimeout,
  ));

  static Duration _configuredTimeout() {
    final timeoutMs = int.tryParse(dotenv.env['API_TIMEOUT_MS'] ?? '');
    return timeoutMs != null && timeoutMs > 0
        ? Duration(milliseconds: timeoutMs)
        : _defaultTimeout;
  }

  Future<void> register({
    required String email,
    required String password,
    required String fullName,
  }) async {
    try {
      await _dio.post('/auth/register', data: {
        'email': email,
        'password': password,
        'full_name': fullName,
      });
    } on DioException catch (e) {
      throw _requestError(e, 'Registration failed');
    }
  }

  Future<void> verifyEmail({
    required String email,
    required String code,
  }) async {
    try {
      final response = await _dio.post('/auth/email/verify', data: {
        'email': email,
        'code': code,
      });
      await _saveAuthResponse(
        response.data,
        fallbackName: email.split('@').first,
        email: email,
      );
    } on DioException catch (e) {
      throw _requestError(e, 'Email verification failed');
    }
  }

  Future<void> resendVerificationCode(String email) async {
    try {
      await _dio.post('/auth/email/resend', data: {'email': email});
    } on DioException catch (e) {
      throw _requestError(e, 'Could not resend the verification code');
    }
  }

  Future<void> requestPasswordReset(String email) async {
    try {
      await _dio.post('/auth/password/forgot', data: {'email': email});
    } on DioException catch (e) {
      throw _requestError(e, 'Could not request a password reset');
    }
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      await _dio.post('/auth/password/reset', data: {
        'email': email,
        'code': code,
        'new_password': newPassword,
      });
    } on DioException catch (e) {
      throw _requestError(e, 'Could not reset the password');
    }
  }

  Future<void> requestPasswordChangeCode() async {
    final token = await _requireToken();
    try {
      await _dio.post(
        '/auth/password/change/request',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (e) {
      throw _requestError(e, 'Could not send a password change code');
    }
  }

  Future<void> changePassword({
    required String code,
    required String newPassword,
  }) async {
    final token = await _requireToken();
    try {
      await _dio.post(
        '/auth/password/change',
        data: {'code': code, 'new_password': newPassword},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (e) {
      throw _requestError(e, 'Could not change the password');
    }
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _dio.post('/auth/login', data: {
        'email': email,
        'password': password,
      });
      await _saveAuthResponse(
        res.data,
        fallbackName: email.split('@').first,
        email: email,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        throw const EmailNotVerifiedException();
      }
      throw _requestError(e, 'Login failed');
    }
  }

  Future<void> _saveAuthResponse(
    dynamic response, {
    required String fallbackName,
    required String email,
  }) async {
    if (response is! Map<String, dynamic>) {
      throw const FormatException('Invalid authentication response');
    }

    final token = response['access_token'];
    if (token is! String || token.isEmpty) {
      throw const FormatException('Authentication response is missing a token');
    }
    final refreshToken = response['refresh_token'];
    if (refreshToken is! String || refreshToken.isEmpty) {
      throw const FormatException(
          'Authentication response is missing a refresh token');
    }

    final user = response['user'];
    final userName = user is Map<String, dynamic> &&
            user['name'] is String &&
            (user['name'] as String).trim().isNotEmpty
        ? (user['name'] as String).trim()
        : fallbackName;
    final userEmail = user is Map<String, dynamic> &&
            user['email'] is String &&
            (user['email'] as String).trim().isNotEmpty
        ? (user['email'] as String).trim()
        : email;

    await SecureStorage.saveToken(token);
    await SecureStorage.saveRefreshToken(refreshToken);
    await SecureStorage.saveUserProfile(name: userName, email: userEmail);
  }

  Future<String> _requireToken() async {
    final token = await SecureStorage.getToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in before changing your password');
    }
    return token;
  }

  Exception _requestError(DioException error, String fallback) {
    final data = error.response?.data;
    final message = data is Map<String, dynamic> ? data['error'] : null;
    return Exception(message is String ? message : fallback);
  }

  Future<void> refreshUserProfile() async {
    final token = await SecureStorage.getToken();
    if (token == null || token.isEmpty) {
      throw StateError('Cannot load a profile without an active session');
    }

    try {
      final response = await _dio.get(
        '/auth/me',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final user = response.data;
      if (user is! Map<String, dynamic> ||
          user['name'] is! String ||
          user['email'] is! String) {
        throw const FormatException('Invalid user profile response');
      }

      await SecureStorage.saveUserProfile(
        name: (user['name'] as String).trim(),
        email: (user['email'] as String).trim(),
      );
    } on DioException catch (e) {
      throw Exception(
          e.response?.data['error'] ?? 'Unable to load your profile');
    }
  }

  Future<void> logout() async {
    await SecureStorage.deleteToken();
  }

  Future<void> requestAccountDeletionCode() async {
    final token = await _requireToken();
    try {
      await _dio.post(
        '/auth/account/delete/request',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (e) {
      throw _requestError(e, 'Could not send an account deletion code');
    }
  }

  Future<void> deleteAccount({required String code}) async {
    final token = await SecureStorage.getToken();
    if (token == null || token.isEmpty) {
      throw StateError('Cannot delete an account without an active session');
    }

    try {
      await _dio.delete(
        '/auth/me',
        data: {'code': code},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (e) {
      final response = e.response?.data;
      final message =
          response is Map<String, dynamic> ? response['error'] : null;
      throw Exception(
        message is String ? message : 'Unable to delete your account',
      );
    }
  }

  Future<bool> hasToken() async {
    final token = await SecureStorage.getToken();
    return token != null && token.isNotEmpty;
  }
}
