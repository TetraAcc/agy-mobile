import 'package:agy_remote/core/l10n/error_l10n.dart';
import 'package:agy_remote/core/l10n/l10n_ext.dart';
import 'package:agy_remote/core/l10n/locale_provider.dart';
import 'package:agy_remote/core/network/api_client.dart';
import 'package:agy_remote/core/theme/app_colors.dart';
import 'package:agy_remote/core/theme/app_fonts.dart';
import 'package:agy_remote/core/theme/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AppLocalizations supports zh/en/ja with agreed terminology', () {
    expect(
      AppLocalizations.supportedLocales.map((l) => l.languageCode),
      containsAll(['zh', 'en', 'ja']),
    );

    final ja = lookupAppLocalizations(const Locale('ja'));
    expect(ja.settingsCatGeneral, '一般');
    expect(ja.settingsCatDesktop, 'デスクトップとファイル転送');
    expect(ja.settingsCatAccount, 'アカウントとバージョン情報');
    expect(ja.settingsFontModeUnified, '統一');
    expect(ja.settingsFontModeMix, '使い分け');
    expect(ja.sidebarGroupByProject, 'プロジェクト別');
    expect(ja.sidebarGroupByActivity, '最近');
    expect(ja.sidebarArchived, 'アーカイブ済み');
    expect(ja.workspaceTabReview, 'レビュー');
    expect(ja.workspaceTabBtw, 'サイド');
    expect(ja.btwTitle, 'サイド質問 (/btw)');

    final en = lookupAppLocalizations(const Locale('en'));
    expect(en.settingsCatGeneral, 'General');
    expect(en.settingsCatDesktop, 'Desktop & File Transfer');
    expect(en.workspaceTabReview, 'Review');
    expect(en.workspaceTabBtw, 'Side Q&A');

    final zh = lookupAppLocalizations(const Locale('zh'));
    expect(zh.settingsCatGeneral, '通用');
    expect(zh.sidebarToday, '今日活跃');
  });

  test('LocaleController persists selected language option', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(localeProvider), AppLanguageOption.system);
    expect(container.read(localeProvider).resolvedLocale, isNull);

    await container.read(localeProvider.notifier).setLanguage(AppLanguageOption.ja);
    expect(container.read(localeProvider), AppLanguageOption.ja);
    expect(container.read(localeProvider).resolvedLocale, const Locale('ja'));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_locale_v1'), 'ja');
  });

  testWidgets('context.l10n falls back safely without MaterialApp delegates', (tester) async {
    late String title;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (ctx) {
            title = ctx.l10n.settingsCatGeneral;
            return Text(title);
          },
        ),
      ),
    );
    expect(title, '通用');
  });

  test('AppFonts.primaryOptionsForLocale adapts cleanly per language', () {
    expect(AppFonts.primaryOptionsForLocale('en'), AppFonts.enOptions);
    expect(AppFonts.primaryOptionsForLocale('en'), isNot(contains(AppFonts.wenkai)));
    expect(AppFonts.primaryOptionsForLocale('en'), contains(AppFonts.latinSystem));

    expect(AppFonts.primaryOptionsForLocale('ja'), AppFonts.jaOptions);
    expect(AppFonts.primaryOptionsForLocale('ja'), contains(AppFonts.bizUdpGothic));
    expect(AppFonts.primaryOptionsForLocale('ja'), contains(AppFonts.shipporiMincho));
    expect(AppFonts.primaryOptionsForLocale('ja'), isNot(contains(AppFonts.wenkai)));

    expect(AppFonts.primaryOptionsForLocale('zh'), AppFonts.cjkOptions);
  });

  test('ThemeState resolves locale-aware font family and fallbacks without mutating saved CJK choice', () {
    final state = ThemeState(
      accent: AppColors.accentThemes.first,
      cjkFont: AppFonts.wenkai,
      latinFont: AppFonts.inter,
      fontMode: FontPairMode.unified,
    );

    // English mode uses Latin font directly and keeps CJK selection intact
    expect(state.resolvedFontFamilyForLocale('en'), 'AgyInter');
    expect(state.cjkFont, AppFonts.wenkai);

    // Japanese mode falls back to JP system font when a Chinese-only font is saved
    expect(state.resolvedFontFamilyForLocale('ja'), isNull);
    expect(
      state.resolvedFontFamilyFallbackForLocale('ja').first,
      AppFonts.jaSystemFallbacks.first,
    );

    // Chinese mode uses the saved CJK font
    expect(state.resolvedFontFamilyForLocale('zh'), 'AgyTsangerJinKai');
  });

  test('localizeErrorWithL10n maps error codes and status codes in zh/en/ja', () {
    final zh = lookupAppLocalizations(const Locale('zh'));
    final en = lookupAppLocalizations(const Locale('en'));
    final ja = lookupAppLocalizations(const Locale('ja'));

    const unauth = UnauthorizedException();
    expect(localizeErrorWithL10n(zh, unauth), zh.errUnauthorized);
    expect(localizeErrorWithL10n(en, unauth), en.errUnauthorized);
    expect(localizeErrorWithL10n(ja, unauth), ja.errUnauthorized);

    const offline = ApiException(500, 'raw', errorCode: 'node_offline');
    expect(localizeErrorWithL10n(en, offline), en.errNodeOffline);
    expect(localizeErrorWithL10n(ja, offline), ja.errNodeOffline);

    const forbidden = ApiException(403, 'raw');
    expect(localizeErrorWithL10n(ja, forbidden), ja.errForbidden);
  });
}
