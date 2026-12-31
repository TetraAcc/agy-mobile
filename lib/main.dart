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
import 'core/theme/app_fonts.dart';
import 'core/theme/font_loader_service.dart';
import 'core/theme/motion_tokens.dart';
import 'core/theme/surface_tokens.dart';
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
  Timer? _webFontWarmupTimer;
  Timer? _webFontDebounceTimer;
  StreamSubscription<void>? _closeReqSub;
  bool _minSplashDone = false;
  bool _webFontWarmupDone = !kIsWeb;
  int _lastSelfLoadedFontCount = 0;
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
      _lastSelfLoadedFontCount = FontLoaderService.loadedCount;
      PaintingBinding.instance.systemFonts.addListener(_onWebSystemFontsReady);
      // Bounded fallback so Web splash covers CJK fallback download without hanging forever.
      _webFontWarmupTimer = Timer(const Duration(milliseconds: 3000), _finishWebFontWarmup);
      WidgetsBinding.instance.addPostFrameCallback((_) => _triggerWebCjkFontWarmup());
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
    if (kIsWeb) {
      PaintingBinding.instance.systemFonts.removeListener(_onWebSystemFontsReady);
    }
    _closeReqSub?.cancel();
    _zoomToastTimer?.cancel();
    _splashHoldTimer?.cancel();
    _webFontWarmupTimer?.cancel();
    _webFontDebounceTimer?.cancel();
    _disposeWebZoom?.call();
    super.dispose();
  }

  void _onWebSystemFontsReady() {
    final selfCount = FontLoaderService.loadedCount;
    if (selfCount != _lastSelfLoadedFontCount) {
      _lastSelfLoadedFontCount = selfCount;
      // Ignore FontLoaderService notifications from Latin/Mono fonts so we still wait
      // for the self-hosted CJK UI fallback or the user's custom CJK font to arrive.
      final cjkOpt = ref.read(themeProvider).cjkFont;
      final cjkReady = cjkOpt.remoteFile != null
          ? FontLoaderService.isLoaded(cjkOpt)
          : FontLoaderService.isLoaded(AppFonts.cjkUiFallback);
      if (cjkReady) {
        _finishWebFontWarmup();
      }
      return;
    }
    // Debounce slightly so parallel CJK woff2 slices finish before dismissing splash.
    final cjkOpt = ref.read(themeProvider).cjkFont;
    if (cjkOpt.remoteFile != null && !FontLoaderService.isLoaded(cjkOpt)) {
      return;
    }
    if (!FontLoaderService.isLoaded(AppFonts.cjkUiFallback)) {
      return;
    }
    _webFontDebounceTimer?.cancel();
    _webFontDebounceTimer = Timer(const Duration(milliseconds: 180), _finishWebFontWarmup);
  }

  void _finishWebFontWarmup() {
    _webFontWarmupTimer?.cancel();
    _webFontWarmupTimer = null;
    _webFontDebounceTimer?.cancel();
    _webFontDebounceTimer = null;
    if (!_webFontWarmupDone && mounted) {
      setState(() => _webFontWarmupDone = true);
    } else {
      _webFontWarmupDone = true;
    }
  }

  void _triggerWebCjkFontWarmup() {
    if (!kIsWeb || _webFontWarmupDone) return;
    try {
      final painter = TextPainter(
        text: const TextSpan(
          text: '正在加载工作台新建会话设置节点终端个人助理登录账号密码请稍候文件审查自动化能力额度记住发送取消确认',
          style: TextStyle(fontSize: 14),
        ),
        textDirection: TextDirection.ltr,
      );
      painter.layout();
      painter.dispose();
    } catch (_) {}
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
    final resolvedHeadingFamily = themeState.resolvedHeadingFontFamilyForLocale(activeLangCode);
    final resolvedHeadingFallback = themeState.resolvedHeadingFontFallbackForLocale(activeLangCode);
    final effectiveHeadingFallbacks =
        resolvedHeadingFallback.isEmpty ? null : resolvedHeadingFallback;

    final lightBase = ThemeData(useMaterial3: true, brightness: Brightness.light);
    final darkBase = ThemeData(useMaterial3: true, brightness: Brightness.dark);
    final lightTextTheme = ThemeState.buildCompactTextTheme(
      lightBase.textTheme,
      fontFamily: resolvedFontFamily,
      fontFamilyFallback: effectiveFallbacks,
      headingFontFamily: resolvedHeadingFamily,
      headingFontFamilyFallback: effectiveHeadingFallbacks,
    );
    final darkTextTheme = ThemeState.buildCompactTextTheme(
      darkBase.textTheme,
      fontFamily: resolvedFontFamily,
      fontFamilyFallback: effectiveFallbacks,
      headingFontFamily: resolvedHeadingFamily,
      headingFontFamilyFallback: effectiveHeadingFallbacks,
    );

    final effectiveAccent = themeState.effectiveAccent;
    final lightTokens = AppSurfaceTokens.resolve(
      style: themeState.visualStyle,
      isDark: false,
      accentOverride: themeState.accent,
    );
    final darkTokens = AppSurfaceTokens.resolve(
      style: themeState.visualStyle,
      isDark: true,
      accentOverride: themeState.accent,
    );

    return MaterialApp(
      navigatorKey: _navKey,
      title: 'AGY Remote',
      debugShowCheckedModeBanner: false,
      themeAnimationDuration: MotionTokens.medium,
      themeAnimationCurve: MotionTokens.curveStandard,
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
        hoverColor: lightTokens.hoverBg,
        dividerTheme: DividerThemeData(
          color: lightTokens.hairline,
          thickness: 1.0,
          space: 1.0,
        ),
        tooltipTheme: const TooltipThemeData(
          waitDuration: Duration(milliseconds: 500),
          showDuration: Duration(seconds: 3),
        ),
        fontFamily: resolvedFontFamily,
        fontFamilyFallback: effectiveFallbacks,
        textTheme: lightTextTheme,
        scaffoldBackgroundColor: lightTokens.shellBg,
        cardColor: lightTokens.cardBg,
        dialogTheme: DialogThemeData(
          backgroundColor: lightTokens.canvasBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(lightTokens.radiusLg),
            side: BorderSide(color: lightTokens.hairline, width: 1.0),
          ),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: lightTokens.elevatedBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(lightTokens.radiusMd),
            side: BorderSide(color: lightTokens.hairline, width: 0.9),
          ),
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: lightTokens.canvasBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(lightTokens.radiusLg),
            ),
            side: BorderSide(color: lightTokens.hairline, width: 0.9),
          ),
        ),
        extensions: [lightTokens],
        colorScheme: ColorScheme.light(
          primary: effectiveAccent.lightPrimary,
          onPrimary: Colors.white,
          secondary: effectiveAccent.lightSecondary,
          onSecondary: Colors.white,
          surface: lightTokens.canvasBg,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: darkTokens.hoverBg,
        dividerTheme: DividerThemeData(
          color: darkTokens.hairline,
          thickness: 1.0,
          space: 1.0,
        ),
        tooltipTheme: const TooltipThemeData(
          waitDuration: Duration(milliseconds: 500),
          showDuration: Duration(seconds: 3),
        ),
        fontFamily: resolvedFontFamily,
        fontFamilyFallback: effectiveFallbacks,
        textTheme: darkTextTheme,
        scaffoldBackgroundColor: darkTokens.shellBg,
        cardColor: darkTokens.cardBg,
        dialogTheme: DialogThemeData(
          backgroundColor: darkTokens.canvasBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(darkTokens.radiusLg),
            side: BorderSide(color: darkTokens.hairline, width: 1.0),
          ),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: darkTokens.elevatedBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(darkTokens.radiusMd),
            side: BorderSide(color: darkTokens.hairline, width: 0.9),
          ),
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: darkTokens.canvasBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(darkTokens.radiusLg),
            ),
            side: BorderSide(color: darkTokens.hairline, width: 0.9),
          ),
        ),
        extensions: [darkTokens],
        colorScheme: ColorScheme.dark(
          primary: effectiveAccent.primary,
          onPrimary: effectiveAccent.darkOnPrimary,
          secondary: effectiveAccent.secondary,
          onSecondary: effectiveAccent.darkOnPrimary,
          surface: darkTokens.canvasBg,
        ),
      ),
      home: Builder(
        builder: (context) {
          final animEnabled = themeState.splashAnimationEnabled;
          final isAuthed = authState.status == AuthStatus.authenticated;
          final showSplash = authState.status == AuthStatus.checking ||
              (kIsWeb && !_webFontWarmupDone) ||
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
                  AuthStatus.authenticated => () {
                      final authedUser = authState.user;
                      if (authedUser == null) {
                        return const LoginScreen(key: ValueKey('login_screen'));
                      }
                      return ValueListenableBuilder<DesktopWindowMode>(
                        key: ValueKey('auth_mode_${authedUser.username}'),
                        valueListenable:
                            DesktopWindowService.instance.modeNotifier,
                        builder: (_, winMode, __) {
                          if (winMode == DesktopWindowMode.capsule) {
                            final currentNodes = ref.watch(
                              hubControllerProvider.select((s) => s.nodes),
                            );
                            return PortalCapsuleView(
                              key: ValueKey(
                                  'portal_capsule_${authedUser.username}'),
                              user: authedUser,
                              initialNodes:
                                  currentNodes.isEmpty ? null : currentNodes,
                            );
                          }
                          return SplitWorkspaceHost(
                            key: ValueKey('home_${authedUser.username}'),
                            user: authedUser,
                          );
                        },
                      );
                    }(),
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
