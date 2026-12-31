import 'dart:async';
import 'dart:convert';

import 'package:agy_remote/core/config/composer_prefs.dart';
import 'package:agy_remote/core/config/notification_prefs.dart';
import 'package:agy_remote/core/config/offline_outbox_store.dart';
import 'package:agy_remote/core/config/quick_commands_prefs.dart';
import 'package:agy_remote/core/config/responsive_layout.dart';
import 'package:agy_remote/core/config/server_config.dart';
import 'package:agy_remote/core/config/sidebar_prefs.dart';
import 'package:agy_remote/core/network/token_store.dart';
import 'package:agy_remote/core/widgets/task_completion_banner.dart';
import 'package:agy_remote/core/platform/desktop_window_service.dart';
import 'package:agy_remote/core/platform/platform_bridge.dart';
import 'package:agy_remote/features/auth/auth_controller.dart';
import 'package:agy_remote/features/auth/login_screen.dart';
import 'package:agy_remote/features/automations/automations_panel.dart';
import 'package:agy_remote/features/chat/bottom_input_bar.dart';
import 'package:agy_remote/features/chat/code_block_builder.dart';
import 'package:agy_remote/features/chat/context_menu_sheet.dart';
import 'package:agy_remote/features/chat/markdown_message_body.dart';
import 'package:agy_remote/features/chat/message_card.dart';
import 'package:agy_remote/features/chat/model_picker_sheet.dart';
import 'package:agy_remote/features/chat/offline_outbox_bar.dart';
import 'package:agy_remote/features/chat/quick_commands_sheet.dart';
import 'package:agy_remote/features/chat/rich_presence_cards.dart';
import 'package:agy_remote/features/chat/session_queue_bar.dart';
import 'package:agy_remote/features/chat/session_steps_bar.dart';
import 'package:agy_remote/features/chat/tool_approval_card.dart';
import 'package:agy_remote/features/hub/download_progress_dialog.dart';
import 'package:agy_remote/features/hub/hub_controller.dart';
import 'package:agy_remote/features/hub/node_power_banner.dart';
import 'package:agy_remote/features/sessions/archived_sessions_dialog.dart';
import 'package:agy_remote/features/sessions/quota_drawer.dart';
import 'package:agy_remote/features/settings/settings_view.dart';
import 'package:agy_remote/features/workspace/btw_panel.dart';
import 'package:agy_remote/features/workspace/change_review_sheet.dart';
import 'package:agy_remote/features/workspace/file_viewer_sheet.dart';
import 'package:agy_remote/features/workspace/session_artifacts_sheet.dart';
import 'package:agy_remote/features/workspace/session_changes_bar.dart';
import 'package:agy_remote/features/workspace/terminal_panel.dart';
import 'package:agy_remote/features/workspace/workspace_explorer_pane.dart';
import 'package:agy_remote/features/workspace/workspace_file_picker_dialog.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:xterm/xterm.dart';
import 'package:agy_remote/core/config/app_runtime_config.dart';

class _TestAuthController extends AuthController {
  @override
  AuthState build() {
    return AuthState(
      status: AuthStatus.unauthenticated,
      serverConfig: ServerConfig(ServerConfig.defaultBaseUrl()),
    );
  }

