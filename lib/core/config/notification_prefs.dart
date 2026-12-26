import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificationPrefs {
  final bool inAppTaskDoneBannerEnabled;

  const NotificationPrefs({
    this.inAppTaskDoneBannerEnabled = true,
  });

  NotificationPrefs copyWith({
    bool? inAppTaskDoneBannerEnabled,
  }) {
    return NotificationPrefs(
      inAppTaskDoneBannerEnabled:
          inAppTaskDoneBannerEnabled ?? this.inAppTaskDoneBannerEnabled,
    );
  }
}

class NotificationPrefsController extends Notifier<NotificationPrefs> {
  static const _inAppTaskDoneBannerKey = 'v2_in_app_task_done_banner_enabled';
  bool _dirty = false;

  @override
  NotificationPrefs build() {
    _dirty = false;
    _loadPrefs();
    return const NotificationPrefs();
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_dirty) return;
      final saved = prefs.getBool(_inAppTaskDoneBannerKey);
      if (saved != null && state.inAppTaskDoneBannerEnabled != saved) {
        state = state.copyWith(inAppTaskDoneBannerEnabled: saved);
      }
    } catch (_) {}
  }

  Future<void> setInAppTaskDoneBannerEnabled(bool enabled) async {
    _dirty = true;
    state = state.copyWith(inAppTaskDoneBannerEnabled: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_inAppTaskDoneBannerKey, enabled);
    } catch (_) {}
  }
}

final notificationPrefsProvider =
    NotifierProvider<NotificationPrefsController, NotificationPrefs>(
  NotificationPrefsController.new,
);
