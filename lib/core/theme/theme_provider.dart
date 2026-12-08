import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/server_config.dart';
import 'app_colors.dart';
import 'app_fonts.dart';
import 'font_loader_service.dart';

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
  final AccentThemeOption accent;
  final AppFontOption cjkFont;
  final AppFontOption latinFont;
  final double fontScale;
  final bool splashAnimationEnabled;
  final String? loadingFontId;
  final int fontRevision;

  const ThemeState({
    this.themeMode = ThemeMode.system,
    required this.accent,
    this.cjkFont = AppFonts.system,
    this.latinFont = AppFonts.inter,
    this.fontScale = defaultFontScale,
    this.splashAnimationEnabled = true,
    this.loadingFontId,
    this.fontRevision = 0,
  });

  /// 向后兼容别名：主语言字体（中/日）。
  AppFontOption get font => cjkFont;

  /// 解析最终主字体：次语言英文（纯 Latin）排第一，不含任何中日汉字，天然隔离给 CJK 回退链。
  String? get resolvedFontFamily {
    final latinFamily = latinFont.fontFamily;
    if (latinFamily != null && latinFamily.isNotEmpty) {
      return latinFamily;
    }
    return cjkFont.fontFamily;
  }

  /// 解析最终字体回退链：紧跟主语言 CJK 字体及其回退链，保证中/日文字与英文/数字各走其道。
  List<String> get resolvedFontFamilyFallback {
    final out = <String>[];
    void addUnique(String? item) {
      if (item == null || item.trim().isEmpty) return;
      if (!out.contains(item)) out.add(item);
    }

    final latinFamily = latinFont.fontFamily;
    if (latinFamily != null && latinFamily.isNotEmpty) {
      // CJK primary placed right after Latin primary so Chinese/Japanese chars hit user's CJK choice first
      addUnique(cjkFont.fontFamily);
      for (final f in cjkFont.fallbacks) {
        addUnique(f);
      }
      for (final f in latinFont.fallbacks) {
        addUnique(f);
      }
    } else {
      for (final f in cjkFont.fallbacks) {
        addUnique(f);
      }
      for (final f in latinFont.fallbacks) {
        addUnique(f);
      }
    }
    return out;
  }

  /// 校验并清理 Material 3 默认带有的宽松 letterSpacing（0.25~0.5），
  /// 对齐中文与现代 Web 紧凑字距（正文与小字全部归零，仅大标题微收）。
  static TextTheme buildCompactTextTheme(
    TextTheme base, {
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    TextStyle? norm(TextStyle? s, {double letterSpacing = 0.0}) {
      if (s == null) return null;
      return s.copyWith(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
        letterSpacing: letterSpacing,
      );
    }

    return base.copyWith(
      displayLarge: norm(base.displayLarge, letterSpacing: -0.25),
      displayMedium: norm(base.displayMedium, letterSpacing: -0.2),
      displaySmall: norm(base.displaySmall, letterSpacing: -0.15),
      headlineLarge: norm(base.headlineLarge, letterSpacing: -0.15),
      headlineMedium: norm(base.headlineMedium, letterSpacing: -0.15),
      headlineSmall: norm(base.headlineSmall, letterSpacing: -0.1),
      titleLarge: norm(base.titleLarge, letterSpacing: -0.1),
      titleMedium: norm(base.titleMedium, letterSpacing: 0.0),
      titleSmall: norm(base.titleSmall, letterSpacing: 0.0),
      bodyLarge: norm(base.bodyLarge, letterSpacing: 0.0),
      bodyMedium: norm(base.bodyMedium, letterSpacing: 0.0),
      bodySmall: norm(base.bodySmall, letterSpacing: 0.0),
      labelLarge: norm(base.labelLarge, letterSpacing: 0.0),
      labelMedium: norm(base.labelMedium, letterSpacing: 0.0),
      labelSmall: norm(base.labelSmall, letterSpacing: 0.0),
    );
  }

  ThemeState copyWith({
    ThemeMode? themeMode,
    AccentThemeOption? accent,
    AppFontOption? cjkFont,
    AppFontOption? latinFont,
    double? fontScale,
    bool? splashAnimationEnabled,
    String? loadingFontId,
    bool clearLoadingFont = false,
    int? fontRevision,
  }) {
    return ThemeState(
      themeMode: themeMode ?? this.themeMode,
      accent: accent ?? this.accent,
      cjkFont: cjkFont ?? this.cjkFont,
      latinFont: latinFont ?? this.latinFont,
      fontScale: fontScale != null ? clampFontScale(fontScale) : this.fontScale,
      splashAnimationEnabled: splashAnimationEnabled ?? this.splashAnimationEnabled,
      loadingFontId: clearLoadingFont ? null : (loadingFontId ?? this.loadingFontId),
      fontRevision: fontRevision ?? this.fontRevision,
    );
  }
}

class ThemeController extends Notifier<ThemeState> {
  static const _themeModeKey = 'app_theme_mode';
  static const _darkModeKey = 'is_dark_mode';
  static const _accentKey = 'accent_theme';
  static const _fontKey = 'app_font_id';
  static const _cjkFontKey = 'app_cjk_font_id';
  static const _latinFontKey = 'app_latin_font_id';
  static const _fontScaleKey = 'app_font_scale';
  static const _splashAnimationKey = 'splash_animation_enabled';

  @override
  ThemeState build() {
    unawaited(_loadPrefs());
    return ThemeState(
      themeMode: ThemeMode.system,
      accent: AppColors.accentThemes.first,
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
      final accentId = prefs.getString(_accentKey) ?? 'emerald';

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
      final savedScale = prefs.getDouble(_fontScaleKey);
      final splashAnim = prefs.getBool(_splashAnimationKey) ?? true;
      state = state.copyWith(
        themeMode: resolvedMode,
        accent: AppColors.getThemeById(accentId),
        cjkFont: cjkOpt,
        latinFont: latinOpt,
        fontScale: savedScale != null ? ThemeState.clampFontScale(savedScale) : null,
        splashAnimationEnabled: splashAnim,
      );

      final serverCfg = await ServerConfig.load();
      await preloadFonts(baseUrl: serverCfg.baseUrl);
    } catch (_) {}
  }

  /// 静默确保当前选中的中/英字体与通用代码等宽字体已从服务端加载就绪。
  Future<void> preloadFonts({required String baseUrl}) async {
    final cleanBase = baseUrl.trim();
    if (cleanBase.isEmpty) return;

    final targets = <AppFontOption>{
      state.cjkFont,
      state.latinFont,
      AppFonts.mono,
    };
    var anyLoaded = false;
    for (final opt in targets) {
      if (opt.remoteFile != null && !FontLoaderService.isLoaded(opt)) {
        final ok = await FontLoaderService.ensureLoaded(opt, baseUrl: cleanBase);
        if (ok) anyLoaded = true;
      }
    }
    if (anyLoaded) {
      state = state.copyWith(fontRevision: state.fontRevision + 1);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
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

  Future<void> setAccentTheme(AccentThemeOption option) async {
    state = state.copyWith(accent: option);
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
