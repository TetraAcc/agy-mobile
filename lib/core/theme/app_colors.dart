import 'package:flutter/material.dart';

import 'surface_tokens.dart';

class AccentThemeOption {
  final String id;
  final String name;
  final Color primary;
  final Color secondary;
  final Color previewColor;
  final Color darkOnPrimary;
  final Color lightPrimary;
  final Color lightSecondary;
  final Color lightPreviewColor;

  const AccentThemeOption({
    required this.id,
    required this.name,
    required this.primary,
    required this.secondary,
    required this.previewColor,
    this.darkOnPrimary = const Color(0xFF11151C),
    required this.lightPrimary,
    required this.lightSecondary,
    required this.lightPreviewColor,
  });

  bool get isAuto => id == 'auto';

  Color primaryFor(bool isDark) => isDark ? primary : lightPrimary;
  Color secondaryFor(bool isDark) => isDark ? secondary : lightSecondary;
  Color previewFor(bool isDark) => isDark ? previewColor : lightPreviewColor;
  Color onPrimaryFor(bool isDark) => isDark ? darkOnPrimary : Colors.white;
}

class AppColors {
  static const Color darkRail = Color(0xFF0D1014);
  static const Color darkBg = Color(0xFF13171D);
  static const Color darkSurface = Color(0xFF181D25);
  static const Color darkCard = Color(0xFF1E242E);
  static const Color darkBorder = Color(0xFF28303D);
  static const Color darkBorderStrong = Color(0xFF333D4D);
  static const Color darkUserBubble = Color(0xFF202733);
  static const Color darkCodeBg = Color(0xFF0F1318);
  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFFACB6C6);
  static const Color darkTextTertiary = Color(0xFFA2B2C6);

  static const Color lightRail = Color(0xFFF2F4F7);
  static const Color lightBg = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFF7F9FB);
  static const Color lightCard = Color(0xFFEEF2F6);
  static const Color lightBorder = Color(0xFFE5E7EB);
  static const Color lightBorderStrong = Color(0xFFD1D5DB);
  static const Color lightUserBubble = Color(0xFFEEF2F6);
  static const Color lightCodeBg = Color(0xFFF5F7FA);
  static const Color lightTextPrimary = Color(0xFF111827);
  static const Color lightTextSecondary = Color(0xFF424C5C);
  static const Color lightTextTertiary = Color(0xFF47566B);

  static const Color lightNewChatBg = Color(0xFFECFDF5);
  static const Color lightNewChatBorder = Color(0xFFA7F3D0);
  static const Color lightNewChatFg = Color(0xFF065F46);
  static const Color darkNewChatBg = Color(0xFF0D281E);
  static const Color darkNewChatBorder = Color(0xFF1B4D3A);
  static const Color darkNewChatFg = Color(0xFF6EE7B7);

  static const Color primarySky = Color(0xFF89B4FA);
  static const Color primaryBlue = Color(0xFF88C0D0);
  static const Color accentCyan = Color(0xFF94E2D5);

  static const Color onlineGreen = Color(0xFF5EEAD4);
  static const Color offlineRed = Color(0xFFF87171);
  static const Color warningAmber = Color(0xFFFBBF24);
  static const Color thinkingPurple = Color(0xFFCBA6F7);

  static Color statusGreen(bool isDark) => isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
  static Color statusAmber(bool isDark) => isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  static Color statusRed(bool isDark) => isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  static Color diffAddFg(bool isDark) => isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857);
  static Color diffDelFg(bool isDark) => isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
  /// 行内代码底色必须保持半透明，避免覆盖 Flutter RenderParagraph 底层绘制的文本选区高亮。
  static Color inlineCodeBg(bool isDark) => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.06);
  static Color accentForeground(bool isDark, [Color? background]) {
    if (background != null) {
      for (final theme in [...accentThemes, slateDefaultAccent, warmDefaultAccent]) {
        if (theme.primary.toARGB32() == background.toARGB32()) {
          return theme.darkOnPrimary;
        }
        if (theme.lightPrimary.toARGB32() == background.toARGB32()) {
          return Colors.white;
        }
      }
      if (background.computeLuminance() > 0.42) {
        final hsl = HSLColor.fromColor(background);
        return hsl
            .withLightness(0.11)
            .withSaturation((hsl.saturation * 0.65).clamp(0.0, 0.55))
            .toColor();
      }
      return Colors.white;
    }
    return isDark ? const Color(0xFF11151C) : Colors.white;
  }

  /// Slate default tool-blue accent (#2F6FEB light / #4C8DFF dark).
  static const AccentThemeOption slateDefaultAccent = AccentThemeOption(
    id: 'slate_default',
    name: '石板蓝',
    primary: Color(0xFF4C8DFF),
    secondary: Color(0xFF75AEFF),
    previewColor: Color(0xFF4C8DFF),
    darkOnPrimary: Color(0xFF071322),
    lightPrimary: Color(0xFF2F6FEB),
    lightSecondary: Color(0xFF1F5BCF),
    lightPreviewColor: Color(0xFF2F6FEB),
  );

  /// Warm default terracotta-orange accent (#B95025 light / #E0894F dark).
  static const AccentThemeOption warmDefaultAccent = AccentThemeOption(
    id: 'warm_default',
    name: '暖炭橙',
    primary: Color(0xFFE0894F),
    secondary: Color(0xFFEEA16E),
    previewColor: Color(0xFFE0894F),
    darkOnPrimary: Color(0xFF26170D),
    lightPrimary: Color(0xFFB95025),
    lightSecondary: Color(0xFF923815),
    lightPreviewColor: Color(0xFFB95025),
  );

  /// Sentinel option that automatically follows the active visual style's native accent.
  static const AccentThemeOption followStyleAccent = AccentThemeOption(
    id: 'auto',
    name: '跟随风格',
    primary: Color(0xFF4C8DFF),
    secondary: Color(0xFF75AEFF),
    previewColor: Color(0xFF4C8DFF),
    darkOnPrimary: Color(0xFF071322),
    lightPrimary: Color(0xFF2F6FEB),
    lightSecondary: Color(0xFF1F5BCF),
    lightPreviewColor: Color(0xFF2F6FEB),
  );

  static AccentThemeOption defaultAccentForStyle(AppVisualStyle style) {
    return switch (style) {
      AppVisualStyle.warmEditorial => warmDefaultAccent,
      AppVisualStyle.studioShell => slateDefaultAccent,
    };
  }

  static const List<AccentThemeOption> accentThemes = [
    followStyleAccent,
    AccentThemeOption(
      id: 'emerald',
      name: '竹青',
      primary: Color(0xFF52D1A0),
      secondary: Color(0xFF5EEAD4),
      previewColor: Color(0xFF52D1A0),
      darkOnPrimary: Color(0xFF06281C),
      lightPrimary: Color(0xFF147A56),
      lightSecondary: Color(0xFF0B5D56),
      lightPreviewColor: Color(0xFF147A56),
    ),
    AccentThemeOption(
      id: 'terracotta',
      name: '赤陶',
      primary: Color(0xFFE0894F),
      secondary: Color(0xFFEEA16E),
      previewColor: Color(0xFFE0894F),
      darkOnPrimary: Color(0xFF26170D),
      lightPrimary: Color(0xFFB95025),
      lightSecondary: Color(0xFF8D3412),
      lightPreviewColor: Color(0xFFB95025),
    ),
    AccentThemeOption(
      id: 'teal',
      name: '天青',
      primary: Color(0xFF4C8DFF),
      secondary: Color(0xFF82B4FF),
      previewColor: Color(0xFF4C8DFF),
      darkOnPrimary: Color(0xFF071322),
      lightPrimary: Color(0xFF2F6FEB),
      lightSecondary: Color(0xFF1A4FBD),
      lightPreviewColor: Color(0xFF2F6FEB),
    ),
    AccentThemeOption(
      id: 'graphite',
      name: '墨灰',
      primary: Color(0xFFE4E4E7),
      secondary: Color(0xFFD4D4D8),
      previewColor: Color(0xFFD4D4D8),
      darkOnPrimary: Color(0xFF09090B),
      lightPrimary: Color(0xFF27272A),
      lightSecondary: Color(0xFF3F3F46),
      lightPreviewColor: Color(0xFF3F3F46),
    ),
  ];

  static AccentThemeOption getThemeById(String id) {
    final cleaned = id.trim().toLowerCase();
    final normalized = switch (cleaned) {
      'amber' || 'nord_amber' => 'terracotta',
      'blue' => 'teal',
      'violet' => 'graphite',
      'sage' => 'emerald',
      _ => cleaned,
    };
    return accentThemes.firstWhere((t) => t.id == normalized, orElse: () => followStyleAccent);
  }
}
