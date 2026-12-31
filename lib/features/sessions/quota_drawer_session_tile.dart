part of 'quota_drawer.dart';

extension _QuotaDrawerSessionTileExt on _QuotaDrawerState {
  Widget _buildSessionTile(
    BuildContext context,
    SessionItem s, {
    required bool isIndented,
    String? projectTag,
  }) {
    final isCurrent = s.id == widget.activeSessionId;
    final isInRightPane = widget.secondarySessionId != null &&
        widget.secondarySessionId!.isNotEmpty &&
        widget.secondaryNodeId == widget.selectedNode &&
        s.id == widget.secondarySessionId;
    final isRunning = widget.runningSessionIds.contains(s.id) || s.isRunning;
    final isSelected = _isMultiSelectMode && _selectedSessionIds.contains(s.id);
    final canSwipePin = !widget.isPermanentSidebar &&
        !_isMultiSelectMode &&
        widget.canWrite &&
        widget.onTogglePinSession != null;
    final canSwipeArchive =
        !widget.isPermanentSidebar && !_isMultiSelectMode && widget.canDelete;

    return SidebarSessionTile(
      session: s,
      isIndented: isIndented,
      projectTag: projectTag,
      isDark: isDark,
      isCurrent: isCurrent,
      isInRightPane: isInRightPane,
      secondaryPaneBadgeLabel: widget.secondaryPaneBadgeLabel,
      isRunning: isRunning,
      isWidgetPinned: widget.widgetPinnedSessionIds.contains(s.id),
      isPermanentSidebar: widget.isPermanentSidebar,
      isMultiSelectMode: _isMultiSelectMode,
      isSelected: isSelected,
      canSwipePin: canSwipePin,
      canSwipeArchive: canSwipeArchive,
      onTap: () {
        final isShift =
            widget.isPermanentSidebar && HardwareKeyboard.instance.isShiftPressed;
        final isCtrlOrMeta = widget.isPermanentSidebar &&
            (HardwareKeyboard.instance.isControlPressed ||
                HardwareKeyboard.instance.isMetaPressed);
        if (widget.canDelete && (_isMultiSelectMode || isShift || isCtrlOrMeta)) {
          HapticFeedback.selectionClick();
          if (!_isMultiSelectMode) {
            _updateState(() => _isMultiSelectMode = true);
          }
          _toggleSelectSession(s.id, range: isShift);
          return;
        }
        HapticFeedback.selectionClick();
        _closeIfDrawer(context);
        widget.onSwitchSession(s);
      },
      onLongPress: _isMultiSelectMode
          ? () {
              HapticFeedback.selectionClick();
              _toggleSelectSession(s.id);
            }
          : () => _showSessionActionSheet(context, s),
      onSwipePin: canSwipePin ? () => widget.onTogglePinSession?.call(s) : null,
      onSwipeArchive: canSwipeArchive
          ? () {
              if (widget.onQuickArchiveSession != null) {
                widget.onQuickArchiveSession!(s);
              } else {
                widget.onDeleteSession(s.id);
              }
            }
          : null,
      onOpenContextMenu: (pos) => _showSessionContextMenu(context, s, pos),
      trailingMenu: (widget.isPermanentSidebar && !_isMultiSelectMode)
          ? _buildSessionPopupMenuButton(context, s)
          : null,
    );
  }

