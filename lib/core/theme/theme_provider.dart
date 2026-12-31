import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/server_config.dart';
import '../config/widget_prefs.dart';
import '../platform/android_native_bridge.dart';
import 'app_colors.dart';
import 'app_fonts.dart';
import 'font_loader_service.dart';
import 'surface_tokens.dart';

enum FontPairMode {
  unified,
  mix,
}

class ThemeState {
  static const double minFontScale = 0.80;
  static const double maxFontScale = 1.60;
  static const double defaultFontScale = 1.0;
  static const double fontScaleStep = 0.05;

  static double clampFontScale(double value) {
    final clamped = value.clamp(minFontScale, maxFontScale).toDouble();
    return (clamped * 100).round() / 100.0;
  }

  final ThemeMode themeMode;
  final AppVisualStyle visualStyle;
  final AccentThemeOption accent;
  final AppFontOption cjkFont;
  final AppFontOption latinFont;
  final FontPairMode fontMode;
  final double fontScale;
  final bool splashAnimationEnabled;
  final String? loadingFontId;
  final int fontRevision;

  const ThemeState({
    this.themeMode = ThemeMode.system,
    this.visualStyle = AppVisualStyle.studioShell,
    required this.accent,
    this.cjkFont = AppFonts.system,
    this.latinFont = AppFonts.inter,
    this.fontMode = FontPairMode.unified,
    this.fontScale = defaultFontScale,
    this.splashAnimationEnabled = true,
    this.loadingFontId,
    this.fontRevision = 0,
  });

  /// 独立圆角画布由视觉风格原生决定：「石板」启用、「暖炭」采用全出血平铺。
  bool get useInsetCanvas => visualStyle == AppVisualStyle.studioShell;

  /// 解析当前实际生效的强调色：当 [accent] 为「跟随风格」时自动采用当前风格的默认强调色，
  /// 否则保留用户手动选择的覆盖强调色。
  AccentThemeOption get effectiveAccent =>
      accent.isAuto ? AppColors.defaultAccentForStyle(visualStyle) : accent;

  /// 向后兼容别名：主语言字体（中/日）。
  AppFontOption get font => cjkFont;

  /// 用户是否保持默认系统字体（未手动指定自定义 CJK 字体，也未开启混排覆盖）。
  bool get isUsingDefaultTypography =>
      fontMode == FontPairMode.unified && cjkFont.id == AppFonts.system.id;

  /// 当前视觉风格推荐的正文主拉丁字体（石板 = Inter，暖炭 = Source Sans 3）。
  AppFontOption get styleDefaultLatinFont => visualStyle == AppVisualStyle.warmEditorial
      ? AppFonts.sourceSans3
      : AppFonts.inter;

  /// 按视觉风格返回需要后台按需预热的字体集合（严格隔离：石板不预载暖炭衬线）。
  List<AppFontOption> get stylePreloadFonts => visualStyle == AppVisualStyle.warmEditorial
      ? const [AppFonts.sourceSans3, AppFonts.serifHeading, AppFonts.mono]
      : const [AppFonts.inter, AppFonts.mono];

  /// 仅在 Web CanvasKit 下拦截未加载完成的远端字体，
  /// 避免远端字体下载完成前将未注册 family 渲染为方框。
  String? _readyFontFamily(AppFontOption opt) {
    final fam = opt.fontFamily;
    if (fam == null || fam.isEmpty) return null;
    if (kIsWeb && !FontLoaderService.isLoaded(opt)) return null;
    return fam;
  }

  /// 解析最终主字体：
  /// - 用户手动选择了自定义字体或混排模式时，严格尊重用户选择。
  /// - 保持默认系统字体时，自动适配当前视觉风格的默认拉丁字体（石板 Inter / 暖炭 Source Sans 3）。
  String? get resolvedFontFamily {
    if (fontMode == FontPairMode.unified) {
      final userFam = _readyFontFamily(cjkFont);
      if (userFam != null) return userFam;
      if (cjkFont.id == AppFonts.system.id) {
        return _readyFontFamily(styleDefaultLatinFont);
      }
      return null;
    }
    final latinFamily = _readyFontFamily(latinFont);
    if (latinFamily != null && latinFamily.isNotEmpty) {
      return latinFamily;
    }
    return _readyFontFamily(cjkFont);
  }

