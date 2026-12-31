import 'package:agy_remote/core/config/app_update_service.dart';
import 'package:agy_remote/core/config/responsive_layout.dart';
import 'package:agy_remote/core/widgets/app_top_toast.dart';
import 'package:agy_remote/core/widgets/context_menu_region.dart';
import 'package:agy_remote/core/widgets/resizable_pill_handle.dart';
import 'package:agy_remote/core/widgets/selection_quote_area.dart';
import 'package:agy_remote/core/widgets/tactile_scale.dart';
import 'package:agy_remote/features/chat/quote_draft_bar.dart';
import 'package:agy_remote/features/hub/home_screen.dart';
import 'package:agy_remote/features/hub/hub_controller.dart';
import 'package:agy_remote/features/workspace/open_workspace_dialog.dart';
import 'package:agy_remote/features/workspace/workspace_explorer_pane.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:agy_remote/core/config/app_runtime_config.dart';

class _TabletHeaderFakeHub extends HubController {
  @override
  HubState build() => const HubState(
        nodes: [
          HostNode(
            id: 'deck',
            name: 'Steam Deck',
            isOnline: true,
            engine: 'cli',
            engineAlive: true,
            canWrite: false,
          ),
        ],
        selectedNodeId: 'deck',
        activeSessionId: 'sess-tab',
        activeSessionTitle: '平板顶栏安全区测试',
      );

  @override
  Future<void> initializeForUser(
    UserProfile user, {
    String? preferredNodeId,
    String? preferredSessionId,
    String? preferredSessionTitle,
    String? preferredRootId,
    String? avoidNodeId,
    String? avoidSessionId,
  }) async {}

  @override
  Future<List<HostNode>> refreshNodes({bool force = false}) async => state.nodes;

  @override
  Future<String?> fetchQuota({bool force = false}) async => null;

  @override
  Future<void> fetchModels() async {}
}

