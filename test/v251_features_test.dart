import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agy_remote/core/utils/cron_utils.dart';
import 'package:agy_remote/features/chat/slash_command_bar.dart';

void main() {
  group('CronUtils', () {
    test('computes same-day evening countdown in Asia/Tokyo', () {
      // 2026-12-06 19:20 JST == 2026-12-06 10:20 UTC
      final nowUtc = DateTime.utc(2026, 12, 6, 10, 20);
      final label = CronUtils.formatNextRunCountdown(
        '0 20 * * *',
        timezone: 'Asia/Tokyo',
        nowUtc: nowUtc,
      );
      expect(label, '今晚 20:00 · 40 分钟后');
    });

    test('computes next-day morning countdown when today slot passed', () {
      // 2026-12-06 19:20 JST == 2026-12-06 10:20 UTC
      final nowUtc = DateTime.utc(2026, 12, 6, 10, 20);
      final label = CronUtils.formatNextRunCountdown(
        '30 8 * * *',
        timezone: 'Asia/Tokyo',
        nowUtc: nowUtc,
      );
      expect(label, '明早 08:30 · 13 小时后');
    });

    test('handles weekly Monday cron', () {
      // 2026-12-06 is Sunday; 19:00 JST -> Monday 09:00 JST is 14 hours later
      final nowUtc = DateTime.utc(2026, 12, 6, 10, 0);
      final label = CronUtils.formatNextRunCountdown(
        '0 9 * * 1',
        timezone: 'Asia/Tokyo',
        nowUtc: nowUtc,
      );
      expect(label, '明早 09:00 · 14 小时后');
    });
  });

  testWidgets('SlashCommandPopup separates workflows and Skills', (tester) async {
    SlashCommandOption? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SlashCommandPopup(
            isDark: true,
            query: '',
            items: const [
              SlashCommandOption(
                command: '/plan',
                title: '先规划再改码',
                description: '输出方案',
                icon: Icons.checklist_rounded,
                expandedPrompt: 'plan:',
              ),
              SlashCommandOption(
                command: '/dual-mail',
                title: 'dual-mail',
                description: '三邮箱整理',
                icon: Icons.auto_awesome_outlined,
                expandedPrompt: '请使用 dual-mail 技能：',
                isSkill: true,
              ),
            ],
            onSelect: (cmd) => picked = cmd,
            onDismiss: () {},
          ),
        ),
      ),
    );

    expect(find.text('工作流'), findsOneWidget);
    expect(find.text('Skills'), findsOneWidget);
    expect(find.text('/dual-mail'), findsOneWidget);

    await tester.tap(find.text('/dual-mail'));
    await tester.pump();
    expect(picked?.command, '/dual-mail');
  });
}
