import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/offline_outbox_store.dart';
import '../../core/config/server_config.dart';
import '../../core/config/session_cache_store.dart';
import '../../core/network/api_client.dart';
import '../../core/network/token_store.dart';
import '../../core/platform/android_native_bridge.dart';
import '../../models/models.dart';

enum AuthStatus { checking, unauthenticated, authenticated }

class AuthState {
  final AuthStatus status;
  final UserProfile? user;
  final ServerConfig serverConfig;
  final bool isLoading;
  final String errorMessage;

  const AuthState({
    required this.status,
    this.user,
    required this.serverConfig,
    this.isLoading = false,
    this.errorMessage = '',
  });

  AuthState copyWith({
    AuthStatus? status,
    UserProfile? user,
    bool clearUser = false,
    ServerConfig? serverConfig,
    bool? isLoading,
    String? errorMessage,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      serverConfig: serverConfig ?? this.serverConfig,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) => PlatformTokenStore());

final apiClientProvider = Provider<ApiClient>((ref) {
  final store = ref.watch(tokenStoreProvider);
  final client = ApiClient(
    serverConfig: ServerConfig(ServerConfig.defaultBaseUrl()),
    tokenStore: store,
  );
  client.onSessionExpired = () {
    ref.read(authControllerProvider.notifier).handleSessionExpired();
  };
  ref.onDispose(client.dispose);
  return client;
});

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(restoreSession);
    return AuthState(
      status: AuthStatus.checking,
      serverConfig: ServerConfig(ServerConfig.defaultBaseUrl()),
    );
  }

  static const String _webCachedUserPrefKey = 'v2_web_cached_user_v1';

  ApiClient get _api => ref.read(apiClientProvider);

  Future<UserProfile?> _readCachedUser() async {
    try {
      String? raw;
      if (_api.isWebPlatform) {
        final prefs = await SharedPreferences.getInstance();
        raw = prefs.getString(_webCachedUserPrefKey);
      } else {
        raw = await _api.tokenStore.readCachedUserJson();
      }
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return UserProfile.fromJson(decoded);
      }
      if (decoded is Map) {
        return UserProfile.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  Future<void> _cacheUserProfile(UserProfile profile) async {
    try {
      final raw = jsonEncode(profile.toJson());
      if (_api.isWebPlatform) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_webCachedUserPrefKey, raw);
      } else {
        await _api.tokenStore.saveCachedUserJson(raw);
      }
    } catch (_) {}
  }

  Future<void> _clearWebCachedUser() async {
    if (!_api.isWebPlatform) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_webCachedUserPrefKey);
    } catch (_) {}
  }

  Future<void> _raceGatewayUrl(ServerConfig cfg) async {
    final direct = cfg.directBaseUrl.trim();
    final primary = cfg.effectivePrimaryUrl.trim();
    if (direct.isEmpty || direct == primary || _api.isWebPlatform) return;
    try {
      final directOk = await _api.probeGatewayHealth(direct);
      // Guard against gateway switch while probe was in flight.
      final cur = state.serverConfig;
      if (cur.effectivePrimaryUrl.trim() != primary ||
          cur.directBaseUrl.trim() != direct) {
        return;
      }
      final target = directOk ? direct : primary;
      if (_api.serverConfig.baseUrl != target) {
        final updated = ServerConfig(
          target,
          directBaseUrl: direct,
          configuredBaseUrl: primary,
        );
        _api.updateServerConfig(updated);
        state = state.copyWith(serverConfig: updated);
      }
      await ServerConfig.saveFastActiveUrl(target);
    } catch (_) {}
  }

  Future<void> _clearAllUserScopes(ServerConfig cfg, String userId) async {
    final urls = <String>{
      cfg.baseUrl,
      cfg.effectivePrimaryUrl,
      if (cfg.directBaseUrl.isNotEmpty) cfg.directBaseUrl,
    };
    for (final url in urls) {
      final scope = SessionCacheStore.scopeKeyFor(baseUrl: url, userId: userId);
      await OfflineOutboxStore.clear(scopeKey: scope);
      await SessionCacheStore.clear(scopeKey: scope);
    }
  }

  Future<void> restoreSession() async {
    final cfg = await ServerConfig.load();
    _api.updateServerConfig(cfg);
    state = state.copyWith(serverConfig: cfg, status: AuthStatus.checking, errorMessage: '');

    try {
      if (_api.isWebPlatform) {
        final cached = await _readCachedUser();
        if (cached != null) {
          state = state.copyWith(status: AuthStatus.authenticated, user: cached, errorMessage: '');
        }
        try {
          final me = await _api.getMe().timeout(const Duration(seconds: 12));
          await _cacheUserProfile(me);
          state = state.copyWith(status: AuthStatus.authenticated, user: me, errorMessage: '');
          return;
        } on UnauthorizedException {
          // ApiClient's 401 interceptor already performed a single locked
          // /api/v2/auth/refresh attempt and retried getMe() before throwing.
          await _clearWebCachedUser();
        } catch (_) {
          if (cached != null) {
            return;
          }
        }
      } else {
        await _api.tokenStore.loadFromStorage();
        final rt = await _api.tokenStore.readRefreshToken();
        if (rt == null || rt.isEmpty) {
          state = state.copyWith(status: AuthStatus.unauthenticated, clearUser: true);
          return;
        }

        final cached = await _readCachedUser();
        if (cached != null) {
          state = state.copyWith(status: AuthStatus.authenticated, user: cached, errorMessage: '');
        }
        if (cfg.directBaseUrl.isNotEmpty) {
          unawaited(_raceGatewayUrl(cfg));
        }

        final outcome = await _api.tryRefreshSessionDetailed();
        if (outcome == RefreshOutcome.refreshed) {
          try {
            final me = await _api.getMe();
            await _cacheUserProfile(me);
            state = state.copyWith(status: AuthStatus.authenticated, user: me, errorMessage: '');
            return;
          } on UnauthorizedException {
            await _api.tokenStore.clear();
            state = state.copyWith(status: AuthStatus.unauthenticated, clearUser: true);
            return;
          } catch (_) {
            if (cached != null) {
              state = state.copyWith(status: AuthStatus.authenticated, user: cached, errorMessage: '');
              return;
            }
          }
        } else if (outcome == RefreshOutcome.authInvalid) {
          await _api.tokenStore.clear();
          state = state.copyWith(status: AuthStatus.unauthenticated, clearUser: true);
          return;
        } else {
          // Transient error (offline, gateway restarting, etc.): keep native user logged in with cached profile.
          if (cached != null) {
            state = state.copyWith(status: AuthStatus.authenticated, user: cached, errorMessage: '');
            return;
          }
        }
      }
    } catch (_) {
      final cached = await _readCachedUser();
      if (cached != null) {
        state = state.copyWith(status: AuthStatus.authenticated, user: cached, errorMessage: '');
        return;
      }
    }

    state = state.copyWith(status: AuthStatus.unauthenticated, clearUser: true);
  }

  Future<void> updateServerUrl(String rawUrl, {String? directUrl}) async {
    final cfg = await ServerConfig.save(rawUrl, directUrl: directUrl);
    _api.updateServerConfig(cfg);
    state = state.copyWith(serverConfig: cfg, errorMessage: '');
    if (cfg.directBaseUrl.isNotEmpty) {
      unawaited(_raceGatewayUrl(cfg));
    } else {
      unawaited(ServerConfig.saveFastActiveUrl(''));
    }
  }

  Future<bool> login({required String username, required String password}) async {
    final cleanUser = username.trim().toLowerCase();
    final cleanPass = password.trim();
    if (cleanUser.isEmpty || cleanPass.isEmpty) {
      state = state.copyWith(errorMessage: '请输入账号和密码');
      return false;
    }

    state = state.copyWith(isLoading: true, errorMessage: '');
    try {
      final res = await _api.login(
        username: cleanUser,
        password: cleanPass,
        deviceInfo: kIsWeb ? 'flutter-web' : 'flutter-native',
      );
      await _cacheUserProfile(res.user);
      unawaited(ServerConfig.recordGateway(
        rawUrl: state.serverConfig.effectivePrimaryUrl,
        username: res.user.username,
      ));
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: res.user,
        isLoading: false,
        errorMessage: '',
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isLoading: false,
        errorMessage: e.message.isNotEmpty ? e.message : '登录失败 (${e.statusCode})',
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isLoading: false,
        errorMessage: '无法连接服务器，请检查地址与网络',
      );
      return false;
    }
  }

  Future<String?> bootstrapInitialAdmin({
    required String username,
    required String password,
    String displayName = '',
  }) async {
    final cleanUser = username.trim().toLowerCase();
    if (cleanUser.isEmpty || password.length < 8) {
      return '请输入账号且密码至少 8 位';
    }
    try {
      final res = await _api.bootstrapInitialAdmin(
        username: cleanUser,
        password: password,
        displayName: displayName.trim(),
        deviceInfo: kIsWeb ? 'flutter-web' : 'flutter-native',
      );
      await _cacheUserProfile(res.user);
      unawaited(ServerConfig.recordGateway(
        rawUrl: state.serverConfig.effectivePrimaryUrl,
        username: res.user.username,
      ));
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: res.user,
        isLoading: false,
        errorMessage: '',
      );
      return null;
    } on ApiException catch (e) {
      return e.message.isNotEmpty ? e.message : '初始化管理员失败 (${e.statusCode})';
    } catch (_) {
      return '无法连接服务器，请检查地址与网络';
    }
  }

  Future<void> updateCurrentUserProfile(UserProfile updated) async {
    await _cacheUserProfile(updated);
    state = state.copyWith(user: updated);
  }

  Future<void> logout() async {
    final cfg = state.serverConfig;
    final userId = state.user != null ? '${state.user!.id}' : '';
    await _api.logout();
    await _clearWebCachedUser();
    await _clearAllUserScopes(cfg, userId);
    unawaited(AndroidNativeBridge.clearWidgetAuth());
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      clearUser: true,
      isLoading: false,
      errorMessage: '',
    );
  }

  void handleSessionExpired() {
    if (state.status == AuthStatus.authenticated) {
      final cfg = state.serverConfig;
      final userId = state.user != null ? '${state.user!.id}' : '';
      unawaited(_clearWebCachedUser());
      unawaited(_clearAllUserScopes(cfg, userId));
      unawaited(AndroidNativeBridge.clearWidgetAuth());
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearUser: true,
        isLoading: false,
        errorMessage: '登录会话已过期，请重新登录',
      );
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);