void main() {
  testWidgets('AppTopToast 渲染顶部灵动胶囊通知并支持动作按钮与自动收起', (tester) async {
    var undoTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () {
                  AppTopToast.show(
                    ctx,
                    '已归档「测试会话」',
                    actionLabel: '撤销',
                    onAction: () => undoTapped = true,
                    duration: const Duration(milliseconds: 500),
                  );
                },
                child: const Text('Trigger'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byKey(const ValueKey('app_top_toast_pill')), findsOneWidget);
    expect(find.text('已归档「测试会话」'), findsOneWidget);
    expect(find.text('撤销'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();

    expect(undoTapped, isTrue);
    expect(find.byKey(const ValueKey('app_top_toast_pill')), findsNothing);
  });

  testWidgets('ResizablePillHandle 支持拖拽更新与双击复位回调', (tester) async {
    double accumulatedDx = 0;
    var doubleTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              height: 200,
              child: ResizablePillHandle(
                key: const ValueKey('test_pill_handle'),
                axis: Axis.vertical,
                isDark: true,
                hitThickness: 16,
                onDragUpdate: (d) => accumulatedDx += d.delta.dx,
                onDoubleTap: () => doubleTapped = true,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.drag(
      find.byKey(const ValueKey('test_pill_handle')),
      const Offset(42, 0),
    );
    await tester.pumpAndSettle();
    expect(accumulatedDx, greaterThan(20));

    final handleFinder = find.byKey(const ValueKey('test_pill_handle'));
    await tester.tap(handleFinder);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(handleFinder);
    await tester.pumpAndSettle();
    expect(doubleTapped, isTrue);
  });

  testWidgets('TactileScale 按压缩放不阻塞内部按钮点击', (tester) async {
    var clicked = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TactileScale(
              child: InkWell(
                onTap: () => clicked++,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('TapMe'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('TapMe'));
    await tester.pumpAndSettle();
    expect(clicked, 1);
  });

  test('AppReleaseInfo.isApkUrlExpiredOrExpiring 准确识别过期与有效签名链接', () {
    final fixedNow = DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000);
    const expired = AppReleaseInfo(
      latestVersion: '2.6.4',
      apkUrl: 'https://gateway.example.com/api/v2/app/latest/apk?asset_id=1&exp=1699999900&sig=abc',
    );
    const expiringSoon = AppReleaseInfo(
      latestVersion: '2.6.4',
      apkUrl: 'https://gateway.example.com/api/v2/app/latest/apk?asset_id=1&exp=1700000030&sig=abc',
    );
    const valid = AppReleaseInfo(
      latestVersion: '2.6.4',
      apkUrl: 'https://gateway.example.com/api/v2/app/latest/apk?asset_id=1&exp=1700043200&sig=abc',
    );
    const unsigned = AppReleaseInfo(
      latestVersion: '2.6.4',
      apkUrl: 'https://github.com/TetraAcc/agy-mobile/releases/download/v2.6.4/app.apk',
    );

    expect(expired.isApkUrlExpiredOrExpiring(now: fixedNow), isTrue);
    expect(expiringSoon.isApkUrlExpiredOrExpiring(now: fixedNow, bufferSeconds: 60), isTrue);
    expect(valid.isApkUrlExpiredOrExpiring(now: fixedNow, bufferSeconds: 60), isFalse);
    expect(unsigned.isApkUrlExpiredOrExpiring(now: fixedNow), isFalse);
  });

  testWidgets('平板宽屏模式下主会话顶栏与右侧工作区顶栏正确避让系统状态栏高度并与侧栏对齐', (tester) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 16);
    tester.view.viewPadding = const FakeViewPadding(top: 28, bottom: 16);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetPadding();
      tester.view.resetViewPadding();
    });

    SharedPreferences.setMockInitialValues({});
    const user = UserProfile(
      id: 1,
      username: 'tetra',
      displayName: 'Tetra',
      role: 'admin',
      defaultNode: 'deck',
      allowedNodes: ['deck'],
    );

    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        overrides: [hubControllerProvider.overrideWith(_TabletHeaderFakeHub.new)],
        child: const MaterialApp(home: HomeScreen(user: user)),
      )),
    );
    await tester.pumpAndSettle();

    final globalTopbarRect =
        tester.getRect(find.byKey(const ValueKey('desktop_shell_topbar')));
    expect(
      globalTopbarRect.height,
      closeTo(ResponsiveLayout.desktopTopbarHeight + 28.0, 0.5),
    );
    final brandRect = tester.getRect(find.text('AGY Remote'));
    expect(brandRect.top, greaterThanOrEqualTo(28.0));

    final sessionHeaderRect =
        tester.getRect(find.byKey(const ValueKey('desktop_session_header')));
    expect(
      sessionHeaderRect.height,
      closeTo(ResponsiveLayout.desktopHeaderHeight, 0.5),
    );
    expect(sessionHeaderRect.top, greaterThanOrEqualTo(globalTopbarRect.bottom));
    // 标题文字顶部必须在 28dp 状态栏与全局顶栏之下
    final titleRect = tester.getRect(find.text('平板顶栏安全区测试'));
    expect(titleRect.top, greaterThanOrEqualTo(globalTopbarRect.bottom));

    // 点击「工作区」展开右侧面板（切到文件与预览或顺便问，不触发终端重连定时器）
    await tester.tap(find.byKey(const ValueKey('desktop_workspace_toggle_btn')));
    await tester.pumpAndSettle();
    // 若自动挂载了终端，切到顺便问并关掉终端以免留下后台 Timer
    if (find.byIcon(Icons.power_settings_new_rounded).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('workspace_tab_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.power_settings_new_rounded));
      await tester.pumpAndSettle();
    }

    final rightHeaderRect =
        tester.getRect(find.byKey(const ValueKey('right_workspace_header')));
    expect(
      rightHeaderRect.height,
      closeTo(ResponsiveLayout.desktopHeaderHeight, 0.5),
    );
    expect(rightHeaderRect.top, closeTo(sessionHeaderRect.top, 0.5));
    expect(rightHeaderRect.bottom, closeTo(sessionHeaderRect.bottom, 0.5));

    final tabChipRect =
        tester.getRect(find.byKey(const ValueKey('workspace_tab_0')));
    expect(tabChipRect.top, greaterThanOrEqualTo(globalTopbarRect.bottom));
    await tester.pump(const Duration(seconds: 2));
  });

  test('HostNode copyWith 与 toJson/fromJson 完整保留 engine 与 terminalElevatedAvailable', () {
    const node = HostNode(
      id: 'windows',
      name: 'Windows PC',
      isOnline: true,
      engineAlive: true,
      version: '2.6.7',
      engine: 'ide',
      canWrite: true,
      canDelete: true,
      terminalElevatedAvailable: true,
    );
    final updated = node.copyWith(engineAlive: false);
    expect(updated.engine, 'ide');
    expect(updated.version, '2.6.7');
    expect(updated.terminalElevatedAvailable, isTrue);
    expect(updated.engineAlive, isFalse);

    final restored = HostNode.fromJson(updated.toJson());
    expect(restored.engine, 'ide');
    expect(restored.terminalElevatedAvailable, isTrue);
    expect(restored.canWrite, isTrue);
  });

  testWidgets('AppContextMenuRegion 右键点击在指针位置弹出菜单并响应选择', (tester) async {
    String? chosen;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (ctx) => AppContextMenuRegion(
                onOpenMenu: (pos) async {
                  chosen = await showAppContextMenu<String>(
                    context: ctx,
                    globalPosition: pos,
                    isDark: true,
                    items: [
                      buildAppContextMenuItem<String>(
                        value: 'pin',
                        icon: Icons.push_pin_rounded,
                        label: '置顶会话',
                        isDark: true,
                      ),
                    ],
                  );
                },
                child: const SizedBox(
                  width: 180,
                  height: 48,
                  child: Center(child: Text('RightClickTarget')),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(
      find.text('RightClickTarget'),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();

    expect(find.text('置顶会话'), findsOneWidget);
    await tester.tap(find.text('置顶会话'));
    await tester.pumpAndSettle();

    expect(chosen, 'pin');
  });

  test('QuoteDraftItem.formatForPrompt 正确拼装纯引用、带标注与用户附言', () {
    const items = [
      QuoteDraftItem(
        id: 'q1',
        source: 'AI 回复',
        excerpt: '把这里改成原生 SelectionArea',
      ),
      QuoteDraftItem(
        id: 'q2',
        source: 'Diff · change_review_sheet.dart (L12-L20)',
        excerpt: 'TextButton.icon(label: 批注)',
        note: '删掉这个旧入口',
      ),
    ];

    final out = QuoteDraftItem.formatForPrompt(items, userMessage: '请按这两处处理');
    expect(out, contains('[1] 来源：AI 回复'));
    expect(out, contains('> 把这里改成原生 SelectionArea'));
    expect(out, contains('[2] 来源：Diff · change_review_sheet.dart (L12-L20)'));
    expect(out, contains('批注：删掉这个旧入口'));
    expect(out, endsWith('请按这两处处理'));
  });

  testWidgets('QuoteDraftBar 展示待发引用与标注并支持编辑、删除、清空', (tester) async {
    String? editedId;
    String? removedId;
    var cleared = false;

    const items = [
      QuoteDraftItem(id: 'q1', source: 'AI 回复', excerpt: '第一段选中内容'),
      QuoteDraftItem(id: 'q2', source: 'home_screen.dart', excerpt: '第二段代码', note: '加空指针保护'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: QuoteDraftBar(
            items: items,
            isDark: true,
            onEditItem: (item) => editedId = item.id,
            onRemoveItem: (id) => removedId = id,
            onClearAll: () => cleared = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已引用 / 标注 (2)'), findsOneWidget);
    expect(find.textContaining('加空指针保护'), findsOneWidget);

    await tester.tap(find.textContaining('加空指针保护'));
    expect(editedId, 'q2');

    await tester.tap(find.byIcon(Icons.close_rounded).first);
    expect(removedId, 'q1');

    await tester.tap(find.text('清空全部'));
    expect(cleared, isTrue);
  });

  testWidgets('WorkspaceExplorerPane 支持懒加载展开目录、点击预览与宽屏分栏', (tester) async {
    String? openedPath;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SizedBox(
            width: 700,
            height: 500,
            child: WorkspaceExplorerPane(
              nodeId: 'windows',
              roots: const [
                FileRootItem(id: 'ws_1', name: 'TetraSync', path: 'D:/Projects/TetraSync'),
              ],
              preferredRootId: 'ws_1',
              isDark: true,
              canWrite: true,
              modifiedFilePaths: const {'lib/main.dart'},
              onRefreshRoots: () async => const [],
              onBrowse: (rootId, subPath) async {
                if (subPath.isEmpty) {
                  return const FileTreeData(
                    rootId: 'ws_1',
                    rootName: 'TetraSync',
                    currentPath: '',
                    items: [
                      FileItem(name: 'lib', isDir: true, path: 'lib', size: 0),
                      FileItem(name: 'README.md', isDir: false, path: 'README.md', size: 120),
                    ],
                  );
                }
                return const FileTreeData(
                  rootId: 'ws_1',
                  rootName: 'TetraSync',
                  currentPath: 'lib',
                  items: [
                    FileItem(name: 'main.dart', isDir: false, path: 'lib/main.dart', size: 420),
                  ],
                );
              },
              onOpenFile: (rootId, item) async => openedPath = item.path,
              onDownloadFile: (_, __) async {},
              onInsertReference: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('lib'), findsOneWidget);
    expect(find.text('README.md'), findsOneWidget);

    await tester.tap(find.text('lib'));
    await tester.pumpAndSettle();
    expect(find.text('main.dart'), findsOneWidget);

    await tester.tap(find.text('main.dart'));
    await tester.pumpAndSettle();
    expect(openedPath, 'lib/main.dart');
  });

  testWidgets('OpenWorkspaceDialog 支持浏览目录与创建新项目文件夹', (tester) async {
    String? createdParent;
    String? createdName;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () {
                OpenWorkspaceDialog.show(
                  ctx,
                  isDark: true,
                  nodeName: 'Windows PC',
                  onBrowse: (path, {bool showHidden = false}) async => const WorkspaceBrowseData(
                    currentPath: 'D:\\Projects',
                    parentPath: 'D:\\',
                    quickPaths: [
                      WorkspaceQuickPath(label: 'Projects', path: 'D:\\Projects'),
                    ],
                    directories: [
                      WorkspaceDirItem(
                        name: 'TetraSync',
                        path: 'D:\\Projects\\TetraSync',
                        isRegistered: true,
                      ),
                    ],
                  ),
                  onOpenWorkspace: (path, {String createName = ''}) async {
                    createdParent = path;
                    createdName = createName;
                    return OpenWorkspaceResult(
                      rootId: 'ws_new',
                      name: createName.isNotEmpty ? createName : 'Projects',
                      path: '$path\\$createName',
                      created: createName.isNotEmpty,
                    );
                  },
                );
              },
              child: const Text('打开弹窗'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开弹窗'));
    await tester.pumpAndSettle();

    expect(find.text('TetraSync'), findsOneWidget);
    await tester.tap(find.text('新建文件夹'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, '输入新项目文件夹名称（将在当前目录下创建）'),
      'my_new_app',
    );
    await tester.tap(find.text('创建并打开'));
    await tester.pumpAndSettle();

    expect(createdParent, 'D:\\Projects');
    expect(createdName, 'my_new_app');
  });

  test('AskQuestionItem.parseFromTool 兼容 List 与 JSON 字符串形式的 questions', () {
    const toolWithJsonStr = ToolCallItem(
      name: 'ask_question',
      args: {
        'questions':
            '[{"question":"选择架构路线？","options":["(Recommended) 方案 A","方案 B"],"is_multi_select":false}]',
      },
    );
    final parsed = AskQuestionItem.parseFromTool(toolWithJsonStr);
    expect(parsed, hasLength(1));
    expect(parsed.first.question, '选择架构路线？');
    expect(parsed.first.options, ['(Recommended) 方案 A', '方案 B']);
    expect(parsed.first.isMultiSelect, isFalse);
  });

  testWidgets('SelectionQuoteArea 鼠标拖选弹出悬浮胶囊后点击引用按钮正常触发回调', (tester) async {
    QuoteDraftItem? quoted;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Center(
            child: SelectionQuoteArea(
              sourceLabel: 'AI 回复',
              isDark: true,
              onAddQuote: (item) => quoted = item,
              child: const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Hello TetraSync global quote selection test',
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.text('Hello TetraSync global quote selection test'));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset(rect.left + 4, rect.center.dy));
    await tester.pump();
    await gesture.down(Offset(rect.left + 4, rect.center.dy));
    await gesture.moveTo(Offset(rect.right - 4, rect.center.dy));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('selection_quote_floating_bar')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('selection_quote_action_btn')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(quoted, isNotNull);
    expect(quoted!.source, 'AI 回复');
    expect(quoted!.excerpt, isNotEmpty);
  });
}