  /// 解析最终字体回退链：统一模式保留风格/主字体回退链；混排模式将主语言 CJK 置于英文之后。
  List<String> get resolvedFontFamilyFallback {
    final out = <String>[];
    void addUnique(String? item) {
      if (item == null || item.trim().isEmpty) return;
      if (!out.contains(item)) out.add(item);
    }

    if (fontMode == FontPairMode.unified) {
      if (cjkFont.id == AppFonts.system.id) {
        for (final f in styleDefaultLatinFont.fallbacks) {
          addUnique(f);
        }
      }
      addUnique(_readyFontFamily(AppFonts.cjkUiFallback));
      for (final f in cjkFont.fallbacks) {
        addUnique(f);
      }
      for (final f in AppFonts.system.fallbacks) {
        addUnique(f);
      }
      return out;
    }

    final latinFamily = _readyFontFamily(latinFont);
    if (latinFamily != null && latinFamily.isNotEmpty) {
      // CJK primary placed right after Latin primary so Chinese/Japanese chars hit user's CJK choice first
      addUnique(_readyFontFamily(cjkFont));
      addUnique(_readyFontFamily(AppFonts.cjkUiFallback));
      for (final f in cjkFont.fallbacks) {
        addUnique(f);
      }
      for (final f in latinFont.fallbacks) {
        addUnique(f);
      }
      for (final f in AppFonts.system.fallbacks) {
        addUnique(f);
      }
    } else {
      addUnique(_readyFontFamily(AppFonts.cjkUiFallback));
      for (final f in cjkFont.fallbacks) {
        addUnique(f);
      }
      for (final f in latinFont.fallbacks) {
        addUnique(f);
      }
      for (final f in AppFonts.system.fallbacks) {
        addUnique(f);
      }
    }
    return out;
  }

  AppFontOption effectiveCjkFontForLocale(String langCode) {
    if (langCode == 'ja') {
      final supported = AppFonts.jaOptions.any((o) => o.id == cjkFont.id);
      return supported ? cjkFont : AppFonts.system;
    }
    return cjkFont;
  }

  /// 按当前界面语言解析主字体：
  /// - `en`：统一采用与中文一致的 FontPairMode，确保多语种设置和混排体验一致。
  /// - `ja`：若已选中文专属字体（如仓耳今楷/思源宋体），回退到日文系统字体，但不覆盖持久化配置。
  /// - `zh`/其他：沿用 [resolvedFontFamily]。
  String? resolvedFontFamilyForLocale(String langCode) {
    if (langCode == 'en') {
      return _readyFontFamily(latinFont);
    }
    if (langCode == 'ja') {
      final effectivePrimary = effectiveCjkFontForLocale('ja');
      if (fontMode == FontPairMode.unified) {
        return _readyFontFamily(effectivePrimary);
      }
      final latinFamily = _readyFontFamily(latinFont);
      if (latinFamily != null && latinFamily.isNotEmpty) {
        return latinFamily;
      }
      return _readyFontFamily(effectivePrimary);
    }
    return resolvedFontFamily;
  }

