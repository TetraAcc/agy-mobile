import 'dart:ui' show FontFeature, lerpDouble;

import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_fonts.dart';

/// Selectable visual surface themes (pure matte solids, zero glassmorphism blur overhead).
enum AppVisualStyle {
  /// Slate (工具感): cool blue-tinted slate, crisp 1px borders, compact density, monospace metadata.
  studioShell,

  /// Warm (阅读感): warm paper / espresso charcoal, generous radii, tonal surfaces & soft shadows, serif headings.
  warmEditorial,
}

/// Theme-scoped syntax highlighting palette for code blocks.
@immutable
class AppSyntaxPalette {
  final Color key;
  final Color string;
  final Color number;
  final Color comment;
  final Color plain;

  const AppSyntaxPalette({
    required this.key,
    required this.string,
    required this.number,
    required this.comment,
    required this.plain,
  });

  static AppSyntaxPalette lerp(AppSyntaxPalette a, AppSyntaxPalette b, double t) {
    return AppSyntaxPalette(
      key: Color.lerp(a.key, b.key, t)!,
      string: Color.lerp(a.string, b.string, t)!,
      number: Color.lerp(a.number, b.number, t)!,
      comment: Color.lerp(a.comment, b.comment, t)!,
      plain: Color.lerp(a.plain, b.plain, t)!,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSyntaxPalette &&
      key == other.key &&
      string == other.string &&
      number == other.number &&
      comment == other.comment &&
      plain == other.plain;

  @override
  int get hashCode => Object.hash(key, string, number, comment, plain);
}

@immutable
class AppSurfaceTokens extends ThemeExtension<AppSurfaceTokens> {
  final AppVisualStyle style;
  final bool useInsetCanvas;

  // Core surface & text hierarchy
  final Color shellBg;
  final Color railBg;
  final Color canvasBg;
  final Color elevatedBg;
  final Color cardBg;
  final Color fillBg;
  final Color hoverBg;
  final Color activeBg;
  /// Subtle divider/border preserved on forms, menus, diff tables, and dialogs in both themes.
  final Color hairline;
  final Color hairlineStrong;
  /// Main layout/card structural border (1px crisp line in Slate, transparent in Warm).
  final Color structuralBorder;
  final Color topRim;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color codeBg;
  final Color userBubble;
  final Color userBubbleText;
  final Color shadowColor;
  final Color editorialCtaBg;
  final Color editorialCtaFg;

  // Semantic accent & status tokens
  final Color styleAccent;
  final Color linkColor;
  final Color onAccent;
  final Color accentSoft;
  final Color selectedBg;
  final Color trackBg;
  final Color successColor;
  final Color focusRingColor;
  final double focusRingSpread;
  final Color cardShadowColor;
  final double cardShadowBlur;
  final double cardShadowOffsetY;

  // Shape & structural differentiation
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double pillRadius;
  final double progressBarRadius;
  final BorderRadius bubbleRadius;
  final bool showStructuralBorders;
  final bool showSelectedAccentBar;
  final bool showStepNumbers;
  final bool avatarIsCircle;

  // Density & typography roles
  final double canvasRadius;
  final double shellPadding;
  final double paneGap;
  final double sidebarWidth;
  final double topbarHeight;
  final double navItemHeight;
  final double readingMaxWidth;
  final double bodyFontSize;
  final double bodyLineHeight;
  final double metaFontSize;
  final double threadGap;
  final bool useSerifHeadings;
  final bool useMonoMeta;
  final bool toolRowUseMono;

  // Syntax highlight palette
  final AppSyntaxPalette syntax;

  const AppSurfaceTokens({
    required this.style,
    required this.useInsetCanvas,
    required this.shellBg,
    required this.railBg,
    required this.canvasBg,
    required this.elevatedBg,
    required this.cardBg,
    required this.fillBg,
    required this.hoverBg,
    required this.activeBg,
    required this.hairline,
    required this.hairlineStrong,
    required this.structuralBorder,
    required this.topRim,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.codeBg,
    required this.userBubble,
    required this.userBubbleText,
    required this.shadowColor,
    required this.editorialCtaBg,
    required this.editorialCtaFg,
    required this.styleAccent,
    required this.linkColor,
    required this.onAccent,
    required this.accentSoft,
    required this.selectedBg,
    required this.trackBg,
    required this.successColor,
    required this.focusRingColor,
    required this.focusRingSpread,
    required this.cardShadowColor,
    required this.cardShadowBlur,
    required this.cardShadowOffsetY,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.pillRadius,
    required this.progressBarRadius,
    required this.bubbleRadius,
    required this.showStructuralBorders,
    required this.showSelectedAccentBar,
    required this.showStepNumbers,
    required this.avatarIsCircle,
    required this.canvasRadius,
    required this.shellPadding,
    required this.paneGap,
    required this.sidebarWidth,
    required this.topbarHeight,
    required this.navItemHeight,
    required this.readingMaxWidth,
    required this.bodyFontSize,
    required this.bodyLineHeight,
    required this.metaFontSize,
    required this.threadGap,
    required this.useSerifHeadings,
    required this.useMonoMeta,
    required this.toolRowUseMono,
    required this.syntax,
  });

  bool get isEditorial => style == AppVisualStyle.warmEditorial;
  bool get useEditorialUserTurns => isEditorial;
  bool get useBorderlessProcessSummary => isEditorial;
  bool get useHeaderlessCodeBlocks => isEditorial;
  bool get useMonochromePrimaryCta => isEditorial;

  factory AppSurfaceTokens.resolve({
    required AppVisualStyle style,
    required bool isDark,
    AccentThemeOption? accentOverride,
  }) {
    final inset = style == AppVisualStyle.studioShell;
    final radius = inset ? 16.0 : 0.0;
    final padding = inset ? 10.0 : 0.0;
    final gap = inset ? 10.0 : 0.0;

    final AppSurfaceTokens base;
    if (style == AppVisualStyle.warmEditorial) {
      if (isDark) {
        base = AppSurfaceTokens(
          style: style,
          useInsetCanvas: false,
          shellBg: const Color(0xFF221D18),
          railBg: const Color(0xFF221D18),
          canvasBg: const Color(0xFF1C1814),
          elevatedBg: const Color(0xFF2A241E),
          cardBg: const Color(0xFF2A241E),
          fillBg: const Color(0xFF342C24),
          hoverBg: const Color(0x0FF2E8DA),
          activeBg: const Color(0x1AF2E8DA),
          // Subtle warm-brown border retained for forms, menus, diff tables & dialogs
          hairline: const Color(0x1AE8D5BE),
          hairlineStrong: const Color(0x2EE8D5BE),
          structuralBorder: Colors.transparent,
          topRim: const Color(0x14FFF4E4),
          textPrimary: const Color(0xFFF2E8DA),
          textSecondary: const Color(0xFFC6B5A2),
          textTertiary: const Color(0xFFC0AE9A),
          codeBg: const Color(0xFF2A241E),
          userBubble: const Color(0xFF673D28),
          userBubbleText: const Color(0xFFFFEFDF),
          shadowColor: const Color(0x8A000000),
          editorialCtaBg: const Color(0xFFE0894F),
          editorialCtaFg: const Color(0xFF26170D),
          styleAccent: const Color(0xFFE0894F),
          linkColor: const Color(0xFFF2A875),
          onAccent: const Color(0xFF26170D),
          accentSoft: const Color(0xFF442D20),
          selectedBg: const Color(0xFF442D20),
          trackBg: const Color(0xFF43372C),
          successColor: const Color(0xFFD9C886),
          focusRingColor: const Color(0x59E0894F),
          focusRingSpread: 2.0,
          cardShadowColor: const Color(0x1F000000),
          cardShadowBlur: 22.0,
          cardShadowOffsetY: 6.0,
          radiusSm: 9.0,
          radiusMd: 12.0,
          radiusLg: 18.0,
          pillRadius: 999.0,
          progressBarRadius: 10.0,
          bubbleRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(5),
            bottomLeft: Radius.circular(18),
          ),
          showStructuralBorders: false,
          showSelectedAccentBar: false,
          showStepNumbers: false,
          avatarIsCircle: true,
          canvasRadius: radius,
          shellPadding: padding,
          paneGap: gap,
          sidebarWidth: 280.0,
          topbarHeight: 58.0,
          navItemHeight: 40.0,
          readingMaxWidth: 940.0,
          bodyFontSize: 15.5,
          bodyLineHeight: 1.80,
          metaFontSize: 12.5,
          threadGap: 17.0,
          useSerifHeadings: true,
          useMonoMeta: false,
          toolRowUseMono: false,
          syntax: const AppSyntaxPalette(
            key: Color(0xFFF0A16F),
            string: Color(0xFFDFC885),
            number: Color(0xFFE9A6A0),
            comment: Color(0xFFC6B5A2),
            plain: Color(0xFFF2E8DA),
          ),
        );
      } else {
        base = AppSurfaceTokens(
          style: style,
          useInsetCanvas: false,
          shellBg: const Color(0xFFEFE7DC),
          railBg: const Color(0xFFEFE7DC),
          canvasBg: const Color(0xFFF6F1EA),
          elevatedBg: const Color(0xFFFBF8F3),
          cardBg: const Color(0xFFFBF8F3),
          fillBg: const Color(0xFFEFE7DC),
          hoverBg: const Color(0x0D392B22),
          activeBg: const Color(0x16392B22),
          // Subtle warm-brown border retained for forms, menus, diff tables & dialogs
          hairline: const Color(0x17392B22),
          hairlineStrong: const Color(0x29392B22),
          structuralBorder: Colors.transparent,
          topRim: const Color(0xF2FFFFFF),
          textPrimary: const Color(0xFF392B22),
          textSecondary: const Color(0xFF6B584A),
          textTertiary: const Color(0xFF5E4D40),
          codeBg: const Color(0xFFEFE5D8),
          userBubble: const Color(0xFFB95025),
          userBubbleText: const Color(0xFFFFFFFF),
          shadowColor: const Color(0x185C3D23),
          editorialCtaBg: const Color(0xFFB95025),
          editorialCtaFg: const Color(0xFFFFFFFF),
          styleAccent: const Color(0xFFB95025),
          linkColor: const Color(0xFF8D3412),
          onAccent: const Color(0xFFFFFFFF),
          accentSoft: const Color(0xFFF0D9C8),
          selectedBg: const Color(0xFFF0D7C5),
          trackBg: const Color(0xFFE8DDCF),
          successColor: const Color(0xFF6B6428),
          focusRingColor: const Color(0x24C2582C),
          focusRingSpread: 3.0,
          cardShadowColor: const Color(0x0F5C3D23),
          cardShadowBlur: 18.0,
          cardShadowOffsetY: 4.0,
          radiusSm: 9.0,
          radiusMd: 12.0,
          radiusLg: 18.0,
          pillRadius: 999.0,
          progressBarRadius: 10.0,
          bubbleRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(5),
            bottomLeft: Radius.circular(18),
          ),
          showStructuralBorders: false,
          showSelectedAccentBar: false,
          showStepNumbers: false,
          avatarIsCircle: true,
          canvasRadius: radius,
          shellPadding: padding,
          paneGap: gap,
          sidebarWidth: 280.0,
          topbarHeight: 58.0,
          navItemHeight: 40.0,
          readingMaxWidth: 940.0,
          bodyFontSize: 15.5,
          bodyLineHeight: 1.80,
          metaFontSize: 12.5,
          threadGap: 17.0,
          useSerifHeadings: true,
          useMonoMeta: false,
          toolRowUseMono: false,
          syntax: const AppSyntaxPalette(
            key: Color(0xFFA33F20),
            string: Color(0xFF6E6020),
            number: Color(0xFF91445E),
            comment: Color(0xFF6B584A),
            plain: Color(0xFF392B22),
          ),
        );
      }
    } else if (isDark) {
      // Slate Dark (工具感)
      base = AppSurfaceTokens(
        style: style,
        useInsetCanvas: true,
        shellBg: const Color(0xFF141C27),
        railBg: const Color(0xFF141C27),
        canvasBg: const Color(0xFF0F1620),
        elevatedBg: const Color(0xFF1A2330),
        cardBg: const Color(0xFF1A2330),
        fillBg: const Color(0xFF202C3B),
        hoverBg: const Color(0x0EE6EDF6),
        activeBg: const Color(0x18E6EDF6),
        hairline: const Color(0xFF2B394B),
        hairlineStrong: const Color(0xFF3A4C63),
        structuralBorder: const Color(0xFF2B394B),
        topRim: const Color(0x17FFFFFF),
        textPrimary: const Color(0xFFE6EDF6),
        textSecondary: const Color(0xFFAAB8C9),
        textTertiary: const Color(0xFFA2B2C6),
        codeBg: const Color(0xFF121C29),
        userBubble: const Color(0xFF203653),
        userBubbleText: const Color(0xFFE6EDF6),
        shadowColor: const Color(0x8C000000),
        editorialCtaBg: const Color(0xFF4C8DFF),
        editorialCtaFg: const Color(0xFF071322),
        styleAccent: const Color(0xFF4C8DFF),
        linkColor: const Color(0xFF82B4FF),
        onAccent: const Color(0xFF071322),
        accentSoft: const Color(0xFF1D3454),
        selectedBg: const Color(0xFF1D3558),
        trackBg: const Color(0xFF304055),
        successColor: const Color(0xFF53CDBB),
        focusRingColor: const Color(0x2E4C8DFF),
        focusRingSpread: 3.0,
        cardShadowColor: Colors.transparent,
        cardShadowBlur: 0.0,
        cardShadowOffsetY: 0.0,
        radiusSm: 4.0,
        radiusMd: 6.0,
        radiusLg: 8.0,
        pillRadius: 6.0,
        progressBarRadius: 2.0,
        bubbleRadius: BorderRadius.circular(6),
        showStructuralBorders: true,
        showSelectedAccentBar: true,
        showStepNumbers: true,
        avatarIsCircle: false,
        canvasRadius: radius,
        shellPadding: padding,
        paneGap: gap,
        sidebarWidth: 264.0,
        topbarHeight: 50.0,
        navItemHeight: 34.0,
        readingMaxWidth: 960.0,
        bodyFontSize: 14.0,
        bodyLineHeight: 1.65,
        metaFontSize: 11.5,
        threadGap: 16.0,
        useSerifHeadings: false,
        useMonoMeta: true,
        toolRowUseMono: true,
        syntax: const AppSyntaxPalette(
          key: Color(0xFF79B8FF),
          string: Color(0xFF60D0C5),
          number: Color(0xFFB4A9FF),
          comment: Color(0xFFA0AEC0),
          plain: Color(0xFFE6EDF6),
        ),
      );
    } else {
      // Slate Light (工具感)
      base = AppSurfaceTokens(
        style: style,
        useInsetCanvas: true,
        shellBg: const Color(0xFFEEF2F7),
        railBg: const Color(0xFFEEF2F7),
        canvasBg: const Color(0xFFF7F9FC),
        elevatedBg: const Color(0xFFFFFFFF),
        cardBg: const Color(0xFFFFFFFF),
        fillBg: const Color(0xFFF0F4F9),
        hoverBg: const Color(0x0C17212F),
        activeBg: const Color(0x1417212F),
        hairline: const Color(0xFFD5DEE9),
        hairlineStrong: const Color(0xFFBAC7D8),
        structuralBorder: const Color(0xFFD5DEE9),
        topRim: const Color(0xE6FFFFFF),
        textPrimary: const Color(0xFF17212F),
        textSecondary: const Color(0xFF4B596C),
        textTertiary: const Color(0xFF47566B),
        codeBg: const Color(0xFFF2F6FB),
        userBubble: const Color(0xFFE6EEFA),
        userBubbleText: const Color(0xFF17212F),
        shadowColor: const Color(0x1A0F172A),
        editorialCtaBg: const Color(0xFF2F6FEB),
        editorialCtaFg: const Color(0xFFFFFFFF),
        styleAccent: const Color(0xFF2F6FEB),
        linkColor: const Color(0xFF1A4FBD),
        onAccent: const Color(0xFFFFFFFF),
        accentSoft: const Color(0xFFDEE9FC),
        selectedBg: const Color(0xFFDCE7FC),
        trackBg: const Color(0xFFDFE6F0),
        successColor: const Color(0xFF087C70),
        focusRingColor: const Color(0x292F6FEB),
        focusRingSpread: 3.0,
        cardShadowColor: Colors.transparent,
        cardShadowBlur: 0.0,
        cardShadowOffsetY: 0.0,
        radiusSm: 4.0,
        radiusMd: 6.0,
        radiusLg: 8.0,
        pillRadius: 6.0,
        progressBarRadius: 2.0,
        bubbleRadius: BorderRadius.circular(6),
        showStructuralBorders: true,
        showSelectedAccentBar: true,
        showStepNumbers: true,
        avatarIsCircle: false,
        canvasRadius: radius,
        shellPadding: padding,
        paneGap: gap,
        sidebarWidth: 264.0,
        topbarHeight: 50.0,
        navItemHeight: 34.0,
        readingMaxWidth: 960.0,
        bodyFontSize: 14.0,
        bodyLineHeight: 1.65,
        metaFontSize: 11.5,
        threadGap: 16.0,
        useSerifHeadings: false,
        useMonoMeta: true,
        toolRowUseMono: true,
        syntax: const AppSyntaxPalette(
          key: Color(0xFF0B61B5),
          string: Color(0xFF066D67),
          number: Color(0xFF5B4BC4),
          comment: Color(0xFF526176),
          plain: Color(0xFF17212F),
        ),
      );
    }

    if (accentOverride == null || accentOverride.isAuto) {
      return base;
    }

    // Harmonize semantic accent-derived tokens when user explicitly overrides the accent color.
    final accent = accentOverride.primaryFor(isDark);
    final onAcc = accentOverride.onPrimaryFor(isDark);
    final link = isDark ? accentOverride.secondaryFor(true) : accentOverride.lightSecondary;
    final soft = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.13 : 0.08),
      base.cardBg,
    );
    final selected = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.14 : 0.09),
      base.railBg,
    );
    final focusRing = accent.withValues(alpha: isDark ? 0.26 : 0.16);
    final overriddenWarmBubble = style == AppVisualStyle.warmEditorial
        ? (isDark
            ? Color.alphaBlend(accent.withValues(alpha: 0.40), base.canvasBg)
            : accent)
        : Color.alphaBlend(accent.withValues(alpha: isDark ? 0.18 : 0.11), base.canvasBg);
    final overriddenBubbleText = style == AppVisualStyle.warmEditorial
        ? (isDark ? const Color(0xFFFFF5EB) : onAcc)
        : base.textPrimary;

    return base.copyWith(
      styleAccent: accent,
      linkColor: link,
      onAccent: onAcc,
      editorialCtaBg: accent,
      editorialCtaFg: onAcc,
      accentSoft: soft,
      selectedBg: selected,
      focusRingColor: focusRing,
      userBubble: overriddenWarmBubble,
      userBubbleText: overriddenBubbleText,
    );
  }

  List<BoxShadow> get cardShadows {
    if (cardShadowColor.a <= 0 || cardShadowBlur <= 0) return const [];
    return [
      BoxShadow(
        color: cardShadowColor,
        blurRadius: cardShadowBlur,
        offset: Offset(0, cardShadowOffsetY),
      ),
    ];
  }

  /// Resolves a heading [TextStyle] using the active theme's heading typography
  /// (serif under Warm when using default typography, geometric sans under Slate).
  TextStyle headingStyle(TextStyle base, ThemeData theme) {
    if (!useSerifHeadings) return base;
    final headingTheme = theme.textTheme.headlineSmall;
    return base.copyWith(
      fontFamily: headingTheme?.fontFamily,
      fontFamilyFallback: headingTheme?.fontFamilyFallback,
    );
  }

  /// Resolves metadata / badge / timestamp [TextStyle]:
  /// monospace with tabular numerals under Slate, humanist sans under Warm.
  TextStyle metaStyle({
    double? fontSize,
    Color? color,
    FontWeight? fontWeight,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontSize: fontSize ?? metaFontSize,
      color: color ?? textSecondary,
      fontWeight: fontWeight,
      height: height,
      letterSpacing: letterSpacing,
      fontFamily: useMonoMeta ? AppFonts.codeFontFamily : null,
      fontFamilyFallback: useMonoMeta ? AppFonts.codeFallbacks : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  List<BoxShadow> get focusRingShadows => [
        BoxShadow(
          color: focusRingColor,
          blurRadius: 0,
          spreadRadius: focusRingSpread,
        ),
      ];

  List<BoxShadow> get canvasShadows {
    if (!useInsetCanvas) return const [];
    return [
      BoxShadow(
        color: shadowColor,
        blurRadius: 24,
        spreadRadius: -10,
        offset: const Offset(0, 10),
      ),
    ];
  }

  List<BoxShadow> get composerShadows {
    if (cardShadowColor.a > 0 && cardShadowBlur > 0) {
      return cardShadows;
    }
    return [
      BoxShadow(
        color: shadowColor.withValues(alpha: shadowColor.a * 0.65),
        blurRadius: 22,
        spreadRadius: -8,
        offset: const Offset(0, 8),
      ),
    ];
  }

  @override
  AppSurfaceTokens copyWith({
    AppVisualStyle? style,
    bool? useInsetCanvas,
    Color? shellBg,
    Color? railBg,
    Color? canvasBg,
    Color? elevatedBg,
    Color? cardBg,
    Color? fillBg,
    Color? hoverBg,
    Color? activeBg,
    Color? hairline,
    Color? hairlineStrong,
    Color? structuralBorder,
    Color? topRim,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? codeBg,
    Color? userBubble,
    Color? userBubbleText,
    Color? shadowColor,
    Color? editorialCtaBg,
    Color? editorialCtaFg,
    Color? styleAccent,
    Color? linkColor,
    Color? onAccent,
    Color? accentSoft,
    Color? selectedBg,
    Color? trackBg,
    Color? successColor,
    Color? focusRingColor,
    double? focusRingSpread,
    Color? cardShadowColor,
    double? cardShadowBlur,
    double? cardShadowOffsetY,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? pillRadius,
    double? progressBarRadius,
    BorderRadius? bubbleRadius,
    bool? showStructuralBorders,
    bool? showSelectedAccentBar,
    bool? showStepNumbers,
    bool? avatarIsCircle,
    double? canvasRadius,
    double? shellPadding,
    double? paneGap,
    double? sidebarWidth,
    double? topbarHeight,
    double? navItemHeight,
    double? readingMaxWidth,
    double? bodyFontSize,
    double? bodyLineHeight,
    double? metaFontSize,
    double? threadGap,
    bool? useSerifHeadings,
    bool? useMonoMeta,
    bool? toolRowUseMono,
    AppSyntaxPalette? syntax,
  }) {
    return AppSurfaceTokens(
      style: style ?? this.style,
      useInsetCanvas: useInsetCanvas ?? this.useInsetCanvas,
      shellBg: shellBg ?? this.shellBg,
      railBg: railBg ?? this.railBg,
      canvasBg: canvasBg ?? this.canvasBg,
      elevatedBg: elevatedBg ?? this.elevatedBg,
      cardBg: cardBg ?? this.cardBg,
      fillBg: fillBg ?? this.fillBg,
      hoverBg: hoverBg ?? this.hoverBg,
      activeBg: activeBg ?? this.activeBg,
      hairline: hairline ?? this.hairline,
      hairlineStrong: hairlineStrong ?? this.hairlineStrong,
      structuralBorder: structuralBorder ?? this.structuralBorder,
      topRim: topRim ?? this.topRim,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      codeBg: codeBg ?? this.codeBg,
      userBubble: userBubble ?? this.userBubble,
      userBubbleText: userBubbleText ?? this.userBubbleText,
      shadowColor: shadowColor ?? this.shadowColor,
      editorialCtaBg: editorialCtaBg ?? this.editorialCtaBg,
      editorialCtaFg: editorialCtaFg ?? this.editorialCtaFg,
      styleAccent: styleAccent ?? this.styleAccent,
      linkColor: linkColor ?? this.linkColor,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      selectedBg: selectedBg ?? this.selectedBg,
      trackBg: trackBg ?? this.trackBg,
      successColor: successColor ?? this.successColor,
      focusRingColor: focusRingColor ?? this.focusRingColor,
      focusRingSpread: focusRingSpread ?? this.focusRingSpread,
      cardShadowColor: cardShadowColor ?? this.cardShadowColor,
      cardShadowBlur: cardShadowBlur ?? this.cardShadowBlur,
      cardShadowOffsetY: cardShadowOffsetY ?? this.cardShadowOffsetY,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      pillRadius: pillRadius ?? this.pillRadius,
      progressBarRadius: progressBarRadius ?? this.progressBarRadius,
      bubbleRadius: bubbleRadius ?? this.bubbleRadius,
      showStructuralBorders: showStructuralBorders ?? this.showStructuralBorders,
      showSelectedAccentBar: showSelectedAccentBar ?? this.showSelectedAccentBar,
      showStepNumbers: showStepNumbers ?? this.showStepNumbers,
      avatarIsCircle: avatarIsCircle ?? this.avatarIsCircle,
      canvasRadius: canvasRadius ?? this.canvasRadius,
      shellPadding: shellPadding ?? this.shellPadding,
      paneGap: paneGap ?? this.paneGap,
      sidebarWidth: sidebarWidth ?? this.sidebarWidth,
      topbarHeight: topbarHeight ?? this.topbarHeight,
      navItemHeight: navItemHeight ?? this.navItemHeight,
      readingMaxWidth: readingMaxWidth ?? this.readingMaxWidth,
      bodyFontSize: bodyFontSize ?? this.bodyFontSize,
      bodyLineHeight: bodyLineHeight ?? this.bodyLineHeight,
      metaFontSize: metaFontSize ?? this.metaFontSize,
      threadGap: threadGap ?? this.threadGap,
      useSerifHeadings: useSerifHeadings ?? this.useSerifHeadings,
      useMonoMeta: useMonoMeta ?? this.useMonoMeta,
      toolRowUseMono: toolRowUseMono ?? this.toolRowUseMono,
      syntax: syntax ?? this.syntax,
    );
  }

  @override
  AppSurfaceTokens lerp(ThemeExtension<AppSurfaceTokens>? other, double t) {
    if (other is! AppSurfaceTokens) return this;
    return AppSurfaceTokens(
      style: t < 0.5 ? style : other.style,
      useInsetCanvas: t < 0.5 ? useInsetCanvas : other.useInsetCanvas,
      shellBg: Color.lerp(shellBg, other.shellBg, t)!,
      railBg: Color.lerp(railBg, other.railBg, t)!,
      canvasBg: Color.lerp(canvasBg, other.canvasBg, t)!,
      elevatedBg: Color.lerp(elevatedBg, other.elevatedBg, t)!,
      cardBg: Color.lerp(cardBg, other.cardBg, t)!,
      fillBg: Color.lerp(fillBg, other.fillBg, t)!,
      hoverBg: Color.lerp(hoverBg, other.hoverBg, t)!,
      activeBg: Color.lerp(activeBg, other.activeBg, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      hairlineStrong: Color.lerp(hairlineStrong, other.hairlineStrong, t)!,
      structuralBorder: Color.lerp(structuralBorder, other.structuralBorder, t)!,
      topRim: Color.lerp(topRim, other.topRim, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      codeBg: Color.lerp(codeBg, other.codeBg, t)!,
      userBubble: Color.lerp(userBubble, other.userBubble, t)!,
      userBubbleText: Color.lerp(userBubbleText, other.userBubbleText, t)!,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t)!,
      editorialCtaBg: Color.lerp(editorialCtaBg, other.editorialCtaBg, t)!,
      editorialCtaFg: Color.lerp(editorialCtaFg, other.editorialCtaFg, t)!,
      styleAccent: Color.lerp(styleAccent, other.styleAccent, t)!,
      linkColor: Color.lerp(linkColor, other.linkColor, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      selectedBg: Color.lerp(selectedBg, other.selectedBg, t)!,
      trackBg: Color.lerp(trackBg, other.trackBg, t)!,
      successColor: Color.lerp(successColor, other.successColor, t)!,
      focusRingColor: Color.lerp(focusRingColor, other.focusRingColor, t)!,
      focusRingSpread:
          lerpDouble(focusRingSpread, other.focusRingSpread, t) ?? other.focusRingSpread,
      cardShadowColor: Color.lerp(cardShadowColor, other.cardShadowColor, t)!,
      cardShadowBlur:
          lerpDouble(cardShadowBlur, other.cardShadowBlur, t) ?? other.cardShadowBlur,
      cardShadowOffsetY:
          lerpDouble(cardShadowOffsetY, other.cardShadowOffsetY, t) ?? other.cardShadowOffsetY,
      radiusSm: lerpDouble(radiusSm, other.radiusSm, t) ?? other.radiusSm,
      radiusMd: lerpDouble(radiusMd, other.radiusMd, t) ?? other.radiusMd,
      radiusLg: lerpDouble(radiusLg, other.radiusLg, t) ?? other.radiusLg,
      pillRadius: lerpDouble(pillRadius, other.pillRadius, t) ?? other.pillRadius,
      progressBarRadius:
          lerpDouble(progressBarRadius, other.progressBarRadius, t) ?? other.progressBarRadius,
      bubbleRadius: BorderRadius.lerp(bubbleRadius, other.bubbleRadius, t) ?? other.bubbleRadius,
      showStructuralBorders: t < 0.5 ? showStructuralBorders : other.showStructuralBorders,
      showSelectedAccentBar: t < 0.5 ? showSelectedAccentBar : other.showSelectedAccentBar,
      showStepNumbers: t < 0.5 ? showStepNumbers : other.showStepNumbers,
      avatarIsCircle: t < 0.5 ? avatarIsCircle : other.avatarIsCircle,
      canvasRadius: lerpDouble(canvasRadius, other.canvasRadius, t) ?? other.canvasRadius,
      shellPadding: lerpDouble(shellPadding, other.shellPadding, t) ?? other.shellPadding,
      paneGap: lerpDouble(paneGap, other.paneGap, t) ?? other.paneGap,
      sidebarWidth: lerpDouble(sidebarWidth, other.sidebarWidth, t) ?? other.sidebarWidth,
      topbarHeight: lerpDouble(topbarHeight, other.topbarHeight, t) ?? other.topbarHeight,
      navItemHeight: lerpDouble(navItemHeight, other.navItemHeight, t) ?? other.navItemHeight,
      readingMaxWidth:
          lerpDouble(readingMaxWidth, other.readingMaxWidth, t) ?? other.readingMaxWidth,
      bodyFontSize: lerpDouble(bodyFontSize, other.bodyFontSize, t) ?? other.bodyFontSize,
      bodyLineHeight:
          lerpDouble(bodyLineHeight, other.bodyLineHeight, t) ?? other.bodyLineHeight,
      metaFontSize: lerpDouble(metaFontSize, other.metaFontSize, t) ?? other.metaFontSize,
      threadGap: lerpDouble(threadGap, other.threadGap, t) ?? other.threadGap,
      useSerifHeadings: t < 0.5 ? useSerifHeadings : other.useSerifHeadings,
      useMonoMeta: t < 0.5 ? useMonoMeta : other.useMonoMeta,
      toolRowUseMono: t < 0.5 ? toolRowUseMono : other.toolRowUseMono,
      syntax: AppSyntaxPalette.lerp(syntax, other.syntax, t),
    );
  }
}

extension AppSurfaceTokensContext on BuildContext {
  AppSurfaceTokens get surfaces {
    final ext = Theme.of(this).extension<AppSurfaceTokens>();
    if (ext != null) return ext;
    final isDark = Theme.of(this).brightness == Brightness.dark;
    return AppSurfaceTokens.resolve(
      style: AppVisualStyle.studioShell,
      isDark: isDark,
    );
  }
}
