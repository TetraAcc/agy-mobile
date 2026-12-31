import 'dart:math' as math;

import 'package:agy_remote/core/config/app_runtime_config.dart';
import 'package:agy_remote/core/l10n/l10n_ext.dart';
import 'package:agy_remote/core/platform/desktop_window_service.dart';
import 'package:agy_remote/core/theme/app_colors.dart';
import 'package:agy_remote/core/theme/surface_tokens.dart';
import 'package:agy_remote/core/widgets/tetra_brand_mark.dart';
import 'package:agy_remote/features/chat/code_block_builder.dart';
import 'package:agy_remote/features/chat/message_card.dart';
import 'package:agy_remote/features/chat/model_brand_icon.dart';
import 'package:agy_remote/features/hub/desktop_shell_topbar.dart';
import 'package:agy_remote/features/hub/portal_capsule_view.dart';
import 'package:agy_remote/features/sessions/quota_drawer.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeData _buildStyledTheme({
  required AppVisualStyle style,
  required bool isDark,
  Color primary = const Color(0xFFD97757),
}) {
  final brightness = isDark ? Brightness.dark : Brightness.light;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
    ).copyWith(primary: primary),
    extensions: [
      AppSurfaceTokens.resolve(style: style, isDark: isDark),
    ],
  );
}

