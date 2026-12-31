import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../models/models.dart';
import '../config/app_update_service.dart';
import '../config/server_config.dart';
import '../platform/platform_bridge.dart';
import 'http_adapter.dart';
import 'token_store.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final String? errorCode;

  const ApiException(this.statusCode, this.message, {this.errorCode});

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException([String message = '未授权或登录已过期', String? errorCode])
      : super(401, message, errorCode: errorCode);
}

class BinaryFileApiException extends ApiException {
  const BinaryFileApiException([String message = '二进制文件不支持文本查看', String? errorCode])
      : super(415, message, errorCode: errorCode);
}

class DownloadCancelledException implements Exception {
  const DownloadCancelledException();
}

enum RefreshOutcome {
  refreshed,
  authInvalid,
  transientError,
}

class ApiClient {
  final Dio _dio;
  final Dio _refreshDio;
  final bool _ownsDio;
  final TokenStore tokenStore;
  final bool isWebPlatform;
  ServerConfig _serverConfig;
  VoidCallback? onSessionExpired;
  Completer<RefreshOutcome>? _refreshCompleter;
  DateTime? _lastTokenSuccessAt;
  DateTime? _lastTokenIssuedAt;
  DateTime? _lastRefreshCompletedAt;
  int _authEpoch = 0;
  static const String _webRefreshLockName = 'tetrasync_auth_refresh_v1';
  static const String _webRefreshDoneKey = 'ts_web_refresh_done_ms';