  /// 按当前界面语言解析回退链，确保日文模式下系统字体优先命中日文字形、英文模式下 CJK 内容也能命中用户字体。
  List<String> resolvedFontFamilyFallbackForLocale(String langCode) {
    final out = <String>[];
    void addUnique(String? item) {
      if (item == null || item.trim().isEmpty) return;
      if (!out.contains(item)) out.add(item);
    }

    if (langCode == 'en') {
      if (fontMode == FontPairMode.mix) {
        addUnique(_readyFontFamily(cjkFont));
      }
      for (final f in latinFont.fallbacks) {
        addUnique(f);
      }
      for (final f in AppFonts.enSystemFallbacks) {
        addUnique(f);
      }
      addUnique(_readyFontFamily(AppFonts.cjkUiFallback));
      for (final f in cjkFont.fallbacks) {
        addUnique(f);
      }
      for (final f in AppFonts.system.fallbacks) {
        addUnique(f);
      }
      return out;
    }

    if (langCode == 'ja') {
      final effectivePrimary = effectiveCjkFontForLocale('ja');
      final primaryFallbacks = effectivePrimary.id == AppFonts.system.id
          ? AppFonts.jaSystemFallbacks
          : effectivePrimary.fallbacks;
      if (fontMode == FontPairMode.unified) {
        for (final f in primaryFallbacks) {
          addUnique(f);
        }
        addUnique(_readyFontFamily(AppFonts.cjkUiFallback));
        return out;
      }
      final latinFamily = _readyFontFamily(latinFont);
      if (latinFamily != null && latinFamily.isNotEmpty) {
        addUnique(_readyFontFamily(effectivePrimary));
      }
      for (final f in primaryFallbacks) {
        addUnique(f);
      }
      addUnique(_readyFontFamily(AppFonts.cjkUiFallback));
      for (final f in latinFont.fallbacks) {
        addUnique(f);
      }
      return out;
    }

    return resolvedFontFamilyFallback;
  }

  /// 解析标题主字体：
  /// - 仅在暖炭风格（`warmEditorial`）且未指定非衬线自定义 CJK 字体（如像素/楷体）时启用衬线标题。
  /// - 石板风格或用户手动切换了自定义 CJK 字体时，标题沿用正文主字体。
  String? resolvedHeadingFontFamilyForLocale(String langCode) {
    final useWarmSerif = visualStyle == AppVisualStyle.warmEditorial &&
        (cjkFont.id == AppFonts.system.id || cjkFont.id == AppFonts.serif.id);
    if (!useWarmSerif) {
      return resolvedFontFamilyForLocale(langCode);
    }
    if (langCode == 'ja') {
      return _readyFontFamily(AppFonts.shipporiMincho) ??
          _readyFontFamily(AppFonts.serifHeading) ??
          _readyFontFamily(AppFonts.serif);
    }
    return _readyFontFamily(AppFonts.serifHeading) ??
        _readyFontFamily(AppFonts.serif);
  }

  /// 解析标题字体回退链：暖炭标题优先命中思源宋体 / 系统衬线，再兜底正文回退链。
  List<String> resolvedHeadingFontFallbackForLocale(String langCode) {
    final useWarmSerif = visualStyle == AppVisualStyle.warmEditorial &&
        (cjkFont.id == AppFonts.system.id || cjkFont.id == AppFonts.serif.id);
    if (!useWarmSerif) {
      return resolvedFontFamilyFallbackForLocale(langCode);
    }
    final out = <String>[];
    void addUnique(String? item) {
      if (item == null || item.trim().isEmpty) return;
      if (!out.contains(item)) out.add(item);
    }

    addUnique(_readyFontFamily(AppFonts.serif));
    final serifFallbacks = langCode == 'ja'
        ? AppFonts.warmJaHeadingSerifFallbacks
        : AppFonts.warmHeadingSerifFallbacks;
    for (final f in serifFallbacks) {
      addUnique(f);
    }
    for (final f in resolvedFontFamilyFallbackForLocale(langCode)) {
      addUnique(f);
    }
    return out;
  }

