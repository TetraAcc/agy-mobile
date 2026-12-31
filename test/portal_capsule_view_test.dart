import 'package:agy_remote/core/platform/desktop_window_service.dart';
import 'package:agy_remote/features/hub/portal_capsule_view.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agy_remote/core/config/app_runtime_config.dart';

void main() {
  const user = UserProfile(
    id: 1,
    username: 'tetra',
    displayName: 'Tetra',
    role: 'admin',
    defaultNode: 'lab_pc',
  );
  const nodes = [
    HostNode(id: 'windows', name: 'Windows PC', isOnline: true, engineAlive: true, canWrite: true),
    HostNode(id: 'lab_pc', name: 'Lab PC', isOnline: true, engineAlive: true, canWrite: true),
    HostNode(id: 'alice_pc', name: 'Alice PC', isOnline: false, engineAlive: false, canWrite: true),
  ];

  testWidgets('顶部横向药丸清爽展示节点名（无 Tooltip），支持展开列表与回调', (tester) async {
    DesktopWindowService.instance.capsuleDockNotifier.value = CapsuleDockEdge.top;
    bool expandedFull = false;

    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 288,
                height: 220,
                child: PortalCapsuleView(
                  user: user,
                  initialNodes: nodes,
                  initialAwake: true,
                  onExpandFull: () => expandedFull = true,
                ),
              ),
            ),
          ),
        ),
      )),
    );
    await tester.pump();

    expect(find.text('Lab PC'), findsOneWidget);
    expect(find.byType(Tooltip), findsNothing);

    await tester.tap(find.byKey(const ValueKey('capsule_toggle_nodes_btn')));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Windows PC'), findsOneWidget);
    expect(find.text('Alice PC'), findsOneWidget);
    expect(find.text('离线'), findsOneWidget);

    await tester.tap(find.text('Windows PC'));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Windows PC'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('capsule_expand_full_btn')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(expandedFull, isTrue);
  });

  testWidgets('右侧竖向药丸保留旋转传送环与双圆按钮（无注释与侧边冗余文本）', (tester) async {
    DesktopWindowService.instance.capsuleDockNotifier.value = CapsuleDockEdge.right;

    await tester.pumpWidget(
      const AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 46,
                height: 144,
                child: PortalCapsuleView(
                  user: user,
                  initialNodes: nodes,
                  initialAwake: true,
                ),
              ),
            ),
          ),
        ),
      )),
    );
    await tester.pump();

    expect(find.byType(Tooltip), findsNothing);
    expect(find.byKey(const ValueKey('capsule_toggle_nodes_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('capsule_expand_full_btn')), findsOneWidget);
  });

  testWidgets('常态无边框羽化微光触条点击可唤醒为药丸态', (tester) async {
    DesktopWindowService.instance.capsuleDockNotifier.value = CapsuleDockEdge.top;

    await tester.pumpWidget(
      const AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 196,
                height: 44,
                child: PortalCapsuleView(
                  user: user,
                  initialNodes: nodes,
                  initialAwake: false,
                ),
              ),
            ),
          ),
        ),
      )),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('capsule_glow_strip')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('capsule_glow_strip')));
    await tester.pump();

    expect(find.text('Lab PC'), findsOneWidget);
    DesktopWindowService.instance.capsuleDockNotifier.value = CapsuleDockEdge.top;
  });

  testWidgets('点击文字传送按钮可展开输入框、传剪贴板与发送按钮并可再次收起', (tester) async {
    DesktopWindowService.instance.capsuleDockNotifier.value = CapsuleDockEdge.top;

    await tester.pumpWidget(
      const AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 310,
                height: 240,
                child: PortalCapsuleView(
                  user: user,
                  initialNodes: nodes,
                  initialAwake: true,
                ),
              ),
            ),
          ),
        ),
      )),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('capsule_send_text_btn')));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const ValueKey('capsule_text_input')), findsOneWidget);
    expect(find.byKey(const ValueKey('capsule_send_clipboard_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('capsule_confirm_send_text_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('capsule_send_text_btn')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('capsule_text_input')), findsNothing);
  });

  testWidgets('展开胶囊节点列表展示打开接收目录与传送日志入口且可切入日志视图', (tester) async {
    DesktopWindowService.instance.capsuleDockNotifier.value = CapsuleDockEdge.top;

    await tester.pumpWidget(
      const AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 310,
                height: 260,
                child: PortalCapsuleView(
                  user: user,
                  initialNodes: nodes,
                  initialAwake: true,
                ),
              ),
            ),
          ),
        ),
      )),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('capsule_toggle_nodes_btn')));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const ValueKey('capsule_open_transfer_dir_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('capsule_view_transfer_log_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('capsule_view_transfer_log_btn')));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('传送日志'), findsOneWidget);
    expect(find.byKey(const ValueKey('capsule_inbox_open_dir_btn')), findsOneWidget);
  });
}