  ApiClient({
    required ServerConfig serverConfig,
    required this.tokenStore,
    Dio? dio,
    bool? isWebOverride,
    this.onSessionExpired,
  })  : _serverConfig = serverConfig,
        isWebPlatform = isWebOverride ?? kIsWeb,
        _ownsDio = dio == null,
        _dio = dio ?? Dio(),
        _refreshDio = Dio() {
    _dio.options = _dio.options.copyWith(
      baseUrl: _serverConfig.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 60),
    );
    if (dio == null) {
      configureDioAdapter(_dio);
    }
    _refreshDio.options = _dio.options;
    _refreshDio.httpClientAdapter = _dio.httpClientAdapter;
    _installInterceptors();
  }

  void dispose() {
    if (_ownsDio) {
      _dio.close(force: false);
    }
  }

  ServerConfig get serverConfig => _serverConfig;

  void updateServerConfig(ServerConfig config) {
    _serverConfig = config;
    _dio.options = _dio.options.copyWith(baseUrl: config.baseUrl);
    _refreshDio.options = _dio.options;
  }

  void _installInterceptors() {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (!isWebPlatform) {
            final tok = tokenStore.accessToken;
            if (tok != null && tok.isNotEmpty && !options.headers.containsKey('Authorization')) {
              options.headers['Authorization'] = 'Bearer $tok';
            }
          }
          handler.next(options);
        },
        onResponse: (response, handler) {
          final path = response.requestOptions.path;
          final status = response.statusCode ?? 0;
          final isPublicAuthProbe = path.contains('/api/v2/auth/bootstrap') ||
              path.contains('/api/v2/auth/logout') ||
              path.contains('/health');
          if (status >= 200 && status < 300 && !isPublicAuthProbe) {
            _lastTokenSuccessAt = DateTime.now();
          }
          handler.next(response);
        },
        onError: (err, handler) async {
          final status = err.response?.statusCode ?? 0;
          final path = err.requestOptions.path;
          final alreadyRetried = err.requestOptions.extra['_retried'] == true;
          final isAuthEndpoint = path.contains('/api/v2/auth/login') ||
              path.contains('/api/v2/auth/refresh') ||
              path.contains('/api/v2/auth/logout');

          if (status == 401 && !isAuthEndpoint && !alreadyRetried) {
            final outcome = await _tryRefreshDetailedLocked();
            if (outcome == RefreshOutcome.refreshed) {
              final retryOpts = err.requestOptions;
              retryOpts.extra['_retried'] = true;
              if (!isWebPlatform && tokenStore.accessToken != null) {
                retryOpts.headers['Authorization'] = 'Bearer ${tokenStore.accessToken}';
              }
              try {
                final resp = await _refreshDio.fetch(retryOpts);
                handler.resolve(resp);
                return;
              } catch (retryErr) {
                if (retryErr is DioException) {
                  handler.next(retryErr);
                  return;
                }
              }
            } else if (outcome == RefreshOutcome.authInvalid) {
              await tokenStore.clear();
              onSessionExpired?.call();
            }
          }
          handler.next(err);
        },
      ),
    );
  }

  Future<bool> refreshSessionLocked() async =>
      (await _tryRefreshDetailedLocked()) == RefreshOutcome.refreshed;

  Future<RefreshOutcome> _tryRefreshDetailedLocked() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    final recentRefresh = _lastRefreshCompletedAt;
    if (recentRefresh != null &&
        DateTime.now().difference(recentRefresh) < const Duration(seconds: 3)) {
      return RefreshOutcome.refreshed;
    }
    final completer = Completer<RefreshOutcome>();
    _refreshCompleter = completer;
    try {
      Future<RefreshOutcome> runRefresh() async {
        if (isWebPlatform) {
          final lastCrossTabMs = PlatformBridge.readWebStorageInt(_webRefreshDoneKey);
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (lastCrossTabMs != null &&
              nowMs >= lastCrossTabMs &&
              nowMs - lastCrossTabMs < 5000) {
            final now = DateTime.now();
            _lastRefreshCompletedAt = now;
            _lastTokenIssuedAt = now;
            _lastTokenSuccessAt = now;
            return RefreshOutcome.refreshed;
          }
        }
        final res = await _performRefreshSessionDetailed();
        if (res == RefreshOutcome.refreshed) {
          final now = DateTime.now();
          _lastRefreshCompletedAt = now;
          _lastTokenIssuedAt = now;
          if (isWebPlatform) {
            PlatformBridge.writeWebStorageInt(
              _webRefreshDoneKey,
              now.millisecondsSinceEpoch,
            );
          }
        }
        return res;
      }

      final result = isWebPlatform
          ? await PlatformBridge.runWithCrossTabAuthLock(
              lockName: _webRefreshLockName,
              task: runRefresh,
            )
          : await runRefresh();
      completer.complete(result);
      return result;
    } catch (_) {
      completer.complete(RefreshOutcome.transientError);
      return RefreshOutcome.transientError;
    } finally {
      _refreshCompleter = null;
    }
  }

  Future<void> ensureFreshSessionIfNeeded({
    Duration maxAge = const Duration(minutes: 20),
  }) async {
    final last = _lastTokenIssuedAt ?? _lastTokenSuccessAt;
    if (last != null && DateTime.now().difference(last) < maxAge) {
      return;
    }
    final outcome = await _tryRefreshDetailedLocked();
    if (outcome == RefreshOutcome.authInvalid) {
      await tokenStore.clear();
      onSessionExpired?.call();
    }
  }

  Future<bool> tryRefreshSession() async =>
      (await _tryRefreshDetailedLocked()) == RefreshOutcome.refreshed;

  Future<RefreshOutcome> tryRefreshSessionDetailed() =>
      _tryRefreshDetailedLocked();

  Future<RefreshOutcome> _performRefreshSessionDetailed() async {
    final capturedEpoch = _authEpoch;
    final storedRefresh = isWebPlatform ? null : await tokenStore.readRefreshToken();
    if (!isWebPlatform && (storedRefresh == null || storedRefresh.isEmpty)) {
      return RefreshOutcome.authInvalid;
    }

    Future<RefreshOutcome> attemptRefresh({required bool allowRotationRetry}) async {
      try {
        final resp = await _refreshDio.post<Map<String, dynamic>>(
          '/api/v2/auth/refresh',
          data: storedRefresh != null
              ? {'refresh_token': storedRefresh}
              : const <String, dynamic>{},
        );
        final data = resp.data;
        if (resp.statusCode == 200 && data != null) {
          if (_authEpoch != capturedEpoch) {
            // Logout or re-login occurred while refresh was in flight; discard stale tokens.
            return RefreshOutcome.transientError;
          }
          final loginRes = LoginResult.fromJson(data);
          final nextRefresh = loginRes.tokens.refreshToken.isNotEmpty
              ? loginRes.tokens.refreshToken
              : (storedRefresh ?? '');
          await tokenStore.saveTokens(
            accessToken: loginRes.tokens.accessToken,
            refreshToken: nextRefresh,
          );
          if (!isWebPlatform) {
            await tokenStore.saveCachedUserJson(jsonEncode(loginRes.user.toJson()));
          }
          _lastTokenSuccessAt = DateTime.now();
          return RefreshOutcome.refreshed;
        }
        return RefreshOutcome.transientError;
      } on DioException catch (e) {
        final code = e.response?.statusCode ?? 0;
        if (code == 401 || code == 403) {
          final detail = (e.response?.data is Map)
              ? (e.response?.data['detail']?.toString() ?? '')
              : '';
          if (allowRotationRetry &&
              detail.toLowerCase().contains('recently rotated')) {
            await Future<void>.delayed(const Duration(milliseconds: 180));
            return attemptRefresh(allowRotationRetry: false);
          }
          return RefreshOutcome.authInvalid;
        }
        return RefreshOutcome.transientError;
      } catch (_) {
        return RefreshOutcome.transientError;
      }
    }

    return attemptRefresh(allowRotationRetry: true);
  }

  Never _throwDioError(DioException err) {
    final code = err.response?.statusCode ?? 0;
    String msg = err.message ?? '网络请求失败';
    String? errorCode;
    final data = err.response?.data;
    if (data is Map) {
      if (data['detail'] != null) {
        msg = data['detail'].toString();
      }
      final rawCode = data['error_code'];
      if (rawCode != null && rawCode.toString().trim().isNotEmpty) {
        errorCode = rawCode.toString().trim();
      }
    } else if (data is String && data.isNotEmpty) {
      msg = data;
    }
    if (code == 401) throw UnauthorizedException(msg, errorCode);
    if (code == 415) throw BinaryFileApiException(msg, errorCode);
    throw ApiException(code, msg, errorCode: errorCode);
  }

  Future<T> _exec<T>(Future<Response<dynamic>> Function() call, T Function(dynamic data) mapper) async {
    try {
      final resp = await call();
      try {
        return mapper(resp.data);
      } on ApiException {
        rethrow;
      } catch (_) {
        throw ApiException(
          resp.statusCode ?? 502,
          '服务端响应格式异常，请确认网关地址与服务状态',
        );
      }
    } on DioException catch (e) {
      _throwDioError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // Auth
  // ---------------------------------------------------------------------------
  Future<LoginResult> login({
    required String username,
    required String password,
    String deviceInfo = '',
  }) async {
    final res = await _exec(
      () => _dio.post<dynamic>(
        '/api/v2/auth/login',
        data: {
          'username': username,
          'password': password,
          'device_info': deviceInfo,
        },
      ),
      (data) => LoginResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
    _authEpoch += 1;
    await tokenStore.saveTokens(
      accessToken: res.tokens.accessToken,
      refreshToken: res.tokens.refreshToken,
    );
    if (!isWebPlatform) {
      await tokenStore.saveCachedUserJson(jsonEncode(res.user.toJson()));
    }
    final now = DateTime.now();
    _lastTokenSuccessAt = now;
    _lastTokenIssuedAt = now;
    return res;
  }

  Future<void> logout() async {
    _authEpoch += 1;
    _lastTokenSuccessAt = null;
    _lastTokenIssuedAt = null;
    _lastRefreshCompletedAt = null;
    final rt = isWebPlatform ? null : await tokenStore.readRefreshToken();
    try {
      await _dio.post<dynamic>(
        '/api/v2/auth/logout',
        data: rt != null ? {'refresh_token': rt} : const <String, dynamic>{},
      );
    } catch (_) {}
    await tokenStore.clear();
  }

  Future<UserProfile> getMe() async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/auth/me'),
      (data) => UserProfile.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<bool> getBootstrapStatus() async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/auth/bootstrap/status'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return map['needs_bootstrap'] == true;
      },
    );
  }

  Future<LoginResult> bootstrapInitialAdmin({
    required String username,
    required String password,
    String displayName = '',
    String deviceInfo = '',
  }) async {
    final res = await _exec(
      () => _dio.post<dynamic>(
        '/api/v2/auth/bootstrap',
        data: {
          'username': username,
          'password': password,
          'display_name': displayName,
          'device_info': deviceInfo,
        },
      ),
      (data) => LoginResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
    await tokenStore.saveTokens(
      accessToken: res.tokens.accessToken,
      refreshToken: res.tokens.refreshToken,
    );
    if (!isWebPlatform) {
      await tokenStore.saveCachedUserJson(jsonEncode(res.user.toJson()));
    }
    _lastTokenSuccessAt = DateTime.now();
    return res;
  }

  Future<UserProfile> updateMyProfile({
    String? username,
    String? displayName,
  }) async {
    final body = <String, dynamic>{};
    if (username != null) body['username'] = username;
    if (displayName != null) body['display_name'] = displayName;
    return _exec(
      () => _dio.patch<dynamic>('/api/v2/auth/me/profile', data: body),
      (data) => UserProfile.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<LoginResult> changeMyPassword({
    required String currentPassword,
    required String newPassword,
    bool revokeOtherSessions = true,
    String deviceInfo = '',
  }) async {
    final res = await _exec(
      () => _dio.post<dynamic>(
        '/api/v2/auth/me/password',
        data: {
          'current_password': currentPassword,
          'new_password': newPassword,
          'revoke_other_sessions': revokeOtherSessions,
          'device_info': deviceInfo,
        },
      ),
      (data) => LoginResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
    await tokenStore.saveTokens(
      accessToken: res.tokens.accessToken,
      refreshToken: res.tokens.refreshToken,
    );
    if (!isWebPlatform) {
      await tokenStore.saveCachedUserJson(jsonEncode(res.user.toJson()));
    }
    _lastTokenSuccessAt = DateTime.now();
    return res;
  }

  Future<HostNode?> renameNode({
    required String nodeId,
    required String name,
  }) async {
    return _exec(
      () => _dio.patch<dynamic>(
        '/api/v2/nodes/${Uri.encodeComponent(nodeId)}/name',
        data: {'name': name},
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final rawNode = map['node'];
        if (rawNode is Map) {
          return HostNode.fromJson(Map<String, dynamic>.from(rawNode));
        }
        return null;
      },
    );
  }

  Future<
      ({
        bool discordConfigured,
        bool discordWebhookEnabled,
        String discordWebhookMasked,
        bool ntfyConfigured,
        bool ntfyEnabled,
        String ntfyUrlMasked,
        List<String> ntfyNodes,
        bool notifyCommandConfigured,
        List<String> availableExternalChannels,
        List<String> externalChannels,
        double minRunSeconds,
        double askQuestionDelaySeconds,
        bool canPersist,
      })> getNotificationStatus() async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/notifications/status'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final rawNodes = map['ntfy_nodes'] as List<dynamic>? ?? const [];
        final rawAvailExt = map['available_external_channels'] as List<dynamic>? ?? const [];
        final rawExt = map['external_channels'] as List<dynamic>? ?? const [];
        return (
          discordConfigured: map['discord_configured'] == true,
          discordWebhookEnabled: map['discord_webhook_enabled'] != false,
          discordWebhookMasked: map['discord_webhook_masked']?.toString() ?? '',
          ntfyConfigured: map['ntfy_configured'] == true,
          ntfyEnabled: map['ntfy_enabled'] != false,
          ntfyUrlMasked: map['ntfy_url_masked']?.toString() ?? '',
          ntfyNodes: rawNodes.map((e) => e.toString()).toList(),
          notifyCommandConfigured: map['notify_command_configured'] == true,
          availableExternalChannels: rawAvailExt.map((e) => e.toString()).toList(),
          externalChannels: rawExt.map((e) => e.toString()).toList(),
          minRunSeconds: (map['min_run_seconds'] as num?)?.toDouble() ?? 15.0,
          askQuestionDelaySeconds:
              (map['ask_question_delay_seconds'] as num?)?.toDouble() ?? 10.0,
          canPersist: map['can_persist'] == true,
        );
      },
    );
  }

  Future<
      ({
        bool ok,
        bool persisted,
        bool discordConfigured,
        bool discordWebhookEnabled,
        String discordWebhookMasked,
        bool ntfyConfigured,
        bool ntfyEnabled,
        String ntfyUrlMasked,
        List<String> externalChannels,
        double minRunSeconds,
        double askQuestionDelaySeconds,
      })> updateNotificationConfig({
    String? discordWebhookUrl,
    bool clearDiscord = false,
    List<String>? externalChannels,
    bool? ntfyEnabled,
    bool? discordWebhookEnabled,
    double? minRunSeconds,
    double? askQuestionDelaySeconds,
  }) async {
    final payload = <String, dynamic>{};
    if (clearDiscord) {
      payload['clear_discord'] = true;
    } else if (discordWebhookUrl != null) {
      payload['discord_webhook_url'] = discordWebhookUrl;
    }
    if (externalChannels != null) {
      payload['external_channels'] = externalChannels;
    }
    if (ntfyEnabled != null) {
      payload['ntfy_enabled'] = ntfyEnabled;
    }
    if (discordWebhookEnabled != null) {
      payload['discord_webhook_enabled'] = discordWebhookEnabled;
    }
    if (minRunSeconds != null) {
      payload['min_run_seconds'] = minRunSeconds;
    }
    if (askQuestionDelaySeconds != null) {
      payload['ask_question_delay_seconds'] = askQuestionDelaySeconds;
    }
    return _exec(
      () => _dio.put<dynamic>('/api/v2/notifications/config', data: payload),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final rawExt = map['external_channels'] as List<dynamic>? ?? const [];
        return (
          ok: map['ok'] == true,
          persisted: map['persisted'] == true,
          discordConfigured: map['discord_configured'] == true,
          discordWebhookEnabled: map['discord_webhook_enabled'] != false,
          discordWebhookMasked: map['discord_webhook_masked']?.toString() ?? '',
          ntfyConfigured: map['ntfy_configured'] == true,
          ntfyEnabled: map['ntfy_enabled'] != false,
          ntfyUrlMasked: map['ntfy_url_masked']?.toString() ?? '',
          externalChannels: rawExt.map((e) => e.toString()).toList(),
          minRunSeconds: (map['min_run_seconds'] as num?)?.toDouble() ?? 15.0,
          askQuestionDelaySeconds:
              (map['ask_question_delay_seconds'] as num?)?.toDouble() ?? 10.0,
        );
      },
    );
  }

  Future<(bool ok, String message)> sendTestNotification({String? channel}) async {
    final clean = (channel ?? '').trim();
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/notifications/test',
        data: clean.isNotEmpty ? {'channel': clean} : null,
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<AssistantOverview> getAssistantOverview({bool refreshQuota = false}) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/assistant/overview',
        queryParameters: refreshQuota ? {'refresh_quota': true} : null,
      ),
      (data) => AssistantOverview.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<(bool ok, String message)> runAssistantAction(
    String action, [
    Map<String, dynamic>? payload,
  ]) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/assistant/action',
        data: <String, dynamic>{
          'action': action,
          if (payload != null) ...payload,
        },
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<GatewayExtensionsStatus> getExtensions() async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/extensions'),
      (data) => GatewayExtensionsStatus.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<Map<String, dynamic>> getAdminExtensions() async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/admin/extensions'),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<Map<String, dynamic>> updateAdminExtensions(Map<String, dynamic> extensionsPayload) async {
    return _exec(
      () => _dio.put<dynamic>('/api/v2/admin/extensions', data: <String, dynamic>{
        'extensions': extensionsPayload,
      }),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<Map<String, dynamic>> getAssistantSettings() async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/assistant/settings'),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<({bool ok, String message, Map<String, dynamic>? settings})> updateAssistantSettings({
    required String plugin,
    required Map<String, dynamic> data,
  }) async {
    return _exec(
      () => _dio.put<dynamic>(
        '/api/v2/assistant/settings',
        data: <String, dynamic>{
          'plugin': plugin,
          'data': data,
        },
      ),
      (raw) {
        final map = Map<String, dynamic>.from(raw as Map);
        final next = map['settings'] is Map
            ? Map<String, dynamic>.from(map['settings'] as Map)
            : null;
        return (
          ok: map['ok'] == true,
          message: map['message']?.toString() ?? '',
          settings: next,
        );
      },
    );
  }

  Future<AppReleaseInfo> getAppLatestRelease({bool force = false}) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/app/latest',
        queryParameters: {'force': force},
      ),
      (data) => AppReleaseInfo.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  // ---------------------------------------------------------------------------
  // Nodes
  // ---------------------------------------------------------------------------
  Future<(List<HostNode>, String)> getNodes({bool forceRefresh = false}) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes',
        queryParameters: forceRefresh ? {'refresh': true} : null,
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final rawNodes = map['nodes'] as List<dynamic>? ?? const [];
        final nodes = rawNodes
            .whereType<Map>()
            .map((e) => HostNode.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        return (nodes, map['default_node']?.toString() ?? '');
      },
    );
  }

  Future<bool> probeGatewayHealth(
    String candidateBaseUrl, {
    Duration timeout = const Duration(milliseconds: 350),
  }) async {
    final cleanUrl = candidateBaseUrl.trim();
    if (cleanUrl.isEmpty) return false;
    final probeDio = Dio(
      BaseOptions(
        baseUrl: cleanUrl,
        connectTimeout: timeout,
        receiveTimeout: timeout,
      ),
    );
    try {
      final resp = await probeDio.get<dynamic>('/api/v2/health');
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      probeDio.close(force: true);
    }
  }

  Future<List<HostNode>> getAdminNodes({bool includeAll = false}) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/admin/nodes',
        queryParameters: includeAll ? {'include_all': true} : null,
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final rawNodes = map['nodes'] as List<dynamic>? ?? const [];
        return rawNodes
            .whereType<Map>()
            .map((e) => HostNode.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      },
    );
  }

  Future<List<UserProfile>> getAdminUsers() async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/admin/users'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final rawUsers = map['users'] as List<dynamic>? ?? const [];
        return rawUsers
            .whereType<Map>()
            .map((e) => UserProfile.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      },
    );
  }

  Future<UserProfile> createAdminUser({
    required String username,
    required String password,
    String displayName = '',
    String role = 'member',
    String defaultNode = '',
    List<UserPermissionGrant> nodes = const [],
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/admin/users',
        data: {
          'username': username,
          'password': password,
          'display_name': displayName,
          'role': role,
          'default_node': defaultNode,
          'nodes': nodes.map((e) => e.toJson()).toList(),
        },
      ),
      (data) => UserProfile.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<UserProfile> updateAdminUserPermissions({
    required String username,
    required List<UserPermissionGrant> nodes,
    String defaultNode = '',
  }) async {
    return _exec(
      () => _dio.put<dynamic>(
        '/api/v2/admin/users/${Uri.encodeComponent(username)}/permissions',
        data: {
          'nodes': nodes.map((e) => e.toJson()).toList(),
          'default_node': defaultNode,
        },
      ),
      (data) => UserProfile.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<int> revokeAdminUserSessions(String username) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/admin/users/${Uri.encodeComponent(username)}/revoke-sessions',
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['revoked_count'] as num?)?.toInt() ?? 0;
      },
    );
  }

  Future<int> resetAdminUserPassword({
    required String username,
    required String password,
    bool revokeSessions = true,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/admin/users/${Uri.encodeComponent(username)}/password',
        data: {
          'password': password,
          'revoke_sessions': revokeSessions,
        },
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['revoked_count'] as num?)?.toInt() ?? 0;
      },
    );
  }

  Future<GatewayUpdateStatus> getGatewayUpdateStatus({bool force = false}) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/admin/gateway/update/status',
        queryParameters: {'force': force},
      ),
      (data) => GatewayUpdateStatus.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<GatewayUpdateApplyResult> applyGatewayUpdate({bool force = false}) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/admin/gateway/update/apply',
        data: {'force': force},
        options: Options(receiveTimeout: const Duration(minutes: 3)),
      ),
      (data) => GatewayUpdateApplyResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<GatewayUpdateStatus> updateGatewayAutoUpdateConfig({
    required bool enabled,
    int? checkIntervalSeconds,
    int? idleSeconds,
  }) async {
    final body = <String, dynamic>{
      'auto_update_enabled': enabled,
      if (checkIntervalSeconds != null)
        'auto_update_check_interval_seconds': checkIntervalSeconds,
      if (idleSeconds != null) 'auto_update_idle_seconds': idleSeconds,
    };
    return _exec(
      () => _dio.put<dynamic>('/api/v2/admin/gateway/update/config', data: body),
      (data) => GatewayUpdateStatus.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<NodeUpdateStatus> getNodeUpdateStatus(
    String nodeId, {
    bool fetch = true,
    bool adminMaintenance = false,
  }) async {
    final path = adminMaintenance
        ? '/api/v2/admin/nodes/$nodeId/update/status'
        : '/api/v2/nodes/$nodeId/update/status';
    return _exec(
      () => _dio.get<dynamic>(
        path,
        queryParameters: {'fetch': fetch},
      ),
      (data) => NodeUpdateStatus.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<NodeUpdateApplyResult> applyNodeUpdate(
    String nodeId, {
    bool force = false,
    bool adminMaintenance = false,
  }) async {
    final path = adminMaintenance
        ? '/api/v2/admin/nodes/$nodeId/update/apply'
        : '/api/v2/nodes/$nodeId/update/apply';
    return _exec(
      () => _dio.post<dynamic>(
        path,
        data: {'force': force},
      ),
      (data) => NodeUpdateApplyResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  // ---------------------------------------------------------------------------
  // Sessions & Messages
  // ---------------------------------------------------------------------------
  Future<SessionTreeData> getSessionTree(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/sessions'),
      (data) => SessionTreeData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<(bool ok, String sessionId, String message)> createSession(
    String nodeId, {
    required String content,
    String? model,
    String? executionModel,
    String mode = 'auto',
    String? effort,
    String? workspacePath,
    String? rootId,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions',
        data: {
          'content': content,
          if (model != null && model.isNotEmpty) 'model': model,
          if (executionModel != null && executionModel.isNotEmpty) 'execution_model': executionModel,
          'mode': mode,
          if (effort != null && effort.isNotEmpty && effort != 'default') 'effort': effort,
          if (workspacePath != null && workspacePath.isNotEmpty) 'workspace_path': workspacePath,
          if (rootId != null && rootId.isNotEmpty) 'root_id': rootId,
        },
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          map['ok'] == true,
          map['session_id']?.toString() ?? '',
          map['message']?.toString() ?? '',
        );
      },
    );
  }

  Future<SessionMessagesPage> getSessionMessages(
    String nodeId,
    String sessionId, {
    int? beforeStep,
    int? includeStep,
    int limit = 60,
  }) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/messages',
        queryParameters: {
          if (beforeStep != null) 'before_step': beforeStep,
          if (includeStep != null) 'include_step': includeStep,
          'limit': limit,
        },
      ),
      (data) => SessionMessagesPage.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<SessionSearchResult> searchNodeSessions(
    String nodeId, {
    required String query,
    int limit = 30,
    bool includeArchived = false,
    String? sessionId,
  }) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/search',
        queryParameters: {
          'q': query,
          'limit': limit,
          if (includeArchived) 'include_archived': true,
          if (sessionId != null && sessionId.isNotEmpty) 'session_id': sessionId,
        },
      ),
      (data) => SessionSearchResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<List<ArchivedSessionItem>> getArchivedSessions(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/sessions/archived'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final raw = map['items'] as List<dynamic>? ?? const [];
        return raw
            .whereType<Map>()
            .map((e) => ArchivedSessionItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      },
    );
  }

  Future<void> restoreSession(String nodeId, String sessionId) async {
    await _exec<void>(
      () => _dio.post<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/restore'),
      (_) {},
    );
  }

  Future<RevertPreviewData> getRevertPreview(
    String nodeId,
    String sessionId, {
    required int stepIndex,
  }) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/revert-preview',
        queryParameters: {'step_index': stepIndex},
      ),
      (data) => RevertPreviewData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<(bool ok, String message)> revertSessionToStep(
    String nodeId,
    String sessionId, {
    required int stepIndex,
    bool conversationOnly = true,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/revert',
        data: {
          'step_index': stepIndex,
          'conversation_only': conversationOnly,
        },
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<(bool ok, String newSessionId, String message)> forkSession(
    String nodeId,
    String sessionId,
  ) async {
    return _exec(
      () => _dio.post<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/fork'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          map['ok'] == true,
          map['new_session_id']?.toString() ?? '',
          map['message']?.toString() ?? '',
        );
      },
    );
  }

  Future<NodeExtensionsData> getNodeExtensions(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/extensions'),
      (data) => NodeExtensionsData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<(bool ok, String message)> toggleNodeMcp(
    String nodeId, {
    required String serverName,
    required bool enabled,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/extensions/mcp/toggle',
        data: {'server_name': serverName, 'enabled': enabled},
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<(bool ok, String message)> refreshNodeMcp(String nodeId) async {
    return _exec(
      () => _dio.post<dynamic>('/api/v2/nodes/$nodeId/extensions/mcp/refresh'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<RemoteOAuthStartData> startNodeRemoteOAuth(
    String nodeId, {
    required String name,
    String targetType = 'auto',
    String provider = 'google',
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/extensions/oauth/start',
        data: {
          'name': name,
          'target_type': targetType,
          'provider': provider,
        },
      ),
      (data) => RemoteOAuthStartData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<(bool ok, String message)> completeNodeRemoteOAuth(
    String nodeId, {
    required String name,
    required String targetType,
    required String codeOrUrl,
    String state = '',
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/extensions/oauth/complete',
        data: {
          'name': name,
          'target_type': targetType,
          'code_or_url': codeOrUrl,
          if (state.isNotEmpty) 'state': state,
        },
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<RemoteOAuthStartData> startAccountOAuthSwitch(String nodeId) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/account/oauth/start',
        options: Options(
          connectTimeout: const Duration(seconds: 40),
          receiveTimeout: const Duration(seconds: 40),
        ),
      ),
      (data) => RemoteOAuthStartData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<(bool ok, String message)> completeAccountOAuthSwitch(
    String nodeId, {
    required String codeOrUrl,
    bool autoRestartEngine = true,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/account/oauth/complete',
        data: {
          'code_or_url': codeOrUrl,
          'auto_restart_engine': autoRestartEngine,
        },
        options: Options(
          connectTimeout: const Duration(seconds: 45),
          receiveTimeout: const Duration(seconds: 45),
        ),
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<(bool ok, String message)> relayAccountOAuthCallback(
    String nodeId, {
    required String callbackUrl,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/account/oauth/relay',
        data: {'callback_url': callbackUrl},
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<(bool ok, String message)> restartNodeEngine(String nodeId) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/engine/restart',
        options: Options(
          connectTimeout: const Duration(seconds: 40),
          receiveTimeout: const Duration(seconds: 40),
        ),
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<(bool ok, String message)> sendMessage(
    String nodeId,
    String sessionId, {
    required String content,
    String? model,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/messages',
        data: {
          'content': content,
          if (model != null && model.isNotEmpty) 'model': model,
        },
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<({bool ok, String message, bool queued, int queuePosition})> sendMessageWithMode(
    String nodeId,
    String sessionId, {
    required String content,
    String? model,
    String? executionModel,
    String? mode,
    String? effort,
    String deliveryMode = 'queue',
    bool interrupt = false,
    String? clientMsgId,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/messages',
        data: {
          'content': content,
          if (model != null && model.isNotEmpty) 'model': model,
          if (executionModel != null && executionModel.isNotEmpty) 'execution_model': executionModel,
          if (mode != null && mode.isNotEmpty) 'mode': mode,
          if (effort != null && effort.isNotEmpty && effort != 'default') 'effort': effort,
          'delivery_mode': deliveryMode,
          if (interrupt) 'interrupt': true,
          if (clientMsgId != null && clientMsgId.isNotEmpty) 'client_msg_id': clientMsgId,
        },
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          ok: map['ok'] == true,
          message: map['message']?.toString() ?? '',
          queued: map['queued'] == true,
          queuePosition: (map['queue_position'] as num?)?.toInt() ?? 0,
        );
      },
    );
  }

  Future<({
    bool ok,
    String answer,
    String model,
    String message,
    String branchId,
    bool isNativeBranch,
    bool isRunning,
  })> askBtw(
    String nodeId,
    String sessionId, {
    required String question,
    String? model,
    List<({String role, String content})> history = const [],
    String? branchId,
    bool asyncMode = false,
  }) async {
    final targetSid = sessionId.trim().isNotEmpty ? sessionId.trim() : '_none';
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$targetSid/btw',
        data: {
          'question': question,
          if (model != null && model.isNotEmpty) 'model': model,
          if (history.isNotEmpty)
            'history': [
              for (final h in history) {'role': h.role, 'content': h.content},
            ],
          if (branchId != null && branchId.isNotEmpty) 'branch_id': branchId,
          if (asyncMode) 'async_mode': true,
        },
        options: Options(receiveTimeout: const Duration(seconds: 100)),
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          ok: map['ok'] == true,
          answer: map['answer']?.toString() ?? '',
          model: map['model']?.toString() ?? '',
          message: map['message']?.toString() ?? '',
          branchId: map['branch_id']?.toString() ?? '',
          isNativeBranch: map['is_native_branch'] == true,
          isRunning: map['is_running'] == true,
        );
      },
    );
  }

  Future<({
    bool supportsNativeBranches,
    List<({String branchId, String title, double updatedAt, int stepCount, bool isRunning})> branches,
  })> getBtwBranches(String nodeId, String sessionId) async {
    final targetSid = sessionId.trim().isNotEmpty ? sessionId.trim() : '_none';
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/sessions/$targetSid/btw/branches'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final rawList = (map['branches'] as List?) ?? const [];
        return (
          supportsNativeBranches: map['supports_native_branches'] == true,
          branches: [
            for (final raw in rawList)
              if (raw is Map)
                (
                  branchId: raw['branch_id']?.toString() ?? '',
                  title: raw['title']?.toString() ?? '顺便问',
                  updatedAt: (raw['updated_at'] as num?)?.toDouble() ?? 0.0,
                  stepCount: (raw['step_count'] as num?)?.toInt() ?? 0,
                  isRunning: raw['is_running'] == true,
                ),
          ],
        );
      },
    );
  }

  Future<({
    bool ok,
    String branchId,
    bool isRunning,
    List<({String role, String content, String thinking, String status, int stepIndex})> messages,
    String message,
  })> getBtwBranchMessages(String nodeId, String sessionId, String branchId) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/btw/branches/$branchId/messages',
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final rawMsgs = (map['messages'] as List?) ?? const [];
        return (
          ok: map['ok'] != false,
          branchId: map['branch_id']?.toString() ?? branchId,
          isRunning: map['is_running'] == true,
          messages: [
            for (final raw in rawMsgs)
              if (raw is Map)
                (
                  role: raw['role']?.toString() ?? 'assistant',
                  content: raw['content']?.toString() ?? '',
                  thinking: raw['thinking']?.toString() ?? '',
                  status: raw['status']?.toString() ?? '',
                  stepIndex: (raw['step_index'] as num?)?.toInt() ?? 0,
                ),
          ],
          message: map['message']?.toString() ?? '',
        );
      },
    );
  }

  Future<({bool ok, String message})> stopBtwBranch(
    String nodeId,
    String sessionId,
    String branchId,
  ) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/btw/branches/$branchId/stop',
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          ok: map['ok'] == true,
          message: map['message']?.toString() ?? '',
        );
      },
    );
  }

  Future<({bool ok, String message})> deleteBtwBranch(
    String nodeId,
    String sessionId,
    String branchId,
  ) async {
    return _exec(
      () => _dio.delete<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/btw/branches/$branchId',
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          ok: map['ok'] == true,
          message: map['message']?.toString() ?? '',
        );
      },
    );
  }

  Future<SessionQueueData> getSessionQueue(String nodeId, String sessionId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/queue'),
      (data) => SessionQueueData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<SessionQueueData> updateQueuedMessage(
    String nodeId,
    String sessionId,
    String itemId,
    String content,
  ) async {
    return _exec(
      () => _dio.put<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/queue/$itemId',
        data: {'content': content},
      ),
      (data) => SessionQueueData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<SessionQueueData> deleteQueuedMessage(String nodeId, String sessionId, String itemId) async {
    return _exec(
      () => _dio.delete<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/queue/$itemId'),
      (data) => SessionQueueData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<SessionQueueData> clearSessionQueue(String nodeId, String sessionId) async {
    return _exec(
      () => _dio.delete<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/queue'),
      (data) => SessionQueueData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<SessionQueueData> setSessionQueuePaused(
    String nodeId,
    String sessionId, {
    required bool paused,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/queue/pause',
        data: {'paused': paused},
      ),
      (data) => SessionQueueData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<(bool ok, String message)> sendQueuedMessageNow(
    String nodeId,
    String sessionId,
    String itemId,
  ) async {
    return _exec(
      () => _dio.post<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/queue/$itemId/send-now'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<(bool ok, String message)> stopSession(String nodeId, String sessionId) async {
    return _exec(
      () => _dio.post<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/stop'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<(bool ok, String message)> deleteSession(
    String nodeId,
    String sessionId, {
    bool purgeDisk = false,
  }) async {
    return _exec(
      () => _dio.delete<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId',
        queryParameters: {'purge_disk': purgeDisk},
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (map['ok'] == true, map['message']?.toString() ?? '');
      },
    );
  }

  Future<({bool ok, bool isPinned, String message})> setSessionPinned(
    String nodeId,
    String sessionId, {
    required bool pinned,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/pin',
        data: {'pinned': pinned},
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          ok: map['ok'] == true,
          isPinned: map['is_pinned'] == true,
          message: map['message']?.toString() ?? '',
        );
      },
    );
  }

  Future<({bool ok, String title, String message})> renameSession(
    String nodeId,
    String sessionId, {
    required String title,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/rename',
        data: {'title': title},
      ),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          ok: map['ok'] == true,
          title: map['title']?.toString() ?? title,
          message: map['message']?.toString() ?? '',
        );
      },
    );
  }

  Future<PendingApprovalsData> getPendingApprovals(
    String nodeId,
    String sessionId,
  ) async {
    try {
      return await _exec(
        () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/approvals'),
        (data) => PendingApprovalsData.fromJson(Map<String, dynamic>.from(data as Map)),
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        return PendingApprovalsData(sessionId: sessionId, supported: false);
      }
      rethrow;
    }
  }

  Future<ApprovalDecisionResult> resolveToolApproval(
    String nodeId,
    String sessionId, {
    required String trajectoryId,
    required int stepIndex,
    required String interactionField,
    required String decision,
    String scope = 'once',
    String denyReason = '',
    String? editedTarget,
    bool sandboxOverride = false,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/approvals/resolve',
        data: {
          'trajectory_id': trajectoryId,
          'step_index': stepIndex,
          'interaction_field': interactionField,
          'decision': decision,
          'scope': scope,
          if (denyReason.trim().isNotEmpty) 'deny_reason': denyReason.trim(),
          if (editedTarget != null && editedTarget.trim().isNotEmpty) 'edited_target': editedTarget.trim(),
          if (sandboxOverride) 'sandbox_override': true,
        },
      ),
      (data) => ApprovalDecisionResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  // ---------------------------------------------------------------------------
  // Uploads, Files, Media, Git, Quota
  // ---------------------------------------------------------------------------
  Future<UploadResult> uploadFile(
    String nodeId,
    String sessionId, {
    required String filename,
    required Uint8List bytes,
  }) async {
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
    });
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/uploads',
        data: formData,
      ),
      (data) => UploadResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<void> removeUploadedFile(
    String nodeId,
    String sessionId, {
    required String path,
  }) async {
    await _exec<void>(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/uploads/remove',
        data: {'path': path},
      ),
      (_) {},
    );
  }

  Future<List<FileRootItem>> getFileRoots(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/files/roots'),
      (data) => (data as List<dynamic>)
          .whereType<Map>()
          .map((e) => FileRootItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Future<WorkspaceBrowseData> browseWorkspaces(
    String nodeId, {
    String path = '',
    bool showHidden = false,
  }) async {
    final params = <String, dynamic>{};
    if (path.isNotEmpty) params['path'] = path;
    if (showHidden) params['show_hidden'] = true;
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/workspaces/browse',
        queryParameters: params.isEmpty ? null : params,
      ),
      (data) => WorkspaceBrowseData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<OpenWorkspaceResult> openOrCreateWorkspace(
    String nodeId, {
    required String path,
    String createName = '',
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/workspaces/open',
        data: {
          'path': path,
          'create_name': createName,
        },
      ),
      (data) => OpenWorkspaceResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<NodeFileTransferResult> transferFileBetweenNodes({
    required String sourceNodeId,
    required String sourceRootId,
    required String sourcePath,
    required String targetNodeId,
    required String targetRootId,
    String targetDir = '',
    bool overwrite = false,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/files/transfer',
        data: {
          'source_node_id': sourceNodeId,
          'source_root_id': sourceRootId,
          'source_path': sourcePath,
          'target_node_id': targetNodeId,
          'target_root_id': targetRootId,
          'target_dir': targetDir,
          'overwrite': overwrite,
        },
      ),
      (data) => NodeFileTransferResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<NodePairBootstrapResult> pairAdminNode({
    required String nodeId,
    required String name,
    required String baseUrl,
    bool grantToSelf = true,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/admin/nodes/pair',
        data: {
          'node_id': nodeId,
          'name': name,
          'base_url': baseUrl,
          'grant_to_self': grantToSelf,
        },
      ),
      (data) => NodePairBootstrapResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<AdminPairCodeResult> createAdminPairCode({int ttlSeconds = 300}) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/admin/nodes/pair-code',
        data: {'ttl_seconds': ttlSeconds},
      ),
      (data) => AdminPairCodeResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<Map<String, dynamic>> uploadLocalFileToNodeRoot({
    required String nodeId,
    required String rootId,
    String subPath = '',
    required String filename,
    required Stream<List<int>> dataStream,
    required int contentLength,
    bool overwrite = false,
    String fromNode = '',
    void Function(int sent, int total)? onSendProgress,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/files/receive-transfer',
        queryParameters: {
          'root_id': rootId,
          'sub_path': subPath,
          'filename': filename,
          'overwrite': overwrite,
          if (fromNode.isNotEmpty) 'from_node': fromNode,
        },
        data: dataStream,
        options: Options(
          headers: {
            Headers.contentTypeHeader: 'application/octet-stream',
            Headers.contentLengthHeader: contentLength,
          },
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(minutes: 10),
        ),
        onSendProgress: onSendProgress,
      ),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<FileTreeData> getFileTree(String nodeId, String rootId, {String path = ''}) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/files/tree',
        queryParameters: {'root_id': rootId, 'path': path},
      ),
      (data) => FileTreeData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<FileContentData> getFileContent(String nodeId, String rootId, String path) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/files/content',
        queryParameters: {'root_id': rootId, 'path': path},
      ),
      (data) => FileContentData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<FileContentData> getSessionFileContent(
    String nodeId,
    String sessionId,
    String path,
  ) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/files/session-content',
        queryParameters: {'session_id': sessionId, 'path': path},
      ),
      (data) => FileContentData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<FileContentData> getFilePreview(String nodeId, String rootId, String path) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/files/preview',
        queryParameters: {'root_id': rootId, 'path': path},
      ),
      (data) => FileContentData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<FileSaveResult> saveFileContent({
    required String nodeId,
    required String rootId,
    required String path,
    required String content,
    double? expectedMtime,
    String? expectedSha256,
    String? newline,
    bool? bom,
  }) async {
    return _exec(
      () => _dio.put<dynamic>(
        '/api/v2/nodes/$nodeId/files/content',
        data: {
          'root_id': rootId,
          'path': path,
          'content': content,
          if (expectedMtime != null) 'expected_mtime': expectedMtime,
          if (expectedSha256 != null && expectedSha256.isNotEmpty) 'expected_sha256': expectedSha256,
          if (newline == 'lf' || newline == 'crlf') 'newline': newline,
          if (bom != null) 'bom': bom,
        },
      ),
      (data) => FileSaveResult.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<ToolCallOutputData> getStepToolOutput({
    required String nodeId,
    required String sessionId,
    required int stepIndex,
  }) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/steps/$stepIndex/tool-output'),
      (data) => ToolCallOutputData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<List<SessionArtifactItem>> getSessionArtifacts({
    required String nodeId,
    required String sessionId,
  }) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/sessions/$sessionId/artifacts'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final raw = map['items'] as List<dynamic>? ?? const [];
        return raw
            .whereType<Map>()
            .map((e) => SessionArtifactItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      },
    );
  }

  Future<DownloadTicket> createDownloadTicket(String nodeId, String rootId, String path) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/files/ticket',
        data: {'root_id': rootId, 'path': path},
      ),
      (data) => DownloadTicket.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  String buildDownloadUrl(String nodeId, String ticket) {
    final base = _serverConfig.baseUrl;
    return '$base/api/v2/nodes/$nodeId/files/download?ticket=${Uri.encodeQueryComponent(ticket)}';
  }

  String buildMediaTicketUrl(String nodeId, String ticket) {
    final base = _serverConfig.baseUrl;
    return '$base/api/v2/nodes/$nodeId/media?ticket=${Uri.encodeQueryComponent(ticket)}';
  }

  String buildMediaUrl(String nodeId, String rawPath, {String? rootId}) {
    final base = _serverConfig.baseUrl;
    final qp = StringBuffer('path=${Uri.encodeQueryComponent(rawPath)}');
    if (rootId != null && rootId.isNotEmpty) {
      qp.write('&root_id=${Uri.encodeQueryComponent(rootId)}');
    }
    return '$base/api/v2/nodes/$nodeId/media?$qp';
  }

  Map<String, String>? authHeadersForMedia() {
    if (isWebPlatform) return null;
    final tok = tokenStore.accessToken;
    if (tok == null || tok.isEmpty) return null;
    return {'Authorization': 'Bearer $tok'};
  }

  Future<SessionChangesData> getSessionChanges(
    String nodeId,
    String sessionId, {
    bool includeHunks = false,
    String? filePath,
    String scope = 'all',
    int? stepIndex,
    int? turnId,
  }) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/sessions/$sessionId/changes',
        queryParameters: {
          'include_hunks': includeHunks,
          if (filePath != null && filePath.isNotEmpty) 'file_path': filePath,
          if (scope != 'all') 'scope': scope,
          if (stepIndex != null) 'step_index': stepIndex,
          if (turnId != null) 'turn_id': turnId,
        },
      ),
      (data) => SessionChangesData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<List<GitRepoItem>> getGitRepos(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/git/repos'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final raw = map['repos'] as List<dynamic>? ?? const [];
        return raw
            .whereType<Map>()
            .map((e) => GitRepoItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      },
    );
  }

  Future<GitDiffData> getGitDiff(
    String nodeId,
    String rootId, {
    String subPath = '',
    String scope = 'uncommitted',
  }) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/git/diff',
        queryParameters: {
          'root_id': rootId,
          if (subPath.isNotEmpty) 'sub_path': subPath,
          'scope': scope,
        },
      ),
      (data) => GitDiffData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<QuotaData> getQuota(String nodeId, {bool force = false}) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/quota',
        queryParameters: force ? const {'force': 'true'} : null,
      ),
      (data) => QuotaData.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<({List<OfficialModelOption> models, String defaultModel})> getModels(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/models'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final raw = map['models'] as List<dynamic>? ?? const [];
        final models = raw
            .whereType<Map>()
            .map((e) => OfficialModelOption.fromJson(Map<String, dynamic>.from(e)))
            .where((m) => m.id.isNotEmpty)
            .toList();
        return (
          models: models,
          defaultModel: map['default_model']?.toString() ?? '',
        );
      },
    );
  }

  Future<NodePowerStatus> getNodePowerStatus(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/power/status'),
      (data) => NodePowerStatus.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<NodePowerStatus> scheduleNodePower(
    String nodeId, {
    String action = 'shutdown',
    int settleSeconds = 20,
    int countdownSeconds = 60,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/power/schedule',
        data: {
          'action': action,
          'settle_seconds': settleSeconds,
          'countdown_seconds': countdownSeconds,
        },
      ),
      (data) => NodePowerStatus.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<NodePowerStatus> cancelNodePower(String nodeId) async {
    return _exec(
      () => _dio.post<dynamic>('/api/v2/nodes/$nodeId/power/cancel'),
      (data) => NodePowerStatus.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<NodePowerStatus> executeNodePower(
    String nodeId, {
    String action = 'shutdown',
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/power/execute',
        data: {'action': action},
      ),
      (data) => NodePowerStatus.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<AutomationListResponse> getAutomations(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/automations'),
      (data) => AutomationListResponse.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<AutomationItem> createAutomation(
    String nodeId, {
    required String id,
    required String displayName,
    String description = '',
    required String cronExpr,
    String timezone = 'Asia/Tokyo',
    required String prompt,
    String workspacePath = '',
    bool enabled = false,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/automations',
        data: {
          'id': id,
          'display_name': displayName,
          'description': description,
          'cron_expr': cronExpr,
          'timezone': timezone,
          'prompt': prompt,
          'workspace_path': workspacePath,
          'enabled': enabled,
        },
      ),
      (data) => AutomationItem.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<AutomationItem> updateAutomation(
    String nodeId,
    String automationId, {
    required String displayName,
    String description = '',
    required String cronExpr,
    String timezone = 'Asia/Tokyo',
    required String prompt,
    String workspacePath = '',
    bool preservePermissions = true,
  }) async {
    return _exec(
      () => _dio.put<dynamic>(
        '/api/v2/nodes/$nodeId/automations/$automationId',
        data: {
          'display_name': displayName,
          'description': description,
          'cron_expr': cronExpr,
          'timezone': timezone,
          'prompt': prompt,
          'workspace_path': workspacePath,
          'preserve_permissions': preservePermissions,
        },
      ),
      (data) => AutomationItem.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<AutomationItem> toggleAutomation(
    String nodeId,
    String automationId, {
    required bool enabled,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/automations/$automationId/toggle',
        data: {'enabled': enabled},
      ),
      (data) => AutomationItem.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<void> deleteAutomation(String nodeId, String automationId) async {
    await _exec<void>(
      () => _dio.delete<dynamic>('/api/v2/nodes/$nodeId/automations/$automationId'),
      (_) {},
    );
  }

  Future<AutomationLogsResponse> getAutomationLogs(
    String nodeId,
    String automationId, {
    int tail = 80,
  }) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/automations/$automationId/logs',
        queryParameters: {'tail': tail},
      ),
      (data) => AutomationLogsResponse.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<(bool ok, String sessionId, String message)> runAutomationNow(
    String nodeId,
    String automationId,
  ) async {
    return _exec(
      () => _dio.post<dynamic>('/api/v2/nodes/$nodeId/automations/$automationId/run'),
      (data) {
        final map = Map<String, dynamic>.from(data as Map);
        return (
          map['ok'] == true,
          map['session_id']?.toString() ?? '',
          map['message']?.toString() ?? '',
        );
      },
    );
  }

  Future<int> downloadUrlToPath(
    String fullUrl,
    String savePath, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    var lastReceived = 0;
    try {
      await _dio.download(
        fullUrl,
        savePath,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          lastReceived = received;
          onProgress?.call(received, total);
        },
      );
      return lastReceived;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const DownloadCancelledException();
      }
      final code = e.response?.statusCode ?? 0;
      if (code == 403) {
        throw const ApiException(403, '无权限下载该文件');
      }
      if (code == 404) {
        throw const ApiException(404, '目标文件不存在或已被移动');
      }
      _throwDioError(e);
    }
  }

  Future<Map<String, dynamic>?> getWidgetSummary(
    List<Map<String, dynamic>> pinnedSessions,
  ) async {
    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/api/v2/widget/summary',
        data: {'pinned_sessions': pinnedSessions},
      );
      return resp.data;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> getPortalInbox(
    String nodeId, {
    int limit = 100,
    String direction = '',
  }) async {
    return _exec(
      () => _dio.get<dynamic>(
        '/api/v2/nodes/$nodeId/portal/inbox',
        queryParameters: {
          'limit': limit,
          if (direction.isNotEmpty) 'direction': direction,
        },
      ),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<Map<String, dynamic>> getPortalConfig(String nodeId) async {
    return _exec(
      () => _dio.get<dynamic>('/api/v2/nodes/$nodeId/portal/config'),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<Map<String, dynamic>> updatePortalConfig(
    String nodeId, {
    required String transferInboxDir,
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/portal/config',
        data: {'transfer_inbox_dir': transferInboxDir},
      ),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<Map<String, dynamic>> appendPortalLog(
    String nodeId,
    Map<String, dynamic> record,
  ) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/portal/log',
        data: record,
      ),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<Map<String, dynamic>> clearPortalHistory(String nodeId) async {
    return _exec(
      () => _dio.post<dynamic>('/api/v2/nodes/$nodeId/portal/history/clear'),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<Map<String, dynamic>> sendPortalText({
    required String nodeId,
    required String text,
    String fromNode = '',
    String title = '',
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/portal/inbox/text',
        data: {
          'text': text,
          if (fromNode.isNotEmpty) 'from_node': fromNode,
          if (title.isNotEmpty) 'title': title,
        },
      ),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }

  Future<Map<String, dynamic>> markPortalInboxRead(
    String nodeId, {
    String itemId = '',
  }) async {
    return _exec(
      () => _dio.post<dynamic>(
        '/api/v2/nodes/$nodeId/portal/inbox/read',
        data: {'item_id': itemId},
      ),
      (data) => Map<String, dynamic>.from(data as Map),
    );
  }
}
