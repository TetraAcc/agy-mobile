import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/config/sidebar_prefs.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/motion_tokens.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/utils/search_highlight_utils.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/context_menu_region.dart';
import '../../core/widgets/tactile_scale.dart';
import '../../models/models.dart';

export '../../core/config/sidebar_prefs.dart' show SidebarGroupBy;
import 'sidebar_node_quota_card.dart';
import 'sidebar_session_tile.dart';
import 'sidebar_status_widgets.dart';

part 'quota_drawer_search.dart';
part 'quota_drawer_multiselect.dart';
part 'quota_drawer_session_tile.dart';

DateTime? parseSessionActivityTime(SessionItem session) {
  for (final rawCandidate in [session.lastModified.trim(), session.updatedAt.trim()]) {
    if (rawCandidate.isEmpty) continue;
    final numeric = num.tryParse(rawCandidate);
    if (numeric != null && numeric > 0) {
      final millis = numeric >= 1e11 ? numeric.round() : (numeric * 1000).round();
      return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal();
    }
    final parsed = DateTime.tryParse(rawCandidate);
    if (parsed != null) {
      return parsed.toLocal();
    }
  }
  return null;
}

class QuotaDrawer extends StatefulWidget {
  final List<HostNode> nodes;
  final String selectedNode;
  final ValueChanged<String> onSwitchNode;
  final VoidCallback? onRefreshNodes;
  final QuotaData? quotaData;
  final bool isLoadingQuota;
  final VoidCallback onRequestQuota;
  final bool canWrite;
  final bool canDelete;
  final bool allowNewSession;
  final VoidCallback onNewSession;
  final void Function(String projectName, String workspacePath, String rootId)? onNewSessionInProject;
  final VoidCallback? onOpenNewProject;
  final Map<String, List<SessionItem>> projects;
  final List<SessionItem> generalSessions;
  final String? activeSessionId;
  final Set<String> runningSessionIds;
  final ValueChanged<SessionItem> onSwitchSession;
  final ValueChanged<SessionItem>? onTogglePinSession;
  final Set<String> widgetPinnedSessionIds;
  final ValueChanged<SessionItem>? onToggleWidgetPinSession;
  final Future<String?> Function(SessionItem session, String newTitle)? onRenameSession;
  final ValueChanged<String> onDeleteSession;
  final ValueChanged<String>? onPermanentDeleteSession;
  final Future<void> Function(List<SessionItem> sessions)? onBatchArchiveSessions;
  final Future<void> Function(List<SessionItem> sessions)? onBatchPermanentDeleteSessions;
  final bool isDark;
  final ValueChanged<bool> onToggleTheme;
  final String currentAccentThemeId;
  final ValueChanged<AccentThemeOption> onSelectAccentTheme;
  final String currentDisplayName;
  final VoidCallback? onLogout;
  final bool isPermanentSidebar;
  final SidebarGroupBy groupBy;
  final ValueChanged<SidebarGroupBy>? onGroupByChanged;
  final DateTime Function()? nowProvider;
  final VoidCallback? onOpenAssistant;
  final VoidCallback? onOpenAutomations;
  final int enabledAutomationsCount;
  final bool isAutomationsOpen;
  final VoidCallback? onOpenExtensions;
  final VoidCallback? onOpenArchivedSessions;
  final int archivedSessionsCount;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenAccountSettings;
  final VoidCallback? onCollapseSidebar;
  final bool hasAppUpdate;
  final String selectedModel;
  final Future<SessionSearchResult> Function(String query, {bool includeArchived})? onSearchHistory;
  final ValueChanged<SessionSearchHit>? onSelectSearchHit;
  final String? secondaryNodeId;
  final String? secondarySessionId;
  final String secondaryPaneBadgeLabel;
  final ValueChanged<SessionItem>? onOpenInSplitPane;
  final ValueChanged<SessionItem>? onQuickArchiveSession;
  final VoidCallback? onSwitchAccount;
  final VoidCallback? onRestartEngine;
  final bool compactDesktopShell;
  final int searchToggleNonce;
  final ValueChanged<bool>? onSearchExpandedChanged;

