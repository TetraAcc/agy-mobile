import 'package:flutter/material.dart';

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
  static const Color darkTextSecondary = Color(0xFF9AA5B4);
  static const Color darkTextTertiary = Color(0xFF7B8696);

  static const Color lightRail = Color(0xFFF2F4F7);
  static const Color lightBg = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFF7F9FB);
  static const Color lightCard = Color(0xFFEEF2F6);
  static const Color lightBorder = Color(0xFFE5E7EB);
  static const Color lightBorderStrong = Color(0xFFD1D5DB);
  static const Color lightUserBubble = Color(0xFFEEF2F6);
  static const Color lightCodeBg = Color(0xFFF5F7FA);
  static const Color lightTextPrimary = Color(0xFF111827);
  static const Color lightTextSecondary = Color(0xFF4B5565);
  static const Color lightTextTertiary = Color(0xFF697586);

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

  static Color statusGreen(bool isDark) => isDark ? const Color(0xFF5EEAD4) : const Color(0xFF0F766E);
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
      for (final theme in accentThemes) {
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

  static const List<AccentThemeOption> accentThemes = [
    AccentThemeOption(
      id: 'emerald',
      name: '抹茶柔绿 (Catppuccin)',
      primary: Color(0xFF52D1A0),
      secondary: Color(0xFF5EEAD4),
      previewColor: Color(0xFF52D1A0),
      darkOnPrimary: Color(0xFF06281C),
      lightPrimary: Color(0xFF147A56),
      lightSecondary: Color(0xFF0F766E),
      lightPreviewColor: Color(0xFF147A56),
    ),
    AccentThemeOption(
      id: 'amber',
      name: '蜜桃暖杏 (Catppuccin)',
      primary: Color(0xFFFAB387),
      secondary: Color(0xFFF9E2AF),
      previewColor: Color(0xFFFAB387),
      darkOnPrimary: Color(0xFF2B1204),
      lightPrimary: Color(0xFFC24E10),
      lightSecondary: Color(0xFFB45309),
      lightPreviewColor: Color(0xFFC24E10),
    ),
    AccentThemeOption(
      id: 'nord_amber',
      name: '麦芒柔金 (Nord)',
      primary: Color(0xFFEBCB8B),
      secondary: Color(0xFFD08770),
      previewColor: Color(0xFFEBCB8B),
      darkOnPrimary: Color(0xFF261B05),
      lightPrimary: Color(0xFF9A6700),
      lightSecondary: Color(0xFFA85432),
      lightPreviewColor: Color(0xFF9A6700),
    ),
    AccentThemeOption(
      id: 'teal',
      name: '霜雪湖蓝 (Nord)',
      primary: Color(0xFF88C0D0),
      secondary: Color(0xFF81A1C1),
      previewColor: Color(0xFF88C0D0),
      darkOnPrimary: Color(0xFF08222B),
      lightPrimary: Color(0xFF1B6E84),
      lightSecondary: Color(0xFF3B6287),
      lightPreviewColor: Color(0xFF1B6E84),
    ),
    AccentThemeOption(
      id: 'violet',
      name: '薰衣草雾紫 (Catppuccin)',
      primary: Color(0xFFCBA6F7),
      secondary: Color(0xFFB4BEFE),
      previewColor: Color(0xFFCBA6F7),
      darkOnPrimary: Color(0xFF1E1035),
      lightPrimary: Color(0xFF6D3EC7),
      lightSecondary: Color(0xFF4E58C8),
      lightPreviewColor: Color(0xFF6D3EC7),
    ),
    AccentThemeOption(
      id: 'blue',
      name: '雾霾天青 (Catppuccin)',
      primary: Color(0xFF89B4FA),
      secondary: Color(0xFF74C7EC),
      previewColor: Color(0xFF89B4FA),
      darkOnPrimary: Color(0xFF091B38),
      lightPrimary: Color(0xFF1D5CD6),
      lightSecondary: Color(0xFF196B96),
      lightPreviewColor: Color(0xFF1D5CD6),
    ),
  ];

  static AccentThemeOption getThemeById(String id) {
    return accentThemes.firstWhere((t) => t.id == id, orElse: () => accentThemes.first);
  }
}