  List<PopupMenuEntry<String>> _buildSessionMenuEntries(
    BuildContext context,
    SessionItem s,
  ) {
    final canRename = widget.canWrite && widget.onRenameSession != null;
    final canPin = widget.canWrite && widget.onTogglePinSession != null;
    final canWidgetPin = widget.onToggleWidgetPinSession != null;
    final isWidgetPinned = widget.widgetPinnedSessionIds.contains(s.id);
    final canArchive = widget.canDelete;
    final canPermDelete = widget.canDelete && widget.onPermanentDeleteSession != null;

    PopupMenuItem<String> buildItem(
      String value,
      IconData icon,
      String label, {
      bool isDanger = false,
    }) {
      return buildAppContextMenuItem<String>(
        value: value,
        icon: icon,
        label: label,
        isDark: isDark,
        isDanger: isDanger,
      );
    }

    final entries = <PopupMenuEntry<String>>[];
    if (widget.onOpenInSplitPane != null) {
      entries.add(buildItem('open_split', Icons.splitscreen_rounded, context.l10n.sidebarOpenSplit));
    }
    if (canRename) {
      entries.add(buildItem('rename', Icons.edit_outlined, context.l10n.sidebarRename));
    }
    if (canPin) {
      entries.add(
        buildItem(
          'pin',
          s.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
          s.isPinned ? context.l10n.sidebarUnpin : context.l10n.sidebarPin,
        ),
      );
    }
    if (canWidgetPin) {
      entries.add(
        buildItem(
          'widget_pin',
          isWidgetPinned ? Icons.widgets_outlined : Icons.widgets_rounded,
          isWidgetPinned ? context.l10n.sidebarUnpinWidget : context.l10n.sidebarPinWidget,
        ),
      );
    }
    if (entries.isNotEmpty) {
      entries.add(const PopupMenuDivider(height: 8));
    }
    entries.add(buildItem('copy_title', Icons.content_copy_rounded, context.l10n.sidebarCopyTitle));
    entries.add(buildItem('copy_id', Icons.tag_rounded, context.l10n.sidebarCopySessionId));
    if (canArchive) {
      entries.add(buildItem('batch_select', Icons.checklist_rounded, context.l10n.sidebarBatchSelect));
    }
    if (canArchive || canPermDelete) {
      entries.add(const PopupMenuDivider(height: 8));
    }
    if (canArchive) {
      entries.add(buildItem('archive', Icons.archive_outlined, context.l10n.sidebarArchive));
    }
    if (canPermDelete) {
      entries.add(buildItem('delete', Icons.delete_outline_rounded, context.l10n.commonDelete, isDanger: true));
    }
    return entries;
  }

  Future<void> _showSessionContextMenu(
    BuildContext context,
    SessionItem s,
    Offset globalPosition,
  ) async {
    final action = await showAppContextMenu<String>(
      context: context,
      globalPosition: globalPosition,
      isDark: isDark,
      minWidth: 172,
      items: _buildSessionMenuEntries(context, s),
    );
    if (action != null && context.mounted) {
      _handleSessionMenuAction(context, s, action);
    }
  }

