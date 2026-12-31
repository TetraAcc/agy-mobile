import 'package:agy_remote/core/config/app_update_service.dart';
import 'package:agy_remote/core/config/server_config.dart';
import 'package:agy_remote/core/utils/file_utils.dart';
import 'package:agy_remote/features/automations/automations_panel.dart';
import 'package:agy_remote/features/chat/bottom_input_bar.dart';
import 'package:agy_remote/features/workspace/assistant_sheet.dart';
import 'package:agy_remote/l10n/generated/app_localizations.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ServerConfig.save 切换不同主网关时自动清除旧直连地址，避免跨网关错发凭据', () async {
    final first = await ServerConfig.save(
      'https://gw-a.example.com',
      directUrl: 'http://192.0.2.21:8768',
    );
    expect(first.effectivePrimaryUrl, 'https://gw-a.example.com');
    expect(first.directBaseUrl, 'http://192.0.2.21:8768');
    await ServerConfig.saveFastActiveUrl('http://192.0.2.21:8768');

    // Switching primary gateway without explicit directUrl must drop old gateway's directUrl.
    final switched = await ServerConfig.save('https://gw-b.example.com');
    expect(switched.effectivePrimaryUrl, 'https://gw-b.example.com');
    expect(switched.directBaseUrl, isEmpty);

    final loaded = await ServerConfig.load();
    expect(loaded.baseUrl, 'https://gw-b.example.com');
    expect(loaded.directBaseUrl, isEmpty);
  });

  test('TokenUsageBucket.fromJson 安全解析字符串与混合数值字段不抛异常', () {
    final bucket = TokenUsageBucket.fromJson({
      'input_tokens': '1234',
      'cache_read_tokens': 56.0,
      'output_tokens': 'not_a_number',
      'thinkingTokens': '78',
      'turns': '3',
    });
    expect(bucket.inputTokens, 1234);
    expect(bucket.cacheReadTokens, 56);
    expect(bucket.outputTokens, 0);
    expect(bucket.thinkingTokens, 78);
    expect(bucket.turns, 3);
  });

  test('FileUtils.cleanCodeString 单趟反转义保留字面量 \\\\n 不误拆换行', () {
    expect(FileUtils.cleanCodeString(r'"line1\nline2"'), 'line1\nline2');
    expect(FileUtils.cleanCodeString(r'"literal\\nkeep"'), r'literal\nkeep');
    expect(FileUtils.cleanCodeString(r'"quote\"ok"'), 'quote"ok');
  });

  test('AppUpdateService 缺少有效 SHA256 时拒绝自动下载', () async {
    final winRes = await AppUpdateService.downloadWindowsZipToTemp(
      windowsUrl: 'https://example.com/app.zip',
      filename: 'app.zip',
      expectedSha256: '',
    );
    expect(winRes.path, isNull);
    expect(winRes.error, isNotNull);
  });

  testWidgets('AutomationsPanel 在空 nodeId 时不因 initState 同步访问 l10n 崩溃', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: AutomationsPanel(
            nodeId: '',
            nodeName: '',
            isDark: false,
            canWrite: true,
            canDelete: true,
            onLoad: (_) async => const AutomationListResponse(items: []),
            onCreate: (_, __) async => throw UnimplementedError(),
            onUpdate: (_, __, ___) async => throw UnimplementedError(),
            onToggle: (_, __, ___) async => throw UnimplementedError(),
            onDelete: (_, __) async {},
            onRunNow: (_, __) async => (false, '', ''),
            onLoadLogs: (_, __) async => const AutomationLogsResponse(id: '', lines: []),
            onOpenSession: (_, __) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('BottomInputBar 在中文/日文 IME composing 态按 Enter 不误触发发送，非 composing 态正常发送', (tester) async {
    final ctrl = TextEditingController();
    var sendCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: BottomInputBar(
            inputController: ctrl,
            isDark: false,
            isConnected: true,
            canWrite: true,
            isThinking: false,
            onShowAddContext: () {},
            onSendMessage: () => sendCount += 1,
            onStopTask: () {},
            onRemoveAttachment: (_) {},
            pendingAttachments: const [],
            selectedMode: 'auto',
            activeModelLabel: 'Claude',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Focus the input field and simulate active IME composing state (Pinyin/Kana).
    await tester.tap(find.byType(TextField));
    await tester.pump();
    ctrl.value = const TextEditingValue(
      text: 'nihao',
      selection: TextSelection.collapsed(offset: 5),
      composing: TextRange(start: 0, end: 5),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(sendCount, 0);

    // Once IME composition commits (composing = TextRange.empty), Enter should trigger send.
    ctrl.value = const TextEditingValue(
      text: '你好',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange.empty,
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(sendCount, 1);

    ctrl.dispose();
  });

  test('GatewayExtensionsStatus 默认全部关闭并解析已启用插件', () {
    expect(GatewayExtensionsStatus.disabled.hasAssistantEntry, isFalse);

    final status = GatewayExtensionsStatus.fromJson({
      'extensions': {
        'assistant': {
          'enabled': true,
          'plugins': ['quota'],
          'can_manage_settings': true,
        },
        'widget_calendar': {'enabled': false},
      },
    });
    expect(status.hasAssistantEntry, isTrue);
    expect(status.assistantPlugins, ['quota']);
    expect(status.canManageAssistantSettings, isTrue);
    expect(status.widgetCalendarEnabled, isFalse);
  });

  testWidgets('AssistantSheet 仅展示已启用的插件 Tab', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: AssistantSheet(
            isDark: false,
            canWrite: true,
            isAdmin: true,
            embedded: true,
            enabledPlugins: const ['quota'],
            onLoad: ({bool refreshQuota = false}) async => const AssistantOverview(
              available: true,
              quotaAvailable: true,
            ),
            onRunAction: (_, __) async => (true, 'ok'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('API 额度'), findsOneWidget);
    expect(find.text('学业日程'), findsNothing);
    expect(find.text('多邮箱'), findsNothing);
  });
}
