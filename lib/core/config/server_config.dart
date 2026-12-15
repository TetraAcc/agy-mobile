import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ServerConfig {
  static const String _prefKey = 'v2_server_base_url';
  static const String _directPrefKey = 'v2_server_direct_url';
  static const String _fastActivePrefKey = 'v2_server_fast_active_url';
  static const String defaultNativeUrl = 'http://127.0.0.1:8768';
  static const String _envDefaultGatewayUrl =
      String.fromEnvironment('DEFAULT_GATEWAY_URL');

  final String baseUrl;
  final String directBaseUrl;
  final String configuredBaseUrl;

  const ServerConfig(
    this.baseUrl, {
    this.directBaseUrl = '',
    this.configuredBaseUrl = '',
  });

  String get effectivePrimaryUrl =>
      configuredBaseUrl.isNotEmpty ? configuredBaseUrl : baseUrl;

  String get wsBaseUrl {
    if (baseUrl.startsWith('https://')) {
      return 'wss://${baseUrl.substring(8)}';
    }
    if (baseUrl.startsWith('http://')) {
      return 'ws://${baseUrl.substring(7)}';
    }
    return 'ws://$baseUrl';
  }

  static String defaultBaseUrl() {
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (origin.startsWith('http://') || origin.startsWith('https://')) {
        return normalizeBaseUrl(origin);
      }
    }
    if (_envDefaultGatewayUrl.trim().isNotEmpty) {
      return normalizeBaseUrl(_envDefaultGatewayUrl);
    }
    return defaultNativeUrl;
  }

  static String normalizeBaseUrl(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) {
      return defaultBaseUrl();
    }
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    if (!cleaned.startsWith('http://') && !cleaned.startsWith('https://')) {
      final isLocalOrIp = cleaned.startsWith('localhost') ||
          cleaned.startsWith('127.') ||
          cleaned.startsWith('192.168.') ||
          cleaned.startsWith('10.') ||
          cleaned.startsWith('100.') ||
          cleaned.contains(':8768') ||
          cleaned.contains(':8765');
      cleaned = '${isLocalOrIp ? 'http' : 'https'}://$cleaned';
    }
    return cleaned;
  }

  static Future<ServerConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    final primary = (saved != null && saved.trim().isNotEmpty)
        ? normalizeBaseUrl(saved)
        : defaultBaseUrl();
    final savedDirect = (prefs.getString(_directPrefKey) ?? '').trim();
    final direct = savedDirect.isNotEmpty ? normalizeBaseUrl(savedDirect) : '';
    final lastFast = (prefs.getString(_fastActivePrefKey) ?? '').trim();
    final active = (!kIsWeb && direct.isNotEmpty && lastFast == direct)
        ? direct
        : primary;
    return ServerConfig(
      active,
      directBaseUrl: direct,
      configuredBaseUrl: primary,
    );
  }

  static Future<ServerConfig> save(
    String rawUrl, {
    String? directUrl,
  }) async {
    final normalized = normalizeBaseUrl(rawUrl);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, normalized);
    String direct;
    if (directUrl != null) {
      final cleanDirect = directUrl.trim();
      if (cleanDirect.isEmpty) {
        await prefs.remove(_directPrefKey);
        direct = '';
      } else {
        direct = normalizeBaseUrl(cleanDirect);
        await prefs.setString(_directPrefKey, direct);
      }
    } else {
      final existing = (prefs.getString(_directPrefKey) ?? '').trim();
      direct = existing.isNotEmpty ? normalizeBaseUrl(existing) : '';
    }
    return ServerConfig(
      normalized,
      directBaseUrl: direct,
      configuredBaseUrl: normalized,
    );
  }

  static Future<void> saveFastActiveUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    if (url.trim().isEmpty) {
      await prefs.remove(_fastActivePrefKey);
    } else {
      await prefs.setString(_fastActivePrefKey, normalizeBaseUrl(url));
    }
  }
}
