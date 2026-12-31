import 'package:agy_remote/core/config/widget_prefs.dart';
import 'package:agy_remote/core/theme/app_colors.dart';
import 'package:agy_remote/core/theme/surface_tokens.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WidgetPrefsController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('defaults to pixel clock font and empty pinned sessions', () async {
      final ctrl = WidgetPrefsController();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(ctrl.state.loaded, isTrue);
      expect(ctrl.state.clockFont, WidgetClockFont.pixel);
      expect(ctrl.state.pinnedSessions, isEmpty);
    });

    test('persists clock font changes and enforces max 5 pinned sessions', () async {
      final ctrl = WidgetPrefsController();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      await ctrl.setClockFont(WidgetClockFont.barlow);
      expect(ctrl.state.clockFont, WidgetClockFont.barlow);

      for (int i = 1; i <= 5; i++) {
        final ok = await ctrl.togglePin(
          PinnedWidgetSession(
            nodeId: 'windows',
            nodeName: 'Win PC',
            sessionId: 'sess-$i',
            title: 'Session $i',
          ),
        );
        expect(ok, isTrue);
      }

      // 6th item returns null when at max capacity
      final overflow = await ctrl.togglePin(
        const PinnedWidgetSession(
          nodeId: 'deck',
          nodeName: 'Deck',
          sessionId: 'sess-6',
          title: 'Session 6',
        ),
      );
      expect(overflow, isNull);
      expect(ctrl.state.pinnedSessions.length, 5);

      // Reorder: move index 0 to index 2
      await ctrl.movePin(0, 2);
      expect(ctrl.state.pinnedSessions[2].sessionId, 'sess-1');

      // Remove and reload via fresh controller
      await ctrl.removePin('windows', 'sess-2');
      expect(ctrl.state.pinnedSessions.length, 4);

      final reloaded = WidgetPrefsController();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(reloaded.state.clockFont, WidgetClockFont.barlow);
      expect(reloaded.state.pinnedSessions.length, 4);
      expect(reloaded.state.isPinned('windows', 'sess-2'), isFalse);
      expect(reloaded.state.isPinned('windows', 'sess-1'), isTrue);
    });

    test('supports follow_theme clock font option while defaulting to pixel', () async {
      expect(WidgetClockFont.fromId(null), WidgetClockFont.pixel);
      expect(WidgetClockFont.fromId('unknown'), WidgetClockFont.pixel);
      expect(WidgetClockFont.fromId('follow_theme'), WidgetClockFont.followTheme);

      final ctrl = WidgetPrefsController();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await ctrl.setClockFont(WidgetClockFont.followTheme);
      expect(ctrl.state.clockFont, WidgetClockFont.followTheme);

      final reloaded = WidgetPrefsController();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(reloaded.state.clockFont, WidgetClockFont.followTheme);
    });

    test('buildWidgetThemePayload maps Slate/Warm tokens and Warm Light grass-green online dot', () {
      final slate = buildWidgetThemePayload(
        visualStyle: AppVisualStyle.studioShell,
        themeMode: ThemeMode.system,
        accent: AppColors.followStyleAccent,
      );
      expect(slate['visual_style'], 'slate');
      expect(slate['card_radius_dp'], 6);
      expect(slate['show_borders'], isTrue);
      expect(slate['use_mono_meta'], isTrue);
      expect((slate['light'] as Map)['accent'], 0xFF2F6FEB);
      expect((slate['dark'] as Map)['accent'], 0xFF4C8DFF);
      expect((slate['dark'] as Map)['canvas_bg'], 0xFF0F1620);

      final warm = buildWidgetThemePayload(
        visualStyle: AppVisualStyle.warmEditorial,
        themeMode: ThemeMode.light,
        accent: AppColors.followStyleAccent,
      );
      expect(warm['visual_style'], 'warm');
      expect(warm['card_radius_dp'], 12);
      expect(warm['show_borders'], isFalse);
      expect(warm['use_serif_headings'], isTrue);
      expect((warm['light'] as Map)['canvas_bg'], 0xFFF6F1EA);
      expect((warm['light'] as Map)['accent'], 0xFFB95025);
      // Warm Light uses vivid grass green instead of olive #6B6428
      expect((warm['light'] as Map)['online_dot'], 0xFF2E8B47);
      expect((warm['dark'] as Map)['canvas_bg'], 0xFF1C1814);
      expect((warm['dark'] as Map)['accent'], 0xFFE0894F);

      final emeraldOverride = buildWidgetThemePayload(
        visualStyle: AppVisualStyle.studioShell,
        themeMode: ThemeMode.dark,
        accent: AppColors.getThemeById('emerald'),
      );
      expect((emeraldOverride['dark'] as Map)['accent'], 0xFF52D1A0);
      expect((emeraldOverride['light'] as Map)['accent'], 0xFF147A56);
    });
  });
}