  Widget _buildSessionPopupMenuButton(BuildContext context, SessionItem s) {
    return PopupMenuButton<String>(
      key: ValueKey('session_more_${s.id}'),
      tooltip: context.l10n.sidebarSessionActionsTooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 172),
      color: context.surfaces.elevatedBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: context.surfaces.hairlineStrong,
        ),
      ),
      onSelected: (action) => _handleSessionMenuAction(context, s, action),
      itemBuilder: (_) => _buildSessionMenuEntries(context, s),
      child: SizedBox(
        width: 28,
        height: 28,
        child: Center(
          child: Icon(
            Icons.more_vert_rounded,
            size: 16,
            color: context.surfaces.textTertiary,
          ),
        ),
      ),
    );
  }

  void _handleSessionMenuAction(BuildContext context, SessionItem s, String action) {
    switch (action) {
      case 'open_split':
        _closeIfDrawer(context);
        widget.onOpenInSplitPane?.call(s);
        break;
      case 'rename':
        _showRenameSessionDialog(context, s);
        break;
      case 'pin':
        widget.onTogglePinSession?.call(s);
        break;
      case 'widget_pin':
        widget.onToggleWidgetPinSession?.call(s);
        break;
      case 'copy_title':
        Clipboard.setData(ClipboardData(text: s.title));
        AppTopToast.show(
          context,
          context.l10n.sidebarCopiedTitle,
          duration: const Duration(milliseconds: 1500),
        );
        break;
      case 'copy_id':
        Clipboard.setData(ClipboardData(text: s.id));
        AppTopToast.show(
          context,
          context.l10n.sidebarCopiedSessionId,
          duration: const Duration(milliseconds: 1500),
        );
        break;
      case 'batch_select':
        _enterMultiSelect(s.id);
        break;
      case 'archive':
        _confirmDeleteSession(context, s);
        break;
      case 'delete':
        _confirmPermanentDeleteSession(context, s);
        break;
    }
  }

  void _showSessionActionSheet(BuildContext context, SessionItem s) {
    final canRename = widget.canWrite && widget.onRenameSession != null;
    final canPin = widget.canWrite && widget.onTogglePinSession != null;
    final canWidgetPin = widget.onToggleWidgetPinSession != null;
    final isWidgetPinned = widget.widgetPinnedSessionIds.contains(s.id);
    final canArchive = widget.canDelete;
    final canPermDelete = widget.canDelete && widget.onPermanentDeleteSession != null;
    final iconColor = isDark ? Colors.white70 : Colors.black87;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.surfaces.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        void runAction(String action) {
          Navigator.pop(ctx);
          _handleSessionMenuAction(context, s, action);
        }

        return SafeArea(
          child: ConstrainedBox(
            constraints: ResponsiveLayout.compactSheetConstraints(ctx),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Text(
                    s.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ),
                const Divider(height: 1),
                if (widget.onOpenInSplitPane != null)
                  ListTile(
                    leading: Icon(Icons.splitscreen_rounded, color: Theme.of(context).colorScheme.primary),
                    title: Text(context.l10n.sidebarOpenSplit),
                    onTap: () => runAction('open_split'),
                  ),
                if (canRename)
                  ListTile(
                    leading: Icon(Icons.edit_outlined, color: iconColor),
                    title: Text(context.l10n.sidebarRename),
                    onTap: () => runAction('rename'),
                  ),
                if (canPin)
                  ListTile(
                    leading: Icon(
                      s.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(s.isPinned ? context.l10n.sidebarUnpin : context.l10n.sidebarPin),
                    onTap: () => runAction('pin'),
                  ),
                if (canWidgetPin)
                  ListTile(
                    leading: Icon(
                      isWidgetPinned ? Icons.widgets_outlined : Icons.widgets_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(
                      isWidgetPinned ? context.l10n.sidebarUnpinWidget : context.l10n.sidebarPinWidget,
                    ),
                    onTap: () => runAction('widget_pin'),
                  ),
                if (canRename || canPin) const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.content_copy_rounded, color: iconColor),
                  title: Text(context.l10n.sidebarCopyTitle),
                  onTap: () => runAction('copy_title'),
                ),
                ListTile(
                  leading: Icon(Icons.tag_rounded, color: iconColor),
                  title: Text(context.l10n.sidebarCopySessionId),
                  onTap: () => runAction('copy_id'),
                ),
                if (canArchive)
                  ListTile(
                    key: const ValueKey('session_sheet_multi_select'),
                    leading: Icon(Icons.checklist_rounded, color: Theme.of(context).colorScheme.primary),
                    title: Text(context.l10n.sidebarBatchSelect),
                    onTap: () => runAction('batch_select'),
                  ),
                if (canArchive || canPermDelete) const Divider(height: 1),
                if (canArchive)
                  ListTile(
                    leading: Icon(Icons.archive_outlined, color: iconColor),
                    title: Text(context.l10n.sidebarArchive),
                    onTap: () => runAction('archive'),
                  ),
                if (canPermDelete)
                  ListTile(
                    leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                    title: Text(context.l10n.commonDelete, style: const TextStyle(color: Colors.redAccent)),
                    onTap: () => runAction('delete'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showRenameSessionDialog(BuildContext context, SessionItem s) {
    final onRename = widget.onRenameSession;
    if (onRename == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => RenameSessionDialog(
        initialTitle: s.title,
        isDark: isDark,
        onSubmit: (nextTitle) => onRename(s, nextTitle),
      ),
    );
  }

  void _confirmDeleteSession(BuildContext context, SessionItem s) {
    final l10n = context.l10n;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: context.surfaces.elevatedBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(l10n.sidebarArchiveConfirmTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: Text(
            l10n.sidebarArchiveConfirmBody(s.title),
            style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.commonCancel, style: TextStyle(color: isDark ? Colors.white60 : Colors.black54)),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onDeleteSession(s.id);
              },
              child: Text(l10n.sidebarArchiveConfirmBtn),
            ),
          ],
        );
      },
    );
  }

  void _confirmPermanentDeleteSession(BuildContext context, SessionItem s) {
    final onPermDelete = widget.onPermanentDeleteSession;
    if (onPermDelete == null) return;
    final l10n = context.l10n;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: context.surfaces.elevatedBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            l10n.sidebarDeleteConfirmTitle,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.redAccent),
          ),
          content: Text(
            l10n.sidebarDeleteConfirmBody(s.title),
            style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.commonCancel, style: TextStyle(color: isDark ? Colors.white60 : Colors.black54)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                onPermDelete(s.id);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent.shade700,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              child: Text(l10n.sidebarDeleteConfirmBtn),
            ),
          ],
        );
      },
    );
  }
}
