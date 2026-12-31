import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedGatewayEntry {
  final String url;
  final String lastUsername;
  final int lastUsedMs;

  const SavedGatewayEntry({
    required this.url,
    this.lastUsername = '',
    required this.lastUsedMs,
  });

  String get displayLabel {
    var out = url.trim();
    if (out.startsWith('https://')) {
      out = out.substring(8);
    } else if (out.startsWith('http://')) {
      out = out.substring(7);
    }
    return out.replaceFirst(RegExp(r'/+$'), '');
  }

  Map<String, dynamic> toJson() => {
        'url': url,
        'last_username': lastUsername,
        'last_used_ms': lastUsedMs,
      };

  factory SavedGatewayEntry.fromJson(Map<String, dynamic> json) {
    return SavedGatewayEntry(
      url: (json['url'] ?? '').toString().trim(),
      lastUsername: (json['last_username'] ?? '').toString().trim(),
      lastUsedMs: (json['last_used_ms'] is int)
          ? json['last_used_ms'] as int
          : int.tryParse((json['last_used_ms'] ?? '0').toString()) ?? 0,
    );
  }
}

class ServerConfig {
  static const String _prefKey = 'v2_server_base_url';
  static const String _directPrefKey = 'v2_server_direct_url';
  static const String _fastActivePrefKey = 'v2_server_fast_active_url';
  static const String _savedGatewaysPrefKey = 'v2_saved_gateways_v1';
  static const int _maxSavedGateways = 8;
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
    final prevRaw = (prefs.getString(_prefKey) ?? '').trim();
    final prevPrimary = prevRaw.isNotEmpty ? normalizeBaseUrl(prevRaw) : '';
    final primaryChanged = prevPrimary.isNotEmpty && prevPrimary != normalized;
    await prefs.setString(_prefKey, normalized);
    String direct;
    if (directUrl != null) {
      final cleanDirect = directUrl.trim();
      if (cleanDirect.isEmpty) {
        await prefs.remove(_directPrefKey);
        await prefs.remove(_fastActivePrefKey);
        direct = '';
      } else {
        direct = normalizeBaseUrl(cleanDirect);
        await prefs.setString(_directPrefKey, direct);
      }
    } else if (primaryChanged) {
      // Switching to a different primary gateway must clear any previous
      // gateway's LAN direct URL so racing cannot send credentials to the old host.
      await prefs.remove(_directPrefKey);
      await prefs.remove(_fastActivePrefKey);
      direct = '';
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

  static Future<List<SavedGatewayEntry>> loadSavedGateways() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_savedGatewaysPrefKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final entries = <SavedGatewayEntry>[];
      final seen = <String>{};
      for (final item in decoded) {
        if (item is! Map) continue;
        final parsed = SavedGatewayEntry.fromJson(Map<String, dynamic>.from(item));
        final normUrl = _normalizeUrlOrNull(parsed.url);
        if (normUrl == null || !seen.add(normUrl)) continue;
        entries.add(SavedGatewayEntry(
          url: normUrl,
          lastUsername: parsed.lastUsername,
          lastUsedMs: parsed.lastUsedMs,
        ));
      }
      entries.sort((a, b) => b.lastUsedMs.compareTo(a.lastUsedMs));
      return entries.take(_maxSavedGateways).toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _savedGatewaysWriteChain = Future<void>.value();

  static Future<T> _serializeGatewayWrite<T>(Future<T> Function() action) {
    final next = _savedGatewaysWriteChain.then((_) => action());
    _savedGatewaysWriteChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  static Future<List<SavedGatewayEntry>> recordGateway({
    required String rawUrl,
    String username = '',
  }) {
    return _serializeGatewayWrite(() async {
      try {
        final normUrl = _normalizeUrlOrNull(rawUrl);
        if (normUrl == null) return await loadSavedGateways();
        final existing = await loadSavedGateways();
        final cleanUser = username.trim();
        final prev = existing.where((e) => e.url == normUrl).firstOrNull;
        final next = <SavedGatewayEntry>[
          SavedGatewayEntry(
            url: normUrl,
            lastUsername:
                cleanUser.isNotEmpty ? cleanUser : (prev?.lastUsername ?? ''),
            lastUsedMs: DateTime.now().millisecondsSinceEpoch,
          ),
          ...existing.where((e) => e.url != normUrl),
        ].take(_maxSavedGateways).toList(growable: false);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _savedGatewaysPrefKey,
          jsonEncode(next.map((e) => e.toJson()).toList(growable: false)),
        );
        return next;
      } catch (_) {
        return const [];
      }
    });
  }

  static Future<List<SavedGatewayEntry>> removeSavedGateway(String rawUrl) {
    return _serializeGatewayWrite(() async {
      try {
        final normUrl = _normalizeUrlOrNull(rawUrl) ?? rawUrl.trim();
        final existing = await loadSavedGateways();
        final next =
            existing.where((e) => e.url != normUrl).toList(growable: false);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _savedGatewaysPrefKey,
          jsonEncode(next.map((e) => e.toJson()).toList(growable: false)),
        );
        return next;
      } catch (_) {
        return const [];
      }
    });
  }
}
