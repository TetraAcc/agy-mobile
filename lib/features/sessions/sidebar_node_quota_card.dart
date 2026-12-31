import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/surface_tokens.dart';
import '../../models/models.dart';
import 'quota_details_panel.dart';

/// Standalone node switcher & expandable quota/token card rendered inside the mobile/secondary drawer.
/// Owns its own [_isQuotaExpanded] state and delegates detailed 5h/weekly/token rendering to [QuotaDetailsPanel].
class SidebarNodeQuotaCard extends StatefulWidget {
  final List<HostNode> nodes;
  final String selectedNode;
  final ValueChanged<String> onSwitchNode;
  final VoidCallback? onRefreshNodes;
  final QuotaData? quotaData;
  final bool isLoadingQuota;
  final VoidCallback onRequestQuota;
  final String selectedModel;
  final bool isDark;
  final VoidCallback? onSwitchAccount;
  final VoidCallback? onRestartEngine;
  final VoidCallback? onBeforeCloseDrawerAction;

  const SidebarNodeQuotaCard({
    super.key,
    required this.nodes,
    required this.selectedNode,
    required this.onSwitchNode,
    this.onRefreshNodes,
    required this.quotaData,
    required this.isLoadingQuota,
    required this.onRequestQuota,
    required this.selectedModel,
    required this.isDark,
    this.onSwitchAccount,
    this.onRestartEngine,
    this.onBeforeCloseDrawerAction,
  });

  @override
  State<SidebarNodeQuotaCard> createState() => _SidebarNodeQuotaCardState();
}

class _SidebarNodeQuotaCardState extends State<SidebarNodeQuotaCard> {
  bool _isQuotaExpanded = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final tokens = context.surfaces;
    final surfaceBg = tokens.cardBg;
    final border = tokens.hairline;
    final textPrimary = tokens.textPrimary;
    final textSecondary = tokens.textSecondary;
    final textTertiary = tokens.textTertiary;
    final primary = Theme.of(context).colorScheme.primary;

    final groups = widget.quotaData?.groups ?? const <QuotaGroup>[];
    final accountEmail = (widget.quotaData?.accountEmail ?? '').trim();
    final accountTier = (widget.quotaData?.accountTier ?? '').trim();
    final isAgentPlatform = widget.quotaData?.isAgentPlatform ?? false;
    final tokenUsage = widget.quotaData?.tokenUsage;
    final todayUsage = tokenUsage?.today;
    final totalUsage = tokenUsage?.total;
    final showTokenOnlySummary =
        groups.isEmpty && (isAgentPlatform || (tokenUsage?.hasAny ?? false));
    final activeNode = widget.nodes.isEmpty
        ? null
        : widget.nodes.firstWhere(
            (n) => n.id == widget.selectedNode,
            orElse: () => widget.nodes.first,
          );

    final summary = resolveSummaryQuota(groups, widget.selectedModel);
    final hasQuotaBucket = summary.hasQuota;
    final overallFraction = summary.fraction;

    final barColor = !hasQuotaBucket
        ? border
        : (overallFraction >= 0.5
            ? primary
            : (overallFraction >= 0.2
                ? AppColors.warningAmber
                : AppColors.offlineRed));
    final pctSummary = !hasQuotaBucket
        ? '--'
        : (summary.seriesLabel.isNotEmpty
            ? '${summary.seriesLabel} ${(overallFraction * 100).round()}%'
            : '${(overallFraction * 100).round()}%');

