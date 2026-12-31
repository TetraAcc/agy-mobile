import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/composer_prefs.dart';
import '../../core/config/widget_prefs.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/l10n/locale_provider.dart';
import '../../core/platform/android_native_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/theme/font_loader_service.dart';
import '../../core/theme/motion_tokens.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/sliding_segmented_pill.dart';

/// Standalone General & Appearance settings section.
/// Owns Android widget preview font preloading and battery optimization check state,
/// reading theme, locale, composer, and widget preferences directly from Riverpod.
class SettingsAppearanceSection extends ConsumerStatefulWidget {
  final bool isDark;
  final Color primary;
  final String currentUrl;

  const SettingsAppearanceSection({
    super.key,
    required this.isDark,
    required this.primary,
    required this.currentUrl,
  });

  static String localizedAccentName(AppLocalizations l10n, AccentThemeOption opt) {
    final langCode = l10n.localeName;
    final isJa = langCode.startsWith('ja');
    final isEn = langCode.startsWith('en');
    return switch (opt.id) {
      'auto' => isJa ? '既定' : (isEn ? 'Auto' : '默认'),
      'emerald' => isJa ? '竹青' : (isEn ? 'Sage' : '竹青'),
      'terracotta' => isJa ? '赤陶' : (isEn ? 'Clay' : '赤陶'),
      'teal' => isJa ? '天青' : (isEn ? 'Cobalt' : '天青'),
      'graphite' => isJa ? '墨灰' : (isEn ? 'Ink' : '墨灰'),
      _ => opt.name,
    };
  }


  @override
  ConsumerState<SettingsAppearanceSection> createState() =>
      _SettingsAppearanceSectionState();
}

