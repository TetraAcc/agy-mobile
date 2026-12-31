import 'package:flutter/material.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/motion_tokens.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/widgets/tetra_brand_mark.dart';
import '../../models/models.dart';
import '../sessions/quota_details_panel.dart';

/// Minimalist full-width desktop global shell topbar (AGY-aligned order).
///
/// Rendered only on wide viewports (`usePermanentSidebar && !isSecondaryPane`).
/// Left cluster: `[Brand △] [Left Sidebar ◫] [Global Search 🔍] [Project]`
/// Right cluster: `[Node · Quota ▾ (full 5h/weekly + tokens)] [Split] [Workspace ◫] [Window Controls]`
class DesktopShellTopbar extends StatelessWidget {
  final bool isDark;
  final bool isSidebarCollapsed;
  final VoidCallback onToggleSidebar;
  final bool isGlobalSearchActive;
  final VoidCallback onToggleGlobalSearch;
  final List<HostNode> nodes;
  final String selectedNodeId;
  final ValueChanged<String> onSwitchNode;
  final VoidCallback onRefreshNodesAndQuota;
  final QuotaData? quotaData;
  final bool isLoadingQuota;
  final String selectedModel;
  final VoidCallback? onSwitchAccount;
  final VoidCallback? onRestartEngine;
  final String projectName;
  final bool isConnected;
  final bool isConnecting;
  final bool showSplitControls;
  final bool isSplitOpen;
  final Axis splitAxis;
  final VoidCallback onOpenSplit;
  final VoidCallback onToggleSplitAxis;
  final VoidCallback onSwapSplit;
  final bool showWorkspaceToggle;
  final bool isWorkspaceOpen;
  final String workspaceNodeName;
  final bool terminalBgActive;
  final bool terminalLive;
  final VoidCallback onToggleWorkspace;
  final VoidCallback? onWindowDragStart;
  final VoidCallback? onWindowDoubleTap;
  final List<Widget> windowControls;

  const DesktopShellTopbar({
    super.key,
    required this.isDark,
    required this.isSidebarCollapsed,
    required this.onToggleSidebar,
    required this.isGlobalSearchActive,
    required this.onToggleGlobalSearch,
    required this.nodes,
    required this.selectedNodeId,
    required this.onSwitchNode,
    required this.onRefreshNodesAndQuota,
    required this.quotaData,
    required this.isLoadingQuota,
    required this.selectedModel,
    this.onSwitchAccount,
    this.onRestartEngine,
    required this.projectName,
    required this.isConnected,
    required this.isConnecting,
    required this.showSplitControls,
    required this.isSplitOpen,
    required this.splitAxis,
    required this.onOpenSplit,
    required this.onToggleSplitAxis,
    required this.onSwapSplit,
    required this.showWorkspaceToggle,
    required this.isWorkspaceOpen,
    this.workspaceNodeName = '',
    required this.terminalBgActive,
    required this.terminalLive,
    required this.onToggleWorkspace,
    this.onWindowDragStart,
    this.onWindowDoubleTap,
    this.windowControls = const [],
  });

  HostNode? get _activeNode {
    if (nodes.isEmpty) return null;
    for (final n in nodes) {
      if (n.id == selectedNodeId) return n;
    }
    return nodes.first;
  }

