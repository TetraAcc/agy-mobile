import 'package:shared_preferences/shared_preferences.dart';

/// Persistence helper for first-launch onboarding completion state.
class OnboardingPrefs {
  static const String seenKey = 'agy_onboarding_seen_v1';

  static Future<bool> hasSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(seenKey) ?? false;
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(seenKey, true);
  }

  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(seenKey);
  }
}
