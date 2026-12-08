import 'package:agy_remote/core/config/widget_prefs.dart';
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
  });
}
