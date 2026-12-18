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
        final normOrigin = _normalizeUrlOrNull(origin);
        if (normOrigin != null) return normOrigin;
      }
    }
    final envUrl = _normalizeUrlOrNull(_envDefaultGatewayUrl);
    if (envUrl != null) {
      return envUrl;
    }
    return defaultNativeUrl;
  }

  static bool _isPrivateOrLocalHost(String host) {
    final h = host.trim().toLowerCase();
    if (h.isEmpty) return false;
    if (h == 'localhost' || h == '127.0.0.1' || h == '::1' || h.endsWith('.local')) {
      return true;
    }
    final ipv4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(h);
    if (ipv4 == null) return false;
    final a = int.tryParse(ipv4.group(1)!) ?? -1;
    final b = int.tryParse(ipv4.group(2)!) ?? -1;
    final c = int.tryParse(ipv4.group(3)!) ?? -1;
    final d = int.tryParse(ipv4.group(4)!) ?? -1;
    if (a < 0 || a > 255 || b < 0 || b > 255 || c < 0 || c > 255 || d < 0 || d > 255) {
      return false;
    }
    if (a == 10 || a == 127) return true;
    if (a == 192 && b == 168) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 100 && b >= 64 && b <= 127) return true; // CGNAT / Tailscale
    return false;
  }

  static String? _normalizeUrlOrNull(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) {
      return null;
    }
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    final hasExplicitScheme =
        cleaned.startsWith('http://') || cleaned.startsWith('https://');
    if (!hasExplicitScheme) {
      final candidateUri = Uri.tryParse('https://$cleaned');
      final host = candidateUri?.host ?? '';
      final scheme = _isPrivateOrLocalHost(host) ? 'http' : 'https';
      cleaned = '$scheme://$cleaned';
    }
    final parsed = Uri.tryParse(cleaned);
    if (parsed == null || (parsed.scheme != 'http' && parsed.scheme != 'https') || parsed.host.isEmpty) {
      return null;
    }
    return parsed.toString().replaceFirst(RegExp(r'/+$'), '');
  }

  static String normalizeBaseUrl(String raw) {
    return _normalizeUrlOrNull(raw) ?? defaultBaseUrl();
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
