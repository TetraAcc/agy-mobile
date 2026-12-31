part of 'quota_drawer.dart';

extension _QuotaDrawerMultiSelectExt on _QuotaDrawerState {
  List<String> _visibleOrderedSessionIds() {
    final ordered = <String>[];
    final seen = <String>{};
    void push(String id) {
      if (seen.add(id)) ordered.add(id);
    }

    if (_groupBy == SidebarGroupBy.activity) {
      final allEntries = _collectAllEntries();
      final now = (widget.nowProvider ?? DateTime.now)();
      final todayStart = DateTime(now.year, now.month, now.day);
      final recent7Start = todayStart.subtract(const Duration(days: 6));
      final running = <_DrawerSessionEntry>[];
      final today = <_DrawerSessionEntry>[];
      final recent7 = <_DrawerSessionEntry>[];
      final older = <_DrawerSessionEntry>[];
      for (final entry in allEntries) {
        if (_isSessionRunning(entry.session)) {
          running.add(entry);
        } else {
          final t = entry.activityTime;
          if (t != null && !t.isBefore(todayStart)) {
            today.add(entry);
          } else if (t != null && !t.isBefore(recent7Start)) {
            recent7.add(entry);
          } else {
            older.add(entry);
          }
        }
      }
      running.sort(_compareEntriesByRecency);
      today.sort(_compareEntriesByRecency);
      recent7.sort(_compareEntriesByRecency);
      older.sort(_compareEntriesByRecency);
      for (final list in [running, today, recent7, older]) {
        for (final e in list) {
          push(e.session.id);
        }
      }
      return ordered;
    }

    for (final item in _collectPinnedEntries()) {
      push(item.session.id);
    }
    for (final entry in widget.projects.entries) {
      for (final s in _sortPinnedFirst(entry.value)) {
        push(s.id);
      }
    }
    for (final s in _sortPinnedFirst(widget.generalSessions)) {
      push(s.id);
    }
    return ordered;
  }

  List<SessionItem> _selectedSessionsInOrder() {
    final byId = <String, SessionItem>{};
    for (final e in _collectAllEntries()) {
      byId[e.session.id] = e.session;
    }
    final result = <SessionItem>[];
    for (final id in _visibleOrderedSessionIds()) {
      if (_selectedSessionIds.contains(id) && byId.containsKey(id)) {
        result.add(byId[id]!);
      }
    }
    return result;
  }

  void _enterMultiSelect([String? initialId]) {
    if (!widget.canDelete) return;
    _updateState(() {
      _isMultiSelectMode = true;
      if (initialId != null && initialId.isNotEmpty) {
        _selectedSessionIds.add(initialId);
        _selectionAnchorId = initialId;
      }
    });
  }

  void _exitMultiSelect() {
    if (!_isMultiSelectMode && _selectedSessionIds.isEmpty) return;
    _updateState(() {
      _isMultiSelectMode = false;
      _selectedSessionIds.clear();
      _selectionAnchorId = null;
    });
  }

  void _toggleSelectSession(String sid, {bool range = false}) {
    _updateState(() {
      if (range) {
        final ordered = _visibleOrderedSessionIds();
        final anchor = _selectionAnchorId ??
            (widget.activeSessionId != null && widget.activeSessionId!.isNotEmpty
                ? widget.activeSessionId!
                : sid);
        final iA = ordered.indexOf(anchor);
        final iB = ordered.indexOf(sid);
        if (iA >= 0 && iB >= 0) {
          final start = iA < iB ? iA : iB;
          final end = iA > iB ? iA : iB;
          for (var i = start; i <= end; i++) {
            _selectedSessionIds.add(ordered[i]);
          }
        } else {
          _selectedSessionIds.add(sid);
        }
        _selectionAnchorId = anchor;
      } else {
        if (!_selectedSessionIds.remove(sid)) {
          _selectedSessionIds.add(sid);
        }
        _selectionAnchorId = sid;
      }
    });
  }

  void _toggleSelectGroup(List<SessionItem> groupSessions) {
    final ids = groupSessions.map((s) => s.id).toList();
    if (ids.isEmpty) return;
    final allSelected = ids.every(_selectedSessionIds.contains);
    _updateState(() {
      if (allSelected) {
        _selectedSessionIds.removeAll(ids);
      } else {
        _selectedSessionIds.addAll(ids);
      }
    });
  }

  void _toggleSelectAll() {
    final allEntries = _collectAllEntries();
    final nonRunningIds = allEntries
        .where((e) => !_isSessionRunning(e.session))
        .map((e) => e.session.id)
        .toList();
    final targetIds = nonRunningIds.isNotEmpty
        ? nonRunningIds
        : allEntries.map((e) => e.session.id).toList();
    if (targetIds.isEmpty) return;
    final allSelected = targetIds.every(_selectedSessionIds.contains);
    _updateState(() {
      if (allSelected) {
        _selectedSessionIds.clear();
      } else {
        _selectedSessionIds
          ..clear()
          ..addAll(targetIds);
      }
    });
  }