  @override
  Future<void> restoreSession() async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('LoginScreen 空输入校验展示错误提示', (tester) async {
    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
        ],
        child: const MaterialApp(home: LoginScreen()),
      )),
    );
    await tester.pump();
    final btn = find.text('立即登录');
    await tester.ensureVisible(btn);
    await tester.tap(btn);
    await tester.pump();
    expect(find.text('请输入账号和密码'), findsOneWidget);
  });

  testWidgets('LoginScreen 展示已记忆网关并支持一键切换与删除', (tester) async {
    await ServerConfig.recordGateway(rawUrl: 'https://gw1.example.com', username: 'alice');
    await ServerConfig.recordGateway(rawUrl: 'http://10.0.0.2:8768', username: 'bob');

    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
        ],
        child: const MaterialApp(home: LoginScreen()),
      )),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('login_saved_gateways_wrap')), findsOneWidget);
    final gw1Chip = find.byKey(const ValueKey('login_gateway_chip_https://gw1.example.com'));
    final gw2Chip = find.byKey(const ValueKey('login_gateway_chip_http://10.0.0.2:8768'));
    expect(gw1Chip, findsOneWidget);
    expect(gw2Chip, findsOneWidget);

    await tester.tap(gw1Chip);
    await tester.pump();
    expect(find.text('https://gw1.example.com'), findsOneWidget);
    expect(find.text('alice'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('login_gateway_remove_http://10.0.0.2:8768')));
    await tester.pumpAndSettle();
    expect(gw2Chip, findsNothing);
    expect(gw1Chip, findsOneWidget);
  });

  testWidgets('LoginScreen 在 Windows 桌面端展示自定义窗口控制按钮', (tester) async {
    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
        ],
        child: const MaterialApp(
          home: LoginScreen(forceDesktopTitleBar: true),
        ),
      )),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('login_desktop_titlebar')), findsOneWidget);
    expect(find.byKey(const ValueKey('login_win_minimize_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('login_win_maximize_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('login_win_close_btn')), findsOneWidget);
  });

  testWidgets('MarkdownMessageBody 无打字机直接渲染正文与代码块且保留主题字体链', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'AgyInter',
          fontFamilyFallback: const ['AgyWenkai'],
        ),
        home: Scaffold(
          body: MarkdownMessageBody(
            text: '你好 Hello\n\n```python\nprint(123)\n```',
            isDark: true,
            resolveMediaUrl: (p) => p,
            onOpenUrl: (_) {},
            onDownloadPath: (_) {},
          ),
        ),
      ),
    );
    expect(find.textContaining('你好 Hello'), findsOneWidget);
    expect(find.text('PYTHON'), findsOneWidget);
    expect(find.text('复制'), findsOneWidget);
    expect(find.textContaining('打字机流式输出中'), findsNothing);

    final mdBody = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    final sheet = mdBody.styleSheet!;
    expect(sheet.blockSpacing, 8.0);
    expect(sheet.listIndent, 18.0);
    expect(sheet.p?.fontFamily, 'AgyInter');
    expect(sheet.p?.fontFamilyFallback, contains('AgyWenkai'));
    expect(sheet.p?.fontSize, 14.0);
    expect(sheet.p?.height, 1.65);
    expect(sheet.p?.letterSpacing, 0.0);
    expect(sheet.code?.fontFamilyFallback, contains('AgyWenkai'));
    // 行内代码底色必须半透明，避免覆盖 Flutter 底层绘制的蓝色选区高亮框
    expect(sheet.code?.backgroundColor, isNotNull);
    expect(sheet.code!.backgroundColor!.a, lessThan(0.2));
  });

  testWidgets('MarkdownMessageBody 浅色模式行内代码底色保持半透明以透出选区高亮', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, brightness: Brightness.light),
        home: Scaffold(
          body: MarkdownMessageBody(
            text: '请打开 `https://example.com/path` 检查配置',
            isDark: false,
            resolveMediaUrl: (p) => p,
            onOpenUrl: (_) {},
            onDownloadPath: (_) {},
          ),
        ),
      ),
    );
    final mdBody = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    final codeBg = mdBody.styleSheet!.code?.backgroundColor;
    expect(codeBg, isNotNull);
    expect(codeBg!.a, greaterThan(0.0));
    expect(codeBg.a, lessThan(0.2));
  });

  testWidgets('MessageCard 读取 tool.args 展示文件名', (tester) async {
    const msg = AgentMessage(
      stepIndex: 2,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已编辑完成',
      thinking: '',
      toolCalls: [ToolCallItem(name: 'edit_file', args: {'Path': r'C:\proj\demo.dart'})],
      timestamp: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageCard(
            msg: msg,
            isDark: true,
            resolveMediaUrl: (p) => p,
            onDownloadFile: (_, {filename}) {},
            onOpenUrl: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('edit: demo.dart'), findsOneWidget);
    expect(find.text('已编辑完成'), findsOneWidget);
  });

  testWidgets('WorkspaceFilePickerDialog 空目录显示空态而非无限转圈', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkspaceFilePickerDialog(
            roots: const [FileRootItem(id: 'scratch', name: 'scratch', path: '/scratch')],
            activeRootId: 'scratch',
            rootName: 'scratch',
            currentSubPath: '',
            files: const [],
            isLoading: false,
            isDark: true,
            onSelectRoot: (_) {},
            onNavigate: (_) {},
            onDownload: (_) {},
            onReadFile: (_) {},
            onInsertRef: (_) {},
          ),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('当前目录为空'), findsOneWidget);
  });

  testWidgets('BottomInputBar 只读节点禁用输入并提示只读', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BottomInputBar(
            inputController: controller,
            isConnected: true,
            isThinking: false,
            canWrite: false,
            isDark: true,
            pendingAttachments: const [],
            onRemoveAttachment: (_) {},
            onShowAddContext: () {},
            onSendMessage: () {},
            onStopTask: () {},
          ),
        ),
      ),
    );
    expect(find.text('当前节点为只读权限'), findsOneWidget);
  });

  testWidgets('ContextMenuSheet 仅保留 5 项真实功能且无假菜单', (tester) async {
    var diffTapped = false;
    var artifactsTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () => ContextMenuSheet.show(
                  ctx,
                  isDark: true,
                  onPickFile: () {},
                  onPickImage: () {},
                  onRequestGitDiff: () => diffTapped = true,
                  onOpenWorkspaceFiles: () {},
                  onOpenSessionArtifacts: () => artifactsTapped = true,
                ),
                child: const Text('打开加号菜单'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开加号菜单'));
    await tester.pumpAndSettle();
    expect(find.text('提及'), findsNothing);
    expect(find.text('快捷操作'), findsNothing);
    expect(find.text('浏览器'), findsNothing);
    expect(find.text('添加本地文件'), findsOneWidget);
    expect(find.text('上传图片'), findsOneWidget);
    expect(find.text('工作区文件'), findsOneWidget);
    expect(find.text('变更评审 (Diff)'), findsOneWidget);
    expect(find.text('会话文档 (Artifacts)'), findsOneWidget);

    await tester.tap(find.text('会话文档 (Artifacts)'));
    await tester.pumpAndSettle();
    expect(artifactsTapped, true);
    expect(diffTapped, false);
  });

  testWidgets('MessageCard edit_file 胶囊可点击跳转对应文件 Diff', (tester) async {
    String? openedPath;
    int? openedStep;
    const msg = AgentMessage(
      stepIndex: 7,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已改写第一段',
      thinking: '',
      toolCalls: [ToolCallItem(name: 'edit_file', args: {'Path': r'C:\novel\ch01.md'})],
      timestamp: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageCard(
            msg: msg,
            isDark: true,
            resolveMediaUrl: (p) => p,
            onDownloadFile: (_, {filename}) {},
            onOpenUrl: (_) {},
            onOpenEditDiff: (p, step) {
              openedPath = p;
              openedStep = step;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('edit: ch01.md'));
    await tester.pump();
    expect(openedPath, r'C:\novel\ch01.md');
    expect(openedStep, 7);
  });

  testWidgets('MessageCard 支持在每轮对话末尾内嵌展示本轮修改 Diff 卡片', (tester) async {
    var turnReviewTapped = false;
    String? turnFileTapped;
    const msg = AgentMessage(
      stepIndex: 4,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已完成第一轮改写',
      thinking: '',
      toolCalls: [],
      timestamp: '',
    );
    const turn = SessionTurnChange(
      turnId: 1,
      turnNumber: 1,
      firstStepIndex: 2,
      lastStepIndex: 2,
      totalFiles: 1,
      totalAdded: 6,
      totalRemoved: 2,
      files: [
        SessionFileChange(
          filePath: 'C:/novel/ch01.md',
          fileName: 'ch01.md',
          directory: 'C:/novel',
          addedLines: 6,
          removedLines: 2,
          editCount: 1,
          lastStepIndex: 2,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageCard(
            msg: msg,
            isDark: true,
            resolveMediaUrl: (p) => p,
            onDownloadFile: (_, {filename}) {},
            onOpenUrl: (_) {},
            turnChanges: turn,
            onOpenTurnReview: () => turnReviewTapped = true,
            onOpenTurnFile: (f) => turnFileTapped = f.fileName,
          ),
        ),
      ),
    );

    expect(find.text('本轮修改'), findsOneWidget);
    expect(find.text('1 个文件'), findsOneWidget);
    await tester.tap(find.text('审查变更'));
    await tester.pump();
    expect(turnReviewTapped, true);

    await tester.tap(find.text('1 个文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ch01.md'));
    await tester.pump();
    expect(turnFileTapped, 'ch01.md');
  });

  testWidgets('SessionChangesBar 展示统计、展开文件清单并响应评审和文件点击', (tester) async {
    var reviewTapped = false;
    SessionFileChange? openedFile;
    const changes = SessionChangesData(
      sessionId: 's1',
      totalFiles: 1,
      totalAdded: 12,
      totalRemoved: 4,
      files: [
        SessionFileChange(
          filePath: 'C:/novel/ch01.md',
          fileName: 'ch01.md',
          directory: 'C:/novel',
          addedLines: 12,
          removedLines: 4,
          editCount: 2,
          lastStepIndex: 8,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionChangesBar(
            changes: changes,
            pendingCommentCount: 1,
            isDark: true,
            onOpenReview: () => reviewTapped = true,
            onOpenFile: (f) => openedFile = f,
          ),
        ),
      ),
    );

    expect(find.text('1 个文件'), findsOneWidget);
    expect(find.text('审查变更 (1)'), findsOneWidget);

    final barRect = tester.getRect(find.byType(SessionChangesBar));
    final btnRect = tester.getRect(
      find.ancestor(
        of: find.text('审查变更 (1)'),
        matching: find.byWidgetPredicate((w) => w is OutlinedButton),
      ),
    );
    expect(btnRect.right, lessThanOrEqualTo(barRect.right));
    expect((barRect.right - btnRect.right).abs(), lessThanOrEqualTo(16.0));

    await tester.tap(find.text('审查变更 (1)'));
    await tester.pump();
    expect(reviewTapped, true);

    await tester.tap(find.text('1 个文件'));
    await tester.pumpAndSettle();
    expect(find.text('ch01.md'), findsOneWidget);
    await tester.tap(find.text('ch01.md'));
    await tester.pump();
    expect(openedFile?.fileName, 'ch01.md');
  });

  testWidgets('ChangeReviewSheet 展示句词对比并接入统一划词引用容器（无旧批注按钮）', (tester) async {
    const changes = SessionChangesData(
      sessionId: 's1',
      totalFiles: 1,
      totalAdded: 1,
      totalRemoved: 1,
      files: [
        SessionFileChange(
          filePath: 'C:/novel/ch01.md',
          fileName: 'ch01.md',
          directory: 'C:/novel',
          addedLines: 1,
          removedLines: 1,
          editCount: 1,
          lastStepIndex: 5,
          hunks: [
            SessionEditHunk(
              hunkId: 's5_h1',
              stepIndex: 5,
              toolName: 'edit_file',
              startLine: 18,
              endLine: 18,
              addedLines: 1,
              removedLines: 1,
              beforeText: '他微笑着推开门',
              afterText: '他冷着脸推开门',
              unifiedDiff: '--- a/ch01.md\n+++ b/ch01.md\n@@ -1,1 +1,1 @@\n-他微笑着推开门\n+他冷着脸推开门',
              inlineSegments: [
                InlineDiffSegment(kind: 'equal', text: '他'),
                InlineDiffSegment(kind: 'delete', text: '微笑着'),
                InlineDiffSegment(kind: 'insert', text: '冷着脸'),
                InlineDiffSegment(kind: 'equal', text: '推开门'),
              ],
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () => ChangeReviewSheet.show(
                  ctx,
                  initialSessionChanges: changes,
                  onFillPrompt: (_) {},
                  onSendPrompt: (_) async => null,
                ),
                child: const Text('打开评审面板'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开评审面板'));
    await tester.pumpAndSettle();

    // First shows changed file list ("评审" -> open file list -> click file)
    expect(find.text('ch01.md'), findsOneWidget);
    await tester.tap(find.text('ch01.md'));
    await tester.pumpAndSettle();

    expect(find.text('L18 · Step 5 (edit_file)'), findsOneWidget);
    expect(find.text('批注'), findsNothing);
    expect(find.byType(SelectionArea), findsAtLeastNWidgets(1));
  });

  testWidgets('WorkspaceFilePickerDialog 对 PDF/图片触发预览且支持独立下载', (tester) async {
    final previewedPdfs = <String>[];
    final previewedImages = <String>[];
    final downloaded = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkspaceFilePickerDialog(
            roots: const [FileRootItem(id: 'ws_1', name: 'proj', path: r'C:\proj')],
            activeRootId: 'ws_1',
            rootName: 'proj',
            currentSubPath: '',
            files: const [
              FileItem(name: '讲义_100%.pdf', isDir: false, path: '讲义_100%.pdf', size: 1024),
              FileItem(name: 'chart.png', isDir: false, path: 'chart.png', size: 512),
            ],
            isLoading: false,
            statusMessage: '已发起下载: chart.png',
            isDark: true,
            onSelectRoot: (_) {},
            onNavigate: (_) {},
            onDownload: downloaded.add,
            onReadFile: (_) {},
            onPreviewPdf: previewedPdfs.add,
            onPreviewImage: previewedImages.add,
            onInsertRef: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('已发起下载: chart.png'), findsOneWidget);
    await tester.tap(find.text('讲义_100%.pdf'));
    await tester.pump();
    expect(previewedPdfs, ['讲义_100%.pdf']);

    await tester.tap(find.text('chart.png'));
    await tester.pump();
    expect(previewedImages, ['chart.png']);

    await tester.tap(find.byIcon(Icons.download_rounded).first);
    await tester.pump();
    expect(downloaded, ['讲义_100%.pdf']);
  });

  testWidgets('SessionStepsBar 展示任务进度并可展开完整清单', (tester) async {
    const steps = [
      PlanStepItem(title: '编写接口', status: 'done'),
      PlanStepItem(title: '部署双端', status: 'in_progress'),
    ];
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SessionStepsBar(steps: steps, isDark: true),
        ),
      ),
    );

    expect(find.text('任务进度 1/2'), findsOneWidget);
    expect(find.text('部署双端'), findsOneWidget);
    await tester.tap(find.text('任务进度 1/2'));
    await tester.pumpAndSettle();
    expect(find.text('编写接口'), findsOneWidget);
  });

  testWidgets('MessageCard 支持点击运行命令胶囊及交互式 ask_question 提交', (tester) async {
    int? openedToolStep;
    String? openedToolName;
    String? quickReply;
    const msg = AgentMessage(
      stepIndex: 12,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '',
      thinking: '',
      toolCalls: [
        ToolCallItem(name: 'run_command', args: {'toolSummary': 'Run pytest', 'CommandLine': 'pytest -v'}),
        ToolCallItem(
          name: 'ask_question',
          args: {
            'questions': [
              {
                'question': '是否继续发布？',
                'options': ['(Recommended) 立即发布', '暂缓'],
                'is_multi_select': false,
              },
            ],
          },
        ),
      ],
      timestamp: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageCard(
              msg: msg,
              isDark: true,
              resolveMediaUrl: (p) => p,
              onDownloadFile: (_, {filename}) {},
              onOpenUrl: (_) {},
              onOpenToolDetail: (step, tool) {
                openedToolStep = step;
                openedToolName = tool.name;
              },
              onSubmitQuickReply: (text) async {
                quickReply = text;
                return null;
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Run pytest'));
    await tester.pump();
    expect(openedToolStep, 12);
    expect(openedToolName, 'run_command');

    await tester.tap(find.text('(Recommended) 立即发布'));
    await tester.pump();
    await tester.tap(find.text('提交选择'));
    await tester.pumpAndSettle();
    expect(quickReply, contains('是否继续发布？'));
    expect(quickReply, contains('(Recommended) 立即发布'));
    expect(find.text('已发送'), findsOneWidget);
  });

  testWidgets('FileViewerSheet 支持编辑保存并更新内容与引用路径', (tester) async {
    String? savedContent;
    double? savedExpectedMtime;
    String? insertedRef;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () => FileViewerSheet.show(
                  ctx,
                  rootId: 'scratch',
                  name: 'ch01.md',
                  path: 'novel/ch01.md',
                  content: '旧第一行',
                  totalLines: 1,
                  truncated: false,
                  size: 12,
                  mtime: 100.0,
                  canWrite: true,
                  onSave: (content, expectedMtime) async {
                    savedContent = content;
                    savedExpectedMtime = expectedMtime;
                    return FileSaveResult(
                      rootId: 'scratch',
                      path: 'novel/ch01.md',
                      name: 'ch01.md',
                      size: content.length,
                      totalLines: 2,
                      mtime: 200.0,
                    );
                  },
                  onInsertReference: (refText) => insertedRef = refText,
                  onDownloadFallback: (_) {},
                ),
                child: const Text('预览文本'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('预览文本'));
    await tester.pumpAndSettle();
    expect(find.text('旧第一行'), findsOneWidget);

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '新版第一行\n新版第二行');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(savedContent, '新版第一行\n新版第二行');
    expect(savedExpectedMtime, closeTo(100.0, 0.01));
    expect(find.text('共 2 行'), findsOneWidget);

    await tester.tap(find.text('引用'));
    await tester.pumpAndSettle();
    expect(insertedRef, '`novel/ch01.md` ');
  });

  testWidgets('BottomInputBar 运行中支持排队入列与立即发送模式且与停止共存', (tester) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    var sentCount = 0;
    var stopCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BottomInputBar(
            inputController: ctrl,
            isConnected: true,
            isThinking: true,
            canWrite: true,
            isDark: true,
            queueMode: ComposerPrefs.queueModeQueue,
            sendKey: ComposerPrefs.sendKeyEnter,
            pendingAttachments: const [],
            onRemoveAttachment: (_) {},
            onShowAddContext: () {},
            onSendMessage: () => sentCount++,
            onStopTask: () => stopCount++,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    expect(find.byIcon(Icons.playlist_add_rounded), findsNothing);

    await tester.enterText(find.byType(TextField), '下一条任务');
    await tester.pump();
    expect(find.byIcon(Icons.playlist_add_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.playlist_add_rounded));
    await tester.pump();
    expect(sentCount, 1);

    // Switch to immediate mode -> displays immediate send icon
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BottomInputBar(
            inputController: ctrl,
            isConnected: true,
            isThinking: true,
            canWrite: true,
            isDark: true,
            queueMode: ComposerPrefs.queueModeImmediate,
            sendKey: ComposerPrefs.sendKeyCtrlEnter,
            pendingAttachments: const [],
            onRemoveAttachment: (_) {},
            onShowAddContext: () {},
            onSendMessage: () => sentCount++,
            onStopTask: () => stopCount++,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pump();
    expect(stopCount, 1);
  });

  testWidgets('SessionQueueBar 展示队列并支持暂停、编辑、插队直发与删除', (tester) async {
    bool? pausedToggled;
    String? editedId;
    String? editedText;
    String? deletedId;
    String? sentNowId;

    const queue = SessionQueueData(
      sessionId: 's1',
      paused: false,
      items: [
        QueuedMessageItem(id: 'q1', content: '先改第一章结尾'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionQueueBar(
            queue: queue,
            isDark: true,
            onTogglePause: (p) async => pausedToggled = p,
            onEditItem: (id, txt) async {
              editedId = id;
              editedText = txt;
            },
            onDeleteItem: (id) async => deletedId = id,
            onSendNow: (id) async => sentNowId = id,
            onClearAll: () async {},
          ),
        ),
      ),
    );

    expect(find.text('待发队列 (1)'), findsOneWidget);
    await tester.tap(find.text('暂停'));
    await tester.pump();
    expect(pausedToggled, true);

    await tester.tap(find.text('待发队列 (1)'));
    await tester.pumpAndSettle();
    expect(find.text('先改第一章结尾'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '改为先改第二章');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(editedId, 'q1');
    expect(editedText, '改为先改第二章');

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    expect(sentNowId, 'q1');

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pump();
    expect(deletedId, 'q1');
  });

  testWidgets('Android 端 BottomInputBar 键盘回车保持换行且支持输入法贴图', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    var sendCount = 0;
    PickedLocalFile? insertedFile;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BottomInputBar(
            inputController: ctrl,
            isConnected: true,
            isThinking: false,
            isDark: true,
            sendKey: ComposerPrefs.sendKeyEnter,
            pendingAttachments: const [],
            onRemoveAttachment: (_) {},
            onShowAddContext: () {},
            onSendMessage: () => sendCount += 1,
            onStopTask: () {},
            onInsertRichContent: (file) => insertedFile = file,
          ),
        ),
      ),
    );

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.textInputAction, TextInputAction.newline);
    expect(field.contentInsertionConfiguration, isNotNull);

    field.contentInsertionConfiguration!.onContentInserted(
      KeyboardInsertedContent(
        mimeType: 'image/png',
        uri: 'content://ime/clipboard_1.png',
        data: Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]),
      ),
    );
    expect(insertedFile, isNotNull);
    expect(insertedFile!.isImage, true);
    expect(insertedFile!.filename.endsWith('.png'), true);
    expect(sendCount, 0);
  });

  testWidgets('ContextMenuSheet 在传入 onTakePhoto 时展示拍照上传选项', (tester) async {
    var photoTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContextMenuSheet(
            isDark: true,
            canWrite: true,
            onPickFile: () {},
            onPickImage: () {},
            onTakePhoto: () => photoTapped = true,
            onRequestGitDiff: () {},
            onOpenWorkspaceFiles: () {},
          ),
        ),
      ),
    );

    expect(find.text('拍照上传'), findsOneWidget);
    await tester.tap(find.text('拍照上传'));
    await tester.pump();
    expect(photoTapped, true);
  });

  testWidgets('QuotaDrawer 在顶部展示已置顶分组且将置顶会话排在普通会话之前', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuotaDrawer(
            nodes: const [
              HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true, canWrite: true),
            ],
            selectedNode: 'win',
            onSwitchNode: (_) {},
            quotaData: null,
            isLoadingQuota: false,
            onRequestQuota: () {},
            onNewSession: () {},
            projects: const {
              'Novel': [
                SessionItem(id: 'p1', title: '普通章节会话', isPinned: false),
                SessionItem(id: 'p2', title: '项目置顶会话', isPinned: true),
              ],
            },
            generalSessions: const [
              SessionItem(id: 'g1', title: '最新未置顶会话', isPinned: false),
              SessionItem(id: 'g2', title: '较早但已置顶会话', isPinned: true),
            ],
            activeSessionId: 'g1',
            onSwitchSession: (_) {},
            onDeleteSession: (_) {},
            isDark: true,
            onToggleTheme: (_) {},
            onSelectAccentTheme: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('已置顶 (2)'), findsOneWidget);
    final pinnedHeaderY = tester.getTopLeft(find.text('已置顶 (2)')).dy;
    final projectsHeaderY = tester.getTopLeft(find.text('项目列表')).dy;
    final pinnedGeneralY = tester.getTopLeft(find.text('较早但已置顶会话').first).dy;
    final normalGeneralY = tester.getTopLeft(find.text('最新未置顶会话')).dy;
    expect(pinnedHeaderY, lessThan(projectsHeaderY));
    expect(pinnedGeneralY, lessThan(normalGeneralY));
  });

  testWidgets('runWithDownloadProgressDialog 同步极速失败时自动关闭弹窗不卡死且不崩溃', (tester) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await runWithDownloadProgressDialog<String>(
                    context: ctx,
                    autoOpen: false,
                    formatBytes: (b) => '$b B',
                    task: (_, __) async => '该文件不在当前受控工作区根目录内，无法下载',
                  );
                },
                child: const Text('触发快速失败下载'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('触发快速失败下载'));
    await tester.pumpAndSettle();

    expect(result, '该文件不在当前受控工作区根目录内，无法下载');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('正在下载文件...'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('runWithDownloadProgressDialog 点击取消按钮后立刻取消任务并关闭弹窗', (tester) async {
    final completer = Completer<String>();
    var tokenCancelled = false;
    String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await runWithDownloadProgressDialog<String>(
                    context: ctx,
                    autoOpen: false,
                    formatBytes: (b) => '$b B',
                    task: (_, cancelToken) async {
                      unawaited(cancelToken.whenCancel.then((_) {
                        tokenCancelled = true;
                        if (!completer.isCompleted) {
                          completer.complete('cancelled');
                        }
                      }));
                      return completer.future;
                    },
                  );
                },
                child: const Text('触发挂起下载'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('触发挂起下载'));
    await tester.pump();
    await tester.pump();
    expect(find.text('正在下载文件...'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(tokenCancelled, true);
    expect(result, 'cancelled');
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ResponsiveLayout 断点与平板工作区弹窗宽度约束', (tester) async {
    Future<void> checkViewport(
      Size size,
      void Function(BuildContext ctx) verify,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) {
              verify(ctx);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    }

    // 1. 手机竖屏 390x844
    await checkViewport(const Size(390, 844), (ctx) {
      expect(ResponsiveLayout.isTabletOrLarger(ctx), false);
      expect(ResponsiveLayout.usePermanentSidebar(ctx), false);
      expect(ResponsiveLayout.nodeBadgeMaxWidth(ctx), 88.0);
      expect(ResponsiveLayout.contentMaxWidth(ctx), 760.0);
    });

    // 2. 小新 Pad Pro 12.7 竖屏 736x1178
    await checkViewport(const Size(736, 1178), (ctx) {
      expect(ResponsiveLayout.isTabletOrLarger(ctx), true);
      expect(ResponsiveLayout.usePermanentSidebar(ctx), false);
      expect(ResponsiveLayout.contentMaxWidth(ctx), 780.0);
      expect(ResponsiveLayout.workspaceSheetConstraints(ctx).maxWidth, greaterThan(640.0));
    });

    // 3. 小新 Pad Pro 12.7 横屏 1280x800
    await checkViewport(const Size(1280, 800), (ctx) {
      expect(ResponsiveLayout.isTabletOrLarger(ctx), true);
      expect(ResponsiveLayout.usePermanentSidebar(ctx), true);
      expect(ResponsiveLayout.useDesktopWorkbench(ctx), true);
      expect(ResponsiveLayout.contentMaxWidth(ctx), 840.0);
      expect(ResponsiveLayout.workspaceSheetConstraints(ctx).maxWidth, 1080.0);
      expect(ResponsiveLayout.nodeBadgeMaxWidth(ctx), 180.0);
    });
  });

  testWidgets('QuotaDrawer 常驻侧边栏模式切换会话与新建会话不误触发 Navigator.pop', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var newSessionTapped = 0;
    String? switchedId;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              QuotaDrawer(
                nodes: const [
                  HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true, canWrite: true),
                ],
                selectedNode: 'win',
                onSwitchNode: (_) {},
                quotaData: null,
                isLoadingQuota: false,
                onRequestQuota: () {},
                onNewSession: () => newSessionTapped += 1,
                projects: const {},
                generalSessions: const [
                  SessionItem(id: 's-tab', title: '平板横屏测试会话'),
                ],
                activeSessionId: '',
                onSwitchSession: (s) => switchedId = s.id,
                onDeleteSession: (_) {},
                isDark: true,
                onToggleTheme: (_) {},
                onSelectAccentTheme: (_) {},
                isPermanentSidebar: true,
              ),
              const Expanded(
                child: Center(child: Text('主聊天区')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Drawer), findsNothing);
    expect(find.text('主聊天区'), findsOneWidget);

    await tester.tap(find.text('新建会话'));
    await tester.pump();
    expect(newSessionTapped, 1);

    await tester.tap(find.text('平板横屏测试会话'));
    await tester.pump();
    expect(switchedId, 's-tab');
    // 路由未被 pop 掉，整个双栏界面保持可见
    expect(find.text('主聊天区'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SessionChangesBar 标注最新修改且 ChangeReviewSheet 支持单步/最新/全部范围切换', (tester) async {
    final requestedScopes = <String>[];

    const multiStepChanges = SessionChangesData(
      sessionId: 's1',
      totalFiles: 1,
      totalAdded: 5,
      totalRemoved: 1,
      files: [
        SessionFileChange(
          filePath: 'C:/novel/ch01.md',
          fileName: 'ch01.md',
          directory: 'C:/novel',
          addedLines: 5,
          removedLines: 1,
          editCount: 2,
          lastStepIndex: 8,
          hunks: [
            SessionEditHunk(
              hunkId: 's3_h1',
              stepIndex: 3,
              toolName: 'edit_file',
              addedLines: 2,
              removedLines: 0,
              beforeText: '旧段落A',
              afterText: '新段落A',
              inlineSegments: [InlineDiffSegment(kind: 'insert', text: '新段落A')],
            ),
            SessionEditHunk(
              hunkId: 's8_h2',
              stepIndex: 8,
              toolName: 'edit_file',
              addedLines: 3,
              removedLines: 1,
              beforeText: '旧段落B',
              afterText: '新段落B',
              inlineSegments: [InlineDiffSegment(kind: 'insert', text: '新段落B')],
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SessionChangesBar(
                changes: multiStepChanges,
                isDark: true,
                onOpenReview: () {},
                onOpenFile: (_) {},
              ),
              Expanded(
                child: ChangeReviewSheet(
                  initialSessionChanges: multiStepChanges,
                  initialFilePath: 'C:/novel/ch01.md',
                  initialStepIndex: 8,
                  initialTurnId: 4,
                  initialScope: 'step',
                  onLoadSessionChangesScoped: ({String scope = 'all', int? stepIndex, int? turnId}) async {
                    requestedScopes.add('$scope:${stepIndex ?? "none"}:${turnId ?? "none"}');
                    return multiStepChanges;
                  },
                  onFillPrompt: (_) {},
                  onSendPrompt: (_) async => null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 底部条显式带有「最新修改」徽标
    expect(find.text('最新修改'), findsWidgets);
    // 默认单步模式下只展示 Step 8 的 hunk，不混入 Step 3 的 hunk
    expect(find.text('单步 #8'), findsOneWidget);
    expect(find.text('本轮修改'), findsOneWidget);
    expect(find.textContaining('新段落B'), findsOneWidget);
    expect(find.textContaining('新段落A'), findsNothing);
    expect(requestedScopes.first, 'all:8:none');

    // 点击「本轮修改」后按 turnId=4 请求
    await tester.tap(find.text('本轮修改'));
    await tester.pumpAndSettle();
    expect(requestedScopes.last, 'all:none:4');

    // 点击「全部修改」后展示全部两个步骤的 hunk
    await tester.tap(find.text('全部修改'));
    await tester.pumpAndSettle();
    expect(requestedScopes.last, 'all:none:none');
    expect(find.textContaining('新段落A'), findsOneWidget);
    expect(find.textContaining('新段落B'), findsOneWidget);
  });

  testWidgets('QuotaDrawer 折叠项目内存在运行中会话时展示项目旁呼吸灯提示', (tester) async {
    var refreshNodesCalls = 0;
    var requestQuotaCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: QuotaDrawer(
              nodes: const [
                HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true),
              ],
              selectedNode: 'win',
              onSwitchNode: (_) {},
              onRefreshNodes: () => refreshNodesCalls += 1,
              quotaData: null,
              isLoadingQuota: false,
              onRequestQuota: () => requestQuotaCalls += 1,
              onNewSession: () {},
              projects: const {
                'RunningProj': [
                  SessionItem(id: 's-run-1', title: '正在生成的代码任务'),
                  SessionItem(id: 's-run-2', title: '后台测试任务', isRunning: true),
                ],
                'IdleProj': [
                  SessionItem(id: 's-idle-1', title: '已结束的历史任务'),
                ],
              },
              generalSessions: const [
                SessionItem(id: 'g-active', title: '当前通用对话'),
              ],
              activeSessionId: 'g-active',
              runningSessionIds: const {'s-run-1'},
              onSwitchSession: (_) {},
              onDeleteSession: (_) {},
              isDark: true,
              onToggleTheme: (_) {},
              onSelectAccentTheme: (_) {},
              isPermanentSidebar: true,
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // RunningProj 与 IdleProj 均处于折叠态，但仅有前者显示呼吸灯与并发数字角标 2
    expect(find.byKey(const ValueKey('proj_breathing_RunningProj')), findsOneWidget);
    expect(find.byKey(const ValueKey('proj_breathing_IdleProj')), findsNothing);
    expect(find.text('2'), findsOneWidget);

    // 打开节点 MenuAnchor 菜单后点击刷新按钮，同时触发节点状态与实时配额刷新
    await tester.tap(find.byKey(const ValueKey('sidebar_node_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const ValueKey('sidebar_refresh_quota_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(refreshNodesCalls, 1);
    expect(requestQuotaCalls, 1);
  });

  testWidgets('MessageCard 展示本轮任务耗时、ContextMenuSheet 含快捷指令、OfflineOutboxBar 交互正常',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const aiMsg = AgentMessage(
      stepIndex: 4,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已完成结构调整',
      thinking: '',
      toolCalls: [],
      timestamp: '2026-11-25T09:01:24Z',
    );

    var quickOpened = false;
    var retryAllTapped = false;
    String? editedId;
    String? editedText;
    String? deletedId;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MessageCard(
                msg: aiMsg,
                isDark: true,
                resolveMediaUrl: (p) => p,
                onDownloadFile: (_, {filename}) {},
                onOpenUrl: (_) {},
                turnDuration: const Duration(minutes: 1, seconds: 24),
              ),
              OfflineOutboxBar(
                items: const [
                  OfflineOutboxItem(
                    id: 'out-1',
                    nodeId: 'win',
                    sessionId: 's1',
                    content: '暂存的离线指令',
                    createdAt: '2026-11-25T09:05:00Z',
                  ),
                ],
                isDark: true,
                onRetryAll: () => retryAllTapped = true,
                onRetryItem: (_) {},
                onEditItem: (id, txt) {
                  editedId = id;
                  editedText = txt;
                },
                onDeleteItem: (id) => deletedId = id,
                onClearAll: () {},
              ),
              Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => ContextMenuSheet.show(
                    ctx,
                    isDark: true,
                    onPickFile: () {},
                    onPickImage: () {},
                    onRequestGitDiff: () {},
                    onOpenWorkspaceFiles: () {},
                    onOpenQuickCommands: () => quickOpened = true,
                  ),
                  child: const Text('打开菜单'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('耗时 1m 24s'), findsOneWidget);
    expect(find.text('等待重连 (1)'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(retryAllTapped, true);

    await tester.tap(find.text('等待重连 (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('编辑内容'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '修改后的离线消息');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(editedId, 'out-1');
    expect(editedText, '修改后的离线消息');

    await tester.tap(find.byTooltip('撤回删除'));
    await tester.pumpAndSettle();
    expect(deletedId, 'out-1');

    await tester.tap(find.text('打开菜单'));
    await tester.pumpAndSettle();
    expect(find.text('快捷指令'), findsOneWidget);
    await tester.tap(find.text('快捷指令'));
    await tester.pumpAndSettle();
    expect(quickOpened, true);
  });

  testWidgets('QuickCommandsSheet 支持新增编辑自定义指令并一键填入', (tester) async {
    SharedPreferences.setMockInitialValues({});
    String? filledPrompt;

    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => QuickCommandsSheet.show(
                  ctx,
                  isDark: true,
                  onFillPrompt: (p) => filledPrompt = p,
                  onSendPrompt: (_) async => null,
                ),
                child: const Text('弹出快捷指令'),
              ),
            ),
          ),
        ),
      )),
    );

    await tester.tap(find.text('弹出快捷指令'));
    await tester.pumpAndSettle();
    expect(find.text(defaultQuickCommands.first.title), findsOneWidget);

    // 新增自定义指令
    await tester.tap(find.text('新增'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '同步发布');
    await tester.enterText(fields.at(1), '请提交代码并打包更新到 Deck');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('同步发布'), findsOneWidget);

    // 点击填入输入框
    await tester.tap(find.text('同步发布'));
    await tester.pumpAndSettle();
    expect(filledPrompt, '请提交代码并打包更新到 Deck');
  });

  testWidgets('MessageCard 渲染 ERROR_MESSAGE 额度超限错误卡片', (tester) async {
    const msg = AgentMessage(
      stepIndex: 68,
      source: 'SYSTEM',
      msgType: 'ERROR_MESSAGE',
      status: 'ERROR',
      content: 'RESOURCE_EXHAUSTED (code 429): Third-party quota reached. Resets in 50m3s.\n模型: claude-sonnet-5-5-medium',
      thinking: '',
      toolCalls: [],
      timestamp: '2026-11-25T02:24:49Z',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageCard(
            msg: msg,
            isDark: true,
            resolveMediaUrl: (p) => p,
            onDownloadFile: (_, {filename}) {},
            onOpenUrl: (_) {},
            turnDuration: const Duration(seconds: 12),
          ),
        ),
      ),
    );

    expect(find.text('模型额度已用尽'), findsOneWidget);
    expect(find.textContaining('RESOURCE_EXHAUSTED (code 429)'), findsOneWidget);
    expect(find.textContaining('Resets in 50m3s.'), findsOneWidget);
    expect(find.text('耗时 12s'), findsOneWidget);
    expect(find.text('复制错误'), findsOneWidget);
  });

  testWidgets('BottomInputBar 模型胶囊、ModelPickerSheet 搜索切换与 MessageCard 模型展示/429换模型', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var switchFromErrorTapped = false;
    String? pickedModel;

    const catalog = [
      OfficialModelOption(
        id: 'gemini-4-neon-high',
        displayName: 'Gemini 4 Neon (High)',
        group: 'Gemini',
        thinkingBadge: 'New',
        remainingFraction: 0.82,
      ),
      OfficialModelOption(
        id: 'gemini-4-neon-low',
        displayName: 'Gemini 4 Neon (Low)',
        group: 'Gemini',
        thinkingBadge: 'New',
        remainingFraction: 0.82,
      ),
      OfficialModelOption(
        id: 'claude-sonnet-5-5-low',
        displayName: 'Claude Sonnet 5.5 (Low)',
        group: 'Claude',
        thinkingBadge: 'New',
        remainingFraction: 0.48,
      ),
      OfficialModelOption(
        id: 'claude-sonnet-5-5-medium',
        displayName: 'Claude Sonnet 5.5 (Medium)',
        group: 'Claude',
        thinkingBadge: 'New',
        remainingFraction: 0.48,
      ),
      OfficialModelOption(
        id: 'gemini-pro-orchestrator-neon',
        displayName: 'Orchestrator (Neon)',
        group: 'Orchestrator',
        thinkingBadge: 'New',
        remainingFraction: 0.58,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MessageCard(
                msg: AgentMessage(
                  stepIndex: 1,
                  source: 'USER_EXPLICIT',
                  msgType: 'USER_INPUT',
                  status: 'SENT',
                  content: '帮我看下时间',
                  thinking: '',
                  toolCalls: const [],
                  timestamp: DateTime.now().toIso8601String(),
                ),
                isDark: true,
                resolveMediaUrl: (p) => p,
                onDownloadFile: (_, {filename}) {},
                onOpenUrl: (_) {},
              ),
              MessageCard(
                msg: AgentMessage(
                  stepIndex: 2,
                  source: 'MODEL',
                  msgType: 'PLANNER_RESPONSE',
                  status: 'DONE',
                  content: '普通回复内容',
                  thinking: '',
                  toolCalls: const [],
                  timestamp: DateTime.now().toIso8601String(),
                  model: 'gemini-4-neon-high',
                ),
                isDark: true,
                resolveMediaUrl: (p) => p,
                onDownloadFile: (_, {filename}) {},
                onOpenUrl: (_) {},
                modelLabel: 'Gemini 4 Neon (High)',
              ),
              MessageCard(
                msg: const AgentMessage(
                  stepIndex: 3,
                  source: 'SYSTEM',
                  msgType: 'ERROR_MESSAGE',
                  status: 'ERROR',
                  content: 'RESOURCE_EXHAUSTED (code 429): Third-party quota reached.',
                  thinking: '',
                  toolCalls: [],
                  timestamp: '',
                ),
                isDark: true,
                resolveMediaUrl: (p) => p,
                onDownloadFile: (_, {filename}) {},
                onOpenUrl: (_) {},
                onSwitchModel: () => switchFromErrorTapped = true,
              ),
              Builder(
                builder: (ctx) => BottomInputBar(
                  inputController: controller,
                  isConnected: true,
                  isThinking: false,
                  canWrite: true,
                  isDark: true,
                  pendingAttachments: const [],
                  onRemoveAttachment: (_) {},
                  onShowAddContext: () {},
                  onSendMessage: () {},
                  onStopTask: () {},
                  activeModelLabel: 'Gemini 4 Neon (High)',
                  isModelSwitchPending: false,
                  onPickModel: () => ModelPickerSheet.show(
                    ctx,
                    isDark: true,
                    models: catalog,
                    activeModel: 'gemini-4-neon-high',
                    pendingModel: '',
                    onSelectModel: (id) => pickedModel = id,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // 1. 消息显示时间戳，模型信息隐性收进 Tooltip（明面仅输入栏胶囊显示模型名），429 卡片展示切换模型按钮
    expect(find.byKey(const ValueKey('user_msg_timestamp')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant_msg_timestamp')), findsOneWidget);
    expect(find.byTooltip('使用模型: Gemini 4 Neon (High)'), findsOneWidget);
    expect(find.text('Gemini 4 Neon (High)'), findsOneWidget);
    expect(find.text('切换模型'), findsOneWidget);
    await tester.tap(find.text('切换模型'));
    await tester.pump();
    expect(switchFromErrorTapped, true);

    // 2. 点击输入栏模型胶囊，按系列折叠展示，默认展开当前 Gemini 4 Neon 二级思考强度
    await tester.tap(find.text('Gemini 4 Neon (High)').last);
    await tester.pumpAndSettle();
    expect(find.text('切换当前会话模型'), findsOneWidget);
    expect(find.text('Neon'), findsOneWidget);
    expect(find.text('Gemini 4 Neon'), findsOneWidget);
    expect(find.text('Sonnet 5.5'), findsOneWidget);
    expect(find.text('当前·High'), findsAtLeastNWidgets(1));
    expect(find.text('82%'), findsAtLeastNWidgets(1));
    expect(find.text('48%'), findsOneWidget);

    // 3. 点击 Sonnet 5.5 展开其二级菜单，右侧显示完整名，选择 Medium 挡位
    await tester.tap(find.text('Sonnet 5.5'));
    await tester.pumpAndSettle();
    expect(find.text('Claude Sonnet 5.5'), findsOneWidget);
    expect(find.text('Low'), findsOneWidget);
    expect(find.text('Medium'), findsOneWidget);
    await tester.tap(find.text('Medium'));
    await tester.pumpAndSettle();
    expect(pickedModel, 'claude-sonnet-5-5-medium');
  });

  testWidgets('QuotaDrawer 支持图钉按钮与长按菜单切换置顶，只读权限隐藏置顶按钮', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final toggled = <(String, bool)>[];

    Widget buildDrawer({required bool canWrite}) {
      return MaterialApp(
        home: Scaffold(
          body: QuotaDrawer(
            nodes: [
              HostNode(
                id: 'win',
                name: 'Windows PC',
                isOnline: true,
                engineAlive: true,
                canWrite: canWrite,
              ),
            ],
            selectedNode: 'win',
            onSwitchNode: (_) {},
            quotaData: null,
            isLoadingQuota: false,
            onRequestQuota: () {},
            canWrite: canWrite,
            onNewSession: () {},
            projects: const {},
            generalSessions: const [
              SessionItem(id: 'g1', title: '待置顶对话', isPinned: false),
              SessionItem(id: 'g2', title: '已置顶对话', isPinned: true),
            ],
            activeSessionId: 'g1',
            onSwitchSession: (_) {},
            onTogglePinSession: (s) => toggled.add((s.id, s.isPinned)),
            onDeleteSession: (_) {},
            isDark: true,
            onToggleTheme: (_) {},
            onSelectAccentTheme: (_) {},
            isPermanentSidebar: true,
          ),
        ),
      );
    }

    await tester.pumpWidget(buildDrawer(canWrite: true));
    await tester.pump();

    // 不再在会话行右下角渲染过小的独立图钉按钮，改为宽屏三点菜单统一收纳
    expect(find.byIcon(Icons.push_pin_outlined), findsNothing);

    // 1. 宽屏点击三点菜单并选择「置顶」触发回调
    await tester.tap(find.byKey(const ValueKey('session_more_g1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('置顶'));
    await tester.pumpAndSettle();
    expect(toggled.last, ('g1', false));

    // 2. 长按已置顶会话弹出底部菜单并点击「取消置顶」
    await tester.longPress(find.text('已置顶对话').last);
    await tester.pumpAndSettle();
    expect(find.text('取消置顶'), findsOneWidget);
    await tester.tap(find.text('取消置顶'));
    await tester.pumpAndSettle();
    expect(toggled.last, ('g2', true));

    // 3. 只读权限下，展开三点菜单仅显示复制项，隐藏置顶/重命名等写操作
    await tester.pumpWidget(buildDrawer(canWrite: false));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('session_more_g1')));
    await tester.pumpAndSettle();
    expect(find.text('复制标题'), findsOneWidget);
    expect(find.text('复制会话 ID'), findsOneWidget);
    expect(find.text('置顶'), findsNothing);
    expect(find.text('重命名'), findsNothing);
  });

  testWidgets('CodeBlockWidget 遵循 MediaQuery.textScaler 按比例缩放代码字号', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: Scaffold(
            body: CodeBlockWidget(
              code: 'print("hello")',
              language: 'python',
              isDark: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final codeText = tester.widget<Text>(
      find.byWidgetPredicate(
        (w) => w is Text && (w.textSpan?.toPlainText().contains('print("hello")') ?? false),
      ),
    );
    expect(codeText.textSpan?.style?.fontSize, closeTo(12.5, 0.01));
    expect(
      MediaQuery.textScalerOf(tester.element(find.byWidget(codeText))).scale(12.5),
      closeTo(12.5 * 1.4, 0.01),
    );
  });

  testWidgets('ChangeReviewSheet 行级 Diff 在窄屏下默认随容器自动折行且支持切换单行横滚', (tester) async {
    const longLine =
        '+这是一段非常非常长的行级 Diff 修改内容，用于在窄屏或收窄浏览器窗口时验证文本是否会自动折行完整显示而不会向右溢出被裁切掉。';
    const changes = SessionChangesData(
      sessionId: 's-wrap',
      totalFiles: 1,
      totalAdded: 1,
      totalRemoved: 1,
      files: [
        SessionFileChange(
          filePath: 'lib/demo/long_diff.dart',
          fileName: 'long_diff.dart',
          directory: 'lib/demo',
          editCount: 1,
          addedLines: 1,
          removedLines: 1,
          hunks: [
            SessionEditHunk(
              hunkId: 'h-wrap',
              stepIndex: 5,
              toolName: 'edit_file',
              startLine: 10,
              endLine: 12,
              addedLines: 1,
              removedLines: 1,
              beforeText: 'old line',
              afterText: 'new long line',
              unifiedDiff: '@@ -10,1 +10,1 @@\n-old line\n$longLine',
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(320, 760)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 700,
                child: ChangeReviewSheet(
                  initialSessionChanges: changes,
                  initialFilePath: 'lib/demo/long_diff.dart',
                  onFillPrompt: (_) {},
                  onSendPrompt: (_) async => null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // `.dart` 文件默认进入行级 Diff 模式，且默认开启自动换行
    expect(find.text('自动换行'), findsOneWidget);
    final diffTextFinder = find.text(longLine);
    expect(diffTextFinder, findsOneWidget);

    // 默认自动换行时不应存在横向滚动容器包裹 Diff 文本，且文本宽不超过窄屏容器并发生多行折行
    expect(
      find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      ),
      findsNothing,
    );
    final diffSize = tester.getSize(diffTextFinder);
    expect(diffSize.width, lessThanOrEqualTo(320));
    expect(diffSize.height, greaterThan(30));

    // Diff 正文由全局统一 SelectionArea 承载划词引用/标注，点击不再弹出旧批注框
    expect(find.byType(SelectionArea), findsAtLeastNWidgets(1));

    // 点击切换到「单行横滚」模式
    await tester.tap(find.text('自动换行'));
    await tester.pumpAndSettle();
    expect(find.text('单行横滚'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      ),
      findsOneWidget,
    );
  });

  testWidgets('MessageCard 渲染插件 Rich Presence 卡片、Gmail 重登引导、MCP 工具胶囊并忽略代码块内示例标签', (tester) async {
    String? submittedReply;
    const msg = AgentMessage(
      stepIndex: 20,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: 'Gmail 授权已过期，请先重新登录：\n\n'
          '<plugin-card catalog-id="gmail"></plugin-card>\n\n'
          '代码说明中的示例标签不应触发卡片：`<plugin-card catalog-id="canva"></plugin-card>`',
      thinking: '',
      toolCalls: [
        ToolCallItem(
          name: 'run_command',
          args: {
            'CommandLine': 'gmail readonly search "is:unread" --max 5',
            'toolSummary': '查询未读邮件',
          },
        ),
        ToolCallItem(
          name: 'call_mcp_tool',
          args: {
            'ServerName': 'cloudflare_cloudflare',
            'ToolName': 'docs',
          },
        ),
        ToolCallItem(
          name: 'list_plugin_accounts',
          args: {},
        ),
      ],
      timestamp: '',
    );

    // 确认解析器跳过行内代码里的 canva，只提取真实 gmail 标签
    final parsedCards = RichPresenceParser.extractPluginCards(msg.content);
    expect(parsedCards.length, 1);
    expect(parsedCards.first.slug, 'gmail');
    expect(parsedCards.first.isAuthRequired, true);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageCard(
              msg: msg,
              isDark: true,
              nodeName: 'Windows PC',
              resolveMediaUrl: (p) => p,
              onDownloadFile: (_, {filename}) {},
              onOpenUrl: (_) {},
              onOpenToolDetail: (_, __) {},
              onSubmitQuickReply: (reply) async {
                submittedReply = reply;
                return null;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 工具胶囊呈现专属插件/MCP 标签
    expect(find.text('Gmail: 查询未读邮件'), findsOneWidget);
    expect(find.text('MCP: cloudflare/docs'), findsOneWidget);
    expect(find.text('检查插件账号'), findsOneWidget);

    // 2. Gmail 插件卡片展示登录提示、节点名称及重试按钮，不出现裸 <plugin-card> 文本或误解析的 Canva 卡片
    expect(find.text('Gmail'), findsOneWidget);
    expect(find.text('需重新登录'), findsOneWidget);
    expect(find.textContaining('【Windows PC】'), findsOneWidget);
    expect(find.text('Canva'), findsNothing);

    // 3. 点击「我已登录，重试」触发快捷回复并切换为已通知状态
    await tester.tap(find.text('我已登录，重试'));
    await tester.pumpAndSettle();
    expect(submittedReply, contains('Gmail'));
    expect(find.text('已通知重试'), findsOneWidget);
  });

  testWidgets('MessageCard 对无插件标签的浏览器人机验证场景渲染人工接管提示卡片', (tester) async {
    String? reply;
    const msg = AgentMessage(
      stepIndex: 21,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '当前结账页触发了 PAYMENT_REQUIRED，请在浏览器中完成支付后通知我继续。',
      thinking: '',
      toolCalls: [
        ToolCallItem(name: 'webview_browser', args: {}),
      ],
      timestamp: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageCard(
              msg: msg,
              isDark: false,
              nodeName: 'Steam Deck',
              resolveMediaUrl: (p) => p,
              onDownloadFile: (_, {filename}) {},
              onOpenUrl: (_) {},
              onSubmitQuickReply: (text) async {
                reply = text;
                return null;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('浏览器操作'), findsOneWidget);
    expect(find.text('需要宿主机浏览器人工接管'), findsOneWidget);
    expect(find.textContaining('【Steam Deck】'), findsOneWidget);

    await tester.tap(find.text('我已处理，继续'));
    await tester.pumpAndSettle();
    expect(reply, contains('继续执行'));
    expect(find.text('已通知继续执行'), findsOneWidget);
  });

  testWidgets('FileViewerSheet 嵌入式模式支持行号高亮、Markdown 渲染切换与独立下载按钮', (tester) async {
    var downloadCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 520,
            height: 640,
            child: FileViewerSheet(
              rootId: 'scratch',
              name: 'guide.md',
              path: 'docs/guide.md',
              content: '# 标题一\n\n第二行正文\n第三行重点',
              totalLines: 4,
              truncated: false,
              size: 64,
              canWrite: true,
              isEmbedded: true,
              highlightStartLine: 3,
              highlightEndLine: 4,
              onDownload: () => downloadCount++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 指定行号高亮时应默认停留在源码视图，嵌入式模式收敛为单行路径条且不重复显示元信息块
    expect(find.textContaining('L3-L4'), findsOneWidget);
    expect(find.textContaining('共 4 行'), findsNothing);
    expect(find.text('第三行重点'), findsOneWidget);
    expect(find.byTooltip('切换 Markdown 预览'), findsOneWidget);

    // 切换到 Markdown 渲染视图
    await tester.tap(find.byTooltip('切换 Markdown 预览'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('切换源码视图'), findsOneWidget);
    expect(find.text('标题一'), findsOneWidget);

    // 点击独立下载按钮
    await tester.tap(find.byTooltip('下载文件'));
    await tester.pump();
    expect(downloadCount, 1);
  });

  testWidgets('FileViewerSheet 支持在文件夹中显示(定位文件)按钮与绝对路径判定', (tester) async {
    expect(FileViewerSheet.isWindowsAbsolutePath(r'D:\Projects\a.txt'), isTrue);
    expect(FileViewerSheet.isWindowsAbsolutePath('C:/Users/demo/b.pdf'), isTrue);
    expect(FileViewerSheet.isWindowsAbsolutePath('docs/guide.md'), isFalse);

    var revealCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 520,
            height: 640,
            child: FileViewerSheet(
              rootId: 'scratch',
              name: 'guide.md',
              path: 'docs/guide.md',
              content: 'hello',
              totalLines: 1,
              truncated: false,
              size: 5,
              isEmbedded: true,
              onDownload: () {},
              onRevealInExplorer: () => revealCount++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('在文件夹中显示'), findsOneWidget);
    await tester.tap(find.byTooltip('在文件夹中显示'));
    await tester.pump();
    expect(revealCount, 1);
  });

  testWidgets('MessageCard 对话文件卡片优先触发智能预览并保留独立下载按钮，二进制包直接下载', (tester) async {
    String? openedPath;
    String? downloadedPath;

    const msg = AgentMessage(
      stepIndex: 30,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已生成脚本与打包产物：\n'
          '脚本路径：C:/repo/script.py\n'
          '打包产物：C:/repo/release.zip',
      thinking: '',
      toolCalls: [],
      timestamp: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageCard(
              msg: msg,
              isDark: true,
              resolveMediaUrl: (p) => p,
              onOpenFile: (p, {filename}) => openedPath = p,
              onDownloadFile: (p, {filename}) => downloadedPath = p,
              onOpenUrl: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 点击 script.py 文件卡片的「预览」按钮应走 onOpenFile 而不是 onDownloadFile
    await tester.tap(find.text('预览'));
    await tester.pump();
    expect(openedPath, contains('script.py'));
    expect(downloadedPath, isNull);

    // 点击卡片右侧独立下载图标应触发 onDownloadFile
    await tester.tap(find.byTooltip('下载文件'));
    await tester.pump();
    expect(downloadedPath, contains('script.py'));

    // 点击二进制文件 release.zip 卡片上的「下载」按钮直接触发下载
    openedPath = null;
    downloadedPath = null;
    await tester.tap(find.text('下载'));
    await tester.pump();
    expect(openedPath, isNull);
    expect(downloadedPath, contains('release.zip'));
  });

  testWidgets('TerminalPanel 建立 PTY WebSocket 后渲染终端并支持快捷键与 Deck 接入当前会话', (tester) async {
    final incoming = StreamController<dynamic>.broadcast();
    final sentFrames = <Map<String, dynamic>>[];
    Uri? connectedUri;
    final fakeChannel = _FakeTerminalWsChannel(
      incoming: incoming,
      onSend: (raw) {
        if (raw is String) {
          sentFrames.add(Map<String, dynamic>.from(jsonDecode(raw) as Map));
        }
      },
    );
    addTearDown(() async {
      await incoming.close();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 560,
            height: 620,
            child: TerminalPanel(
              serverConfig: const ServerConfig('https://hub.example.com'),
              tokenStore: MemoryTokenStore(initialAccess: 'tok-test'),
              nodeId: 'deck-node',
              nodeName: 'Steam Deck',
              initialCwd: '/home/user/work',
              activeSessionId: 'sid-deck-42',
              isEmbedded: true,
              wsConnectOverride: (uri, {headers}) {
                connectedUri = uri;
                return fakeChannel;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(connectedUri?.path, '/ws/v2/nodes/deck-node/terminal');
    expect(connectedUri?.queryParameters['cwd'], '/home/user/work');

    // 服务端返回 ready + output 帧
    incoming.add(jsonEncode({
      'type': 'ready',
      'shell': 'bash',
      'platform': 'deck',
      'cwd': '/home/user/work',
    }));
    incoming.add(jsonEncode({
      'type': 'output',
      'data': 'deck@steamdeck:~/work\$ ',
    }));
    await tester.pumpAndSettle();

    expect(find.text('Steam Deck · bash'), findsOneWidget);
    expect(find.text('接入当前会话'), findsOneWidget);
    expect(find.text('/rewind'), findsOneWidget);

    // 点击「接入当前会话」应发送 agy --conversation=sid-deck-42\r
    await tester.tap(find.text('接入当前会话'));
    await tester.pump();
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == 'agy --conversation=sid-deck-42\r'),
      true,
    );

    // 点击 Ctrl+C 和滚动到可视区域后的 /rewind 快捷键应发送对应控制序列
    await tester.tap(find.text('Ctrl+C'));
    await tester.ensureVisible(find.text('/rewind'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('/rewind'));
    await tester.pump();
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == '\x03'),
      true,
    );
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == '/rewind\r'),
      true,
    );

    // 验证 TerminalView 配置了 AgyMono 等宽回退链
    final termView = tester.widget<TerminalView>(find.byType(TerminalView));
    expect(termView.textStyle.fontFamilyFallback, contains('AgyMono'));
    expect(termView.autofocus, true);

    // 切换到全键盘模式，验证 F1-F12 功能区、Home/End 及粘滞修饰键（Ctrl+L -> \x0c）
    await tester.tap(find.text('全键盘'));
    await tester.pumpAndSettle();
    expect(find.text('快捷栏'), findsOneWidget);
    expect(find.text('F1'), findsOneWidget);
    expect(find.text('F5'), findsOneWidget);
    expect(find.text('F12'), findsOneWidget);
    expect(find.text('Shift'), findsOneWidget);

    await tester.tap(find.text('F5'));
    await tester.pump();
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == '\x1b[15~'),
      true,
    );

    // 点亮 Ctrl 粘滞键后点击字母 L，应发送 \x0c 并自动复位 Ctrl
    await tester.tap(find.text('Ctrl'));
    await tester.pump();
    await tester.tap(find.text('L'));
    await tester.pump();
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == '\x0c'),
      true,
    );

    // 再切回快捷栏模式
    await tester.tap(find.text('快捷栏'));
    await tester.pumpAndSettle();
    expect(find.text('全键盘'), findsOneWidget);
    expect(find.text('F5'), findsNothing);
    expect(connectedUri?.queryParameters.containsKey('token'), false);
  });

  testWidgets('TerminalPanel 全键盘修饰键对方向键/退格/系统输入生效且切回快捷栏复位 Shift', (tester) async {
    final incoming = StreamController<dynamic>.broadcast();
    final sentFrames = <Map<String, dynamic>>[];
    final fakeChannel = _FakeTerminalWsChannel(
      incoming: incoming,
      onSend: (raw) {
        if (raw is String) {
          sentFrames.add(Map<String, dynamic>.from(jsonDecode(raw) as Map));
        }
      },
    );
    addTearDown(() async {
      await incoming.close();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 420,
            height: 520,
            child: TerminalPanel(
              serverConfig: const ServerConfig('https://hub.example.com'),
              tokenStore: MemoryTokenStore(initialAccess: 'tok-test'),
              nodeId: 'win-node',
              nodeName: 'Windows',
              isEmbedded: true,
              wsConnectOverride: (uri, {headers}) => fakeChannel,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    incoming.add(jsonEncode({
      'type': 'ready',
      'shell': 'pwsh',
      'platform': 'windows',
      'cwd': r'C:\work',
    }));
    await tester.pumpAndSettle();

    // 展开全键盘：Ctrl + ← 应发送 \x1b[1;5D
    await tester.tap(find.text('全键盘'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ctrl'));
    await tester.pump();
    await tester.tap(find.text('←'));
    await tester.pump();
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == '\x1b[1;5D'),
      true,
    );

    // Alt + ⌫ 应发送 \x1b\x7f
    await tester.tap(find.text('Alt'));
    await tester.pump();
    await tester.tap(find.text('⌫'));
    await tester.pump();
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == '\x1b\x7f'),
      true,
    );

    // 点亮 Shift 后模拟终端输出小写字母 a，应应用 Shift 发送大写 A 并复位 Shift
    await tester.tap(find.text('Shift'));
    await tester.pump();
    final termView = tester.widget<TerminalView>(find.byType(TerminalView));
    termView.terminal.textInput('a');
    await tester.pump();
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == 'A'),
      true,
    );

    // 再次点亮 Shift 后直接切回快捷栏，点击 Tab 应发送普通 \t 而非残留的 \x1b[Z
    await tester.tap(find.text('Shift'));
    await tester.pump();
    await tester.tap(find.text('快捷栏'));
    await tester.pumpAndSettle();
    sentFrames.clear();
    await tester.tap(find.text('Tab'));
    await tester.pump();
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == '\t'),
      true,
    );
    expect(
      sentFrames.any((f) => f['type'] == 'input' && f['data'] == '\x1b[Z'),
      false,
    );
  });

  testWidgets('TerminalPanel 4401 刷新期间手动重连不覆盖新连接，且极矮屏展开全键盘不溢出', (tester) async {
    final channels = <_FakeTerminalWsChannel>[];
    final controllers = <StreamController<dynamic>>[];
    final sentByConn = <int, List<Map<String, dynamic>>>{};
    final refreshCompleter = Completer<bool>();
    final liveStates = <bool>[];
    var connIdx = 0;

    addTearDown(() async {
      for (final c in controllers) {
        if (!c.isClosed) await c.close();
      }
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 210, // 模拟横屏手机弹出键盘后的极矮可用高度
            child: TerminalPanel(
              serverConfig: const ServerConfig('https://hub.example.com'),
              tokenStore: MemoryTokenStore(initialAccess: 'tok-test'),
              onRefreshAuth: () => refreshCompleter.future,
              nodeId: 'win-node',
              nodeName: 'Windows',
              isEmbedded: true,
              onConnectionChanged: liveStates.add,
              wsConnectOverride: (uri, {headers}) {
                final idx = connIdx++;
                final ctrl = StreamController<dynamic>.broadcast();
                controllers.add(ctrl);
                sentByConn[idx] = [];
                final ch = _FakeTerminalWsChannel(
                  incoming: ctrl,
                  onSend: (raw) {
                    if (raw is String) {
                      sentByConn[idx]!.add(Map<String, dynamic>.from(jsonDecode(raw) as Map));
                    }
                  },
                );
                channels.add(ch);
                return ch;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(channels.length, 1);

    // 极矮屏幕下展开全键盘不应触发 RenderFlex overflow
    await tester.tap(find.text('全键盘'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 模拟连接 0 因 4401 关闭并卡在异步 refreshCompleter
    channels[0].closeCodeOverride = 4401;
    await controllers[0].close();
    await tester.pump();

    // 在刷新尚未返回前用户手动点击「重新连接终端」，立即开启连接 1
    await tester.tap(find.byTooltip('重新连接终端'));
    await tester.pump();
    expect(channels.length, 2);

    controllers[1].add(jsonEncode({
      'type': 'ready',
      'shell': 'pwsh',
      'platform': 'windows',
      'cwd': r'C:\work',
    }));
    await tester.pump();
    expect(liveStates.last, true);

    // 此时旧连接的刷新终于完成，不得覆盖连接 1
    refreshCompleter.complete(true);
    await tester.pump();
    expect(channels.length, 2);
  });

  testWidgets('ToolApprovalDock 支持编辑命令、选择授权范围、拒绝附言与只读权限拦截且矮屏不溢出', (tester) async {
    final recorded = <({bool allow, String scope, String denyReason, String? editedTarget})>[];
    const items = [
      ToolApprovalItem(
        approvalId: 'traj-1:3:permission',
        sessionId: 's1',
        trajectoryId: 'traj-1',
        stepIndex: 3,
        interactionKind: 'permission',
        rawInteractionField: 'permission',
        category: 'command',
        title: '终端命令权限审批',
        actionLabel: 'Run command',
        target: 'npm run build',
        cwd: r'C:\repo\web',
        reason: '命令包含构建脚本触发确认',
        shellName: 'pwsh',
        canRemember: true,
        allowedScopes: ['once', 'conversation', 'workspace'],
        suggestedPersistPattern: 'npm run *',
        editableCommand: true,
      ),
      ToolApprovalItem(
        approvalId: 'traj-1:4:mcp',
        sessionId: 's1',
        trajectoryId: 'traj-1',
        stepIndex: 4,
        interactionKind: 'mcp',
        rawInteractionField: 'mcp',
        category: 'mcp',
        title: 'MCP 工具审批',
        target: 'github/list_issues',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BottomInputBar(
            inputController: TextEditingController(),
            isConnected: true,
            isThinking: true,
            canWrite: true,
            isDark: true,
            pendingAttachments: const [],
            onRemoveAttachment: (_) {},
            onShowAddContext: () {},
            onSendMessage: () {},
            onStopTask: () {},
            approvalBar: ToolApprovalDock(
              approvals: items,
              resolvingIds: const {},
              canWrite: true,
              isDark: true,
              onResolve: (
                item, {
                required bool allow,
                String scope = 'once',
                String denyReason = '',
                String? editedTarget,
              }) async {
                recorded.add((
                  allow: allow,
                  scope: scope,
                  denyReason: denyReason,
                  editedTarget: editedTarget,
                ));
                return null;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('终端命令权限审批'), findsOneWidget);
    expect(find.text('队列 1/2'), findsOneWidget);
    expect(find.text('npm run build'), findsOneWidget);
    expect(find.text('本会话允许'), findsOneWidget);

    // 切换授权范围并编辑命令后允许
    await tester.tap(find.text('本会话允许'));
    await tester.pump();
    await tester.tap(find.byTooltip('编辑命令后再允许'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'npm run build -- --profile');
    await tester.pump();
    await tester.tap(find.text('本会话允许').last);
    await tester.pump();

    expect(recorded.length, 1);
    expect(recorded.first.allow, true);
    expect(recorded.first.scope, 'conversation');
    expect(recorded.first.editedTarget, 'npm run build -- --profile');

    // 打开拒绝附言并提交拒绝
    await tester.tap(find.byTooltip('添加拒绝附言'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, '可选：告诉 Agent 拒绝原因或替代方案...'), '先只跑单测');
    await tester.pump();
    await tester.tap(find.text('拒绝'));
    await tester.pump();

    expect(recorded.length, 2);
    expect(recorded[1].allow, false);
    expect(recorded[1].denyReason, '先只跑单测');

    // 只读模式 + 极矮横屏无溢出且隐藏操作按钮
    tester.view.physicalSize = const Size(568, 320);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: BottomInputBar(
              inputController: TextEditingController(),
              isConnected: true,
              isThinking: true,
              canWrite: false,
              isDark: false,
              pendingAttachments: const [],
              onRemoveAttachment: (_) {},
              onShowAddContext: () {},
              onSendMessage: () {},
              onStopTask: () {},
              approvalBar: ToolApprovalDock(
                approvals: items,
                resolvingIds: const {},
                canWrite: false,
                isDark: false,
                onResolve: (
                  _, {
                  required bool allow,
                  String scope = 'once',
                  String denyReason = '',
                  String? editedTarget,
                }) async =>
                    null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('当前账号为只读权限，无权远程审批此操作。'), findsOneWidget);
    expect(find.text('拒绝'), findsNothing);
  });

  testWidgets('TerminalPanel 在提供 onMinimize 与 onClose 时分离渲染收起与结束会话按钮且互不误触', (tester) async {
    final incoming = StreamController<dynamic>.broadcast();
    final fakeChannel = _FakeTerminalWsChannel(
      incoming: incoming,
      onSend: (_) {},
    );
    addTearDown(() async {
      await incoming.close();
    });

    var minimizeCount = 0;
    var closeCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 640,
            child: TerminalPanel(
              serverConfig: const ServerConfig('https://hub.example.com'),
              tokenStore: MemoryTokenStore(initialAccess: 'tok-test'),
              nodeId: 'deck-node',
              nodeName: 'Deck',
              isEmbedded: true,
              onMinimize: () => minimizeCount += 1,
              onClose: () => closeCount += 1,
              wsConnectOverride: (uri, {headers}) => fakeChannel,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    incoming.add(jsonEncode({
      'type': 'ready',
      'shell': 'bash',
      'platform': 'deck',
      'cwd': '/home/user',
    }));
    await tester.pumpAndSettle();

    expect(find.byTooltip('收起终端（后台保持运行）'), findsOneWidget);
    expect(find.byTooltip('结束终端会话'), findsOneWidget);
    expect(find.byTooltip('关闭终端'), findsNothing);

    await tester.tap(find.byTooltip('收起终端（后台保持运行）'));
    await tester.pump();
    expect(minimizeCount, 1);
    expect(closeCount, 0);

    await tester.tap(find.byTooltip('结束终端会话'));
    await tester.pump();
    expect(minimizeCount, 1);
    expect(closeCount, 1);
  });

  testWidgets('NodePowerBanner 正确渲染待命、多任务监听与倒计时状态并响应取消', (tester) async {
    final parsed = NodePowerStatus.fromJson({
      'supported': true,
      'enabled': true,
      'action': 'sleep',
      'state': 'countdown',
      'running_sessions': 0,
      'queued_messages': 0,
      'pending_approvals': 0,
      'remaining_seconds': 42,
      'armed_by': 'alice',
    });
    expect(parsed.actionLabel, '睡眠');
    expect(parsed.isCountdown, isTrue);
    expect(parsed.remainingSeconds, 42);

    var cancelCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              NodePowerBanner(
                nodeName: 'Windows PC',
                status: const NodePowerStatus(
                  enabled: true,
                  action: 'shutdown',
                  state: 'armed',
                  runningSessions: 2,
                  pendingApprovals: 1,
                  queuedMessages: 3,
                ),
                isDark: true,
                isUpdating: false,
                maxContentWidth: 800,
                onCancel: () => cancelCount += 1,
              ),
              NodePowerBanner(
                nodeName: 'Windows PC',
                status: parsed,
                isDark: false,
                isUpdating: false,
                maxContentWidth: 800,
                onCancel: () => cancelCount += 1,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('2 个运行中、1 个待审批、3 条排队'), findsOneWidget);
    expect(find.textContaining('将在 42s 后自动睡眠'), findsOneWidget);

    await tester.tap(find.text('取消').first);
    await tester.pump();
    expect(cancelCount, 1);
  });

  testWidgets('QuotaDrawer 常驻侧边栏会为会话标题保留充足宽度不被时间戳挤压', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const longTitle = '排查电源睡眠与网卡节能设置诊断任务';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: ResponsiveLayout.permanentSidebarWidth,
            height: 800,
            child: QuotaDrawer(
              nodes: const [
                HostNode(id: 'win', name: 'Alice PC', isOnline: true, engineAlive: true, canWrite: true, canDelete: true),
              ],
              selectedNode: 'win',
              onSwitchNode: (_) {},
              quotaData: null,
              isLoadingQuota: false,
              onRequestQuota: () {},
              onNewSession: () {},
              projects: const {
                '工作区': [
                  SessionItem(
                    id: 'sess-long-title',
                    title: longTitle,
                    updatedAt: '2026-11-22',
                  ),
                ],
              },
              generalSessions: const [],
              activeSessionId: 'sess-long-title',
              runningSessionIds: const {},
              canWrite: true,
              canDelete: true,
              onSwitchSession: (_) {},
              onDeleteSession: (_) {},
              onTogglePinSession: (_) {},
              isDark: true,
              onToggleTheme: (_) {},
              onSelectAccentTheme: (_) {},
              isPermanentSidebar: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleFinder = find.text(longTitle);
    final timeFinder = find.text('2026-11-22');
    expect(titleFinder, findsOneWidget);
    expect(timeFinder, findsOneWidget);

    final titleRect = tester.getRect(titleFinder);
    final timeRect = tester.getRect(timeFinder);
    expect(titleRect.width, greaterThanOrEqualTo(180.0));
    expect(titleRect.bottom, lessThanOrEqualTo(timeRect.top + 2.0));
  });

  testWidgets('QuotaDrawer 支持在按项目与按活跃分组间切换，并按运行中/已置顶/今日/近7天/更早分类排序', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SidebarGroupBy? changedTo;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: ResponsiveLayout.permanentSidebarWidth,
            height: 850,
            child: QuotaDrawer(
              nodes: const [
                HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true, canWrite: true),
              ],
              selectedNode: 'win',
              onSwitchNode: (_) {},
              quotaData: null,
              isLoadingQuota: false,
              onRequestQuota: () {},
              onNewSession: () {},
              nowProvider: () => DateTime(2026, 11, 27, 15, 0),
              onGroupByChanged: (mode) => changedTo = mode,
              projects: const {
                'ProjA': [
                  SessionItem(
                    id: 's_run',
                    title: '正在构建任务',
                    updatedAt: '2026-11-27',
                    lastModified: '2026-11-27T14:55:00',
                    isRunning: true,
                  ),
                  SessionItem(
                    id: 's_today_old',
                    title: '今日较早会话',
                    updatedAt: '2026-11-27',
                    lastModified: '2026-11-27T09:10:00',
                  ),
                ],
                'ProjB': [
                  SessionItem(
                    id: 's_pin',
                    title: '置顶待办会话',
                    updatedAt: '2026-11-20',
                    lastModified: '2026-11-20T10:00:00',
                    isPinned: true,
                  ),
                  SessionItem(
                    id: 's_recent',
                    title: '三天前讨论',
                    updatedAt: '2026-11-24',
                    lastModified: '2026-11-24T12:00:00',
                  ),
                ],
              },
              generalSessions: const [
                SessionItem(
                  id: 's_today_new',
                  title: '今日最新会话',
                  updatedAt: '2026-11-27',
                  lastModified: '2026-11-27T14:20:00',
                ),
                SessionItem(
                  id: 's_older',
                  title: '上个月旧会话',
                  updatedAt: '2026-10-15',
                  lastModified: '2026-10-15T08:00:00',
                ),
              ],
              activeSessionId: null,
              runningSessionIds: const {'s_run'},
              onSwitchSession: (_) {},
              onDeleteSession: (_) {},
              isDark: true,
              onToggleTheme: (_) {},
              onSelectAccentTheme: (_) {},
              isPermanentSidebar: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('项目列表'), findsOneWidget);
    expect(find.text('按项目'), findsOneWidget);
    expect(find.text('按活跃'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sidebar_group_by_activity')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(changedTo, SidebarGroupBy.activity);
    expect(find.text('项目列表'), findsNothing);
    expect(find.text('运行中 (1)'), findsOneWidget);
    expect(find.text('已置顶 (1)'), findsNothing);
    expect(find.text('今日活跃 (2)'), findsOneWidget);
    expect(find.text('近 7 天 (1)'), findsOneWidget);
    expect(find.text('更早 (2)'), findsOneWidget);

    expect(find.text('正在构建任务'), findsOneWidget);
    expect(find.text('今日最新会话'), findsOneWidget);
    expect(find.text('今日较早会话'), findsOneWidget);
    expect(find.text('三天前讨论'), findsOneWidget);
    // 跨项目会话展示所属项目标签
    expect(find.text('ProjA'), findsWidgets);
    expect(find.text('ProjB'), findsWidgets);

    // 今日活跃按时间倒序排列
    expect(
      tester.getTopLeft(find.text('今日最新会话')).dy,
      lessThan(tester.getTopLeft(find.text('今日较早会话')).dy),
    );

    // 「更早」默认折叠，点击分节头后展开（含置顶但已超过 7 天的会话）
    expect(find.text('置顶待办会话'), findsNothing);
    expect(find.text('上个月旧会话'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('activity_section_older')));
    await tester.tap(find.byKey(const ValueKey('activity_section_older')));
    await tester.pump();
    expect(find.text('置顶待办会话'), findsOneWidget);
    expect(find.text('上个月旧会话'), findsOneWidget);

    // 切回「按项目」
    await tester.tap(find.byKey(const ValueKey('sidebar_group_by_project')));
    await tester.pump();
    expect(changedTo, SidebarGroupBy.project);
    expect(find.text('项目列表'), findsOneWidget);
  });

  test('SidebarPrefsController 持久化与恢复侧边栏 GroupBy 偏好', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(sidebarPrefsProvider), SidebarGroupBy.project);
    await container.read(sidebarPrefsProvider.notifier).setGroupBy(SidebarGroupBy.activity);
    expect(container.read(sidebarPrefsProvider), SidebarGroupBy.activity);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('v2_sidebar_group_by'), 'activity');

    final restored = ProviderContainer();
    addTearDown(restored.dispose);
    restored.read(sidebarPrefsProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(restored.read(sidebarPrefsProvider), SidebarGroupBy.activity);
  });

  testWidgets('QuotaDrawer 将自动化入口置于新建会话正下方并响应点击与启用计数', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var openedCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: ResponsiveLayout.permanentSidebarWidth,
            height: 800,
            child: QuotaDrawer(
              nodes: const [
                HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true, canWrite: true),
              ],
              selectedNode: 'win',
              onSwitchNode: (_) {},
              quotaData: null,
              isLoadingQuota: false,
              onRequestQuota: () {},
              onNewSession: () {},
              projects: const {},
              generalSessions: const [],
              activeSessionId: null,
              onSwitchSession: (_) {},
              onDeleteSession: (_) {},
              isDark: true,
              onToggleTheme: (_) {},
              onSelectAccentTheme: (_) {},
              isPermanentSidebar: true,
              onOpenAutomations: () => openedCount++,
              enabledAutomationsCount: 2,
              isAutomationsOpen: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final newBtn = find.text('新建会话');
    final autoBtn = find.byKey(const ValueKey('sidebar_automations_entry'));
    final searchToggleBtn = find.byKey(const ValueKey('sidebar_search_toggle_btn'));
    final searchHint = find.text('搜索会话标题、工程或历史对话...');
    expect(newBtn, findsOneWidget);
    expect(autoBtn, findsOneWidget);
    expect(searchToggleBtn, findsOneWidget);
    // 搜索框默认收起，点击左上角全局搜索按钮后按需展开
    expect(searchHint, findsNothing);
    expect(find.descendant(of: autoBtn, matching: find.text('自动化')), findsOneWidget);
    expect(find.descendant(of: autoBtn, matching: find.text('2')), findsOneWidget);

    await tester.tap(searchToggleBtn);
    await tester.pumpAndSettle();
    expect(searchHint, findsOneWidget);

    final newRect = tester.getRect(newBtn);
    final autoRect = tester.getRect(autoBtn);
    final searchRect = tester.getRect(searchHint);
    expect(autoRect.top, greaterThan(newRect.bottom - 2.0));
    expect(autoRect.bottom, lessThan(searchRect.top + 2.0));

    await tester.tap(autoBtn);
    await tester.pump();
    expect(openedCount, 1);
  });

  testWidgets('AutomationsPanel 支持展示原生自动化、切换启停、展开历史跳会话、加载日志与可视化新建 Cron',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final items = <AutomationItem>[
      const AutomationItem(
        id: 'daily-flight',
        displayName: '每日大阪机票走势监控',
        description: '抓取各地飞大阪报价',
        enabled: true,
        cronExpr: '0 9,21 * * *',
        timezone: 'Asia/Tokyo',
        prompt: 'Check flights',
        workspacePath: 'C:/flight-monitor',
        accessGrants: ['mcp(playwright/browser_navigate)'],
        nextRunText: 'in 8h',
        lastRunAtMs: 1795830621000,
        lastRunOk: true,
        eventCount: 1,
        recentEvents: [
          AutomationRunEvent(
            eventId: 'evt-1',
            timestampMs: 1795830621000,
            ok: true,
            conversationId: 'conv-flight-1',
          ),
        ],
      ),
    ];

    String? openedSessionId;
    int? lastEnabledCount;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AutomationsPanel(
            nodeId: 'win',
            nodeName: 'Windows PC',
            isDark: true,
            canWrite: true,
            canDelete: true,
            onLoad: (_) async => AutomationListResponse(items: List.of(items)),
            onToggle: (_, id, enabled) async {
              final cur = items.firstWhere((e) => e.id == id);
              final next = AutomationItem(
                id: cur.id,
                displayName: cur.displayName,
                description: cur.description,
                enabled: enabled,
                cronExpr: cur.cronExpr,
                timezone: cur.timezone,
                prompt: cur.prompt,
                workspacePath: cur.workspacePath,
                accessGrants: cur.accessGrants,
                nextRunText: enabled ? 'in 8h' : '',
                lastRunAtMs: cur.lastRunAtMs,
                lastRunOk: cur.lastRunOk,
                eventCount: cur.eventCount,
                recentEvents: cur.recentEvents,
              );
              items[0] = next;
              return next;
            },
            onRunNow: (_, __) async => (true, 'conv-run-now', 'OK'),
            onCreate: (_, form) async {
              final created = AutomationItem(
                id: form.id,
                displayName: form.displayName,
                description: form.description,
                enabled: false,
                cronExpr: form.cronExpr,
                timezone: form.timezone,
                prompt: form.prompt,
                workspacePath: form.workspacePath,
              );
              items.add(created);
              return created;
            },
            onUpdate: (_, id, form) async => items.first,
            onDelete: (_, __) async {},
            onLoadLogs: (_, id) async => AutomationLogsResponse(
              id: id,
              lines: const ['2026-11-28 Scheduler started for CRON_TZ=Asia/Tokyo 0 9,21 * * *'],
            ),
            onOpenSession: (sid, _) => openedSessionId = sid,
            onCountChanged: (cnt) => lastEnabledCount = cnt,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('每日大阪机票走势监控'), findsOneWidget);
    expect(find.text('每天 09:00, 21:00 (Asia/Tokyo)'), findsOneWidget);
    expect(lastEnabledCount, 1);

    // 切换启停开关
    await tester.tap(find.byKey(const ValueKey('automation_toggle_daily-flight')));
    await tester.pumpAndSettle();
    expect(lastEnabledCount, 0);
    expect(find.text('未启用'), findsOneWidget);

    // 展开历史并点击打开会话
    await tester.tap(find.byKey(const ValueKey('automation_history_btn_daily-flight')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('automation_open_session_conv-flight-1')));
    await tester.pump();
    expect(openedSessionId, 'conv-flight-1');

    // 加载调度日志
    await tester.tap(find.byKey(const ValueKey('automation_logs_btn_daily-flight')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Scheduler started'), findsOneWidget);

    // 新建自动化
    await tester.tap(find.byKey(const ValueKey('automation_create_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('automation_form_name')), 'Weekly Audit');
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('automation_form_prompt')), 'Check all packages');
    await tester.tap(find.byKey(const ValueKey('automation_form_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Weekly Audit'), findsOneWidget);
  });

  testWidgets('QuotaDrawer 在底部展示已归档入口并响应点击，归档图标与提示语简洁一致', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var archivedEntryTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: ResponsiveLayout.permanentSidebarWidth,
            height: 800,
            child: QuotaDrawer(
              nodes: const [
                HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true, canWrite: true, canDelete: true),
              ],
              selectedNode: 'win',
              onSwitchNode: (_) {},
              quotaData: null,
              isLoadingQuota: false,
              onRequestQuota: () {},
              onNewSession: () {},
              canWrite: true,
              canDelete: true,
              projects: const {},
              generalSessions: const [
                SessionItem(id: 's-1', title: '待归档会话'),
              ],
              activeSessionId: null,
              onSwitchSession: (_) {},
              onDeleteSession: (_) {},
              isDark: true,
              onToggleTheme: (_) {},
              onSelectAccentTheme: (_) {},
              isPermanentSidebar: true,
              onOpenArchivedSessions: () => archivedEntryTaps++,
              archivedSessionsCount: 3,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final entry = find.byKey(const ValueKey('sidebar_archived_entry'));
    expect(entry, findsOneWidget);
    expect(find.descendant(of: entry, matching: find.text('已归档')), findsOneWidget);
    expect(find.descendant(of: entry, matching: find.text('3')), findsOneWidget);
    expect(find.textContaining('双向同步'), findsNothing);

    await tester.tap(entry);
    await tester.pump();
    expect(archivedEntryTaps, 1);

    // 宽屏点击行尾三点菜单中的「归档」弹出确认框
    await tester.tap(find.byKey(const ValueKey('session_more_s-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('归档'));
    await tester.pumpAndSettle();
    expect(find.text('归档会话？'), findsOneWidget);
    expect(find.text('确认归档'), findsOneWidget);
  });

  testWidgets('ArchivedSessionsDialog 支持搜索已归档会话、查看与一键召回', (tester) async {
    final archived = <ArchivedSessionItem>[
      const ArchivedSessionItem(
        id: 'arch-1',
        title: 'Playwright 安装指南',
        projectName: 'tools',
        updatedAt: '2026-11-22',
      ),
      const ArchivedSessionItem(
        id: 'arch-2',
        title: '网关连接排查',
        projectName: 'agy_mobile_app',
        updatedAt: '2026-11-20',
      ),
    ];
    String? restoredId;
    String? openedId;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (_) => ArchivedSessionsDialog(
                    isDark: true,
                    canWrite: true,
                    onLoad: () async => List.of(archived),
                    onRestore: (item) async {
                      restoredId = item.id;
                      return null;
                    },
                    onOpenSession: (item) => openedId = item.id,
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('已归档会话'), findsOneWidget);
    expect(find.text('Playwright 安装指南'), findsOneWidget);
    expect(find.text('网关连接排查'), findsOneWidget);
    expect(find.textContaining('双向同步'), findsNothing);

    // 搜索过滤
    await tester.enterText(find.byType(TextField), '网关');
    await tester.pumpAndSettle();
    expect(find.text('Playwright 安装指南'), findsNothing);
    expect(find.text('网关连接排查'), findsOneWidget);

    // 召回
    await tester.tap(find.byKey(const ValueKey('restore_archived_arch-2')));
    await tester.pumpAndSettle();
    expect(restoredId, 'arch-2');
    expect(find.text('网关连接排查'), findsNothing);

    // 清空搜索并点击条目打开查看
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Playwright 安装指南'));
    await tester.pumpAndSettle();
    expect(openedId, 'arch-1');
  });

  testWidgets('MessageCard 解析 agent-embed 标签为单一交互预览卡片且点击回调正常', (tester) async {
    String? openedPath;
    String? openedName;
    const msg = AgentMessage(
      stepIndex: 10,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已生成交互原型：\n<agent-embed src="file:///C:/tmp/settings_refactor_ui_preview.html" title="Settings Refactor Preview">展示侧边栏与 5 分类设置页交互。</agent-embed>',
      thinking: '',
      toolCalls: [],
      timestamp: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageCard(
            msg: msg,
            isDark: true,
            resolveMediaUrl: (p) => p,
            onDownloadFile: (_, {filename}) {},
            onOpenFile: (path, {filename}) {
              openedPath = path;
              openedName = filename;
            },
            onOpenUrl: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AgentEmbedCard), findsOneWidget);
    expect(find.text('Settings Refactor Preview'), findsOneWidget);
    expect(find.text('HTML 交互预览'), findsOneWidget);
    expect(find.text('展示侧边栏与 5 分类设置页交互。'), findsOneWidget);
    expect(find.textContaining('<agent-embed'), findsNothing);

    await tester.tap(find.text('预览'));
    await tester.pump();
    expect(openedPath, 'file:///C:/tmp/settings_refactor_ui_preview.html');
    expect(openedName, 'settings_refactor_ui_preview.html');
  });

  testWidgets('FileViewerSheet 支持 HTML 预览/源码切换与 Office 只读 Markdown 预览', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FileViewerSheet(
            rootId: 'brain',
            name: 'demo_preview.html',
            path: 'demo_preview.html',
            content: '<html><body><h1>Hello Preview</h1></body></html>',
            totalLines: 1,
            truncated: false,
            size: 48,
            canWrite: true,
            isEmbedded: true,
            onOpenExternal: () {},
            onDownload: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认处于交互预览态（非 Web 展示浏览器引导，点击切换后展示 HTML 源码）
    expect(find.textContaining('交互式 HTML 预览'), findsOneWidget);
    expect(find.byKey(const ValueKey('file_viewer_html_toggle')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('file_viewer_html_toggle')));
    await tester.pumpAndSettle();
    expect(find.textContaining('<h1>Hello Preview</h1>'), findsOneWidget);

    // Office 只读 Markdown 预览与 FileViewerSheet.show 不被 .docx 二进制检测拦截
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => FileViewerSheet.show(
                ctx,
                rootId: 'brain',
                name: 'report.docx',
                path: 'report.docx',
                content: '# 季度总结\n\n| 模块 | 进度 |\n| --- | --- |\n| 预览 | 已完成 |',
                totalLines: 5,
                truncated: false,
                size: 2048,
                canWrite: false,
                isOfficePreview: true,
                onDownloadFallback: (_) {},
              ),
              child: const Text('OpenDocx'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenDocx'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Office 文档内容预览'), findsOneWidget);
    expect(find.text('季度总结'), findsOneWidget);
    expect(find.text('已完成'), findsOneWidget);
    expect(find.text('编辑'), findsNothing);
  });

  testWidgets('QuotaDrawer 底部精简为单行控件并正确响应账号、主题与设置点击', (tester) async {
    var themeToggledTo = <bool>[];
    var settingsTapped = 0;
    var accountTapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: QuotaDrawer(
              nodes: const [
                HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true),
              ],
              selectedNode: 'win',
              onSwitchNode: (_) {},
              quotaData: null,
              isLoadingQuota: false,
              onRequestQuota: () {},
              onNewSession: () {},
              projects: const {},
              generalSessions: const [],
              activeSessionId: '',
              onSwitchSession: (_) {},
              onDeleteSession: (_) {},
              isDark: true,
              onToggleTheme: (v) => themeToggledTo.add(v),
              onSelectAccentTheme: (_) {},
              currentDisplayName: 'Tetra',
              isPermanentSidebar: true,
              onOpenSettings: () => settingsTapped += 1,
              onOpenAccountSettings: () => accountTapped += 1,
              hasAppUpdate: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('护眼强调色'), findsNothing);
    expect(find.text('夜间模式'), findsNothing);
    expect(find.text('Tetra'), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar_footer_account')), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar_footer_theme_toggle')), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar_footer_settings')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sidebar_footer_account')));
    await tester.pump();
    expect(accountTapped, 1);

    await tester.tap(find.byKey(const ValueKey('sidebar_footer_theme_toggle')));
    await tester.pump();
    expect(themeToggledTo, [false]);

    await tester.tap(find.byKey(const ValueKey('sidebar_footer_settings')));
    await tester.pump();
    expect(settingsTapped, 1);
  });

  testWidgets('SettingsView 在宽屏展示分栏 5 分类且翻译消息与输入，手机端支持两级导航', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const testUser = UserProfile(
      id: 1,
      username: 'tetra',
      displayName: 'Tetra',
      role: 'member',
      defaultNode: 'win',
    );

    // 1) 宽屏分栏弹窗
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    Widget buildHarness() {
      return AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => SettingsView.open(
                  ctx,
                  user: testUser,
                  currentUrl: 'https://gateway.example.com',
                  onSaveUrl: (_) async {},
                  onLogout: () {},
                ),
                child: const Text('OpenSettings'),
              ),
            ),
          ),
        ),
      ));
    }

    await tester.pumpWidget(buildHarness());

    await tester.tap(find.text('OpenSettings'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings_nav_general')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_nav_node')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_nav_network')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_nav_account')), findsOneWidget);
    expect(find.text('护眼强调色'), findsOneWidget);
    expect(find.text('运行中发送策略'), findsOneWidget);
    expect(find.text('发送快捷键'), findsOneWidget);
    expect(find.text('Input Box'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings_nav_account')));
    await tester.pumpAndSettle();
    expect(find.text('退出登录'), findsOneWidget);

    await tester.tap(find.byTooltip('关闭设置'));
    await tester.pumpAndSettle();

    // 2) 手机窄屏全屏两级导航
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(buildHarness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenSettings'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings_mobile_item_general')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_mobile_item_node')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_mobile_item_network')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_mobile_item_account')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings_mobile_item_general')));
    await tester.pumpAndSettle();
    expect(find.text('运行中发送策略'), findsOneWidget);
    expect(find.text('Input Box'), findsNothing);

    await tester.tap(find.byTooltip('返回分类列表'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings_mobile_item_general')), findsOneWidget);
  });

  testWidgets('SettingsView 管理员可在连接与通知中配置通知且不显示过时 Discord 教程', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const adminUser = UserProfile(
      id: 1,
      username: 'tetra',
      displayName: 'Tetra',
      role: 'admin',
      defaultNode: 'win',
    );

    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => SettingsView.open(
                  ctx,
                  user: adminUser,
                  currentUrl: 'https://gateway.example.com',
                  onSaveUrl: (_) async {},
                  onLogout: () {},
                ),
                child: const Text('OpenAdminSettings'),
              ),
            ),
          ),
        ),
      )),
    );

    await tester.tap(find.text('OpenAdminSettings'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings_nav_network')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings_discord_webhook_input')), findsNothing);
    expect(find.byKey(const ValueKey('settings_save_notify_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_discord_guide_toggle')), findsNothing);
    expect(find.textContaining('1. 打开 Discord'), findsNothing);
  });

  testWidgets('QuotaDrawer 手机端移除行尾小按钮并通过长按菜单支持重命名、复制、归档与永久删除', (tester) async {
    tester.view.physicalSize = const Size(400, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final renamed = <(String, String)>[];
    final archived = <String>[];
    final deleted = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuotaDrawer(
            nodes: const [
              HostNode(
                id: 'win',
                name: 'Windows PC',
                isOnline: true,
                engineAlive: true,
                canWrite: true,
                canDelete: true,
              ),
            ],
            selectedNode: 'win',
            onSwitchNode: (_) {},
            quotaData: null,
            isLoadingQuota: false,
            onRequestQuota: () {},
            canWrite: true,
            canDelete: true,
            onNewSession: () {},
            projects: const {},
            generalSessions: const [
              SessionItem(id: 's-mob-1', title: '周四微处理器', updatedAt: '刚刚'),
            ],
            activeSessionId: 's-mob-1',
            onSwitchSession: (_) {},
            onTogglePinSession: (_) {},
            onRenameSession: (s, nextTitle) async {
              renamed.add((s.id, nextTitle));
              return null;
            },
            onDeleteSession: (id) => archived.add(id),
            onPermanentDeleteSession: (id) => deleted.add(id),
            isDark: true,
            onToggleTheme: (_) {},
            onSelectAccentTheme: (_) {},
            isPermanentSidebar: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 手机端抽屉无三点按钮、无右下角图钉与归档小图标
    expect(find.byKey(const ValueKey('session_more_s-mob-1')), findsNothing);
    expect(find.byIcon(Icons.push_pin_outlined), findsNothing);
    expect(find.byIcon(Icons.archive_outlined), findsNothing);

    // 长按会话条目弹出完整 5 组菜单并执行重命名
    await tester.longPress(find.text('周四微处理器'));
    await tester.pumpAndSettle();
    expect(find.text('重命名'), findsOneWidget);
    expect(find.text('置顶'), findsOneWidget);
    expect(find.text('复制标题'), findsOneWidget);
    expect(find.text('复制会话 ID'), findsOneWidget);
    expect(find.text('归档'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    expect(find.text('重命名会话'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('rename_session_input')), '微处理器课程笔记');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(renamed, [('s-mob-1', '微处理器课程笔记')]);

    // 长按执行永久删除（二次危险确认）
    await tester.longPress(find.text('周四微处理器'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('永久删除会话？'), findsOneWidget);
    await tester.tap(find.text('永久删除'));
    await tester.pumpAndSettle();
    expect(deleted, ['s-mob-1']);
    expect(archived, isEmpty);
  });

  testWidgets('QuotaDrawer 桌面常驻轨展示品牌顶栏、收起回调且保留点击展开多模型详细配额', (tester) async {
    var collapsed = false;
    final quota = QuotaData(
      groups: [
        QuotaGroup(
          displayName: 'Gemini',
          buckets: [
            QuotaBucket(
              bucketId: 'gemini_5h',
              displayName: '5h',
              window: '5h',
              remainingFraction: 0.78,
              resetTime: '',
            ),
            QuotaBucket(
              bucketId: 'gemini_weekly',
              displayName: 'weekly',
              window: 'weekly',
              remainingFraction: 0.91,
              resetTime: '',
            ),
          ],
        ),
        QuotaGroup(
          displayName: 'Claude',
          buckets: [
            QuotaBucket(
              bucketId: 'claude_5h',
              displayName: '5h',
              window: '5h',
              remainingFraction: 0.64,
              resetTime: '',
            ),
          ],
        ),
      ],
      description: '',
      accountEmail: 'user@example.com',
      accountTier: 'Pro',
    );

    Widget buildWithModel(String modelId) {
      return MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              QuotaDrawer(
                nodes: const [
                  HostNode(id: 'windows', name: 'Windows PC', isOnline: true, engineAlive: true, canWrite: true),
                ],
                selectedNode: 'windows',
                onSwitchNode: (_) {},
                quotaData: quota,
                isLoadingQuota: false,
                selectedModel: modelId,
                onRequestQuota: () {},
                onNewSession: () {},
                projects: const {},
                generalSessions: const [],
                activeSessionId: null,
                onSwitchSession: (_) {},
                onDeleteSession: (_) {},
                isDark: true,
                onToggleTheme: (_) {},
                onSelectAccentTheme: (_) {},
                isPermanentSidebar: true,
                onCollapseSidebar: () => collapsed = true,
              ),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ),
      );
    }

    await tester.pumpWidget(buildWithModel('gemini-4-hydrogen-medium'));
    await tester.pumpAndSettle();

    // 品牌顶栏与收起按钮
    expect(find.text('AGY Remote'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sidebar_collapse_btn')));
    expect(collapsed, isTrue);

    // 默认折叠态显示节点名以及当前所选 Gemini 系列的剩余配额（78%），账号详情收纳在 MenuAnchor 中
    expect(find.text('Windows PC'), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar_node_menu_btn')), findsOneWidget);
    expect(find.text('Gemini 78%'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sidebar_node_menu_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sidebar_node_account_email')), findsOneWidget);
    expect(find.text('user@example.com'), findsOneWidget);
    expect(find.text('Pro'), findsOneWidget);
    // 关闭 MenuAnchor 浮层后再测试配额详情展开
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade)).crossFadeState,
      CrossFadeState.showFirst,
    );
    await tester.tap(find.byKey(const ValueKey('sidebar_quota_toggle')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade)).crossFadeState,
      CrossFadeState.showSecond,
    );
    expect(find.text('Gemini 系列'), findsOneWidget);
    expect(find.text('Claude & GPT'), findsOneWidget);
    expect(find.text('5小时滑动'), findsNWidgets(2));
    expect(find.text('周额度'), findsOneWidget);

    // 切换到 Claude 模型后，顶部摘要条同步切换为 Claude 64%
    await tester.pumpWidget(buildWithModel('claude-sonnet-4-6'));
    await tester.pumpAndSettle();
    expect(find.text('Claude 64%'), findsOneWidget);
  });

  testWidgets('SessionChangesBar 嵌入输入坞模式展示紧凑单行与审查变更入口', (tester) async {
    var reviewTapped = false;
    const changes = SessionChangesData(
      sessionId: 's1',
      totalFiles: 2,
      totalAdded: 182,
      totalRemoved: 110,
      files: [
        SessionFileChange(
          filePath: 'lib/a.dart',
          fileName: 'a.dart',
          directory: 'lib',
          addedLines: 148,
          removedLines: 92,
          editCount: 1,
          lastStepIndex: 1,
        ),
        SessionFileChange(
          filePath: 'lib/b.dart',
          fileName: 'b.dart',
          directory: 'lib',
          addedLines: 34,
          removedLines: 18,
          editCount: 1,
          lastStepIndex: 2,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionChangesBar(
            changes: changes,
            isDark: true,
            embeddedInComposer: true,
            onOpenReview: () => reviewTapped = true,
            onOpenFile: (_) {},
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('composer_changes_strip')), findsOneWidget);
    expect(find.text('审查变更 · 2 个文件'), findsOneWidget);
    expect(find.text('+182'), findsOneWidget);
    expect(find.text('-110'), findsOneWidget);
    final reviewBtn = find.byKey(const ValueKey('composer_open_review_btn'));
    expect(reviewBtn, findsOneWidget);

    final stripRect = tester.getRect(find.byKey(const ValueKey('composer_changes_strip')));
    final summaryRect = tester.getRect(find.text('审查变更 · 2 个文件'));
    final reviewRect = tester.getRect(reviewBtn);
    expect(reviewRect.left, greaterThan(summaryRect.right));
    expect(stripRect.right - reviewRect.right, lessThanOrEqualTo(20.0));

    await tester.tap(reviewBtn);
    await tester.pump();
    expect(reviewTapped, isTrue);
  });

  testWidgets('ChangeReviewSheet 嵌入右侧工作区模式省略弹窗标题并自动展开唯一变更文件', (tester) async {
    const singleFileChanges = SessionChangesData(
      sessionId: 's1',
      totalFiles: 1,
      totalAdded: 1,
      totalRemoved: 1,
      files: [
        SessionFileChange(
          filePath: 'lib/features/hub/home_screen.dart',
          fileName: 'home_screen.dart',
          directory: 'lib/features/hub',
          addedLines: 1,
          removedLines: 1,
          editCount: 1,
          lastStepIndex: 3,
          hunks: [
            SessionEditHunk(
              hunkId: 's3_h1',
              stepIndex: 3,
              toolName: 'edit_file',
              startLine: 11,
              endLine: 11,
              addedLines: 1,
              removedLines: 1,
              beforeText: '  return const SizedBox();',
              afterText: '  return const Scaffold();',
              unifiedDiff: '--- a/home_screen.dart\n+++ b/home_screen.dart\n@@ -10,2 +10,2 @@\n-  return const SizedBox();\n+  return const Scaffold();',
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SizedBox(
            width: 520,
            height: 760,
            child: ChangeReviewSheet(
              initialSessionChanges: singleFileChanges,
              isEmbedded: true,
              onFillPrompt: (_) {},
              onSendPrompt: (_) async => null,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('变更评审 (Diff)'), findsNothing);
    expect(find.text('lib/features/hub/home_screen.dart'), findsOneWidget);
    expect(find.textContaining('return const Scaffold();'), findsOneWidget);
  });

  test('ChangeReviewSheet.splitGitDiffSections 正确拆分多文件 Diff 并统计增删行', () {
    const raw = '''diff --git a/lib/a.dart b/lib/a.dart
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -1,2 +1,4 @@
+final a = 1;
+++count;
--- sql comment
-final oldA = 0;
diff --git a/lib/b.dart b/lib/b.dart
--- a/lib/b.dart
+++ b/lib/b.dart
@@ -1 +1,2 @@
+final b = 2;''';
    final sections = ChangeReviewSheet.splitGitDiffSections(raw);
    expect(sections.length, 2);
    expect(sections[0].title, 'lib/a.dart');
    expect(sections[0].added, 2);
    expect(sections[0].removed, 2);
    expect(sections[1].title, 'lib/b.dart');
    expect(sections[1].added, 1);
    expect(sections[1].removed, 0);
  });

  testWidgets('SessionArtifactsSheet 展示交付物类型徽章与摘要', (tester) async {
    const items = [
      SessionArtifactItem(
        name: 'implementation_plan.md',
        relPath: 'implementation_plan.md',
        size: 2048,
        isMarkdown: true,
        summary: '重构桌面端三栏工作台并实现中英日字体隔离方案。',
        userFacing: true,
        artifactType: 'implementation_plan',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SizedBox(
            width: 560,
            height: 680,
            child: SessionArtifactsSheet(
              sessionTitle: '重构桌面端工作台',
              isDark: true,
              onLoadArtifacts: () async => items,
              onPreviewText: (_) async {},
              onPreviewImage: (_) {},
              onDownload: (_) async {},
              onSendPrompt: (_) async => null,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('implementation_plan.md'), findsOneWidget);
    expect(find.text('方案文档'), findsOneWidget);
    expect(find.text('重构桌面端三栏工作台并实现中英日字体隔离方案。'), findsOneWidget);
  });

  testWidgets('TurnProcessFoldCard 默认折叠中间过程且过程步骤不显示时间戳与复制按钮', (tester) async {
    var expanded = false;
    const step1 = AgentMessage(
      stepIndex: 1,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '我们先读取脚本看看参数解析',
      thinking: '定位入口',
      timestamp: '2026-12-02T09:49:00Z',
      toolCalls: [ToolCallItem(name: 'read_file', args: {'path': 'run.py'})],
    );
    const finalReply = AgentMessage(
      stepIndex: 2,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已添加确认逻辑。',
      thinking: '',
      toolCalls: [],
      timestamp: '2026-12-02T09:50:00Z',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ListView(
                children: [
                  TurnProcessFoldCard(
                    stepCount: 1,
                    toolCount: 1,
                    previewText: '我们先读取脚本看看参数解析',
                    isExpanded: expanded,
                    isDark: true,
                    onToggle: () => setState(() => expanded = !expanded),
                    children: expanded
                        ? [
                            MessageCard(
                              msg: step1,
                              isDark: true,
                              showFooterMeta: false,
                              isProcessStep: true,
                              resolveMediaUrl: (p) => p,
                              onDownloadFile: (p, {filename}) {},
                              onOpenUrl: (_) {},
                            ),
                          ]
                        : const <Widget>[],
                  ),
                  MessageCard(
                    msg: finalReply,
                    isDark: true,
                    showFooterMeta: true,
                    resolveMediaUrl: (p) => p,
                    onDownloadFile: (p, {filename}) {},
                    onOpenUrl: (_) {},
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认折叠：过程标题与预览可见，但展开内容隐藏；最终回复仅出现 1 个时间戳和复制按钮
    expect(find.text('执行过程 · 1 步 · 1 个工具'), findsOneWidget);
    expect(find.text('思考过程 · 定位入口'), findsNothing);
    expect(find.byKey(const ValueKey('assistant_msg_timestamp')), findsOneWidget);
    expect(find.text('复制 Markdown'), findsOneWidget);

    // 点击展开后，过程思考与工具可见，但时间戳与复制按钮仍只有最终回复那 1 处
    await tester.tap(find.byKey(const ValueKey('turn_process_fold_toggle')));
    await tester.pumpAndSettle();

    expect(find.text('思考过程 · 定位入口'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant_msg_timestamp')), findsOneWidget);
    expect(find.text('复制 Markdown'), findsOneWidget);
  });

  testWidgets('BtwPanel 支持旁路提问、渲染回答、填入主输入框与清空', (tester) async {
    var items = <BtwMessageItem>[];
    String? copiedToMain;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (ctx, setState) {
              return BtwPanel(
                isDark: true,
                canWrite: true,
                isBusy: false,
                items: items,
                onSendQuestion: (q) async {
                  setState(() {
                    items = [
                      ...items,
                      BtwMessageItem(role: 'user', content: q),
                      const BtwMessageItem(
                        role: 'assistant',
                        content: '不会，503 会保留凭证。',
                      ),
                    ];
                  });
                },
                onClear: () => setState(() => items = []),
                onCopyToMainInput: (ans) => copiedToMain = ans,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('顺便问一句 (/btw)'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('btw_panel_input')), '503会掉线吗');
    await tester.tap(find.byKey(const ValueKey('btw_panel_send_btn')));
    await tester.pumpAndSettle();

    expect(find.text('503会掉线吗'), findsOneWidget);
    expect(find.textContaining('503 会保留凭证'), findsOneWidget);

    await tester.tap(find.text('填入主输入框'));
    expect(copiedToMain, '不会，503 会保留凭证。');

    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(find.text('顺便问一句 (/btw)'), findsOneWidget);
  });

  testWidgets('BtwPanel 支持原生分支切换、新建/删除与停止生成按钮', (tester) async {
    var stopped = false;
    var createdNew = false;
    String? deletedId;
    String? selectedId;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: BtwPanel(
            isDark: true,
            canWrite: true,
            isBusy: true,
            supportsNativeBranches: true,
            activeBranchId: 'b1',
            branches: const [
              BtwBranchItem(branchId: 'b1', title: '分支一：排查报错'),
              BtwBranchItem(branchId: 'b2', title: '分支二：重构方案'),
            ],
            items: const [
              BtwMessageItem(role: 'user', content: '为什么报错？'),
              BtwMessageItem(
                role: 'assistant',
                content: '正在分析...',
                thinking: '查看调用栈',
                isStreaming: true,
              ),
            ],
            onSendQuestion: (_) async {},
            onClear: () {},
            onStop: () => stopped = true,
            onNewBranch: () => createdNew = true,
            onSelectBranch: (id) => selectedId = id,
            onDeleteBranch: (id) => deletedId = id,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('分支一：排查报错'), findsOneWidget);
    expect(find.text('思考过程'), findsOneWidget);
    expect(find.byKey(const ValueKey('btw_panel_stop_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('btw_panel_stop_btn')));
    expect(stopped, isTrue);
    expect(createdNew, isFalse);
    expect(deletedId, isNull);
    expect(selectedId, isNull);
  });

  testWidgets('MessageCard 在用户发言下方展示回退按钮，在 AI 回复下方展示重做按钮', (tester) async {
    var rewindTapped = false;
    var retryTapped = false;
    const userMsg = AgentMessage(
      stepIndex: 1,
      source: 'USER',
      msgType: 'USER_INPUT',
      status: 'DONE',
      content: '帮我重构一下 UI',
      thinking: '',
      toolCalls: [],
      timestamp: '2026-12-12T23:00:00Z',
    );
    const aiMsg = AgentMessage(
      stepIndex: 2,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已完成重构。',
      thinking: '',
      toolCalls: [],
      timestamp: '2026-12-12T23:00:10Z',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              MessageCard(
                msg: userMsg,
                isDark: false,
                resolveMediaUrl: (p) => p,
                onDownloadFile: (_, {filename}) {},
                onOpenUrl: (_) {},
                onRewindHere: () => rewindTapped = true,
              ),
              MessageCard(
                msg: aiMsg,
                isDark: false,
                resolveMediaUrl: (p) => p,
                onDownloadFile: (_, {filename}) {},
                onOpenUrl: (_) {},
                onRetryHere: () => retryTapped = true,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('user_rewind_btn')), findsOneWidget);
    expect(find.text('回退'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant_retry_btn')), findsOneWidget);
    expect(find.text('重做'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('user_rewind_btn')));
    await tester.pump();
    expect(rewindTapped, isTrue);

    await tester.tap(find.byKey(const ValueKey('assistant_retry_btn')));
    await tester.pump();
    expect(retryTapped, isTrue);
  });

  testWidgets(
    '桌面端终端使用 hardwareKeyboardOnly 绕过 xterm viewId 缺陷，支持物理键盘输入与 KeyUp 防双发',
    (tester) async {
      final incoming = StreamController<dynamic>.broadcast();
      final sentFrames = <Map<String, dynamic>>[];
      final fakeChannel = _FakeTerminalWsChannel(
        incoming: incoming,
        onSend: (raw) {
          if (raw is String) {
            sentFrames.add(Map<String, dynamic>.from(jsonDecode(raw) as Map));
          }
        },
      );
      addTearDown(() async {
        await incoming.close();
      });

      final externalFocus = FocusNode(debugLabel: 'external_chat_input');
      addTearDown(externalFocus.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Focus(focusNode: externalFocus, child: const SizedBox(height: 20)),
                Expanded(
                  child: TerminalPanel(
                    serverConfig: const ServerConfig('https://hub.example.com'),
                    tokenStore: MemoryTokenStore(initialAccess: 'tok-test'),
                    nodeId: 'windows',
                    nodeName: 'Windows PC',
                    isEmbedded: true,
                    wsConnectOverride: (uri, {headers}) => fakeChannel,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      incoming.add(jsonEncode({
        'type': 'ready',
        'shell': 'powershell',
        'platform': 'windows',
        'cwd': r'D:\Projects\TetraSync',
      }));
      await tester.pumpAndSettle();

      // 模拟外部抢占焦点后重新点击 TerminalView
      externalFocus.requestFocus();
      await tester.pump();
      await tester.tap(find.byType(TerminalView));
      await tester.pump(const Duration(milliseconds: 350));

      final termView = tester.widget<TerminalView>(find.byType(TerminalView));
      expect(termView.hardwareKeyboardOnly, isTrue);
      expect(termView.deleteDetection, isFalse);

      sentFrames.clear();
      // 模拟物理键盘输入 `/ls` + 回车（经由 CustomKeyboardListener + TerminalView 完整管线）
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      final inputs = sentFrames
          .where((f) => f['type'] == 'input')
          .map((f) => f['data']?.toString() ?? '')
          .join();
      expect(inputs, '/ls\r');
    },
    variant: const TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets(
    'Windows 桌面端 BottomInputBar 按 Ctrl+V 不劫持文本粘贴并同时触发富媒体粘贴检测',
    (WidgetTester tester) async {
      DesktopWindowService.debugOverrideIsWindowsDesktop = true;
      addTearDown(() => DesktopWindowService.debugOverrideIsWindowsDesktop = null);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
        if (call.method == 'Clipboard.getData') {
          return <String, dynamic>{'text': 'pasted_hello'};
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final inputController = TextEditingController(text: 'prefix ');
      addTearDown(inputController.dispose);
      int desktopPasteCalls = 0;
      bool outerFallbackTriggered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Focus(
              skipTraversal: true,
              canRequestFocus: false,
              onKeyEvent: (_, KeyEvent event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.keyV &&
                    HardwareKeyboard.instance.isControlPressed) {
                  final primary = FocusManager.instance.primaryFocus;
                  final ctx = primary?.context;
                  final inEditable = ctx != null &&
                      (ctx.widget is EditableText ||
                          ctx.findAncestorStateOfType<EditableTextState>() != null ||
                          ctx.findAncestorWidgetOfExactType<EditableText>() != null);
                  if (inEditable) {
                    return KeyEventResult.ignored;
                  }
                  outerFallbackTriggered = true;
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: CallbackShortcuts(
                bindings: const <ShortcutActivator, VoidCallback>{},
                child: Column(
                  children: [
                    const Spacer(),
                    BottomInputBar(
                      isDark: false,
                      isConnected: true,
                      canWrite: true,
                      isThinking: false,
                      hasPendingQuotes: false,
                      inputController: inputController,
                      pendingAttachments: const [],
                      onRemoveAttachment: (_) {},
                      onShowAddContext: () {},
                      onSendMessage: () {},
                      onStopTask: () {},
                      onPasteRichFromDesktop: () {
                        desktopPasteCalls++;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextField));
      await tester.pump();
      inputController.selection = TextSelection.collapsed(offset: inputController.text.length);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(desktopPasteCalls, 1);
      expect(outerFallbackTriggered, isFalse);
      expect(inputController.text, 'prefix pasted_hello');
    },
    variant: const TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets('WorkspaceExplorerPane 宽屏预览文件时默认折叠目录树并支持点击展开收起', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 780,
            height: 500,
            child: WorkspaceExplorerPane(
              nodeId: 'deck',
              roots: const [
                FileRootItem(id: 'ws_1', name: 'Workspace', path: '/workspace'),
              ],
              preferredRootId: 'ws_1',
              isDark: true,
              canWrite: true,
              activePreviewRootId: 'ws_1',
              activePreviewPath: 'README.md',
              previewWidget: const Center(child: Text('PREVIEW_CONTENT')),
              onClosePreview: () {},
              onRefreshRoots: () async => const [
                FileRootItem(id: 'ws_1', name: 'Workspace', path: '/workspace'),
              ],
              onBrowse: (rootId, subPath) async => const FileTreeData(
                rootId: 'ws_1',
                rootName: 'Workspace',
                currentPath: '',
                items: [
                  FileItem(name: 'README.md', path: 'README.md', isDir: false, size: 120),
                ],
              ),
              onOpenFile: (_, __) async {},
              onDownloadFile: (_, __) async {},
              onInsertReference: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认折叠：正文可见，目录树项不可见，顶部有“目录树”切换按钮
    expect(find.text('PREVIEW_CONTENT'), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace_tree_toggle_btn')), findsOneWidget);
    expect(find.text('目录树'), findsOneWidget);
    expect(find.text('Workspace'), findsNothing);

    // 点击展开目录树
    await tester.tap(find.byKey(const ValueKey('workspace_tree_toggle_btn')));
    await tester.pumpAndSettle();
    expect(find.text('收起目录树'), findsOneWidget);
    expect(find.text('Workspace'), findsOneWidget);
    expect(find.text('PREVIEW_CONTENT'), findsOneWidget);

    // 再次点击收起目录树
    await tester.tap(find.byKey(const ValueKey('workspace_tree_toggle_btn')));
    await tester.pumpAndSettle();
    expect(find.text('目录树'), findsOneWidget);
    expect(find.text('Workspace'), findsNothing);
  });

  testWidgets('SettingsView 节点控制支持立即重启/关机二次确认及宿主机拦截', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const testUser = UserProfile(
      id: 1,
      username: 'tetra',
      displayName: 'Tetra',
      role: 'member',
      defaultNode: 'win',
    );
    final remoteNode = const HostNode(
      id: 'win',
      name: 'Windows PC',
      isOnline: true,
      engineAlive: true,
      isLocal: false,
      canWrite: true,
    );
    final localNode = const HostNode(
      id: 'deck',
      name: 'Steam Deck',
      isOnline: true,
      engineAlive: true,
      isLocal: true,
      canWrite: true,
    );

    final fakeHub = _FakePowerHubController(
      HubState(
        nodes: [remoteNode, localNode],
        selectedNodeId: 'win',
        runningSessionIds: const {'s1'},
        nodePowerStatus: const NodePowerStatus(supported: true, enabled: false),
      ),
    );

    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        overrides: [hubControllerProvider.overrideWith(() => fakeHub)],
        child: MaterialApp(
          home: Scaffold(
            body: SettingsView(
              user: testUser,
              currentUrl: 'https://gateway.example.com',
              isSplitPane: true,
              onSaveUrl: (_) async {},
              onLogout: () {},
            ),
          ),
        ),
      )),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings_nav_node')));
    await tester.pumpAndSettle();

    expect(find.text('节点电源控制'), findsOneWidget);
    expect(find.text('重启'), findsOneWidget);
    expect(find.byKey(const ValueKey('node_power_reboot_now_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('node_power_shutdown_now_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('node_power_reboot_now_btn')));
    await tester.pumpAndSettle();

    expect(find.text('立即重启 Windows PC？'), findsOneWidget);
    expect(find.textContaining('1 个运行中会话'), findsOneWidget);

    await tester.tap(find.text('确认立即重启'));
    await tester.pumpAndSettle();
    expect(fakeHub.executedActions, ['reboot']);

    // 切换为网关宿主机时禁用远程电源控制
    fakeHub.setTestState(
      HubState(
        nodes: [remoteNode, localNode],
        selectedNodeId: 'deck',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('node_power_reboot_now_btn')), findsNothing);
    expect(find.text('网关宿主机（Steam Deck）不支持远程电源控制'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('MarkdownMessageBody 使用 flutter_math_fork 渲染块级与行内 LaTeX 公式，跳过货币与代码块', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MarkdownMessageBody(
              text: r'''
行内公式 $x(t - t_0) \Leftrightarrow X(\omega)e^{-j\omega t_0}$ 以及 \(E = mc^2\)，价格 $100 保持原样。

$$
X(\omega) = \int_{-\infty}^{\infty} x(t) e^{-j\omega t} dt
$$

\[
x(t) = \begin{cases} 1 & (|t| < 1) \\ 0 & (|t| \ge 1) \end{cases}
\]

```tex
$a + b = c$
```
''',
              isDark: true,
              resolveMediaUrl: (p) => p,
              onOpenUrl: (_) {},
              onDownloadPath: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 4 处公式（2 个行内 + 2 个块级）应渲染为 Math widget
    expect(find.byType(Math), findsNWidgets(4));
    // 货币数字 $100 与代码块内容保持原样不误解析为公式
    expect(find.textContaining(r'$100'), findsOneWidget);
    expect(find.textContaining(r'$a + b = c$'), findsOneWidget);
  });

  testWidgets('TaskCompletionBanner 支持排队显示 +N 角标与一键跳转推进队列', (tester) async {
    addTearDown(TaskCompletionBanner.dismissAll);
    final jumped = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () {
                TaskCompletionBanner.show(
                  ctx,
                  notice: const TaskCompletionNotice(
                    nodeId: 'win',
                    nodeName: 'Windows PC',
                    sessionId: 's1',
                    sessionTitle: '后台任务一',
                  ),
                  statusLabel: '任务已完成',
                  actionLabel: '查看',
                  onJump: () => jumped.add('s1'),
                );
                TaskCompletionBanner.show(
                  ctx,
                  notice: const TaskCompletionNotice(
                    nodeId: 'deck',
                    nodeName: 'Steam Deck',
                    sessionId: 's2',
                    sessionTitle: '后台任务二',
                  ),
                  statusLabel: '任务已完成',
                  actionLabel: '查看',
                  onJump: () => jumped.add('s2'),
                );
              },
              child: const Text('触发两条'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('触发两条'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('task_completion_banner_card')), findsOneWidget);
    expect(find.text('任务已完成'), findsOneWidget);
    expect(find.text(' · Windows PC'), findsOneWidget);
    expect(find.text('后台任务一'), findsOneWidget);
    expect(find.byKey(const ValueKey('task_completion_banner_queue_badge')), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);

    // 点击「查看」触发回调并自动展示队列中的下一条
    await tester.tap(find.byKey(const ValueKey('task_completion_banner_jump_btn')));
    await tester.pumpAndSettle();
    expect(jumped, ['s1']);
    expect(find.text('后台任务二'), findsOneWidget);
    expect(find.text(' · Steam Deck'), findsOneWidget);
    expect(find.byKey(const ValueKey('task_completion_banner_queue_badge')), findsNothing);
  });

  testWidgets('TaskCompletionBanner 队列堆积时支持一键关闭所有', (tester) async {
    addTearDown(TaskCompletionBanner.dismissAll);
    late BuildContext capturedCtx;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: Builder(
            builder: (ctx) {
              capturedCtx = ctx;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    TaskCompletionBanner.show(
      capturedCtx,
      notice: const TaskCompletionNotice(
        nodeId: 'win',
        nodeName: 'Windows PC',
        sessionId: 's1',
        sessionTitle: '后台任务一',
      ),
      statusLabel: '任务已完成',
      actionLabel: '查看',
      onJump: () {},
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('task_completion_banner_card')), findsOneWidget);
    expect(find.byKey(const ValueKey('task_completion_banner_dismiss_all_btn')), findsNothing);

    TaskCompletionBanner.show(
      capturedCtx,
      notice: const TaskCompletionNotice(
        nodeId: 'deck',
        nodeName: 'Steam Deck',
        sessionId: 's2',
        sessionTitle: '后台任务二',
      ),
      statusLabel: '任务已完成',
      actionLabel: '查看',
      onJump: () {},
    );
    TaskCompletionBanner.show(
      capturedCtx,
      notice: const TaskCompletionNotice(
        nodeId: 'lab',
        nodeName: 'Lab PC',
        sessionId: 's3',
        sessionTitle: '后台任务三',
      ),
      statusLabel: '任务已完成',
      actionLabel: '查看',
      onJump: () {},
    );
    await tester.pumpAndSettle();

    expect(find.text('+2'), findsOneWidget);
    expect(find.byKey(const ValueKey('task_completion_banner_dismiss_all_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('task_completion_banner_dismiss_all_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('task_completion_banner_card')), findsNothing);
    expect(find.byKey(const ValueKey('task_completion_banner_queue_badge')), findsNothing);
    expect(find.byKey(const ValueKey('task_completion_banner_dismiss_all_btn')), findsNothing);
  });

  testWidgets('SettingsView 连接与通知展示应用内横幅开关与预览按钮（普通成员可见）', (tester) async {
    addTearDown(TaskCompletionBanner.dismissAll);
    const member = UserProfile(
      id: 2,
      username: 'guest',
      displayName: 'Guest',
      role: 'member',
      defaultNode: 'win',
      allowedNodes: ['win'],
      nodePermissions: {},
    );
    final container = ProviderContainer(
      overrides: [
        hubControllerProvider.overrideWith(
          () => _FakePowerHubController(
            const HubState(
              nodes: [
                HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true),
              ],
              selectedNodeId: 'win',
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: SettingsView(
              initialCategory: SettingsCategory.network,
              isSplitPane: true,
              user: member,
              currentUrl: 'http://127.0.0.1:8768',
              onSaveUrl: (_) async {},
              onLogout: () {},
            ),
          ),
        ),
      )),
    );
    await tester.pumpAndSettle();

    final sw = find.byKey(const ValueKey('settings_switch_in_app_task_banner'));
    final previewBtn = find.byKey(const ValueKey('settings_preview_in_app_banner_btn'));
    expect(sw, findsOneWidget);
    expect(previewBtn, findsOneWidget);
    expect(container.read(notificationPrefsProvider).inAppTaskDoneBannerEnabled, true);

    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(container.read(notificationPrefsProvider).inAppTaskDoneBannerEnabled, false);

    await tester.tap(previewBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task_completion_banner_card')), findsOneWidget);
  });
}

class _FakePowerHubController extends HubController {
  final HubState _initial;
  final List<String> executedActions = [];

  _FakePowerHubController(this._initial);

  @override
  HubState build() => _initial;

  void setTestState(HubState next) => state = next;

  @override
  Future<void> refreshNodePowerStatus() async {}

  @override
  Future<String?> executeNodePowerNow({required String action}) async {
    executedActions.add(action);
    return null;
  }
}

class _FakeTerminalWsSink extends Fake implements WebSocketSink {
  final void Function(dynamic data) onSend;
  final Completer<void> _done = Completer<void>();

  _FakeTerminalWsSink(this.onSend);

  @override
  void add(dynamic data) => onSend(data);

  @override
  Future close([int? closeCode, String? closeReason]) async {
    if (!_done.isCompleted) {
      _done.complete();
    }
  }

  @override
  Future get done => _done.future;
}

class _FakeTerminalWsChannel extends Fake implements WebSocketChannel {
  final StreamController<dynamic> incoming;
  late final _FakeTerminalWsSink _sink;
  int? closeCodeOverride;
  String? closeReasonOverride;

  _FakeTerminalWsChannel({
    required this.incoming,
    required void Function(dynamic data) onSend,
  }) {
    _sink = _FakeTerminalWsSink(onSend);
  }

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  int? get closeCode => closeCodeOverride;

  @override
  String? get closeReason => closeReasonOverride;

  @override
  Future<void> get ready => Future<void>.value();
}
