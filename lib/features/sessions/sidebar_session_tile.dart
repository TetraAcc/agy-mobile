import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/widgets/context_menu_region.dart';
import '../../models/models.dart';
import 'sidebar_status_widgets.dart';

/// Standalone session list row widget for the sidebar & drawer.
/// Decoupled from [_QuotaDrawerState] so styling, dual-theme variants, multi-select,
/// and swipe interactions are self-contained and directly testable.
class SidebarSessionTile extends StatelessWidget {
  final SessionItem session;
  final bool isIndented;
  final String? projectTag;
  final bool isDark;
  final bool isCurrent;
  final bool isInRightPane;
  final String secondaryPaneBadgeLabel;
  final bool isRunning;
  final bool isWidgetPinned;
  final bool isPermanentSidebar;
  final bool isMultiSelectMode;
  final bool isSelected;
  final bool canSwipePin;
  final bool canSwipeArchive;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onSwipePin;
  final VoidCallback? onSwipeArchive;
  final ValueChanged<Offset> onOpenContextMenu;
  final Widget? trailingMenu;

  const SidebarSessionTile({
    super.key,
    required this.session,
    required this.isIndented,
    this.projectTag,
    required this.isDark,
    required this.isCurrent,
    required this.isInRightPane,
    required this.secondaryPaneBadgeLabel,
    required this.isRunning,
    required this.isWidgetPinned,
    required this.isPermanentSidebar,
    required this.isMultiSelectMode,
    required this.isSelected,
    required this.canSwipePin,
    required this.canSwipeArchive,
    required this.onTap,
    required this.onLongPress,
    this.onSwipePin,
    this.onSwipeArchive,
    required this.onOpenContextMenu,
    this.trailingMenu,
  });

  @override
  Widget build(BuildContext context) {
    final s = session;
    final primary = Theme.of(context).colorScheme.primary;
    final tokens = context.surfaces;
    final textPrimary = tokens.textPrimary;
    final textSecondary = tokens.textSecondary;
    final textTertiary = tokens.textTertiary;
    final subtitleColor = (isCurrent || isSelected) ? textSecondary : textTertiary;
    final activeBg = tokens.selectedBg;
    final tileRadius = BorderRadius.circular(tokens.radiusMd);
    final verticalPad = tokens.navItemHeight >= 38.0 ? 9.5 : 6.5;

    final showTimestamp = s.updatedAt.isNotEmpty && !isRunning;
    final hasProjectTag = projectTag != null && projectTag!.isNotEmpty;
    final showMetaRow = isRunning || hasProjectTag || showTimestamp;

    Widget tileCard = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: isSelected
            ? primary.withValues(alpha: isDark ? 0.16 : 0.12)
            : (isCurrent ? activeBg : Colors.transparent),
        borderRadius: tileRadius,
        border: isSelected
            ? Border.all(color: primary.withValues(alpha: 0.42), width: 0.9)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        borderRadius: tileRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Stack(
            children: [
              if (tokens.showSelectedAccentBar)
                Positioned(
                  left: 0,
                  top: 6,
                  bottom: 6,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: (isCurrent && !isMultiSelectMode) ? 1.0 : 0.0,
                    child: Container(
                      width: 2.5,
                      decoration: BoxDecoration(
                        color: primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  10,
                  verticalPad,
                  (isPermanentSidebar && !isMultiSelectMode) ? 4 : 10,
                  verticalPad,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (isMultiSelectMode) ...[
                      Container(
                        key: ValueKey('session_check_${s.id}'),
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? primary : Colors.transparent,
                          border: Border.all(
                            color: isSelected
                                ? primary
                                : (isDark ? Colors.white30 : Colors.black26),
                            width: 1.5,
                          ),
                        ),
                        child: isSelected
                            ? Icon(
                                Icons.check_rounded,
                                size: 12.5,
                                color: AppColors.accentForeground(isDark, primary),
                              )
                            : null,
                      ),
                      const SizedBox(width: 9),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              if (isRunning) ...[
                                RunningSessionPulseDot(color: primary),
                                const SizedBox(width: 7),
                              ] else if (s.isPinned) ...[
                                Icon(
                                  Icons.push_pin_rounded,
                                  size: 12,
                                  color: primary,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  s.title,
                                  style: TextStyle(
                                    color: isCurrent ? textPrimary : textSecondary,
                                    fontSize: 13,
                                    fontWeight: isCurrent
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isInRightPane) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(
                                      alpha: isDark ? 0.22 : 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    secondaryPaneBadgeLabel,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: primary,
                                    ),
                                  ),
                                ),
                              ],
                              if (isWidgetPinned) ...[
                                const SizedBox(width: 5),
                                Tooltip(
                                  message: context.l10n.sidebarPinnedWidgetTooltip,
                                  child: Icon(
                                    Icons.widgets_rounded,
                                    size: 12,
                                    color: primary.withValues(alpha: 0.85),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (showMetaRow) ...[
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                if (isRunning)
                                  Text(
                                    context.l10n.sidebarJustNowRunning,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: primary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  )
                                else ...[
                                  if (hasProjectTag)
                                    Flexible(
                                      child: Text(
                                        projectTag!,
                                        style: tokens.metaStyle(
                                          color: subtitleColor,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  if (hasProjectTag && showTimestamp)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: Text(
                                        '·',
                                        style: tokens.metaStyle(
                                          color: subtitleColor,
                                        ),
                                      ),
                                    ),
                                  if (showTimestamp)
                                    Text(
                                      s.updatedAt,
                                      style: tokens.metaStyle(
                                        color: subtitleColor,
                                      ),
                                      maxLines: 1,
                                    ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailingMenu != null) trailingMenu!,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (canSwipePin || canSwipeArchive) {
      final swipeDirection = (canSwipePin && canSwipeArchive)
          ? DismissDirection.horizontal
          : (canSwipePin
              ? DismissDirection.startToEnd
              : DismissDirection.endToStart);
      final amberColor = AppColors.statusAmber(isDark);

      tileCard = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Dismissible(
          key: ValueKey('swipe_session_${s.id}'),
          direction: swipeDirection,
          dismissThresholds: const {
            DismissDirection.startToEnd: 0.28,
            DismissDirection.endToStart: 0.32,
          },
          background: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: isDark ? 0.22 : 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  s.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                  size: 15,
                  color: primary,
                ),
                const SizedBox(width: 6),
                Text(
                  s.isPinned
                      ? context.l10n.sidebarUnpin
                      : context.l10n.sidebarPin,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: primary,
                  ),
                ),
              ],
            ),
          ),
          secondaryBackground: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: amberColor.withValues(alpha: isDark ? 0.22 : 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.sidebarArchive,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: amberColor,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.archive_outlined,
                  size: 15,
                  color: amberColor,
                ),
              ],
            ),
          ),
          confirmDismiss: (dir) async {
            if (dir == DismissDirection.startToEnd && canSwipePin) {
              HapticFeedback.lightImpact();
              onSwipePin?.call();
              return false;
            }
            if (dir == DismissDirection.endToStart && canSwipeArchive) {
              HapticFeedback.mediumImpact();
              onSwipeArchive?.call();
              return false;
            }
            return false;
          },
          child: tileCard,
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(left: isIndented ? 18 : 8, right: 8, bottom: 2),
      child: isMultiSelectMode
          ? tileCard
          : AppContextMenuRegion(
              onOpenMenu: onOpenContextMenu,
              child: tileCard,
            ),
    );
  }
}
