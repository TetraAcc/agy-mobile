import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/android_native_bridge.dart';
import '../platform/platform_bridge.dart';
import '../platform/windows_updater.dart';

const String kFallbackAppVersion = '3.1.0';
const String kAppVersionDefine = String.fromEnvironment('APP_VERSION', defaultValue: '');

class AppReleaseInfo {
  final String latestVersion;
  final String tagName;
  final String releaseName;
  final String releaseNotes;
  final String apkUrl;
  final String apkName;
  final int apkSize;
  final String apkSha256;
  final String windowsUrl;
  final String windowsName;
  final int windowsSize;
  final String windowsSha256;
  final String htmlUrl;
  final String publishedAt;
  final String source;
  final String error;

  const AppReleaseInfo({
    this.latestVersion = '',
    this.tagName = '',
    this.releaseName = '',
    this.releaseNotes = '',
    this.apkUrl = '',
    this.apkName = '',
    this.apkSize = 0,
    this.apkSha256 = '',
    this.windowsUrl = '',
    this.windowsName = '',
    this.windowsSize = 0,
    this.windowsSha256 = '',
    this.htmlUrl = '',
    this.publishedAt = '',
    this.source = 'github',
    this.error = '',
  });

  factory AppReleaseInfo.fromJson(Map<String, dynamic> json) {
    return AppReleaseInfo(
      latestVersion: json['latest_version']?.toString() ?? '',
      tagName: json['tag_name']?.toString() ?? '',
      releaseName: json['release_name']?.toString() ?? '',
      releaseNotes: json['release_notes']?.toString() ?? '',
      apkUrl: json['apk_url']?.toString() ?? '',
      apkName: json['apk_name']?.toString() ?? '',
      apkSize: (json['apk_size'] as num?)?.toInt() ?? 0,
      apkSha256: json['apk_sha256']?.toString().trim().toLowerCase() ?? '',
      windowsUrl: json['windows_url']?.toString() ?? '',
      windowsName: json['windows_name']?.toString() ?? '',
      windowsSize: (json['windows_size'] as num?)?.toInt() ?? 0,
      windowsSha256: json['windows_sha256']?.toString().trim().toLowerCase() ?? '',
      htmlUrl: json['html_url']?.toString() ?? '',
      publishedAt: json['published_at']?.toString() ?? '',
      source: json['source']?.toString() ?? 'github',
      error: json['error']?.toString() ?? '',
    );
  }

  static bool _isSignedUrlExpiredOrExpiring(
    String rawUrl, {
    DateTime? now,
    int bufferSeconds = 60,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    final rawExp = uri.queryParameters['exp'];
    if (rawExp == null || rawExp.isEmpty) return false;
    final expSeconds = int.tryParse(rawExp);
    if (expSeconds == null || expSeconds <= 0) return false;
    final nowSeconds = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    return (nowSeconds + bufferSeconds) >= expSeconds;
  }

  /// Returns true when [apkUrl] carries a signed `exp` query timestamp that has
  /// already expired or will expire within [bufferSeconds].
  bool isApkUrlExpiredOrExpiring({DateTime? now, int bufferSeconds = 60}) {
    return _isSignedUrlExpiredOrExpiring(apkUrl, now: now, bufferSeconds: bufferSeconds);
  }

  bool isWindowsUrlExpiredOrExpiring({DateTime? now, int bufferSeconds = 60}) {
    return _isSignedUrlExpiredOrExpiring(windowsUrl, now: now, bufferSeconds: bufferSeconds);
  }

  bool isPlatformDownloadUrlExpiredOrExpiring({DateTime? now, int bufferSeconds = 60}) {
    if (WindowsUpdater.isWindowsNative) {
      return isWindowsUrlExpiredOrExpiring(now: now, bufferSeconds: bufferSeconds);
    }
    return isApkUrlExpiredOrExpiring(now: now, bufferSeconds: bufferSeconds);
  }

  bool get hasCurrentPlatformAsset {
    if (WindowsUpdater.isWindowsNative) {
      return windowsUrl.trim().isNotEmpty;
    }
    if (AndroidNativeBridge.isAndroidNative) {
      return apkUrl.trim().isNotEmpty;
    }
    return apkUrl.trim().isNotEmpty || windowsUrl.trim().isNotEmpty || htmlUrl.trim().isNotEmpty;
  }
}

String normalizeSemver(String raw) {
  var cleaned = raw.trim();
  if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
    cleaned = cleaned.substring(1).trim();
  }
  final plusIdx = cleaned.indexOf('+');
  if (plusIdx >= 0) {
    cleaned = cleaned.substring(0, plusIdx);
  }
  final dashIdx = cleaned.indexOf('-');
  if (dashIdx >= 0) {
    cleaned = cleaned.substring(0, dashIdx);
  }
  return cleaned.trim();
}

