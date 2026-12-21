import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorage {
  static const _storage = FlutterSecureStorage();

  static const _tokenKey = 'auth_token';
  static const _refreshTokenKey = 'refresh_token';
  static const _userNameKey = 'user_name';
  static const _userEmailKey = 'user_email';
  static const _themeModeKey = 'theme_mode';
  static const _appLockEnabledKey = 'app_lock_enabled';

  static Future<void> saveToken(String token) async {
    await _storage.write(key: _tokenKey, value: token);
  }

  static Future<String?> getToken() async {
    return await _storage.read(key: _tokenKey);
  }

  static Future<void> saveRefreshToken(String token) async {
    await _storage.write(key: _refreshTokenKey, value: token);
  }

  static Future<String?> getRefreshToken() async {
    return await _storage.read(key: _refreshTokenKey);
  }

  static Future<void> deleteToken() async {
    await Future.wait([
      _storage.delete(key: _tokenKey),
      _storage.delete(key: _refreshTokenKey),
    ]);
  }

  static Future<void> saveUserProfile({
    required String name,
    required String email,
  }) async {
    await Future.wait([
      _storage.write(key: _userNameKey, value: name),
      _storage.write(key: _userEmailKey, value: email),
    ]);
  }

  static Future<String?> getUserName() => _storage.read(key: _userNameKey);

  static Future<String?> getUserEmail() => _storage.read(key: _userEmailKey);

  static Future<void> deleteUserProfile() async {
    await Future.wait([
      _storage.delete(key: _userNameKey),
      _storage.delete(key: _userEmailKey),
    ]);
  }

  static Future<String?> getThemeMode() => _storage.read(key: _themeModeKey);

  static Future<void> saveThemeMode(String mode) =>
      _storage.write(key: _themeModeKey, value: mode);

  static Future<bool> isAppLockEnabled() async =>
      await _storage.read(key: _appLockEnabledKey) == 'true';

  static Future<void> setAppLockEnabled(bool enabled) async {
    if (enabled) {
      await _storage.write(key: _appLockEnabledKey, value: 'true');
    } else {
      await _storage.delete(key: _appLockEnabledKey);
    }
  }

  static Future<bool> markDashboardVisited(String email) async {
    final key = 'dashboard_seen_${email.toLowerCase()}';
    final alreadyVisited = await _storage.read(key: key) == 'true';
    if (!alreadyVisited) {
      await _storage.write(key: key, value: 'true');
    }
    return !alreadyVisited;
  }
}
