import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import 'app_fonts.dart';

enum FontLoadFailure {
  none,
  networkError,
  serverUnavailable,
  invalidFile,
}

class FontLoaderService {
  static final Set<String> _loadedFamilies = <String>{};
  static final Map<String, Future<bool>> _inFlight = <String, Future<bool>>{};
  static FontLoadFailure _lastFailure = FontLoadFailure.none;

  static FontLoadFailure get lastFailure => _lastFailure;

  static bool isLoaded(AppFontOption option) {
    final fam = option.fontFamily;
    if (fam == null || option.remoteFile == null) return true;
    return _loadedFamilies.contains(fam);
  }

  static Future<bool> ensureLoaded(
    AppFontOption option, {
    required String baseUrl,
    Dio? dio,
  }) async {
    final fam = option.fontFamily;
    final file = option.remoteFile;
    if (fam == null || file == null) {
      _lastFailure = FontLoadFailure.none;
      return true;
    }
    if (_loadedFamilies.contains(fam)) {
      _lastFailure = FontLoadFailure.none;
      return true;
    }

    final existing = _inFlight[fam];
    if (existing != null) return existing;

    final future = _downloadAndRegister(fam, file, baseUrl: baseUrl, dio: dio);
    _inFlight[fam] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(fam);
    }
  }

  static Future<bool> _downloadAndRegister(
    String family,
    String filename, {
    required String baseUrl,
    Dio? dio,
  }) async {
    final cleanBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleanBase.isEmpty) {
      _lastFailure = FontLoadFailure.networkError;
      return false;
    }

    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 60),
          ),
        );
    try {
      final resp = await client.get<List<int>>(
        '$cleanBase/static-fonts/$filename',
        options: Options(responseType: ResponseType.bytes),
      );
      final raw = resp.data;
      if (resp.statusCode != 200 || raw == null || raw.length < 1024) {
        _lastFailure = resp.statusCode == 404
            ? FontLoadFailure.serverUnavailable
            : FontLoadFailure.invalidFile;
        return false;
      }
      // Reject accidental HTML error responses
      if (raw[0] == 0x3C) {
        _lastFailure = FontLoadFailure.invalidFile;
        return false;
      }
      final bytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
      final loader = FontLoader(family);
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      _loadedFamilies.add(family);
      _lastFailure = FontLoadFailure.none;
      return true;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 404) {
        _lastFailure = FontLoadFailure.serverUnavailable;
      } else if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.response == null) {
        _lastFailure = FontLoadFailure.networkError;
      } else {
        _lastFailure = FontLoadFailure.serverUnavailable;
      }
      return false;
    } catch (_) {
      _lastFailure = FontLoadFailure.invalidFile;
      return false;
    }
  }
}