  const QuotaDrawer({
    super.key,
    required this.nodes,
    required this.selectedNode,
    required this.onSwitchNode,
    this.onRefreshNodes,
    required this.quotaData,
    required this.isLoadingQuota,
    required this.onRequestQuota,
    this.canWrite = true,
    this.canDelete = false,
    this.allowNewSession = true,
    required this.onNewSession,
    this.onNewSessionInProject,
    this.onOpenNewProject,
    required this.projects,
    required this.generalSessions,
    required this.activeSessionId,
    this.runningSessionIds = const {},
    required this.onSwitchSession,
    this.onTogglePinSession,
    this.widgetPinnedSessionIds = const {},
    this.onToggleWidgetPinSession,
    this.onRenameSession,
    required this.onDeleteSession,
    this.onPermanentDeleteSession,
    this.onBatchArchiveSessions,
    this.onBatchPermanentDeleteSessions,
    required this.isDark,
    required this.onToggleTheme,
    this.currentAccentThemeId = 'emerald',
    required this.onSelectAccentTheme,
    this.currentDisplayName = '',
    this.onLogout,
    this.isPermanentSidebar = false,
    this.groupBy = SidebarGroupBy.project,
    this.onGroupByChanged,
    this.nowProvider,
    this.onOpenAssistant,
    this.onOpenAutomations,
    this.enabledAutomationsCount = 0,
    this.isAutomationsOpen = false,
    this.onOpenExtensions,
    this.onOpenArchivedSessions,
    this.archivedSessionsCount = 0,
    this.onOpenSettings,
    this.onOpenAccountSettings,
    this.onCollapseSidebar,
    this.hasAppUpdate = false,
    this.selectedModel = '',
    this.onSearchHistory,
    this.onSelectSearchHit,
    this.secondaryNodeId,
    this.secondarySessionId,
    this.secondaryPaneBadgeLabel = 'R',
    this.onOpenInSplitPane,
    this.onQuickArchiveSession,
    this.onSwitchAccount,
    this.onRestartEngine,
    this.compactDesktopShell = false,
    this.searchToggleNonce = 0,
    this.onSearchExpandedChanged,
  });

  @override
  State<QuotaDrawer> createState() => _QuotaDrawerState();
}

typedef _DrawerSessionEntry = ({
  SessionItem session,
  String? projectName,
  DateTime? activityTime,
  int order,
});