  Future<void> _runBatchArchive(BuildContext context) async {
    if (_isBatchWorking || _selectedSessionIds.isEmpty) return;
    final sessions = _selectedSessionsInOrder();
    if (sessions.isEmpty) return;
    _updateState(() => _isBatchWorking = true);
    try {
      if (widget.onBatchArchiveSessions != null) {
        await widget.onBatchArchiveSessions!(sessions);
      } else {
        for (final s in sessions) {
          widget.onDeleteSession(s.id);
        }
      }
      if (mounted) _exitMultiSelect();
    } finally {
      if (mounted) _updateState(() => _isBatchWorking = false);
    }
  }

  Future<void> _confirmAndRunBatchDelete(BuildContext context) async {
    if (_isBatchWorking || _selectedSessionIds.isEmpty) return;
    final sessions = _selectedSessionsInOrder();
    if (sessions.isEmpty) return;
    final l10n = context.l10n;
    final previewItems = sessions.take(5).toList();
    final extraCount = sessions.length - previewItems.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.sidebarBatchDeleteTitle(sessions.length)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.sidebarBatchDeleteDesc,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white70 : Colors.black87,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: context.surfaces.hairline,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in previewItems)
                    Text(
                      '• ${s.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  if (extraCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        l10n.sidebarBatchDeleteMore(extraCount),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('sidebar_batch_delete_confirm_btn'),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.sidebarBatchDeleteBtn(sessions.length)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _updateState(() => _isBatchWorking = true);
    try {
      if (widget.onBatchPermanentDeleteSessions != null) {
        await widget.onBatchPermanentDeleteSessions!(sessions);
      } else if (widget.onPermanentDeleteSession != null) {
        for (final s in sessions) {
          widget.onPermanentDeleteSession!(s.id);
        }
      }
      if (mounted) _exitMultiSelect();
    } finally {
      if (mounted) _updateState(() => _isBatchWorking = false);
    }
  }

  Widget _buildMultiSelectHeaderBar(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final allEntries = _collectAllEntries();
    final nonRunningIds = allEntries
        .where((e) => !_isSessionRunning(e.session))
        .map((e) => e.session.id)
        .toList();
    final targetIds = nonRunningIds.isNotEmpty
        ? nonRunningIds
        : allEntries.map((e) => e.session.id).toList();
    final allSelected = targetIds.isNotEmpty && targetIds.every(_selectedSessionIds.contains);
    return Container(
      key: const ValueKey('sidebar_multi_select_bar'),
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: isDark ? 0.14 : 0.09),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.sidebarSelectedCount(_selectedSessionIds.length),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: primary,
              ),
            ),
          ),
          TextButton(
            key: const ValueKey('sidebar_multi_select_all_btn'),
            onPressed: _isBatchWorking ? null : _toggleSelectAll,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              allSelected ? context.l10n.sidebarDeselectAll : context.l10n.sidebarSelectAll,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            key: const ValueKey('sidebar_multi_select_done_btn'),
            onPressed: _isBatchWorking ? null : _exitMultiSelect,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              context.l10n.sidebarDone,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupSelectPill(BuildContext context, List<SessionItem> groupSessions) {
    final primary = Theme.of(context).colorScheme.primary;
    final allSelected =
        groupSessions.isNotEmpty && groupSessions.every((s) => _selectedSessionIds.contains(s.id));
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: _isBatchWorking ? null : () => _toggleSelectGroup(groupSessions),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
        decoration: BoxDecoration(
          color: primary.withValues(alpha: allSelected ? 0.22 : 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: primary.withValues(alpha: 0.35), width: 0.8),
        ),
        child: Text(
          allSelected ? context.l10n.sidebarDeselectGroup : context.l10n.sidebarSelectGroup,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: primary,
          ),
        ),
      ),
    );
  }

  Widget _buildBatchActionBar(BuildContext context) {
    final count = _selectedSessionIds.length;
    final hasSelection = count > 0 && !_isBatchWorking;
    final canPermDelete = widget.onBatchPermanentDeleteSessions != null ||
        widget.onPermanentDeleteSession != null;
    final primary = Theme.of(context).colorScheme.primary;
    final danger = AppColors.statusRed(isDark);
    return Container(
      key: const ValueKey('sidebar_batch_action_bar'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131822) : const Color(0xFFF3F6FA),
        border: Border(top: BorderSide(color: primary.withValues(alpha: 0.3), width: 0.9)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const ValueKey('sidebar_batch_archive_btn'),
              onPressed: hasSelection ? () => _runBatchArchive(context) : null,
              icon: _isBatchWorking
                  ? const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 1.8),
                    )
                  : const Icon(Icons.archive_outlined, size: 15),
              label: Text(
                context.l10n.sidebarBatchArchiveBtn(count),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: primary,
                side: BorderSide(color: hasSelection ? primary.withValues(alpha: 0.55) : Colors.grey.withValues(alpha: 0.3)),
                padding: const EdgeInsets.symmetric(vertical: 9),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
            ),
          ),
          if (canPermDelete) ...[
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('sidebar_batch_delete_btn'),
                onPressed: hasSelection ? () => _confirmAndRunBatchDelete(context) : null,
                icon: const Icon(Icons.delete_outline_rounded, size: 15),
                label: Text(
                  context.l10n.sidebarBatchDeleteBtn(count),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: danger,
                  side: BorderSide(color: hasSelection ? danger.withValues(alpha: 0.55) : Colors.grey.withValues(alpha: 0.3)),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
