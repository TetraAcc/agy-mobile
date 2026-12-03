import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class TokenStore {
  String? get accessToken;
  Future<void> loadFromStorage() async {}
  Future<String?> readRefreshToken();
  Future<String?> readCachedUserJson() async => null;
  Future<void> saveCachedUserJson(String json) async {}
  Future<void> saveTokens({required String accessToken, required String refreshToken});
  Future<void> clear();
}

class PlatformTokenStore implements TokenStore {
  static const String _refreshKey = 'agy_v2_refresh_token';
  static const String _accessKey = 'agy_v2_access_token';
  static const String _cachedUserKey = 'agy_v2_cached_user';

  final FlutterSecureStorage _secureStorage;
  String? _accessToken;

  PlatformTokenStore({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  @override
  String? get accessToken => kIsWeb ? null : _accessToken;

  @override
  Future<void> loadFromStorage() async {
    if (kIsWeb) return;
    try {
      final stored = await _secureStorage.read(key: _accessKey);
      if (stored != null && stored.isNotEmpty) {
        _accessToken = stored;
      }
    } catch (_) {}
  }

  @override
  Future<String?> readRefreshToken() async {
    if (kIsWeb) return null;
    try {
      return await _secureStorage.read(key: _refreshKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> readCachedUserJson() async {
    if (kIsWeb) return null;
    try {
      return await _secureStorage.read(key: _cachedUserKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveCachedUserJson(String json) async {
    if (kIsWeb || json.isEmpty) return;
    try {
      await _secureStorage.write(key: _cachedUserKey, value: json);
    } catch (_) {}
  }

  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {
    if (kIsWeb) {
      // Web relies solely on HttpOnly cookies managed by the Gateway.
      _accessToken = null;
      return;
    }
    _accessToken = accessToken;
    if (accessToken.isNotEmpty) {
      try {
        await _secureStorage.write(key: _accessKey, value: accessToken);
      } catch (_) {}
    }
    if (refreshToken.isNotEmpty) {
      try {
        await _secureStorage.write(key: _refreshKey, value: refreshToken);
      } catch (_) {}
    }
  }

  @override
  Future<void> clear() async {
    _accessToken = null;
    if (kIsWeb) return;
    try {
      await _secureStorage.delete(key: _refreshKey);
    } catch (_) {}
    try {
      await _secureStorage.delete(key: _accessKey);
    } catch (_) {}
    try {
      await _secureStorage.delete(key: _cachedUserKey);
    } catch (_) {}
  }
}

class MemoryTokenStore implements TokenStore {
  String? _access;
  String? _refresh;
  String? _cachedUserJson;

  MemoryTokenStore({
    String? initialAccess,
    String? initialRefresh,
    String? initialCachedUserJson,
  })  : _access = initialAccess,
        _refresh = initialRefresh,
        _cachedUserJson = initialCachedUserJson;

  @override
  String? get accessToken => _access;

  @override
  Future<void> loadFromStorage() async {}

  @override
  Future<String?> readRefreshToken() async => _refresh;

  @override
  Future<String?> readCachedUserJson() async => _cachedUserJson;

  @override
  Future<void> saveCachedUserJson(String json) async {
    if (json.isNotEmpty) {
      _cachedUserJson = json;
    }
  }

  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {
    _access = accessToken;
    if (refreshToken.isNotEmpty) {
      _refresh = refreshToken;
    }
  }

  @override
  Future<void> clear() async {
    _access = null;
    _refresh = null;
    _cachedUserJson = null;
  }
}