  /// 校验并清理 Material 3 默认带有的宽松 letterSpacing（0.25~0.5），
  /// 对齐中文与现代 Web 紧凑字距（正文与小字全部归零，仅大标题微收）。
  /// 当传入 [headingFontFamily] 时，仅对 display / headline / titleLarge 级别生效。
  static TextTheme buildCompactTextTheme(
    TextTheme base, {
    String? fontFamily,
    List<String>? fontFamilyFallback,
    String? headingFontFamily,
    List<String>? headingFontFamilyFallback,
  }) {
    final effectiveHeadingFamily = headingFontFamily ?? fontFamily;
    final effectiveHeadingFallback = headingFontFamilyFallback ?? fontFamilyFallback;

    TextStyle? normBody(TextStyle? s, {double letterSpacing = 0.0}) {
      if (s == null) return null;
      return s.copyWith(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
        letterSpacing: letterSpacing,
      );
    }

    TextStyle? normHeading(TextStyle? s, {double letterSpacing = -0.1}) {
      if (s == null) return null;
      return s.copyWith(
        fontFamily: effectiveHeadingFamily,
        fontFamilyFallback: effectiveHeadingFallback,
        letterSpacing: letterSpacing,
      );
    }

    return base.copyWith(
      displayLarge: normHeading(base.displayLarge, letterSpacing: -0.25),
      displayMedium: normHeading(base.displayMedium, letterSpacing: -0.2),
      displaySmall: normHeading(base.displaySmall, letterSpacing: -0.15),
      headlineLarge: normHeading(base.headlineLarge, letterSpacing: -0.15),
      headlineMedium: normHeading(base.headlineMedium, letterSpacing: -0.15),
      headlineSmall: normHeading(base.headlineSmall, letterSpacing: -0.1),
      titleLarge: normHeading(base.titleLarge, letterSpacing: -0.1),
      titleMedium: normBody(base.titleMedium, letterSpacing: 0.0),
      titleSmall: normBody(base.titleSmall, letterSpacing: 0.0),
      bodyLarge: normBody(base.bodyLarge, letterSpacing: 0.0),
      bodyMedium: normBody(base.bodyMedium, letterSpacing: 0.0),
      bodySmall: normBody(base.bodySmall, letterSpacing: 0.0),
      labelLarge: normBody(base.labelLarge, letterSpacing: 0.0),
      labelMedium: normBody(base.labelMedium, letterSpacing: 0.0),
      labelSmall: normBody(base.labelSmall, letterSpacing: 0.0),
    );
  }

  ThemeState copyWith({
    ThemeMode? themeMode,
    AppVisualStyle? visualStyle,
    AccentThemeOption? accent,
    AppFontOption? cjkFont,
    AppFontOption? latinFont,
    FontPairMode? fontMode,
    double? fontScale,
    bool? splashAnimationEnabled,
    String? loadingFontId,
    bool clearLoadingFont = false,
    int? fontRevision,
  }) {
    return ThemeState(
      themeMode: themeMode ?? this.themeMode,
      visualStyle: visualStyle ?? this.visualStyle,
      accent: accent ?? this.accent,
      cjkFont: cjkFont ?? this.cjkFont,
      latinFont: latinFont ?? this.latinFont,
      fontMode: fontMode ?? this.fontMode,
      fontScale: fontScale != null ? clampFontScale(fontScale) : this.fontScale,
      splashAnimationEnabled: splashAnimationEnabled ?? this.splashAnimationEnabled,
      loadingFontId: clearLoadingFont ? null : (loadingFontId ?? this.loadingFontId),
      fontRevision: fontRevision ?? this.fontRevision,
    );
  }
}

class ThemeController extends Notifier<ThemeState> {
  static const _themeModeKey = 'app_theme_mode';
  static const _visualStyleKey = 'app_visual_style';
  static const _darkModeKey = 'is_dark_mode';
  static const _accentKey = 'accent_theme';
  static const _fontKey = 'app_font_id';
  static const _cjkFontKey = 'app_cjk_font_id';
  static const _latinFontKey = 'app_latin_font_id';
  static const _fontModeKey = 'app_font_mode';
  static const _fontScaleKey = 'app_font_scale';
  static const _splashAnimationKey = 'splash_animation_enabled';

  @override
  ThemeState build() {
    unawaited(_loadPrefs());
    return ThemeState(
      themeMode: ThemeMode.system,
      accent: AppColors.followStyleAccent,
      cjkFont: AppFonts.system,
      latinFont: AppFonts.inter,
    );
  }

