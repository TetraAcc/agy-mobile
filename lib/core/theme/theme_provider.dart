import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/server_config.dart';
import 'app_colors.dart';
import 'app_fonts.dart';
import 'font_loader_service.dart';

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
    required this.accent,
    this.cjkFont = AppFonts.system,
    this.latinFont = AppFonts.inter,
    this.fontMode = FontPairMode.unified,
    this.fontScale = defaultFontScale,
    this.splashAnimationEnabled = true,
    this.loadingFontId,
    this.fontRevision = 0,
  });

  /// 向后兼容别名：主语言字体（中/日）。
  AppFontOption get font => cjkFont;

  /// 解析最终主字体：
  /// - [FontPairMode.unified]（全局统一）：直接使用 [cjkFont] 控制全语种字形。
  /// - [FontPairMode.mix]（组合混排）：[latinFont] 排第一，[cjkFont] 走回退链。
  String? get resolvedFontFamily {
    if (fontMode == FontPairMode.unified) {
      return cjkFont.fontFamily;
    }
    final latinFamily = latinFont.fontFamily;
    if (latinFamily != null && latinFamily.isNotEmpty) {
      return latinFamily;
    }
    return cjkFont.fontFamily;
  }

  /// 解析最终字体回退链：统一模式仅保留主字体回退链；混排模式将主语言 CJK 置于英文之后。
  List<String> get resolvedFontFamilyFallback {
    final out = <String>[];
    void addUnique(String? item) {
      if (item == null || item.trim().isEmpty) return;
      if (!out.contains(item)) out.add(item);
    }

    if (fontMode == FontPairMode.unified) {
      for (final f in cjkFont.fallbacks) {
        addUnique(f);
      }
      return out;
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

  AppFontOption effectiveCjkFontForLocale(String langCode) {
    if (langCode == 'ja') {
      final supported = AppFonts.jaOptions.any((o) => o.id == cjkFont.id);
      return supported ? cjkFont : AppFonts.system;
    }
    return cjkFont;
  }

  /// 按当前界面语言解析主字体：
  /// - `en`：仅使用英文/数字字体，不加载或强制应用 CJK 字体。
  /// - `ja`：若已选中文专属字体（如仓耳今楷/思源宋体），回退到日文系统字体，但不覆盖持久化配置。
  /// - `zh`/其他：沿用 [resolvedFontFamily]。
  String? resolvedFontFamilyForLocale(String langCode) {
    if (langCode == 'en') {
      return latinFont.fontFamily;
    }
    if (langCode == 'ja') {
      final effectivePrimary = effectiveCjkFontForLocale('ja');
      if (fontMode == FontPairMode.unified) {
        return effectivePrimary.fontFamily;
      }
      final latinFamily = latinFont.fontFamily;
      if (latinFamily != null && latinFamily.isNotEmpty) {
        return latinFamily;
      }
      return effectivePrimary.fontFamily;
    }
    return resolvedFontFamily;
  }

  /// 按当前界面语言解析回退链，确保日文模式下系统字体优先命中日文字形。
  List<String> resolvedFontFamilyFallbackForLocale(String langCode) {
    final out = <String>[];
    void addUnique(String? item) {
      if (item == null || item.trim().isEmpty) return;
      if (!out.contains(item)) out.add(item);
    }

    if (langCode == 'en') {
      for (final f in latinFont.fallbacks) {
        addUnique(f);
      }
      for (final f in AppFonts.enSystemFallbacks) {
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
        return out;
      }
      final latinFamily = latinFont.fontFamily;
      if (latinFamily != null && latinFamily.isNotEmpty) {
        addUnique(effectivePrimary.fontFamily);
      }
      for (final f in primaryFallbacks) {
        addUnique(f);
      }
      for (final f in latinFont.fallbacks) {
        addUnique(f);
      }
      return out;
    }

    return resolvedFontFamilyFallback;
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
    FontPairMode? fontMode,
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
      state = state.copyWith(
        themeMode: resolvedMode,
        accent: AppColors.getThemeById(accentId),
        cjkFont: cjkOpt,
        latinFont: latinOpt,
        fontMode: resolvedFontMode,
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
      if (state.fontMode == FontPairMode.mix) state.latinFont,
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