class _QuotaDrawerState extends State<QuotaDrawer> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';
  bool _isSearchExpanded = false;
  late SidebarGroupBy _groupBy;
  final Map<String, bool> _activitySectionExpanded = {};
  Timer? _remoteSearchDebounce;
  int _remoteSearchSeq = 0;
  bool _includeArchivedInSearch = false;
  bool _isRemoteSearching = false;
  SessionSearchResult? _remoteSearchResult;
  String _remoteSearchError = '';
  bool _isMultiSelectMode = false;
  final Set<String> _selectedSessionIds = <String>{};
  String? _selectionAnchorId;
  bool _isBatchWorking = false;

  void _updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  void initState() {
    super.initState();
    _groupBy = widget.groupBy;
  }

  @override
  void didUpdateWidget(covariant QuotaDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.groupBy != oldWidget.groupBy && widget.groupBy != _groupBy) {
      _groupBy = widget.groupBy;
    }
    if (widget.searchToggleNonce != oldWidget.searchToggleNonce) {
      _toggleSearch();
    }
    if (widget.selectedNode != oldWidget.selectedNode) {
      _remoteSearchDebounce?.cancel();
      _remoteSearchSeq++;
      _remoteSearchResult = null;
      _remoteSearchError = '';
      _isRemoteSearching = false;
      _isMultiSelectMode = false;
      _selectedSessionIds.clear();
      _selectionAnchorId = null;
      if (_searchQuery.isNotEmpty) {
        _scheduleRemoteSearch(_searchQuery);
      }
    } else if (!widget.canDelete && _isMultiSelectMode) {
      _isMultiSelectMode = false;
      _selectedSessionIds.clear();
      _selectionAnchorId = null;
    } else if (_selectedSessionIds.isNotEmpty) {
      final validIds = _collectAllEntries().map((e) => e.session.id).toSet();
      _selectedSessionIds.removeWhere((id) => !validIds.contains(id));
      if (_selectionAnchorId != null && !validIds.contains(_selectionAnchorId)) {
        _selectionAnchorId = null;
      }
    }
  }

  @override
  void dispose() {
    _remoteSearchDebounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _clearRemoteSearchState() {
    _remoteSearchDebounce?.cancel();
    _remoteSearchSeq++;
    _isRemoteSearching = false;
    _remoteSearchResult = null;
    _remoteSearchError = '';
  }

  void _scheduleRemoteSearch(String query, {bool immediate = false}) {
    _remoteSearchDebounce?.cancel();
    if (widget.onSearchHistory == null || query.trim().isEmpty) {
      setState(() => _clearRemoteSearchState());
      return;
    }
    if (immediate) {
      _executeRemoteSearch(query.trim());
    } else {
      _remoteSearchDebounce = Timer(const Duration(milliseconds: 300), () {
        if (!mounted || _searchQuery.trim() != query.trim()) return;
        _executeRemoteSearch(query.trim());
      });
    }
  }

  Future<void> _executeRemoteSearch(String query) async {
    final fetcher = widget.onSearchHistory;
    if (fetcher == null || query.isEmpty) return;
    final seq = ++_remoteSearchSeq;
    setState(() {
      _isRemoteSearching = true;
      _remoteSearchError = '';
    });
    try {
      final result = await fetcher(query, includeArchived: _includeArchivedInSearch);
      if (!mounted || seq != _remoteSearchSeq) return;
      setState(() {
        _isRemoteSearching = false;
        _remoteSearchResult = result;
      });
    } catch (e) {
      if (!mounted || seq != _remoteSearchSeq) return;
      setState(() {
        _isRemoteSearching = false;
        _remoteSearchError = context.l10n.sidebarHistorySearchFailed('$e');
      });
    }
  }

  void _toggleSearch() {
    final next = !_isSearchExpanded;
    setState(() {
      _isSearchExpanded = next;
      if (next && _isMultiSelectMode) {
        _isMultiSelectMode = false;
        _selectedSessionIds.clear();
        _selectionAnchorId = null;
      }
      if (!next) {
        _searchController.clear();
        _searchQuery = '';
        _clearRemoteSearchState();
      }
    });
    widget.onSearchExpandedChanged?.call(next);
    if (next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    } else {
      _searchFocusNode.unfocus();
    }
  }

  bool get isDark => widget.isDark;

  void _setGroupBy(SidebarGroupBy mode) {
    if (_groupBy == mode) return;
    setState(() => _groupBy = mode);
    widget.onGroupByChanged?.call(mode);
  }

  void _closeIfDrawer(BuildContext context) {
    if (!widget.isPermanentSidebar) {
      Navigator.pop(context);
    }
  }

  List<SessionItem> _sortPinnedFirst(List<SessionItem> items) {
    if (items.length <= 1) return items;
    final pinned = <SessionItem>[];
    final rest = <SessionItem>[];
    for (final s in items) {
      if (s.isPinned) {
        pinned.add(s);
      } else {
        rest.add(s);
      }
    }
    if (pinned.isEmpty) return items;
    return [...pinned, ...rest];
  }

  List<({SessionItem session, String? projectName})> _collectPinnedEntries() {
    final seen = <String>{};
    final out = <({SessionItem session, String? projectName})>[];
    for (final entry in widget.projects.entries) {
      for (final s in entry.value) {
        if (s.isPinned && seen.add(s.id)) {
          out.add((session: s, projectName: entry.key));
        }
      }
    }
    for (final s in widget.generalSessions) {
      if (s.isPinned && seen.add(s.id)) {
        out.add((session: s, projectName: null));
      }
    }
    return out;
  }

  List<_DrawerSessionEntry> _collectAllEntries() {
    final seen = <String>{};
    final out = <_DrawerSessionEntry>[];
    var order = 0;
    for (final entry in widget.projects.entries) {
      for (final s in entry.value) {
        if (seen.add(s.id)) {
          out.add((
            session: s,
            projectName: entry.key,
            activityTime: parseSessionActivityTime(s),
            order: order++,
          ));
        }
      }
    }
    for (final s in widget.generalSessions) {
      if (seen.add(s.id)) {
        out.add((
          session: s,
          projectName: null,
          activityTime: parseSessionActivityTime(s),
          order: order++,
        ));
      }
    }
    return out;
  }

  bool _isSessionRunning(SessionItem s) => widget.runningSessionIds.contains(s.id) || s.isRunning;

  int _compareEntriesByRecency(_DrawerSessionEntry a, _DrawerSessionEntry b) {
    final at = a.activityTime;
    final bt = b.activityTime;
    if (at != null && bt != null) {
      final cmp = bt.compareTo(at);
      if (cmp != 0) return cmp;
    } else if (bt != null) {
      return 1;
    } else if (at != null) {
      return -1;
    }
    return a.order.compareTo(b.order);
  }


  Widget _buildAssistantEntryButton(BuildContext context) {
    final fg = context.surfaces.textSecondary;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('sidebar_assistant_entry'),
        onTap: () {
          _closeIfDrawer(context);
          widget.onOpenAssistant?.call();
        },
        child: SizedBox(
          height: 34,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(Icons.dashboard_customize_outlined, size: 16, color: fg),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.sidebarAssistant,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAutomationsEntryButton(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final selected = widget.isAutomationsOpen;
    final fg = selected
        ? (context.surfaces.textPrimary)
        : (context.surfaces.textSecondary);
    return Material(
      color: selected
          ? (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06))
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('sidebar_automations_entry'),
        onTap: () {
          _closeIfDrawer(context);
          widget.onOpenAutomations?.call();
        },
        child: SizedBox(
          height: 34,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: selected ? primary : fg,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.sidebarAutomations,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
                if (widget.enabledAutomationsCount > 0)
                  Text(
                    '${widget.enabledAutomationsCount}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: context.surfaces.textTertiary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExtensionsEntryButton(BuildContext context) {
    final fg = context.surfaces.textSecondary;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('sidebar_extensions_entry'),
        onTap: () {
          _closeIfDrawer(context);
          widget.onOpenExtensions?.call();
        },
        child: SizedBox(
          height: 34,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(Icons.extension_outlined, size: 16, color: fg),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.sidebarNodeCapabilities,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }


  Widget _buildGroupBySwitcher(BuildContext context) {
    final runningCount = _collectAllEntries().where((e) => _isSessionRunning(e.session)).length;
    final tokens = context.surfaces;
    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: tokens.hairline,
          width: 0.8,
        ),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: MotionTokens.medium,
            curve: MotionTokens.curveStandard,
            alignment: _groupBy == SidebarGroupBy.project
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.elevatedBg,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: tokens.topRim, width: 0.8),
                  boxShadow: [
                    BoxShadow(
                      color: tokens.shadowColor.withValues(alpha: tokens.shadowColor.a * 0.4),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              _buildGroupBySegment(
                context,
                key: const ValueKey('sidebar_group_by_project'),
                mode: SidebarGroupBy.project,
                label: context.l10n.sidebarGroupByProject,
              ),
              _buildGroupBySegment(
                context,
                key: const ValueKey('sidebar_group_by_activity'),
                mode: SidebarGroupBy.activity,
                label: context.l10n.sidebarGroupByActivity,
                badgeCount: runningCount,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGroupBySegment(
    BuildContext context, {
    required Key key,
    required SidebarGroupBy mode,
    required String label,
    int badgeCount = 0,
  }) {
    final selected = _groupBy == mode;
    final primary = Theme.of(context).colorScheme.primary;
    final tokens = context.surfaces;
    return Expanded(
      child: InkWell(
        key: key,
        onTap: () => _setGroupBy(mode),
        borderRadius: BorderRadius.circular(6.5),
        child: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: AnimatedDefaultTextStyle(
                  duration: MotionTokens.fast,
                  style: DefaultTextStyle.of(context).style.copyWith(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? tokens.textPrimary : tokens.textSecondary,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 5),
                Semantics(
                  label: context.l10n.sidebarRunningSessionsTooltip(badgeCount),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProjectGroupedList(BuildContext context) {
    final pinnedEntries = _collectPinnedEntries();
    final sortedGeneral = _sortPinnedFirst(widget.generalSessions);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (pinnedEntries.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Icon(
                  Icons.push_pin_rounded,
                  size: 12,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 5),
                Text(
                  '${context.l10n.sidebarPinned} (${pinnedEntries.length})',
                  style: TextStyle(
                    color: context.surfaces.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          for (final item in pinnedEntries)
            _buildSessionTile(
              context,
              item.session,
              isIndented: false,
              projectTag: item.projectName,
            ),
          const SizedBox(height: 6),
        ],
        if (widget.projects.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
            child: Text(
              context.l10n.sidebarProjectsTitle,
              style: TextStyle(
                color: context.surfaces.textTertiary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final entry in widget.projects.entries) ...[
            Builder(
              builder: (context) {
                final runningCount = entry.value.where(_isSessionRunning).length;
                return Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    initiallyExpanded: entry.value.any((s) => s.id == widget.activeSessionId),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
                    title: AppContextMenuRegion(
                      onOpenMenu: (pos) async {
                        final canCreate = widget.canWrite &&
                            widget.allowNewSession &&
                            entry.value.isNotEmpty &&
                            widget.onNewSessionInProject != null;
                        final picked = await showAppContextMenu<String>(
                          context: context,
                          globalPosition: pos,
                          isDark: isDark,
                          items: [
                            if (canCreate)
                              buildAppContextMenuItem<String>(
                                value: 'new_in_project',
                                icon: Icons.add_rounded,
                                label: context.l10n.sidebarNewSessionInProject,
                                isDark: isDark,
                                iconColor: Theme.of(context).colorScheme.primary,
                              ),
                            buildAppContextMenuItem<String>(
                              value: 'copy_project',
                              icon: Icons.content_copy_rounded,
                              label: context.l10n.sidebarCopyProjectName,
                              isDark: isDark,
                            ),
                          ],
                        );
                        if (picked == null || !context.mounted) return;
                        if (picked == 'new_in_project') {
                          final firstWithWs = entry.value.firstWhere(
                            (s) => s.workspacePath.isNotEmpty,
                            orElse: () => entry.value.first,
                          );
                          _closeIfDrawer(context);
                          widget.onNewSessionInProject?.call(
                            entry.key,
                            firstWithWs.workspacePath,
                            firstWithWs.rootId,
                          );
                        } else if (picked == 'copy_project') {
                          Clipboard.setData(ClipboardData(text: entry.key));
                          AppTopToast.show(
                            context,
                            context.l10n.sidebarCopiedProjectName,
                            duration: const Duration(milliseconds: 1500),
                          );
                        }
                      },
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              entry.key,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.surfaces.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (runningCount > 0) ...[
                            const SizedBox(width: 8),
                            ProjectBreathingDot(
                              key: ValueKey('proj_breathing_${entry.key}'),
                              color: Theme.of(context).colorScheme.primary,
                              count: runningCount,
                            ),
                          ],
                        ],
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isMultiSelectMode)
                          _buildGroupSelectPill(context, entry.value)
                        else if (widget.canWrite && widget.allowNewSession && entry.value.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.add_rounded, size: 17),
                            color: context.surfaces.textSecondary,
                            tooltip: context.l10n.sidebarNewSessionInProject,
                            splashRadius: 15,
                            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                            padding: EdgeInsets.zero,
                            onPressed: () {
                              final firstWithWs = entry.value.firstWhere(
                                (s) => s.workspacePath.isNotEmpty,
                                orElse: () => entry.value.first,
                              );
                              _closeIfDrawer(context);
                              widget.onNewSessionInProject?.call(
                                entry.key,
                                firstWithWs.workspacePath,
                                firstWithWs.rootId,
                              );
                            },
                          ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 17,
                          color: context.surfaces.textTertiary,
                        ),
                      ],
                    ),
                    children: _sortPinnedFirst(entry.value)
                        .map((s) => _buildSessionTile(context, s, isIndented: true))
                        .toList(),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 6),
        ],
        if (sortedGeneral.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.sidebarSessionsTitle,
                    style: TextStyle(
                      color: context.surfaces.textTertiary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_isMultiSelectMode) _buildGroupSelectPill(context, sortedGeneral),
              ],
            ),
          ),
          for (final s in sortedGeneral)
            _buildSessionTile(context, s, isIndented: false),
        ],
      ],
    );
  }

  Widget _buildActivityGroupedList(BuildContext context) {
    final allEntries = _collectAllEntries();
    if (allEntries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
          child: Text(
            context.l10n.sidebarNoSessions,
            style: TextStyle(fontSize: 12, color: context.surfaces.textTertiary),
          ),
        ),
      );
    }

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

    final runningAccent = Theme.of(context).colorScheme.primary;
    final olderDefaultExpanded =
        (running.isEmpty && today.isEmpty && recent7.isEmpty) ||
            older.any((e) => e.session.id == widget.activeSessionId);

    final sections = <({
      String key,
      String title,
      Widget leading,
      List<_DrawerSessionEntry> items,
      bool defaultExpanded,
    })>[
      if (running.isNotEmpty)
        (
          key: 'running',
          title: '${context.l10n.sidebarRunning} (${running.length})',
          leading: ProjectBreathingDot(
            key: const ValueKey('activity_running_dot'),
            color: runningAccent,
            count: 1,
          ),
          items: running,
          defaultExpanded: true,
        ),
      if (today.isNotEmpty)
        (
          key: 'today',
          title: '${context.l10n.sidebarToday} (${today.length})',
          leading: Icon(Icons.today_rounded, size: 12.5, color: context.surfaces.textSecondary),
          items: today,
          defaultExpanded: true,
        ),
      if (recent7.isNotEmpty)
        (
          key: 'recent7',
          title: '${context.l10n.sidebarLast7Days} (${recent7.length})',
          leading: Icon(Icons.date_range_rounded, size: 12.5, color: context.surfaces.textSecondary),
          items: recent7,
          defaultExpanded: true,
        ),
      if (older.isNotEmpty)
        (
          key: 'older',
          title: '${context.l10n.sidebarOlder} (${older.length})',
          leading: Icon(Icons.history_rounded, size: 12.5, color: context.surfaces.textTertiary),
          items: older,
          defaultExpanded: olderDefaultExpanded,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          Builder(
            builder: (context) {
              final sec = sections[i];
              final isExpanded = _activitySectionExpanded[sec.key] ?? sec.defaultExpanded;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildActivitySectionHeader(
                    context,
                    sectionKey: sec.key,
                    title: sec.title,
                    leading: sec.leading,
                    isExpanded: isExpanded,
                    groupSessions: sec.items.map((e) => e.session).toList(),
                    onToggle: () {
                      setState(() {
                        _activitySectionExpanded[sec.key] = !isExpanded;
                      });
                    },
                  ),
                  if (isExpanded)
                    for (final item in sec.items)
                      _buildSessionTile(
                        context,
                        item.session,
                        isIndented: false,
                        projectTag: item.projectName,
                      ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildActivitySectionHeader(
    BuildContext context, {
    required String sectionKey,
    required String title,
    required Widget leading,
    required bool isExpanded,
    List<SessionItem> groupSessions = const [],
    required VoidCallback onToggle,
  }) {
    return InkWell(
      key: ValueKey('activity_section_$sectionKey'),
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isDark ? Colors.white60 : Colors.black54,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (_isMultiSelectMode && groupSessions.isNotEmpty) ...[
              _buildGroupSelectPill(context, groupSessions),
              const SizedBox(width: 4),
            ],
            Icon(
              isExpanded ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_right_rounded,
              size: 16,
              color: context.surfaces.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandHeader(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final searchActive = _isSearchExpanded || _searchQuery.isNotEmpty;
    final secondaryText = context.surfaces.textSecondary;
    return SizedBox(
      height: widget.isPermanentSidebar ? ResponsiveLayout.desktopHeaderHeight : 48.0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'AGY Remote',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.surfaces.headingStyle(
                  TextStyle(
                    fontSize: context.surfaces.isEditorial ? 16.5 : 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: context.surfaces.textPrimary,
                  ),
                  Theme.of(context),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: searchActive ? context.l10n.sidebarCollapseSearch : context.l10n.sidebarGlobalSearch,
              // On narrow modal drawer, avoid hover tooltip popping over the node selector
              // when opening the drawer with a mouse pointer.
              triggerMode: widget.isPermanentSidebar
                  ? TooltipTriggerMode.tap
                  : TooltipTriggerMode.longPress,
              child: InkWell(
                key: const ValueKey('sidebar_search_toggle_btn'),
                onTap: _toggleSearch,
                borderRadius: BorderRadius.circular(8),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: searchActive
                        ? primary.withValues(alpha: isDark ? 0.16 : 0.12)
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.black.withValues(alpha: 0.04)),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: searchActive
                          ? primary.withValues(alpha: 0.42)
                          : (context.surfaces.hairline),
                      width: 0.9,
                    ),
                  ),
                  child: Icon(
                    searchActive ? Icons.search_off_rounded : Icons.search_rounded,
                    size: 16,
                    color: searchActive ? primary : secondaryText,
                  ),
                ),
              ),
            ),
            if (widget.onCollapseSidebar != null) ...[
              const SizedBox(width: 4),
              IconButton(
                key: const ValueKey('sidebar_collapse_btn'),
                tooltip: context.l10n.sidebarCollapse,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.keyboard_double_arrow_left_rounded,
                  size: 19,
                  color: secondaryText,
                ),
                onPressed: widget.onCollapseSidebar,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFooterAvatar(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final cleanName = widget.currentDisplayName.trim();
    final initial = cleanName.isNotEmpty ? cleanName.substring(0, 1).toUpperCase() : '';
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
        border: Border.all(
          color: primary.withValues(alpha: isDark ? 0.36 : 0.32),
          width: 0.9,
        ),
      ),
      alignment: Alignment.center,
      child: initial.isNotEmpty
          ? Text(
              initial,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: primary,
                height: 1.0,
              ),
            )
          : Icon(Icons.person_rounded, size: 14, color: primary),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final tokens = context.surfaces;
    final ctaBg = tokens.useMonochromePrimaryCta ? tokens.editorialCtaBg : primary;
    final ctaFg = tokens.useMonochromePrimaryCta
        ? tokens.editorialCtaFg
        : AppColors.accentForeground(isDark, primary);
    final railBg = tokens.railBg;
    final railBorder = tokens.hairline;
    final secondaryText = tokens.textSecondary;
    final tertiaryText = tokens.textTertiary;

    final content = SafeArea(
      top: !widget.compactDesktopShell,
      right: !widget.isPermanentSidebar,
      child: Column(
        children: [
          if (!widget.compactDesktopShell) ...[
            _buildBrandHeader(context),
            SidebarNodeQuotaCard(
              nodes: widget.nodes,
              selectedNode: widget.selectedNode,
              onSwitchNode: widget.onSwitchNode,
              onRefreshNodes: widget.onRefreshNodes,
              quotaData: widget.quotaData,
              isLoadingQuota: widget.isLoadingQuota,
              onRequestQuota: widget.onRequestQuota,
              selectedModel: widget.selectedModel,
              isDark: isDark,
              onSwitchAccount: widget.onSwitchAccount,
              onRestartEngine: widget.onRestartEngine,
              onBeforeCloseDrawerAction: () => _closeIfDrawer(context),
            ),
          ] else
            SizedBox(height: tokens.useInsetCanvas ? 4 : 10),
          if (widget.allowNewSession)
            Padding(
              padding: EdgeInsets.fromLTRB(
                widget.compactDesktopShell ? 10 : 12,
                0,
                widget.compactDesktopShell ? 10 : 12,
                8,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TactileScale(
                          enabled: widget.canWrite,
                          pressedScale: 0.96,
                          child: Material(
                            color: widget.canWrite ? ctaBg : tokens.cardBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                tokens.useMonochromePrimaryCta ? 9 : 10,
                              ),
                              side: widget.canWrite
                                  ? BorderSide.none
                                  : BorderSide(color: tokens.hairline, width: 0.8),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: widget.canWrite
                                  ? () {
                                      _closeIfDrawer(context);
                                      widget.onNewSession();
                                    }
                                  : null,
                              child: SizedBox(
                                height: 36,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.add_rounded,
                                        size: 18,
                                        color: widget.canWrite ? ctaFg : secondaryText,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          widget.canWrite
                                              ? context.l10n.sidebarNewSession
                                              : context.l10n.sidebarReadOnlyNoCreate,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: widget.canWrite ? ctaFg : secondaryText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.canWrite && widget.onOpenNewProject != null) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: context.l10n.sidebarOpenWorkspaceTooltip,
                          child: TactileScale(
                            pressedScale: 0.94,
                            child: Material(
                              color: tokens.cardBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(color: tokens.hairline, width: 0.8),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                key: const ValueKey('sidebar_open_project_btn'),
                                onTap: () {
                                  _closeIfDrawer(context);
                                  widget.onOpenNewProject!();
                                },
                                child: SizedBox(
                                  width: 38,
                                  height: 36,
                                  child: Icon(
                                    Icons.create_new_folder_outlined,
                                    size: 17,
                                    color: secondaryText,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                if (widget.onOpenAssistant != null) ...[
                  const SizedBox(height: 5),
                  _buildAssistantEntryButton(context),
                ],
                if (widget.onOpenAutomations != null) ...[
                  const SizedBox(height: 4),
                  _buildAutomationsEntryButton(context),
                ],
                if (widget.onOpenExtensions != null) ...[
                  const SizedBox(height: 4),
                  _buildExtensionsEntryButton(context),
                ],
                if (_isSearchExpanded || _searchQuery.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: tokens.cardBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.45),
                        width: 0.9,
                      ),
                    ),
                    child: TextField(
                      focusNode: _searchFocusNode,
                      controller: _searchController,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.surfaces.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: context.l10n.sidebarSearchAllHint,
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: tertiaryText,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 15,
                          color: tertiaryText,
                        ),
                        suffixIcon: InkWell(
                          onTap: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                              _isSearchExpanded = false;
                              _clearRemoteSearchState();
                            });
                            widget.onSearchExpandedChanged?.call(false);
                            _searchFocusNode.unfocus();
                          },
                          child: Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: secondaryText,
                          ),
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 7.5),
                      ),
                      onChanged: (val) {
                        final trimmed = val.trim();
                        setState(() => _searchQuery = trimmed);
                        _scheduleRemoteSearch(trimmed);
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                if (_isMultiSelectMode)
                  _buildMultiSelectHeaderBar(context)
                else if (widget.isPermanentSidebar && widget.canDelete && _collectAllEntries().isNotEmpty)
                  Row(
                    children: [
                      Expanded(child: _buildGroupBySwitcher(context)),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: context.l10n.sidebarBatchSelect,
                        child: Material(
                          color: tokens.cardBg,
                          borderRadius: BorderRadius.circular(9),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: const ValueKey('sidebar_multi_select_btn'),
                            onTap: _enterMultiSelect,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: tokens.hairline,
                                  width: 0.8,
                                ),
                              ),
                              child: Icon(
                                Icons.checklist_rounded,
                                size: 17,
                                color: secondaryText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  _buildGroupBySwitcher(context),
              ],
            ),
          ),
          Expanded(
            child: _searchQuery.isNotEmpty
                ? _buildSearchResults(context)
                : (_groupBy == SidebarGroupBy.activity
                    ? _buildActivityGroupedList(context)
                    : _buildProjectGroupedList(context)),
          ),
          if (_isMultiSelectMode)
            _buildBatchActionBar(context)
          else
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: railBorder, width: 0.9)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.onOpenArchivedSessions != null) ...[
                  Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('sidebar_archived_entry'),
                      onTap: () {
                        _closeIfDrawer(context);
                        widget.onOpenArchivedSessions!();
                      },
                      child: SizedBox(
                        height: 32,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              Icon(
                                Icons.archive_outlined,
                                size: 15,
                                color: secondaryText,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  context.l10n.sidebarArchived,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: secondaryText,
                                  ),
                                ),
                              ),
                              if (widget.archivedSessionsCount > 0)
                                Text(
                                  '${widget.archivedSessionsCount}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: tertiaryText,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        key: const ValueKey('sidebar_footer_account'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          _closeIfDrawer(context);
                          final cb = widget.onOpenAccountSettings ?? widget.onOpenSettings ?? widget.onLogout;
                          cb?.call();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: Row(
                            children: [
                              _buildFooterAvatar(context),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  widget.currentDisplayName.trim().isNotEmpty
                                      ? widget.currentDisplayName.trim()
                                      : context.l10n.sidebarAccountFallback,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: context.surfaces.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('sidebar_footer_theme_toggle'),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      tooltip: isDark ? context.l10n.sidebarSwitchToLight : context.l10n.sidebarSwitchToDark,
                      icon: Icon(
                        isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                        size: 18,
                        color: secondaryText,
                      ),
                      onPressed: () => widget.onToggleTheme(!isDark),
                    ),
                    IconButton(
                      key: const ValueKey('sidebar_footer_settings'),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      tooltip: widget.hasAppUpdate ? context.l10n.sidebarSettingsWithUpdate : context.l10n.sidebarSettings,
                      icon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            Icons.settings_outlined,
                            size: 18,
                            color: secondaryText,
                          ),
                          if (widget.hasAppUpdate)
                            Positioned(
                              right: -2,
                              top: -2,
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.redAccent,
                                ),
                              ),
                            ),
                        ],
                      ),
                      onPressed: () {
                        _closeIfDrawer(context);
                        widget.onOpenSettings?.call();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final wrappedContent = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_isMultiSelectMode) {
            _exitMultiSelect();
          }
        },
      },
      child: content,
    );

    if (widget.isPermanentSidebar) {
      return SizedBox(
        width: widget.compactDesktopShell
            ? ResponsiveLayout.compactSidebarWidth
            : ResponsiveLayout.permanentSidebarWidth,
        child: Material(
          color: railBg,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: tokens.useInsetCanvas
                  ? null
                  : Border(
                      right: BorderSide(
                        color: railBorder,
                        width: 0.8,
                      ),
                    ),
            ),
            child: wrappedContent,
          ),
        ),
      );
    }

    return Drawer(
      backgroundColor: railBg,
      child: wrappedContent,
    );
  }
}