class _SettingsAppearanceSectionState
    extends ConsumerState<SettingsAppearanceSection> {
  bool? _ignoringBatteryOpt;

  @override
  void initState() {
    super.initState();
    if (AndroidNativeBridge.isAndroidNative) {
      unawaited(_preloadWidgetFonts());
    }
  }

  Future<void> _preloadWidgetFonts() async {
    final loadedAny = await WidgetFontPreviewLoader.ensureAllLoaded();
    final ignoring = await AndroidNativeBridge.isIgnoringBatteryOptimizations();
    if (!mounted) return;
    if (loadedAny || _ignoringBatteryOpt != ignoring) {
      setState(() => _ignoringBatteryOpt = ignoring);
    }
  }


  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = widget.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAppearanceSection(isDark, primary),
        const SizedBox(height: 18),
        Divider(color: context.surfaces.hairline, height: 1),
        const SizedBox(height: 14),
        _buildInputSection(isDark, primary),
      ],
    );
  }

  Widget _buildAppearanceSection(bool isDark, Color primary) {
    final l10n = context.l10n;
    final appLang = ref.watch(localeProvider);
    final themeState = ref.watch(themeProvider);
    final themeNotifier = ref.read(themeProvider.notifier);
    final tokens = context.surfaces;
    final langCode = Localizations.localeOf(context).languageCode;
    final styleTitle = switch (langCode) {
      'ja' => 'ビジュアルスタイル',
      'en' => 'Visual Style',
      _ => '视觉风格',
    };
    final studioLabel = switch (langCode) {
      'ja' => 'スレート',
      'en' => 'Slate',
      _ => '石板',
    };
    final warmLabel = switch (langCode) {
      'ja' => 'ウォーム',
      'en' => 'Warm',
      _ => '暖炭',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tokens.hairline, width: 0.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSegmented(
                title: l10n.settingsLanguageTitle,
                options: [
                  (id: AppLanguageOption.system.name, label: l10n.langFollowSystem),
                  (id: AppLanguageOption.zh.name, label: l10n.langZh),
                  (id: AppLanguageOption.ja.name, label: l10n.langJa),
                  (id: AppLanguageOption.en.name, label: l10n.langEn),
                ],
                selectedId: appLang.name,
                onSelected: (id) {
                  final next = AppLanguageOption.fromStorage(id);
                  unawaited(ref.read(localeProvider.notifier).setLanguage(next));
                },
                isDark: isDark,
                primary: primary,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Divider(color: tokens.hairline, height: 1),
              ),
              _buildSegmented(
                title: l10n.settingsThemeTitle,
                options: [
                  (id: 'system', label: l10n.settingsThemeSystem),
                  (id: 'light', label: l10n.settingsThemeLight),
                  (id: 'dark', label: l10n.settingsThemeDark),
                ],
                selectedId: themeState.themeMode.name,
                onSelected: (id) {
                  final mode = switch (id) {
                    'light' => ThemeMode.light,
                    'dark' => ThemeMode.dark,
                    _ => ThemeMode.system,
                  };
                  themeNotifier.setThemeMode(mode);
                },
                isDark: isDark,
                primary: primary,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Divider(color: tokens.hairline, height: 1),
              ),
              _buildSegmented(
                title: styleTitle,
                options: [
                  (id: AppVisualStyle.studioShell.name, label: studioLabel),
                  (id: AppVisualStyle.warmEditorial.name, label: warmLabel),
                ],
                selectedId: themeState.visualStyle.name,
                onSelected: (id) {
                  final nextStyle = id == AppVisualStyle.warmEditorial.name
                      ? AppVisualStyle.warmEditorial
                      : AppVisualStyle.studioShell;
                  unawaited(themeNotifier.setVisualStyle(nextStyle));
                },
                isDark: isDark,
                primary: primary,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Divider(color: tokens.hairline, height: 1),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.settingsSplashAnimTitle,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: themeState.splashAnimationEnabled,
                    activeTrackColor: primary,
                    activeThumbColor: AppColors.accentForeground(isDark, primary),
                    onChanged: themeNotifier.setSplashAnimationEnabled,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                l10n.settingsAccentLabel,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                SettingsAppearanceSection.localizedAccentName(l10n, themeState.accent),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: primary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: AppColors.accentThemes.map((opt) {
            final isSelected = opt.id == themeState.accent.id;
            final swatch = opt.isAuto
                ? AppColors.defaultAccentForStyle(themeState.visualStyle).previewFor(isDark)
                : opt.previewFor(isDark);
            final label = SettingsAppearanceSection.localizedAccentName(l10n, opt);
            return InkWell(
              key: ValueKey('settings_accent_${opt.id}'),
              onTap: () => themeNotifier.setAccentTheme(opt),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: MotionTokens.fast,
                curve: MotionTokens.curveQuick,
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected
                      ? swatch.withValues(alpha: isDark ? 0.16 : 0.12)
                      : tokens.cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? swatch.withValues(alpha: isDark ? 0.65 : 0.55)
                        : tokens.hairline,
                    width: isSelected ? 1.2 : 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: swatch,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: isSelected ? tokens.textPrimary : tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        Builder(
          builder: (ctx) {
            final langCode = Localizations.localeOf(ctx).languageCode;
            // Unify font mode + font catalog across ZH and EN so switching UI language
            // never hides CJK reading fonts or changes the available font list.
            final primaryOptions = langCode == 'ja'
                ? AppFonts.primaryOptionsForLocale('ja')
                : AppFonts.cjkOptions;
            final effectivePrimaryId = primaryOptions.any((o) => o.id == themeState.cjkFont.id)
                ? themeState.cjkFont.id
                : AppFonts.system.id;
            final effectiveLatinId =
                AppFonts.latinOptions.any((o) => o.id == themeState.latinFont.id)
                    ? themeState.latinFont.id
                    : AppFonts.inter.id;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSegmented(
                  title: l10n.settingsFontModeTitle,
                  options: [
                    (id: 'unified', label: l10n.settingsFontModeUnified),
                    (id: 'mix', label: l10n.settingsFontModeMix),
                  ],
                  selectedId: themeState.fontMode.name,
                  onSelected: (id) {
                    final nextMode =
                        id == FontPairMode.mix.name ? FontPairMode.mix : FontPairMode.unified;
                    unawaited(themeNotifier.setFontMode(nextMode, baseUrl: widget.currentUrl));
                  },
                  isDark: isDark,
                  primary: primary,
                ),
                const SizedBox(height: 14),
                Text(
                  themeState.fontMode == FontPairMode.unified
                      ? l10n.settingsFontGlobalLabel
                      : l10n.settingsFontPrimaryLabel,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
                ),
                const SizedBox(height: 8),
                _buildFontGrid(
                  context: ctx,
                  options: primaryOptions,
                  selectedId: effectivePrimaryId,
                  loadingFontId: themeState.loadingFontId,
                  isDark: isDark,
                  primary: primary,
                  onSelect: (opt) => themeNotifier.setCjkFont(opt, baseUrl: widget.currentUrl),
                ),
                if (themeState.fontMode == FontPairMode.mix) ...[
                  const SizedBox(height: 16),
                  Text(
                    l10n.settingsFontLatinLabel,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
                  ),
                  const SizedBox(height: 8),
                  _buildFontGrid(
                    context: ctx,
                    options: AppFonts.latinOptions,
                    selectedId: effectiveLatinId,
                    loadingFontId: themeState.loadingFontId,
                    isDark: isDark,
                    primary: primary,
                    onSelect: (opt) => themeNotifier.setLatinFont(opt, baseUrl: widget.currentUrl),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        Row(
          children: [
            Flexible(
              child: Text(
                l10n.settingsFontScaleLabel,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.16 : 0.10),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${(themeState.fontScale * 100).round()}%',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: primary),
              ),
            ),
            const Spacer(),
            if ((themeState.fontScale - ThemeState.defaultFontScale).abs() > 0.001)
              TextButton(
                onPressed: () => themeNotifier.resetFontScale(),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(l10n.settingsRestoreDefault, style: const TextStyle(fontSize: 11.5)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            IconButton(
              tooltip: l10n.settingsFontDecreaseTooltip,
              icon: const Icon(Icons.text_decrease_rounded, size: 18),
              visualDensity: VisualDensity.compact,
              onPressed: themeState.fontScale <= ThemeState.minFontScale + 0.001
                  ? null
                  : () => themeNotifier.stepFontScale(-ThemeState.fontScaleStep),
            ),
            Expanded(
              child: Slider(
                value: themeState.fontScale.clamp(ThemeState.minFontScale, ThemeState.maxFontScale),
                min: ThemeState.minFontScale,
                max: ThemeState.maxFontScale,
                divisions: 16,
                label: '${(themeState.fontScale * 100).round()}%',
                onChanged: (val) => themeNotifier.setFontScale(val),
              ),
            ),
            IconButton(
              tooltip: l10n.settingsFontIncreaseTooltip,
              icon: const Icon(Icons.text_increase_rounded, size: 18),
              visualDensity: VisualDensity.compact,
              onPressed: themeState.fontScale >= ThemeState.maxFontScale - 0.001
                  ? null
                  : () => themeNotifier.stepFontScale(ThemeState.fontScaleStep),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            (label: context.l10n.settingsScaleCompact, scale: 0.85),
            (label: context.l10n.settingsScaleStandard, scale: 1.00),
            (label: context.l10n.settingsScaleComfort, scale: 1.15),
            (label: context.l10n.settingsScaleLarge, scale: 1.30),
          ].map((preset) {
            final selected = (themeState.fontScale - preset.scale).abs() < 0.015;
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => themeNotifier.setFontScale(preset.scale),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: selected
                      ? primary.withValues(alpha: isDark ? 0.16 : 0.10)
                      : tokens.cardBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected
                        ? primary.withValues(alpha: 0.7)
                        : tokens.hairline,
                    width: selected ? 1.1 : 0.8,
                  ),
                ),
                child: Text(
                  preset.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? primary : (isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        if (kIsWeb) ...[
          const SizedBox(height: 8),
          Text(
            context.l10n.settingsWebZoomHint,
            style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45),
          ),
        ],
        if (AndroidNativeBridge.isAndroidNative) ...[
          const SizedBox(height: 18),
          Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
          const SizedBox(height: 14),
          _buildAndroidWidgetSection(context, isDark, primary),
        ],
      ],
    );
  }

  Widget _buildAndroidWidgetSection(
    BuildContext context,
    bool isDark,
    Color primary,
  ) {
    final widgetPrefs = ref.watch(widgetPrefsProvider);
    final widgetCtrl = ref.read(widgetPrefsProvider.notifier);
    final tokens = context.surfaces;
    final textPrimary = tokens.textPrimary;
    final textSecondary = tokens.textTertiary;
    final cardBg = tokens.cardBg;
    final borderColor = tokens.hairline;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                context.l10n.settingsAndroidWidgetTitle,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: primary,
                ),
              ),
            ),
            if (AndroidNativeBridge.isAndroidNative)
              TextButton.icon(
                onPressed: () async {
                  await AndroidNativeBridge.requestWidgetRefresh();
                  if (!context.mounted) return;
                  AppTopToast.show(
                    context,
                    context.l10n.settingsWidgetRefreshedToast,
                    duration: const Duration(milliseconds: 1600),
                  );
                },
                icon: const Icon(Icons.refresh_rounded, size: 15),
                label: Text(context.l10n.settingsWidgetRefreshBtn, style: const TextStyle(fontSize: 11.5)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          context.l10n.settingsWidgetClockFont,
          style: TextStyle(fontSize: 11.5, color: textSecondary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: WidgetClockFont.values.map((fontOpt) {
            final selected = widgetPrefs.clockFont == fontOpt;
            final loaded = WidgetFontPreviewLoader.isLoaded(fontOpt);
            final labelColor = selected ? primary : textPrimary;
            final isPixel = fontOpt == WidgetClockFont.pixel;
            final isFollowTheme = fontOpt == WidgetClockFont.followTheme;
            final lang = Localizations.localeOf(context).languageCode;
            final followLabel = switch (lang) {
              'zh' => '跟随主题',
              'ja' => 'テーマ連動',
              _ => 'Follow theme',
            };
            final chipLabel = isFollowTheme
                ? Text(
                    '$followLabel 15:48',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontFamily: tokens.useSerifHeadings
                          ? (WidgetFontPreviewLoader.isLoaded(WidgetClockFont.dmserif)
                              ? WidgetClockFont.dmserif.previewFontFamily
                              : null)
                          : (WidgetFontPreviewLoader.isLoaded(WidgetClockFont.space)
                              ? WidgetClockFont.space.previewFontFamily
                              : null),
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: labelColor.withValues(alpha: 0.92),
                    ),
                  )
                : Text(
                    '15:48',
                    style: TextStyle(
                      fontSize: 16,
                      fontFamily: loaded
                          ? fontOpt.previewFontFamily
                          : (isPixel ? AppFonts.pixel.fontFamily : null),
                      fontFamilyFallback: !loaded && isPixel ? AppFonts.pixel.fallbacks : null,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: labelColor.withValues(alpha: 0.92),
                    ),
                  );
            return ChoiceChip(
              label: chipLabel,
              selected: selected,
              selectedColor: primary.withValues(alpha: isDark ? 0.20 : 0.12),
              backgroundColor: cardBg,
              side: BorderSide(
                color: selected ? primary.withValues(alpha: 0.7) : borderColor,
              ),
              onSelected: (_) => widgetCtrl.setClockFont(fontOpt),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        Text(
          context.l10n.settingsWidgetPinnedCount(widgetPrefs.pinnedSessions.length, WidgetPrefsState.maxPinnedSessions),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        if (widgetPrefs.pinnedSessions.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              context.l10n.settingsWidgetEmpty,
              style: TextStyle(fontSize: 11.5, color: textSecondary, height: 1.4),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                for (int i = 0; i < widgetPrefs.pinnedSessions.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: borderColor),
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    title: Text(
                      widgetPrefs.pinnedSessions[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      widgetPrefs.pinnedSessions[i].nodeName.isNotEmpty
                          ? widgetPrefs.pinnedSessions[i].nodeName
                          : widgetPrefs.pinnedSessions[i].nodeId,
                      style: TextStyle(fontSize: 11, color: textSecondary),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: context.l10n.settingsMoveUpTip,
                          icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: i == 0 ? null : () => widgetCtrl.movePin(i, i - 1),
                        ),
                        IconButton(
                          tooltip: context.l10n.settingsMoveDownTip,
                          icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: i == widgetPrefs.pinnedSessions.length - 1
                              ? null
                              : () => widgetCtrl.movePin(i, i + 1),
                        ),
                        IconButton(
                          tooltip: context.l10n.settingsUnpinTip,
                          icon: const Icon(Icons.close_rounded, size: 16, color: Colors.redAccent),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => widgetCtrl.removePin(
                            widgetPrefs.pinnedSessions[i].nodeId,
                            widgetPrefs.pinnedSessions[i].sessionId,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (AndroidNativeBridge.isAndroidNative) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.settingsBatteryOptTitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () async {
                    await AndroidNativeBridge.openBatteryOptimizationSettings();
                    await Future<void>.delayed(const Duration(milliseconds: 500));
                    final ignoring = await AndroidNativeBridge.isIgnoringBatteryOptimizations();
                    if (mounted) setState(() => _ignoringBatteryOpt = ignoring);
                  },
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  child: Text(
                    _ignoringBatteryOpt == true ? context.l10n.settingsBatteryAllowed : context.l10n.settingsBatteryGoSet,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _localizedFontName(AppLocalizations l10n, AppFontOption opt) {
    return switch (opt.id) {
      'system' => l10n.fontNameSystem,
      'wenkai' => l10n.fontNameWenkai,
      'pixel' || 'latin_pixel' => l10n.fontNamePixel,
      'serif' => l10n.fontNameSerif,
      'biz_udp_gothic' => l10n.fontNameBizUdpGothic,
      'shippori_mincho' => l10n.fontNameShipporiMincho,
      'inter' => l10n.fontNameInter,
      'mono' => l10n.fontNameMono,
      'latin_system' => l10n.fontNameLatinSystem,
      _ => opt.name,
    };
  }


  Widget _buildFontGrid({
    required BuildContext context,
    required List<AppFontOption> options,
    required String selectedId,
    required String? loadingFontId,
    required bool isDark,
    required Color primary,
    required Future<bool> Function(AppFontOption option) onSelect,
  }) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final maxWidth = constraints.maxWidth.isFinite ? constraints.maxWidth : 440.0;
        final itemWidth = ((maxWidth - spacing) / 2).floorToDouble();
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: options.map((opt) {
            final isSelected = selectedId == opt.id;
            final isLoading = loadingFontId == opt.id;
            final fontLabel = _localizedFontName(l10n, opt);
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: loadingFontId != null
                  ? null
                  : () async {
                      final ok = await onSelect(opt);
                      if (!ok && context.mounted) {
                        final msg = switch (FontLoaderService.lastFailure) {
                          FontLoadFailure.networkError => l10n.settingsFontLoadNetworkError(fontLabel),
                          FontLoadFailure.serverUnavailable => l10n.settingsFontLoadServerUnavailable(fontLabel),
                          _ => l10n.settingsFontLoadFailed(fontLabel),
                        };
                        AppTopToast.show(
                          context,
                          msg,
                          isError: true,
                          duration: const Duration(seconds: 3),
                        );
                      }
                    },
              child: Container(
                width: itemWidth > 0 ? itemWidth : null,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? primary.withValues(alpha: isDark ? 0.14 : 0.08)
                      : context.surfaces.cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? primary.withValues(alpha: 0.7)
                        : context.surfaces.hairline,
                    width: isSelected ? 1.2 : 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        fontLabel,
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: opt.fontFamily,
                          fontFamilyFallback: opt.fallbacks,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: isSelected
                              ? primary
                              : (context.surfaces.textPrimary),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isLoading)
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: primary),
                      )
                    else if (isSelected)
                      Icon(Icons.check_rounded, size: 15, color: primary),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }


  Widget _buildInputSection(bool isDark, Color primary) {
    final prefs = ref.watch(composerPrefsProvider);
    final prefsNotifier = ref.read(composerPrefsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.settingsComposerSection,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
        ),
        const SizedBox(height: 12),
        _buildSegmented(
          title: context.l10n.settingsRunningSendPolicy,
          options: [
            (id: ComposerPrefs.queueModeQueue, label: context.l10n.chatQueueTooltip),
            (id: ComposerPrefs.queueModeImmediate, label: context.l10n.chatSteerTooltip),
          ],
          selectedId: prefs.queueMode,
          onSelected: prefsNotifier.setQueueMode,
          isDark: isDark,
          primary: primary,
        ),
        const SizedBox(height: 16),
        _buildSegmented(
          title: context.l10n.settingsSendShortcutTitle,
          subtitle: prefs.isCtrlEnterToSend ? context.l10n.settingsShortcutCtrlEnter : context.l10n.settingsShortcutEnter,
          options: const [
            (id: ComposerPrefs.sendKeyEnter, label: 'Enter'),
            (id: ComposerPrefs.sendKeyCtrlEnter, label: 'Ctrl+Enter'),
          ],
          selectedId: prefs.sendKey,
          onSelected: prefsNotifier.setSendKey,
          isDark: isDark,
          primary: primary,
        ),
      ],
    );
  }

  Widget _buildSegmented({
    required String title,
    String? subtitle,
    required List<({String id, String label})> options,
    required String selectedId,
    required ValueChanged<String> onSelected,
    required bool isDark,
    required Color primary,
  }) {
    final tokens = context.surfaces;
    final hasSub = subtitle != null && subtitle.trim().isNotEmpty;
    final stackVertically = options.length >= 4;
    final pill = SlidingSegmentedPill<String>(
      expand: stackVertically,
      height: 34,
      fontSize: 12,
      itemPadding: const EdgeInsets.symmetric(horizontal: 10),
      options: options
          .map((o) => SlidingSegmentOption<String>(value: o.id, label: o.label))
          .toList(),
      selected: selectedId,
      onChanged: onSelected,
    );
    if (stackVertically) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          if (hasSub) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
            ),
          ],
          const SizedBox(height: 8),
          pill,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
              if (hasSub) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          fit: FlexFit.loose,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: pill,
          ),
        ),
      ],
    );
  }
}
