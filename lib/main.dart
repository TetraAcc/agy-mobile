import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/l10n_ext.dart';
import 'core/l10n/locale_provider.dart';
import 'core/platform/desktop_window_service.dart';
import 'core/platform/platform_bridge.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/theme_provider.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/hub/hub_controller.dart';
import 'features/hub/portal_capsule_view.dart';
import 'features/hub/split_workspace_host.dart';
import 'features/splash/tetra_splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  runApp(const ProviderScope(child: AgyRemoteApp()));
}

class AgyRemoteApp extends ConsumerStatefulWidget {
  const AgyRemoteApp({super.key});

  @override
  ConsumerState<AgyRemoteApp> createState() => _AgyRemoteAppState();
}

class _AgyRemoteAppState extends ConsumerState<AgyRemoteApp> {
  VoidCallback? _disposeWebZoom;
  Timer? _zoomToastTimer;
  Timer? _splashHoldTimer;
  StreamSubscription<void>? _closeReqSub;
  bool _minSplashDone = false;
  bool _showZoomBadge = false;
  int _zoomBadgePercent = 100;
  bool _closeDialogOpen = false;
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    if (DesktopWindowService.isWindowsDesktop) {
      unawaited(DesktopWindowService.instance.initialize());
      _closeReqSub = DesktopWindowService.instance.closeRequests.listen((_) {
        if (mounted) unawaited(_handleDesktopCloseRequest());
      });
    }
    _splashHoldTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted) {
        setState(() => _minSplashDone = true);
      }
    });
    if (kIsWeb) {
      _disposeWebZoom = PlatformBridge.registerWebZoomShortcuts(
        onStepZoom: (delta) {
          final current = ref.read(themeProvider).fontScale;
          final target = ThemeState.clampFontScale(current + delta);
          unawaited(ref.read(themeProvider.notifier).setFontScale(target));
          _triggerZoomBadge(target);
        },
        onResetZoom: () {
          unawaited(ref.read(themeProvider.notifier).resetFontScale());
          _triggerZoomBadge(ThemeState.defaultFontScale);
        },
      );
    }
  }

  @override
  void dispose() {
    _closeReqSub?.cancel();
    _zoomToastTimer?.cancel();
    _splashHoldTimer?.cancel();
    _disposeWebZoom?.call();
    super.dispose();
  }

  Future<void> _handleDesktopCloseRequest() async {
    final winSvc = DesktopWindowService.instance;
    if (winSvc.modeNotifier.value == DesktopWindowMode.capsule) {
      await winSvc.closeAndExit();
      return;
    }
    final auth = ref.read(authControllerProvider);
    if (auth.status != AuthStatus.authenticated) {
      await winSvc.closeAndExit();
      return;
    }
    final action = winSvc.closeActionNotifier.value;
    if (action == DesktopCloseAction.capsule) {
      await winSvc.enterCapsuleMode();
      return;
    }
    if (action == DesktopCloseAction.trayExit) {
      await winSvc.closeAndExit();
      return;
    }
    if (_closeDialogOpen) return;
    final ctx = _navKey.currentContext;
    if (ctx == null || !ctx.mounted) {
      await winSvc.closeAndExit();
      return;
    }
    _closeDialogOpen = true;
    bool rememberChoice = true;
    try {
      final chosen = await showDialog<DesktopCloseAction>(
        context: ctx,
        builder: (dCtx) {
          final l10n = dCtx.l10n;
          return StatefulBuilder(
            builder: (_, setLocalState) => AlertDialog(
              title: Text(
                l10n.desktopCloseTitle,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.desktopCloseBody,
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: rememberChoice,
                    onChanged: (v) => setLocalState(() => rememberChoice = v == true),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(l10n.desktopCloseRemember, style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dCtx).pop(),
                  child: Text(l10n.commonCancel),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(dCtx).pop(DesktopCloseAction.trayExit),
                  child: Text(l10n.desktopCloseTrayOnly),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dCtx).pop(DesktopCloseAction.capsule),
                  child: Text(l10n.desktopCloseCapsule),
                ),
              ],
            ),
          );
        },
      );
      if (chosen == null) return;
      if (rememberChoice) {
        await winSvc.setCloseAction(chosen);
      }
      if (chosen == DesktopCloseAction.capsule) {
        await winSvc.enterCapsuleMode();
      } else if (chosen == DesktopCloseAction.trayExit) {
        await winSvc.closeAndExit();
      }
    } finally {
      _closeDialogOpen = false;
    }
  }

  void _triggerZoomBadge(double scale) {
    if (!mounted) return;
    setState(() {
      _zoomBadgePercent = (scale * 100).round();
      _showZoomBadge = true;
    });
    _zoomToastTimer?.cancel();
    _zoomToastTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() => _showZoomBadge = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      final baseUrl = next.serverConfig.baseUrl.trim();
      if (baseUrl.isNotEmpty &&
          (prev == null ||
              prev.serverConfig.baseUrl != next.serverConfig.baseUrl ||
              prev.status != next.status)) {
        unawaited(ref.read(themeProvider.notifier).preloadFonts(baseUrl: baseUrl));
      }
    });
    final themeState = ref.watch(themeProvider);
    final appLang = ref.watch(localeProvider);
    final authState = ref.watch(authControllerProvider);
    final activeLangCode = appLang.resolvedLocale?.languageCode ??
        WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    final resolvedFontFamily = themeState.resolvedFontFamilyForLocale(activeLangCode);
    final resolvedFontFallback = themeState.resolvedFontFamilyFallbackForLocale(activeLangCode);
    final effectiveFallbacks = resolvedFontFallback.isEmpty ? null : resolvedFontFallback;

    final lightBase = ThemeData(useMaterial3: true, brightness: Brightness.light);
    final darkBase = ThemeData(useMaterial3: true, brightness: Brightness.dark);
    final lightTextTheme = ThemeState.buildCompactTextTheme(
      lightBase.textTheme,
      fontFamily: resolvedFontFamily,
      fontFamilyFallback: effectiveFallbacks,
    );
    final darkTextTheme = ThemeState.buildCompactTextTheme(
      darkBase.textTheme,
      fontFamily: resolvedFontFamily,
      fontFamilyFallback: effectiveFallbacks,
    );

    return MaterialApp(
      navigatorKey: _navKey,
      title: 'AGY Remote',
      debugShowCheckedModeBanner: false,
      locale: appLang.resolvedLocale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      themeMode: themeState.themeMode,
      builder: (ctx, child) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final mediaQuery = MediaQuery.of(ctx);
        final combinedFactor =
            (mediaQuery.textScaler.scale(1.0) * themeState.fontScale).clamp(0.75, 2.2).toDouble();
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: Stack(
            children: [
              MediaQuery(
                data: mediaQuery.copyWith(textScaler: TextScaler.linear(combinedFactor)),
                child: child ?? const SizedBox.shrink(),
              ),
              if (_showZoomBadge)
                Positioned(
                  top: mediaQuery.padding.top + 14,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: AnimatedOpacity(
                        opacity: _showZoomBadge ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 160),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: (isDark ? AppColors.darkCard : AppColors.lightTextPrimary)
                                .withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.24),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.format_size_rounded,
                                size: 15,
                                color: Theme.of(ctx).colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                ctx.l10n.zoomBadge(_zoomBadgePercent),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.black.withValues(alpha: 0.04),
        dividerTheme: const DividerThemeData(
          color: AppColors.lightBorder,
          thickness: 1.0,
          space: 1.0,
        ),
        fontFamily: resolvedFontFamily,
        fontFamilyFallback: effectiveFallbacks,
        textTheme: lightTextTheme,
        scaffoldBackgroundColor: AppColors.lightBg,
        colorScheme: ColorScheme.light(
          primary: themeState.accent.lightPrimary,
          onPrimary: Colors.white,
          secondary: themeState.accent.lightSecondary,
          onSecondary: Colors.white,
          surface: AppColors.lightBg,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.white.withValues(alpha: 0.04),
        dividerTheme: const DividerThemeData(
          color: AppColors.darkBorder,
          thickness: 1.0,
          space: 1.0,
        ),
        fontFamily: resolvedFontFamily,
        fontFamilyFallback: effectiveFallbacks,
        textTheme: darkTextTheme,
        scaffoldBackgroundColor: AppColors.darkBg,
        colorScheme: ColorScheme.dark(
          primary: themeState.accent.primary,
          onPrimary: themeState.accent.darkOnPrimary,
          secondary: themeState.accent.secondary,
          onSecondary: themeState.accent.darkOnPrimary,
          surface: AppColors.darkBg,
        ),
      ),
      home: Builder(
        builder: (context) {
          final animEnabled = themeState.splashAnimationEnabled;
          final isAuthed = authState.status == AuthStatus.authenticated;
          final showSplash = authState.status == AuthStatus.checking ||
              (!isAuthed && animEnabled && !_minSplashDone);
          final Widget screen = showSplash
              ? TetraSplashScreen(
                  key: const ValueKey('tetra_splash'),
                  animate: animEnabled,
                )
              : switch (authState.status) {
                  AuthStatus.checking => TetraSplashScreen(
                      key: const ValueKey('tetra_splash'),
                      animate: animEnabled,
                    ),
                  AuthStatus.unauthenticated =>
                    const LoginScreen(key: ValueKey('login_screen')),
                  AuthStatus.authenticated => ValueListenableBuilder<DesktopWindowMode>(
                      key: ValueKey('auth_mode_${authState.user!.username}'),
                      valueListenable: DesktopWindowService.instance.modeNotifier,
                      builder: (_, winMode, __) {
                        if (winMode == DesktopWindowMode.capsule) {
                          final currentNodes = ref.watch(
                            hubControllerProvider.select((s) => s.nodes),
                          );
                          return PortalCapsuleView(
                            key: ValueKey('portal_capsule_${authState.user!.username}'),
                            user: authState.user!,
                            initialNodes: currentNodes.isEmpty ? null : currentNodes,
                          );
                        }
                        return SplitWorkspaceHost(
                          key: ValueKey('home_${authState.user!.username}'),
                          user: authState.user!,
                        );
                      },
                    ),
                };

          return AnimatedSwitcher(
            duration: animEnabled
                ? const Duration(milliseconds: 280)
                : Duration.zero,
            switchOutCurve: Curves.easeOutCubic,
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (child, animation) {
              if (!animEnabled) return child;
              final isSplashChild = child.key == const ValueKey('tetra_splash');
              if (isSplashChild) {
                return FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 1.03, end: 1.0).animate(animation),
                    child: child,
                  ),
                );
              }
              return FadeTransition(opacity: animation, child: child);
            },
            child: screen,
          );
        },
      ),
    );
  }
}