  static ThemeMode _parseThemeMode(String? raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedMode = prefs.getString(_themeModeKey);
      final ThemeMode resolvedMode;
      if (savedMode != null && savedMode.isNotEmpty) {
        resolvedMode = _parseThemeMode(savedMode);
      } else if (prefs.containsKey(_darkModeKey)) {
        final legacyDark = prefs.getBool(_darkModeKey) ?? false;
        resolvedMode = legacyDark ? ThemeMode.dark : ThemeMode.light;
      } else {
        resolvedMode = ThemeMode.system;
      }
      final accentId = prefs.getString(_accentKey) ?? 'auto';

      var cjkId = prefs.getString(_cjkFontKey);
      var latinId = prefs.getString(_latinFontKey);
      if (cjkId == null && latinId == null) {
        // 兼容历史单字体配置平滑迁移
        final legacyId = prefs.getString(_fontKey);
        if (legacyId == AppFonts.mono.id || legacyId == AppFonts.inter.id) {
          latinId = legacyId;
          cjkId = AppFonts.system.id;
        } else if (legacyId != null && legacyId.isNotEmpty) {
          cjkId = legacyId;
        }
      }

      final cjkOpt = AppFonts.getCjkById(cjkId);
      final latinOpt = AppFonts.getLatinById(latinId);
      final savedFontMode = prefs.getString(_fontModeKey);
      final FontPairMode resolvedFontMode;
      if (savedFontMode == FontPairMode.mix.name) {
        resolvedFontMode = FontPairMode.mix;
      } else if (savedFontMode == FontPairMode.unified.name) {
        resolvedFontMode = FontPairMode.unified;
      } else if (latinId == AppFonts.latinSystem.id || latinId == 'system') {
        resolvedFontMode = FontPairMode.unified;
      } else if (latinId != null && latinId.isNotEmpty) {
        resolvedFontMode = FontPairMode.mix;
      } else {
        resolvedFontMode = FontPairMode.unified;
      }
      final savedScale = prefs.getDouble(_fontScaleKey);
      final splashAnim = prefs.getBool(_splashAnimationKey) ?? true;
      final savedStyle = prefs.getString(_visualStyleKey);
      final resolvedStyle = savedStyle == AppVisualStyle.warmEditorial.name
          ? AppVisualStyle.warmEditorial
          : AppVisualStyle.studioShell;
      state = state.copyWith(
        themeMode: resolvedMode,
        visualStyle: resolvedStyle,
        accent: AppColors.getThemeById(accentId),
        cjkFont: cjkOpt,
        latinFont: latinOpt,
        fontMode: resolvedFontMode,
        fontScale: savedScale != null ? ThemeState.clampFontScale(savedScale) : null,
        splashAnimationEnabled: splashAnim,
      );
      _syncWidgetTheme();

      final serverCfg = await ServerConfig.load();
      await preloadFonts(baseUrl: serverCfg.baseUrl);
    } catch (_) {}
  }

  void _syncWidgetTheme() {
    if (!AndroidNativeBridge.isAndroidNative) return;
    unawaited(
      AndroidNativeBridge.syncWidgetState(
        themeConfig: buildWidgetThemePayload(
          visualStyle: state.visualStyle,
          themeMode: state.themeMode,
          accent: state.accent,
        ),
      ),
    );
  }

  String _lastBaseUrl = '';

  /// 静默确保当前选中的中/英字体、当前视觉风格的专属字体及通用代码等宽字体已从服务端加载就绪。
  /// 暖炭衬线标题子集与 Source Sans 3 仅在 Warm 激活时按需预热，绝不影响石板首屏流量。
  Future<void> preloadFonts({required String baseUrl}) async {
    final cleanBase = baseUrl.trim();
    if (cleanBase.isEmpty) return;
    _lastBaseUrl = cleanBase;

    final targets = <AppFontOption>{
      if (kIsWeb) AppFonts.cjkUiFallback,
      state.cjkFont,
      if (state.fontMode == FontPairMode.mix) state.latinFont,
      ...state.stylePreloadFonts,
    };
    final futures = <Future<bool>>[];
    for (final opt in targets) {
      if (opt.remoteFile != null && !FontLoaderService.isLoaded(opt)) {
        futures.add(FontLoaderService.ensureLoaded(opt, baseUrl: cleanBase));
      }
    }
    if (futures.isEmpty) return;
    final results = await Future.wait(futures);
    if (results.any((ok) => ok)) {
      state = state.copyWith(fontRevision: state.fontRevision + 1);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    _syncWidgetTheme();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeModeKey, mode.name);
      if (mode == ThemeMode.system) {
        await prefs.remove(_darkModeKey);
      } else {
        await prefs.setBool(_darkModeKey, mode == ThemeMode.dark);
      }
    } catch (_) {}
  }

  Future<void> setDarkMode(bool isDark) =>
      setThemeMode(isDark ? ThemeMode.dark : ThemeMode.light);

  Future<void> setVisualStyle(AppVisualStyle style) async {
    if (state.visualStyle == style) return;
    state = state.copyWith(visualStyle: style);
    _syncWidgetTheme();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_visualStyleKey, style.name);
    } catch (_) {}
    if (_lastBaseUrl.isNotEmpty) {
      unawaited(preloadFonts(baseUrl: _lastBaseUrl));
    }
  }

  Future<void> setAccentTheme(AccentThemeOption option) async {
    state = state.copyWith(accent: option);
    _syncWidgetTheme();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_accentKey, option.id);
    } catch (_) {}
  }

  Future<bool> setCjkFont(AppFontOption option, {required String baseUrl}) async {
    if (option.remoteFile == null) {
      state = state.copyWith(
        cjkFont: option,
        clearLoadingFont: true,
        fontRevision: state.fontRevision + 1,
      );
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cjkFontKey, option.id);
      } catch (_) {}
      return true;
    }

    state = state.copyWith(loadingFontId: option.id);
    final loaded = await FontLoaderService.ensureLoaded(option, baseUrl: baseUrl);
    state = state.copyWith(
      cjkFont: option,
      clearLoadingFont: true,
      fontRevision: state.fontRevision + 1,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cjkFontKey, option.id);
    } catch (_) {}
    return loaded;
  }

  Future<bool> setLatinFont(AppFontOption option, {required String baseUrl}) async {
    if (option.remoteFile == null) {
      state = state.copyWith(
        latinFont: option,
        clearLoadingFont: true,
        fontRevision: state.fontRevision + 1,
      );
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_latinFontKey, option.id);
      } catch (_) {}
      return true;
    }

    state = state.copyWith(loadingFontId: option.id);
    final loaded = await FontLoaderService.ensureLoaded(option, baseUrl: baseUrl);
    state = state.copyWith(
      latinFont: option,
      clearLoadingFont: true,
      fontRevision: state.fontRevision + 1,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_latinFontKey, option.id);
    } catch (_) {}
    return loaded;
  }

  Future<void> setFontMode(FontPairMode mode, {required String baseUrl}) async {
    if (state.fontMode == mode) return;
    state = state.copyWith(
      fontMode: mode,
      fontRevision: state.fontRevision + 1,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_fontModeKey, mode.name);
    } catch (_) {}
    if (mode == FontPairMode.mix) {
      await preloadFonts(baseUrl: baseUrl);
    }
  }

  /// 向后兼容旧接口，按槽位路由到主语言或英文设置。
  Future<bool> setFont(AppFontOption option, {required String baseUrl}) {
    if (option.slot == AppFontSlot.latin) {
      return setLatinFont(option, baseUrl: baseUrl);
    }
    return setCjkFont(option, baseUrl: baseUrl);
  }

  Future<void> setFontScale(double scale) async {
    final next = ThemeState.clampFontScale(scale);
    if ((state.fontScale - next).abs() < 0.001) return;
    state = state.copyWith(fontScale: next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_fontScaleKey, next);
    } catch (_) {}
  }

  Future<void> stepFontScale(double delta) => setFontScale(state.fontScale + delta);

  Future<void> resetFontScale() => setFontScale(ThemeState.defaultFontScale);

  Future<void> setSplashAnimationEnabled(bool enabled) async {
    if (state.splashAnimationEnabled == enabled) return;
    state = state.copyWith(splashAnimationEnabled: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_splashAnimationKey, enabled);
    } catch (_) {}
  }
}

final themeProvider = NotifierProvider<ThemeController, ThemeState>(ThemeController.new);
