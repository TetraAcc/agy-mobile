import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguageOption {
  system,
  zh,
  ja,
  en;

  Locale? get resolvedLocale => switch (this) {
        AppLanguageOption.system => null,
        AppLanguageOption.zh => const Locale('zh'),
        AppLanguageOption.ja => const Locale('ja'),
        AppLanguageOption.en => const Locale('en'),
      };

  static AppLanguageOption fromStorage(String? raw) => switch (raw?.trim()) {
        'zh' => AppLanguageOption.zh,
        'ja' => AppLanguageOption.ja,
        'en' => AppLanguageOption.en,
        _ => AppLanguageOption.system,
      };
}

class LocaleController extends Notifier<AppLanguageOption> {
  static const String _localePrefKey = 'app_locale_v1';

  @override
  AppLanguageOption build() {
    unawaited(_load());
    return AppLanguageOption.system;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_localePrefKey);
      final parsed = AppLanguageOption.fromStorage(saved);
      if (parsed != state) {
        state = parsed;
      }
    } catch (_) {}
  }

  Future<void> setLanguage(AppLanguageOption option) async {
    if (state == option) return;
    state = option;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localePrefKey, option.name);
    } catch (_) {}
  }
}

final localeProvider = NotifierProvider<LocaleController, AppLanguageOption>(
  LocaleController.new,
);