int compareSemver(String a, String b) {
  final partsA = normalizeSemver(a).split('.');
  final partsB = normalizeSemver(b).split('.');
  final maxLen = partsA.length > partsB.length ? partsA.length : partsB.length;
  for (var i = 0; i < maxLen; i++) {
    final segA = i < partsA.length ? (int.tryParse(partsA[i]) ?? 0) : 0;
    final segB = i < partsB.length ? (int.tryParse(partsB[i]) ?? 0) : 0;
    if (segA != segB) {
      return segA.compareTo(segB);
    }
  }
  return 0;
}

bool isAppUpdateAvailable(String currentVersion, String latestVersion) {
  final normLatest = normalizeSemver(latestVersion);
  if (normLatest.isEmpty) return false;
  return compareSemver(normLatest, currentVersion) > 0;
}

bool isPlatformAppUpdateAvailable(
  String currentVersion,
  AppReleaseInfo? release, {
  bool? isAndroid,
  bool? isWindows,
}) {
  if (release == null) return false;
  if (!isAppUpdateAvailable(currentVersion, release.latestVersion)) return false;
  final win = isWindows ?? WindowsUpdater.isWindowsNative;
  final and = isAndroid ?? AndroidNativeBridge.isAndroidNative;
  if (win) return release.windowsUrl.trim().isNotEmpty;
  if (and) return release.apkUrl.trim().isNotEmpty;
  return true;
}

class AppUpdateService {
  static const String _ignoredVersionKey = 'agy_ignored_app_update_version';
  static String? _cachedWebVersion;

  static bool get isSelfUpdateSupported =>
      AndroidNativeBridge.isAndroidNative || WindowsUpdater.isWindowsNative;