  Color _dotColorFor(HostNode node, AppSurfaceTokens tokens) {
    if (!node.isOnline) return tokens.textTertiary.withValues(alpha: 0.45);
    return node.engineAlive
        ? AppColors.statusGreen(isDark)
        : AppColors.statusAmber(isDark);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.surfaces;
    final primary = Theme.of(context).colorScheme.primary;
    final topInset = MediaQuery.paddingOf(context).top;
    final bgColor = tokens.useInsetCanvas ? tokens.shellBg : tokens.railBg;

    return Container(
      key: const ValueKey('desktop_shell_topbar'),
      height: ResponsiveLayout.desktopTopbarHeight + topInset,
      padding: EdgeInsets.fromLTRB(12, topInset, 10, 0),
      decoration: BoxDecoration(
        color: bgColor,
        border: tokens.useInsetCanvas
            ? null
            : Border(bottom: BorderSide(color: tokens.hairline, width: 0.8)),
      ),
      child: Row(
        children: [
          _buildBrandMark(context, primary, tokens),
          const SizedBox(width: 8),
          Tooltip(
            message: isSidebarCollapsed
                ? context.l10n.sidebarExpand
                : context.l10n.sidebarCollapse,
            child: InkWell(
              key: const ValueKey('desktop_topbar_sidebar_toggle'),
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              onTap: onToggleSidebar,
              child: SizedBox(
                width: 28,
                height: 28,
                child: Center(
                  child: _PanelToggleGlyph(
                    side: _PanelSide.left,
                    open: !isSidebarCollapsed,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          Tooltip(
            message: isGlobalSearchActive
                ? context.l10n.sidebarCollapseSearch
                : context.l10n.sidebarGlobalSearch,
            child: InkWell(
              key: const ValueKey('desktop_topbar_search_btn'),
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              onTap: onToggleGlobalSearch,
              child: AnimatedContainer(
                duration: MotionTokens.fast,
                curve: MotionTokens.curveQuick,
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isGlobalSearchActive
                      ? primary.withValues(alpha: isDark ? 0.16 : 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(tokens.radiusSm),
                ),
                child: Icon(
                  isGlobalSearchActive
                      ? Icons.search_off_rounded
                      : Icons.search_rounded,
                  size: 17,
                  color: isGlobalSearchActive ? primary : tokens.textSecondary,
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart:
                  onWindowDragStart != null ? (_) => onWindowDragStart!() : null,
              onDoubleTap: onWindowDoubleTap,
              child: Container(
                height: double.infinity,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: projectName.isNotEmpty
                    ? Text(
                        projectName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.metaStyle(
                          fontWeight: FontWeight.w500,
                          color: tokens.textSecondary,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
          _buildNodeQuotaPill(context, primary, tokens),
          if (showSplitControls) ...[
            const SizedBox(width: 6),
            if (isSplitOpen) ...[
              _buildIconButton(
                key: const ValueKey('split_pane_axis_btn'),
                tooltip: splitAxis == Axis.vertical
                    ? context.l10n.hubSplitToHorizontalTip
                    : context.l10n.hubSplitToVerticalTip,
                active: true,
                primary: primary,
                tokens: tokens,
                onTap: onToggleSplitAxis,
                child: Icon(
                  splitAxis == Axis.vertical
                      ? Icons.vertical_split_rounded
                      : Icons.horizontal_split_rounded,
                  size: 16,
                  color: primary,
                ),
              ),
              const SizedBox(width: 2),
              _buildIconButton(
                key: const ValueKey('split_pane_swap_btn'),
                tooltip: splitAxis == Axis.vertical
                    ? context.l10n.hubSwapVerticalSplitTip
                    : context.l10n.hubSwapSplitTip,
                active: true,
                primary: primary,
                tokens: tokens,
                onTap: onSwapSplit,
                child: Icon(
                  splitAxis == Axis.vertical
                      ? Icons.swap_vert_rounded
                      : Icons.swap_horiz_rounded,
                  size: 16,
                  color: primary,
                ),
              ),
            ] else
              _buildIconButton(
                key: const ValueKey('desktop_split_pane_toggle_btn'),
                tooltip: context.l10n.hubOpenSplitTip,
                active: false,
                primary: primary,
                tokens: tokens,
                hasLabel: MediaQuery.sizeOf(context).width >= 1280.0,
                onTap: onOpenSplit,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.view_column_outlined,
                      size: 16.5,
                      color: tokens.textSecondary,
                    ),
                    if (MediaQuery.sizeOf(context).width >= 1280.0) ...[
                      const SizedBox(width: 5),
                      Text(
                        context.l10n.workspaceSplitView,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
          if (showWorkspaceToggle) ...[
            const SizedBox(width: 4),
            _buildIconButton(
              key: const ValueKey('desktop_workspace_toggle_btn'),
              tooltip: () {
                final base = isWorkspaceOpen
                    ? context.l10n.workspaceToggleCollapse
                    : context.l10n.hubExpandWorkspaceTip;
                final node = workspaceNodeName.trim();
                return node.isNotEmpty ? '$base · $node' : base;
              }(),
              active: isWorkspaceOpen,
              primary: primary,
              tokens: tokens,
              hasLabel: MediaQuery.sizeOf(context).width >= 1280.0,
              onTap: onToggleWorkspace,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _PanelToggleGlyph(
                        side: _PanelSide.right,
                        open: isWorkspaceOpen,
                        color: isWorkspaceOpen ? primary : tokens.textSecondary,
                      ),
                      if (terminalBgActive)
                        Positioned(
                          right: -3,
                          top: -3,
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: terminalLive
                                  ? AppColors.statusGreen(isDark)
                                  : AppColors.statusAmber(isDark),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (MediaQuery.sizeOf(context).width >= 1280.0) ...[
                    const SizedBox(width: 6),
                    Text(
                      context.l10n.workspacePanel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isWorkspaceOpen ? primary : tokens.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (windowControls.isNotEmpty) ...[
            const SizedBox(width: 4),
            ...windowControls,
          ],
        ],
      ),
    );
  }

  Widget _buildBrandMark(BuildContext context, Color primary, AppSurfaceTokens tokens) {
    return Tooltip(
      message: 'AGY Remote',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TetraBrandMark(
            key: ValueKey('desktop_topbar_brand_tetra'),
            size: 19,
          ),
          const SizedBox(width: 7),
          Text(
            'AGY Remote',
            style: tokens.headingStyle(
              TextStyle(
                fontSize: tokens.isEditorial ? 14.5 : 13.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: tokens.textPrimary,
              ),
              Theme.of(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNodeQuotaPill(
    BuildContext context,
    Color primary,
    AppSurfaceTokens tokens,
  ) {
    final activeNode = _activeNode;
    final groups = quotaData?.groups ?? const <QuotaGroup>[];
    final summary = resolveSummaryQuota(groups, selectedModel);
    final accountEmail = (quotaData?.accountEmail ?? '').trim();
    final accountTier = (quotaData?.accountTier ?? '').trim();
    final todayUsage = quotaData?.tokenUsage?.today;

    final lang = Localizations.localeOf(context).languageCode;
    final pct = (summary.fraction * 100).round();
    String? quotaChip;
    if (!isConnected) {
      quotaChip =
          isConnecting ? context.l10n.hubConnecting : context.l10n.hubDisconnected;
    } else if (summary.hasQuota) {
      final remWord = switch (lang) {
        'zh' => '余',
        'ja' => '残',
        _ => 'left',
      };
      quotaChip = summary.seriesLabel.isNotEmpty
          ? (lang == 'en'
              ? '${summary.seriesLabel} $pct% $remWord'
              : '${summary.seriesLabel} $remWord$pct%')
          : (lang == 'en' ? '$pct% $remWord' : '$remWord$pct%');
    } else if (todayUsage != null && todayUsage.totalTokens > 0) {
      quotaChip = formatCompactTokenCount(todayUsage.totalTokens);
    }

    final nodeQuotaTooltip = (isConnected && summary.hasQuota)
        ? switch (lang) {
            'zh' =>
              '${summary.seriesLabel.isNotEmpty ? "${summary.seriesLabel} " : ""}剩余配额 $pct%（5小时/周窗口最低值）· 点击查看详情与切换节点',
            'ja' =>
              '${summary.seriesLabel.isNotEmpty ? "${summary.seriesLabel} " : ""}残りクォータ $pct%（5時間/週間枠の最小値）· クリックで詳細・ノード切替',
            _ =>
              '${summary.seriesLabel.isNotEmpty ? "${summary.seriesLabel} " : ""}remaining quota: $pct% (lowest of 5h/weekly window) · Click for details & node menu',
          }
        : context.l10n.sidebarNodeMenuTooltip;

    Color quotaColorFor(double f) {
      if (f >= 0.5) return primary;
      if (f >= 0.2) return AppColors.statusAmber(isDark);
      return AppColors.statusRed(isDark);
    }

    final pillDotColor = !isConnected
        ? (isConnecting
            ? primary.withValues(alpha: 0.72)
            : AppColors.statusRed(isDark))
        : (activeNode != null
            ? _dotColorFor(activeNode, tokens)
            : AppColors.statusGreen(isDark));

    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(tokens.elevatedBg),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(6),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            side: BorderSide(color: tokens.hairline, width: 0.9),
          ),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
      ),
      menuChildren: [
        if (nodes.length > 1) ...[
          for (final node in nodes)
            MenuItemButton(
              key: ValueKey('topbar_node_option_${node.id}'),
              onPressed: () => onSwitchNode(node.id),
              leadingIcon: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _dotColorFor(node, tokens),
                ),
              ),
              trailingIcon: node.id == selectedNodeId
                  ? Icon(Icons.check_rounded, size: 15, color: primary)
                  : null,
              child: Text(
                node.name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight:
                      node.id == selectedNodeId ? FontWeight.w600 : FontWeight.w400,
                  color: node.id == selectedNodeId
                      ? tokens.textPrimary
                      : tokens.textSecondary,
                ),
              ),
            ),
          Divider(height: 1, thickness: 0.8, color: tokens.hairline),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: 256,
              maxWidth: 292,
              maxHeight: 360,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (accountEmail.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.account_circle_outlined,
                          size: 13.5,
                          color: tokens.textTertiary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            accountEmail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        if (accountTier.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              accountTier,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Divider(height: 1, thickness: 0.8, color: tokens.hairline),
                    const SizedBox(height: 8),
                  ],
                  QuotaDetailsPanel(
                    quotaData: quotaData,
                    isLoadingQuota: isLoadingQuota,
                    isDark: isDark,
                    onRequestQuota: onRefreshNodesAndQuota,
                  ),
                ],
              ),
            ),
          ),
        ),
        Divider(height: 1, thickness: 0.8, color: tokens.hairline),
        MenuItemButton(
          key: const ValueKey('topbar_refresh_quota_btn'),
          leadingIcon: isLoadingQuota
              ? SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.6, color: primary),
                )
              : Icon(Icons.refresh_rounded, size: 15, color: tokens.textSecondary),
          onPressed: isLoadingQuota ? null : onRefreshNodesAndQuota,
          child: Text(
            context.l10n.sidebarRefreshNodesQuota,
            style: TextStyle(fontSize: 12.5, color: tokens.textPrimary),
          ),
        ),
        if (onSwitchAccount != null)
          MenuItemButton(
            key: const ValueKey('topbar_switch_account_btn'),
            leadingIcon: Icon(
              Icons.switch_account_outlined,
              size: 15,
              color: tokens.textSecondary,
            ),
            onPressed: onSwitchAccount,
            child: Text(
              context.l10n.sidebarSwitchAccount,
              style: TextStyle(fontSize: 12.5, color: tokens.textPrimary),
            ),
          ),
        if (onRestartEngine != null)
          MenuItemButton(
            key: const ValueKey('topbar_restart_engine_btn'),
            leadingIcon: Icon(
              Icons.restart_alt_rounded,
              size: 15,
              color: tokens.textSecondary,
            ),
            onPressed: onRestartEngine,
            child: Text(
              context.l10n.sidebarRestartIde,
              style: TextStyle(fontSize: 12.5, color: tokens.textPrimary),
            ),
          ),
      ],
      builder: (_, controller, __) => Tooltip(
        message: nodeQuotaTooltip,
        child: InkWell(
          key: const ValueKey('desktop_shell_node_pill'),
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
          child: AnimatedContainer(
            duration: MotionTokens.fast,
            curve: MotionTokens.curveQuick,
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: tokens.cardBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tokens.hairline, width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6.5,
                  height: 6.5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: pillDotColor,
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 132),
                  child: Text(
                    activeNode?.name ?? context.l10n.sidebarNoNodesAvailable,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                if (isLoadingQuota) ...[
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.4,
                      color: primary,
                    ),
                  ),
                ] else if (quotaChip != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Text(
                      '·',
                      style: TextStyle(fontSize: 12, color: tokens.textTertiary),
                    ),
                  ),
                  Text(
                    quotaChip,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: !isConnected
                          ? pillDotColor
                          : (summary.hasQuota
                              ? quotaColorFor(summary.fraction)
                              : tokens.textSecondary),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                const SizedBox(width: 3),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 14,
                  color: tokens.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton({
    required Key key,
    required String tooltip,
    required bool active,
    required Color primary,
    required AppSurfaceTokens tokens,
    required VoidCallback onTap,
    required Widget child,
    bool hasLabel = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: AnimatedContainer(
          duration: MotionTokens.fast,
          curve: MotionTokens.curveQuick,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          height: 28,
          padding: hasLabel
              ? const EdgeInsets.symmetric(horizontal: 8)
              : EdgeInsets.zero,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? primary.withValues(alpha: isDark ? 0.16 : 0.11)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: child,
        ),
      ),
    );
  }
}

enum _PanelSide { left, right }

/// Crisp minimalist panel toggle icon (rounded frame + left or right rail divider).
class _PanelToggleGlyph extends StatelessWidget {
  final _PanelSide side;
  final bool open;
  final Color color;

  const _PanelToggleGlyph({
    required this.side,
    required this.open,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(16, 14),
      painter: _PanelTogglePainter(side: side, open: open, color: color),
    );
  }
}

class _PanelTogglePainter extends CustomPainter {
  final _PanelSide side;
  final bool open;
  final Color color;

  const _PanelTogglePainter({
    required this.side,
    required this.open,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.7, 0.7, size.width - 1.4, size.height - 1.4),
      const Radius.circular(3.2),
    );

    final dividerX =
        side == _PanelSide.left ? size.width * 0.36 : size.width * 0.64;

    if (open) {
      final fillPaint = Paint()
        ..color = color.withValues(alpha: 0.22)
        ..style = PaintingStyle.fill;
      canvas.save();
      canvas.clipRRect(rect);
      if (side == _PanelSide.left) {
        canvas.drawRect(Rect.fromLTWH(0, 0, dividerX, size.height), fillPaint);
      } else {
        canvas.drawRect(
          Rect.fromLTWH(dividerX, 0, size.width - dividerX, size.height),
          fillPaint,
        );
      }
      canvas.restore();
    }

    canvas.drawRRect(rect, stroke);
    canvas.drawLine(
      Offset(dividerX, 1.0),
      Offset(dividerX, size.height - 1.0),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _PanelTogglePainter oldDelegate) =>
      oldDelegate.side != side ||
      oldDelegate.open != open ||
      oldDelegate.color != color;
}