Widget _wrap({
  required ThemeData theme,
  required Widget child,
  Locale locale = const Locale('zh'),
}) {
  return AppRuntimeConfigScope(
    config: AppRuntimeConfig.testing,
    child: ProviderScope(
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: theme,
        home: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  const user = UserProfile(
    id: 1,
    username: 'tetra',
    displayName: 'Tetra',
    role: 'admin',
    defaultNode: 'windows',
  );
  const nodes = [
    HostNode(
      id: 'windows',
      name: 'Windows PC',
      isOnline: true,
      engineAlive: true,
      canWrite: true,
    ),
  ];

  test('evalPortalTetraSpinYaw enforces 1-turn Expo fast-to-slow deceleration + settle hold', () {
    const fullTurn = 2 * math.pi;
    expect(evalPortalTetraSpinYaw(0.0), closeTo(0.0, 1e-6));
    expect(evalPortalTetraSpinYaw(-0.1), closeTo(0.0, 1e-6));

    // Fast launch: within first 25% of 1.50s cycle it already sweeps > 80% of a turn (~83.2%)
    final early = evalPortalTetraSpinYaw(0.25);
    expect(early, greaterThan(0.80 * fullTurn));
    expect(early, lessThan(fullTurn));

    // Calm settle hold after 1.32s / 1.50s = 0.88
    expect(evalPortalTetraSpinYaw(0.88), closeTo(fullTurn, 1e-6));
    expect(evalPortalTetraSpinYaw(0.95), closeTo(fullTurn, 1e-6));
    expect(evalPortalTetraSpinYaw(1.0), closeTo(fullTurn, 1e-6));
    expect(evalPortalTetraSpinYaw(1.5), closeTo(fullTurn, 1e-6));

    // Monotonically non-decreasing across [0, 1]
    double prev = 0.0;
    for (var i = 1; i <= 50; i++) {
      final cur = evalPortalTetraSpinYaw(i / 50.0);
      expect(cur, greaterThanOrEqualTo(prev - 1e-9));
      prev = cur;
    }
  });

  testWidgets('DesktopShellTopbar uses 3D TetraBrandMark instead of flat triangle icon',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        theme: _buildStyledTheme(style: AppVisualStyle.warmEditorial, isDark: true),
        child: DesktopShellTopbar(
          isDark: true,
          isSidebarCollapsed: false,
          onToggleSidebar: () {},
          isGlobalSearchActive: false,
          onToggleGlobalSearch: () {},
          nodes: nodes,
          selectedNodeId: 'windows',
          onSwitchNode: (_) {},
          onRefreshNodesAndQuota: () {},
          quotaData: null,
          isLoadingQuota: false,
          selectedModel: 'gemini-4-neon-high',
          projectName: 'TetraSync',
          isConnected: true,
          isConnecting: false,
          showSplitControls: true,
          isSplitOpen: false,
          splitAxis: Axis.horizontal,
          onOpenSplit: () {},
          onToggleSplitAxis: () {},
          onSwapSplit: () {},
          showWorkspaceToggle: true,
          isWorkspaceOpen: false,
          terminalBgActive: false,
          terminalLive: false,
          onToggleWorkspace: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('desktop_topbar_brand_tetra')), findsOneWidget);
    expect(find.byType(TetraBrandMark), findsOneWidget);
    expect(find.byIcon(Icons.change_history_rounded), findsNothing);
  });

  testWidgets('PortalCapsuleView adapts cleanly to Warm Editorial dark and light matte tokens',
      (tester) async {
    DesktopWindowService.instance.capsuleDockNotifier.value = CapsuleDockEdge.top;

    for (final isDark in [true, false]) {
      final tokens = AppSurfaceTokens.resolve(
        style: AppVisualStyle.warmEditorial,
        isDark: isDark,
      );
      await tester.pumpWidget(
        _wrap(
          theme: _buildStyledTheme(style: AppVisualStyle.warmEditorial, isDark: isDark),
          child: const Center(
            child: SizedBox(
              width: 248,
              height: 48,
              child: PortalCapsuleView(
                user: user,
                initialNodes: nodes,
                initialAwake: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pillMaterial = tester.widget<Material>(
        find.ancestor(
          of: find.text('Windows PC'),
          matching: find.byType(Material),
        ).first,
      );
      expect(pillMaterial.color, equals(tokens.canvasBg));
      expect(pillMaterial.color, isNot(equals(const Color(0xFF10151F))));

      // Action buttons must have transparent default background (no heavy solid circles)
      final actionBtnMaterial = tester.widget<Material>(
        find.ancestor(
          of: find.byKey(const ValueKey('capsule_toggle_nodes_btn')),
          matching: find.byType(Material),
        ).first,
      );
      expect(actionBtnMaterial.color, equals(Colors.transparent));
    }
  });

  testWidgets('MessageCard, TurnProcessFoldCard, and CodeBlockWidget differentiate Slate vs Warm Editorial',
      (tester) async {
    final userMsg = AgentMessage(
      stepIndex: 1,
      source: 'USER_EXPLICIT',
      msgType: 'USER_INPUT',
      status: 'DONE',
      content: '对比双风格结构',
      thinking: '',
      toolCalls: const [],
      timestamp: '2026-12-30T06:00:00Z',
    );

    Widget buildShowcase(AppVisualStyle style) {
      return _wrap(
        theme: _buildStyledTheme(style: style, isDark: true),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MessageCard(
                msg: userMsg,
                isDark: true,
                resolveMediaUrl: (p) => p,
                onDownloadFile: (_, {filename}) {},
                onOpenUrl: (_) {},
              ),
              const EditorialAiTurnHeader(modelId: 'claude-sonnet-5-5-medium'),
              TurnProcessFoldCard(
                stepCount: 3,
                toolCount: 2,
                previewText: '读取配置',
                isExpanded: false,
                isDark: true,
                onToggle: () {},
                children: const [],
              ),
              const CodeBlockWidget(
                code: 'final x = 1;\nfinal y = 2;',
                language: 'dart',
                isDark: true,
              ),
            ],
          ),
        ),
      );
    }

    // 1. Slate (studioShell): crisp 6px user bubble with structural border, bordered process card, 36px code header
    await tester.pumpWidget(buildShowcase(AppVisualStyle.studioShell));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('user_message_bubble')), findsOneWidget);
    final slateBubble = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('user_message_bubble')),
    );
    final slateDec = slateBubble.decoration as BoxDecoration;
    expect(slateDec.color, const Color(0xFF203653));
    expect(slateDec.borderRadius, BorderRadius.circular(6));
    expect(slateDec.border, isNotNull);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    expect(
      find.descendant(
        of: find.byType(CodeBlockWidget),
        matching: find.byWidgetPredicate((w) => w is Container && w.constraints?.minHeight == 36 && w.constraints?.maxHeight == 36),
      ),
      findsOneWidget,
    );

    // 2. Warm Editorial: right-aligned terracotta user bubble (18/18/5/18, borderless), chevron process line, headerless code frame, AI header
    await tester.pumpWidget(buildShowcase(AppVisualStyle.warmEditorial));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('user_message_bubble')), findsOneWidget);
    final warmBubble = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('user_message_bubble')),
    );
    final warmDec = warmBubble.decoration as BoxDecoration;
    expect(warmDec.color, const Color(0xFF673D28));
    expect(
      warmDec.borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(18),
        topRight: Radius.circular(18),
        bottomRight: Radius.circular(5),
        bottomLeft: Radius.circular(18),
      ),
    );
    expect(warmDec.border, isNull);
    expect(find.byKey(const ValueKey('editorial_ai_turn_header')), findsOneWidget);
    expect(find.byType(ModelBrandIcon), findsOneWidget);
    expect(find.text('Claude Sonnet 5.5 (Medium)'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CodeBlockWidget),
        matching: find.byWidgetPredicate((w) => w is Container && w.constraints?.minHeight == 36 && w.constraints?.maxHeight == 36),
      ),
      findsNothing,
    );
  });

  testWidgets('QuotaDrawer +新建会话 button switches between accent (Slate) and monochrome (Warm Editorial)',
      (tester) async {
    const accent = Color(0xFF45B890);

    Widget buildDrawer(AppVisualStyle style) {
      return _wrap(
        theme: _buildStyledTheme(style: style, isDark: true, primary: accent),
        child: SizedBox(
          width: 260,
          height: 700,
          child: QuotaDrawer(
            isDark: true,
            isPermanentSidebar: true,
            compactDesktopShell: true,
            nodes: nodes,
            selectedNode: 'windows',
            onSwitchNode: (_) {},
            onRefreshNodes: () {},
            quotaData: null,
            isLoadingQuota: false,
            onRequestQuota: () {},
            selectedModel: 'gemini-4-neon-high',
            currentDisplayName: 'Tetra',
            projects: const {},
            generalSessions: const [],
            activeSessionId: '',
            onSwitchSession: (_) {},
            onDeleteSession: (_) async {},
            onNewSession: () {},
            onToggleTheme: (_) {},
            onSelectAccentTheme: (_) {},
            onOpenSettings: () {},
            onLogout: () {},
          ),
        ),
      );
    }

    Material findNewSessionButtonMaterial() {
      return tester.widget<Material>(
        find.ancestor(
          of: find.text('新建会话'),
          matching: find.byType(Material),
        ).first,
      );
    }

    await tester.pumpWidget(buildDrawer(AppVisualStyle.studioShell));
    await tester.pumpAndSettle();
    expect(findNewSessionButtonMaterial().color, equals(accent));

    await tester.pumpWidget(buildDrawer(AppVisualStyle.warmEditorial));
    await tester.pumpAndSettle();
    final warmTokens = AppSurfaceTokens.resolve(
      style: AppVisualStyle.warmEditorial,
      isDark: true,
    );
    expect(findNewSessionButtonMaterial().color, equals(warmTokens.editorialCtaBg));
  });

  testWidgets('split tooltips and fork button render localized Chinese labels',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Widget buildTopbar(Axis axis) => _wrap(
          theme: _buildStyledTheme(style: AppVisualStyle.warmEditorial, isDark: false),
          child: DesktopShellTopbar(
            isDark: false,
            isSidebarCollapsed: false,
            onToggleSidebar: () {},
            isGlobalSearchActive: false,
            onToggleGlobalSearch: () {},
            nodes: nodes,
            selectedNodeId: 'windows',
            onSwitchNode: (_) {},
            onRefreshNodesAndQuota: () {},
            quotaData: null,
            isLoadingQuota: false,
            selectedModel: 'gemini-4-neon-high',
            projectName: 'TetraSync',
            isConnected: true,
            isConnecting: false,
            showSplitControls: true,
            isSplitOpen: true,
            splitAxis: axis,
            onOpenSplit: () {},
            onToggleSplitAxis: () {},
            onSwapSplit: () {},
            showWorkspaceToggle: true,
            isWorkspaceOpen: false,
            terminalBgActive: false,
            terminalLive: false,
            onToggleWorkspace: () {},
          ),
        );

    await tester.pumpWidget(buildTopbar(Axis.horizontal));
    await tester.pump();
    expect(find.byTooltip('切换为上下分屏'), findsOneWidget);
    expect(find.byTooltip('互换左右窗格位置'), findsOneWidget);
    expect(find.byTooltip('Switch to top/bottom split'), findsNothing);

    await tester.pumpWidget(buildTopbar(Axis.vertical));
    await tester.pump();
    expect(find.byTooltip('切换为左右分屏'), findsOneWidget);
    expect(find.byTooltip('互换上下窗格位置'), findsOneWidget);
    expect(find.byTooltip('Switch to left/right split'), findsNothing);

    final aiMsg = AgentMessage(
      stepIndex: 2,
      source: 'MODEL',
      msgType: 'PLANNER_RESPONSE',
      status: 'DONE',
      content: '已完成排查。',
      thinking: '',
      toolCalls: const [],
      timestamp: '2026-12-30T08:41:00Z',
    );
    await tester.pumpWidget(
      _wrap(
        theme: _buildStyledTheme(style: AppVisualStyle.warmEditorial, isDark: false),
        child: MessageCard(
          msg: aiMsg,
          isDark: false,
          resolveMediaUrl: (p) => p,
          onDownloadFile: (_, {filename}) {},
          onOpenUrl: (_) {},
          onForkHere: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('分叉'), findsOneWidget);
    expect(find.text('Fork'), findsNothing);
  });

  test('Accent migration preserves explicit overrides and defaults unset to Auto', () {
    expect(AppColors.getThemeById('emerald').id, equals('emerald'));
    expect(AppColors.getThemeById('EMERALD').id, equals('emerald'));
    expect(AppColors.getThemeById('sage').id, equals('emerald'));
    expect(AppColors.getThemeById('terracotta').id, equals('terracotta'));
    expect(AppColors.getThemeById('amber').id, equals('terracotta'));
    expect(AppColors.getThemeById('blue').id, equals('teal'));
    expect(AppColors.getThemeById('violet').id, equals('graphite'));
    expect(AppColors.getThemeById('auto').isAuto, isTrue);
    expect(AppColors.getThemeById('').isAuto, isTrue);

    final warmWithSage = AppSurfaceTokens.resolve(
      style: AppVisualStyle.warmEditorial,
      isDark: true,
      accentOverride: AppColors.getThemeById('emerald'),
    );
    expect(warmWithSage.styleAccent, equals(const Color(0xFF52D1A0)));
  });

  test('All 20 (style x mode x accent) combos meet WCAG AA >= 4.5:1 across all surfaces', () {
    double contrast(Color fg, Color bg) {
      final l1 = fg.computeLuminance();
      final l2 = bg.computeLuminance();
      final lighter = l1 > l2 ? l1 : l2;
      final darker = l1 > l2 ? l2 : l1;
      return (lighter + 0.05) / (darker + 0.05);
    }

    for (final style in AppVisualStyle.values) {
      for (final isDark in [false, true]) {
        for (final accent in AppColors.accentThemes) {
          final t = AppSurfaceTokens.resolve(
            style: style,
            isDark: isDark,
            accentOverride: accent,
          );
          final bgs = <String, Color>{
            'canvas': t.canvasBg,
            'shell': t.shellBg,
            'card': t.cardBg,
            'fill': t.fillBg,
            'selected': t.selectedBg,
            'accentSoft': t.accentSoft,
          };
          final fgs = <String, Color>{
            'textPrimary': t.textPrimary,
            'textSecondary': t.textSecondary,
            'textTertiary': t.textTertiary,
            'linkColor': t.linkColor,
          };
          for (final fgEntry in fgs.entries) {
            for (final bgEntry in bgs.entries) {
              final ratio = contrast(fgEntry.value, bgEntry.value);
              expect(
                ratio,
                greaterThanOrEqualTo(4.5),
                reason: '$style (dark=$isDark, accent=${accent.id}) '
                    '${fgEntry.key} on ${bgEntry.key} = ${ratio.toStringAsFixed(2)}:1',
              );
            }
          }
        }
      }
    }
  });
}