    Color dotColorFor(HostNode node) {
      if (!node.isOnline) return textTertiary.withValues(alpha: 0.45);
      return node.engineAlive
          ? AppColors.statusGreen(isDark)
          : AppColors.statusAmber(isDark);
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 2, 12, 10),
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MenuAnchor(
            style: MenuStyle(
              backgroundColor: WidgetStatePropertyAll(tokens.elevatedBg),
              surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
              elevation: const WidgetStatePropertyAll(4),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: border, width: 1.0),
                ),
              ),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(vertical: 6),
              ),
            ),
            menuChildren: [
              if (widget.nodes.length > 1) ...[
                for (final node in widget.nodes)
                  MenuItemButton(
                    key: ValueKey('sidebar_node_option_${node.id}'),
                    onPressed: () => widget.onSwitchNode(node.id),
                    leadingIcon: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dotColorFor(node),
                      ),
                    ),
                    trailingIcon: node.id == widget.selectedNode
                        ? Icon(Icons.check_rounded, size: 15, color: primary)
                        : null,
                    child: Text(
                      node.name,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: node.id == widget.selectedNode
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: node.id == widget.selectedNode
                            ? textPrimary
                            : textSecondary,
                      ),
                    ),
                  ),
                Divider(height: 1, thickness: 1.0, color: border),
              ],
              if (accountEmail.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 7, 12, 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_circle_outlined,
                        size: 14,
                        color: textTertiary,
                      ),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 165),
                        child: Text(
                          accountEmail,
                          key: const ValueKey('sidebar_node_account_email'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: textPrimary,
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
                            color: primary.withValues(alpha: isDark ? 0.14 : 0.09),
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
                ),
                Divider(height: 1, thickness: 1.0, color: border),
              ],
              MenuItemButton(
                key: const ValueKey('sidebar_refresh_quota_btn'),
                leadingIcon: widget.isLoadingQuota
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: primary,
                        ),
                      )
                    : Icon(Icons.refresh_rounded, size: 15, color: textSecondary),
                onPressed: widget.isLoadingQuota
                    ? null
                    : () {
                        widget.onRefreshNodes?.call();
                        widget.onRequestQuota();
                      },
                child: Text(
                  context.l10n.sidebarRefreshNodesQuota,
                  style: TextStyle(fontSize: 12.5, color: textPrimary),
                ),
              ),
              if (widget.onSwitchAccount != null)
                MenuItemButton(
                  key: const ValueKey('sidebar_switch_account_btn'),
                  leadingIcon: Icon(
                    Icons.switch_account_outlined,
                    size: 15,
                    color: textSecondary,
                  ),
                  onPressed: () {
                    widget.onBeforeCloseDrawerAction?.call();
                    widget.onSwitchAccount?.call();
                  },
                  child: Text(
                    context.l10n.sidebarSwitchAccount,
                    style: TextStyle(fontSize: 12.5, color: textPrimary),
                  ),
                ),
              if (widget.onRestartEngine != null)
                MenuItemButton(
                  key: const ValueKey('sidebar_restart_engine_btn'),
                  leadingIcon: Icon(
                    Icons.restart_alt_rounded,
                    size: 15,
                    color: textSecondary,
                  ),
                  onPressed: () {
                    widget.onBeforeCloseDrawerAction?.call();
                    widget.onRestartEngine?.call();
                  },
                  child: Text(
                    context.l10n.sidebarRestartIde,
                    style: TextStyle(fontSize: 12.5, color: textPrimary),
                  ),
                ),
            ],
            builder: (_, controller, __) => Tooltip(
              message: context.l10n.sidebarNodeMenuTooltip,
              child: InkWell(
                key: const ValueKey('sidebar_node_menu_btn'),
                borderRadius: BorderRadius.circular(6),
                onTap: () {
                  if (controller.isOpen) {
                    controller.close();
                  } else {
                    controller.open();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      if (activeNode != null) ...[
                        Container(
                          width: 7.5,
                          height: 7.5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: dotColorFor(activeNode),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          activeNode?.name ?? context.l10n.sidebarNoNodesAvailable,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: activeNode != null ? textPrimary : textTertiary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      if (widget.isLoadingQuota)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: SizedBox(
                            width: 11,
                            height: 11,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: primary,
                            ),
                          ),
                        ),
                      AnimatedRotation(
                        turns: controller.isOpen ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Tooltip(
            message: _isQuotaExpanded
                ? (showTokenOnlySummary
                    ? context.l10n.sidebarCollapseTokenDetails
                    : context.l10n.sidebarCollapseQuotaDetails)
                : (showTokenOnlySummary
                    ? context.l10n.sidebarExpandTokenDetails
                    : context.l10n.sidebarExpandQuotaDetails),
            child: InkWell(
              key: const ValueKey('sidebar_quota_toggle'),
              onTap: () => setState(() => _isQuotaExpanded = !_isQuotaExpanded),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    if (showTokenOnlySummary) ...[
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          totalUsage != null
                              ? context.l10n.sidebarTodayAndTotalToken(
                                  formatCompactTokenCount(todayUsage?.totalTokens ?? 0),
                                  formatCompactTokenCount(totalUsage.totalTokens),
                                )
                              : context.l10n.sidebarTodayTokenOnly(
                                  formatCompactTokenCount(todayUsage?.totalTokens ?? 0),
                                ),
                          key: const ValueKey('sidebar_token_summary_text'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: textPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        widget.isLoadingQuota ? '...' : 'tokens',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: textTertiary,
                        ),
                      ),
                    ] else ...[
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: hasQuotaBucket ? overallFraction : 0.0,
                            minHeight: 4,
                            backgroundColor: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : context.surfaces.hairline,
                            valueColor: AlwaysStoppedAnimation<Color>(barColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        widget.isLoadingQuota && !hasQuotaBucket ? '...' : pctSummary,
                        key: const ValueKey('sidebar_quota_summary_text'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: textSecondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    const SizedBox(width: 2),
                    Icon(
                      _isQuotaExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(color: border, height: 1),
                  const SizedBox(height: 8),
                  QuotaDetailsPanel(
                    quotaData: widget.quotaData,
                    isLoadingQuota: widget.isLoadingQuota,
                    isDark: isDark,
                    onRequestQuota: widget.onRequestQuota,
                  ),
                ],
              ),
            ),
            crossFadeState: _isQuotaExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ],
      ),
    );
  }
}