  static Future<String> resolveCurrentVersion() async {
    if (AndroidNativeBridge.isAndroidNative) {
      final info = await AndroidNativeBridge.getAppVersion();
      final v = normalizeSemver(info?.versionName ?? '');
      if (v.isNotEmpty) return v;
    }
    final defined = normalizeSemver(kAppVersionDefine);
    if (defined.isNotEmpty) return defined;
    if (kIsWeb) {
      final cached = _cachedWebVersion;
      if (cached != null && cached.isNotEmpty) return cached;
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 3),
          receiveTimeout: const Duration(seconds: 3),
        ),
      );
      try {
        final resp = await dio.get<dynamic>(
          Uri.base.resolve('version.json').toString(),
        );
        if (resp.statusCode == 200) {
          final data = resp.data;
          final map = data is Map
              ? data
              : (data is String ? jsonDecode(data) : null);
          if (map is Map) {
            final v = normalizeSemver(map['version']?.toString() ?? '');
            if (v.isNotEmpty) {
              _cachedWebVersion = v;
              return v;
            }
          }
        }
      } catch (_) {
      } finally {
        dio.close();
      }
    }
    return kFallbackAppVersion;
  }

  static Future<String> getIgnoredVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return normalizeSemver(prefs.getString(_ignoredVersionKey) ?? '');
    } catch (_) {
      return '';
    }
  }

  static Future<void> setIgnoredVersion(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final norm = normalizeSemver(version);
      if (norm.isEmpty) {
        await prefs.remove(_ignoredVersionKey);
      } else {
        await prefs.setString(_ignoredVersionKey, norm);
      }
    } catch (_) {}
  }

  static Future<void> clearIgnoredVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_ignoredVersionKey);
    } catch (_) {}
  }

  static final RegExp _sha256HexRe = RegExp(r'^[0-9a-f]{64}$');

  static bool _isAllowedDownloadUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'https' || scheme == 'http') && uri.host.isNotEmpty;
  }

  static Future<({String? path, String? error, bool cancelled})> downloadApkToCache({
    required String apkUrl,
    required String filename,
    String expectedSha256 = '',
    void Function(int received, int total)? onProgress,
    Object? cancelToken,
  }) async {
    if (!AndroidNativeBridge.isAndroidNative) {
      return (path: null, error: '仅支持 Android 原生客户端内下载更新', cancelled: false);
    }
    if (!_isAllowedDownloadUrl(apkUrl)) {
      return (path: null, error: '未提供有效 APK 下载链接', cancelled: false);
    }
    final expectedHash = expectedSha256.trim().toLowerCase();
    if (!_sha256HexRe.hasMatch(expectedHash)) {
      return (
        path: null,
        error: '缺少有效的安装包 SHA256 校验值，已拒绝自动下载，请手动前往 GitHub Release 下载',
        cancelled: false,
      );
    }
    final dir = await AndroidNativeBridge.getDownloadsDir();
    if (dir == null || dir.isEmpty) {
      return (path: null, error: '无法访问应用下载缓存目录', cancelled: false);
    }
    final rawName = filename.trim().isEmpty ? 'tetrasync-update.apk' : filename.trim();
    final safeName = rawName.replaceAll(RegExp(r'[/\\:*?"<>|]+'), '_');
    final sep = dir.endsWith('/') ? '' : '/';
    final savePath = '$dir$sep$safeName';
    final dl = await PlatformBridge.downloadUrlToLocalFile(
      url: apkUrl,
      savePath: savePath,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    if (dl.cancelled) {
      return (path: null, error: null, cancelled: true);
    }
    if (!dl.ok) {
      return (path: null, error: dl.error ?? '下载安装包失败', cancelled: false);
    }
    final actualHash = await PlatformBridge.computeFileSha256(savePath);
    if (actualHash == null || actualHash != expectedHash) {
      await PlatformBridge.deleteLocalFile(savePath);
      return (path: null, error: '安装包 SHA256 校验失败，已删除损坏文件，请重试', cancelled: false);
    }
    return (path: savePath, error: null, cancelled: false);
  }

  static Future<({String? path, String? error, bool cancelled})> downloadWindowsZipToTemp({
    required String windowsUrl,
    required String filename,
    String expectedSha256 = '',
    void Function(int received, int total)? onProgress,
    Object? cancelToken,
  }) async {
    if (!WindowsUpdater.isWindowsNative) {
      return (path: null, error: '仅支持 Windows 原生客户端内下载更新', cancelled: false);
    }
    if (!_isAllowedDownloadUrl(windowsUrl)) {
      return (path: null, error: '当前 Release 暂未附带 Windows 便携版压缩包', cancelled: false);
    }
    final expectedHash = expectedSha256.trim().toLowerCase();
    if (!_sha256HexRe.hasMatch(expectedHash)) {
      return (
        path: null,
        error: '缺少有效的安装包 SHA256 校验值，已拒绝自动更新，请手动前往 GitHub Release 下载',
        cancelled: false,
      );
    }
    final dir = await WindowsUpdater.getUpdateTempDir();
    if (dir == null || dir.isEmpty) {
      return (path: null, error: '无法访问临时更新目录', cancelled: false);
    }
    final rawName = filename.trim().isEmpty ? 'tetrasync-windows-update.zip' : filename.trim();
    final safeName = rawName.replaceAll(RegExp(r'[/\\:*?"<>|]+'), '_');
    final savePath = '$dir\\$safeName';
    final dl = await PlatformBridge.downloadUrlToLocalFile(
      url: windowsUrl,
      savePath: savePath,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    if (dl.cancelled) {
      return (path: null, error: null, cancelled: true);
    }
    if (!dl.ok) {
      return (path: null, error: dl.error ?? '下载更新包失败', cancelled: false);
    }
    final actualHash = await PlatformBridge.computeFileSha256(savePath);
    if (actualHash == null || actualHash != expectedHash) {
      await PlatformBridge.deleteLocalFile(savePath);
      return (path: null, error: '安装包 SHA256 校验失败，已删除损坏文件，请重试', cancelled: false);
    }
    return (path: savePath, error: null, cancelled: false);
  }
}
