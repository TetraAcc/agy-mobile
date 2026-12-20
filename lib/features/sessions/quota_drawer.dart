import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/config/sidebar_prefs.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/search_highlight_utils.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/context_menu_region.dart';
import '../../models/models.dart';

export '../../core/config/sidebar_prefs.dart' show SidebarGroupBy;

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
  bool _isQuotaExpanded = false;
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

  Widget _buildSearchResults(BuildContext context) {
    final query = _searchQuery.toLowerCase();
    final List<({SessionItem session, String? projectName})> results = [];

    for (final entry in widget.projects.entries) {
      for (final s in entry.value) {
        if (s.title.toLowerCase().contains(query) ||
            s.preview.toLowerCase().contains(query) ||
            entry.key.toLowerCase().contains(query)) {
          results.add((session: s, projectName: entry.key));
        }
      }
    }

    for (final s in widget.generalSessions) {
      if (s.title.toLowerCase().contains(query) || s.preview.toLowerCase().contains(query)) {
        results.add((session: s, projectName: null));
      }
    }
    results.sort((a, b) => (b.session.isPinned ? 1 : 0).compareTo(a.session.isPinned ? 1 : 0));

    final localIds = results.map((e) => e.session.id).toSet();
    final remoteHits = (_remoteSearchResult?.query.toLowerCase() == query)
        ? _remoteSearchResult!.hits.where((h) => h.stepIndex != null || !localIds.contains(h.sessionId)).toList()
        : const <SessionSearchHit>[];
    final primary = Theme.of(context).colorScheme.primary;
    final secondaryText = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final tertiaryText = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    Widget buildSearchBarHeader() {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 12, 4),
        child: Row(
          children: [
            if (_isRemoteSearching) ...[
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.8, color: primary),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.l10n.sidebarHistorySearching,
                  style: TextStyle(fontSize: 11, color: tertiaryText),
                ),
              ),
            ] else
              Expanded(
                child: Text(
                  _remoteSearchResult != null
                      ? '${context.l10n.sidebarHistorySearchedCount(_remoteSearchResult!.searchedSessions)}${_remoteSearchResult!.truncated ? context.l10n.sidebarHistorySearchedPartial : ''}'
                      : context.l10n.sidebarSearchScopeHint,
                  style: TextStyle(fontSize: 11, color: tertiaryText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (widget.onSearchHistory != null)
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  setState(() => _includeArchivedInSearch = !_includeArchivedInSearch);
                  _scheduleRemoteSearch(_searchQuery, immediate: true);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _includeArchivedInSearch
                        ? primary.withValues(alpha: 0.16)
                        : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _includeArchivedInSearch
                          ? primary.withValues(alpha: 0.45)
                          : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                    ),
                  ),
                  child: Text(
                    context.l10n.sidebarIncludeArchived,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: _includeArchivedInSearch ? FontWeight.w600 : FontWeight.w500,
                      color: _includeArchivedInSearch ? primary : secondaryText,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (results.isEmpty && remoteHits.isEmpty && !_isRemoteSearching) {
      return Column(
        children: [
          buildSearchBarHeader(),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_off_rounded, size: 36, color: isDark ? Colors.white24 : Colors.black26),
                    const SizedBox(height: 10),
                    Text(
                      _remoteSearchError.isNotEmpty
                          ? _remoteSearchError
                          : context.l10n.sidebarSearchEmpty(_searchQuery),
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black45),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        buildSearchBarHeader(),
        if (results.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            child: Text(
              context.l10n.sidebarSearchTitleHits(results.length),
              style: TextStyle(
                color: tertiaryText,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (final item in results)
            _buildSessionTile(context, item.session, isIndented: false, projectTag: item.projectName),
        ],
        if (remoteHits.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 5),
            child: Text(
              context.l10n.sidebarSearchBodyHits(remoteHits.length),
              style: TextStyle(
                color: tertiaryText,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (final hit in remoteHits) _buildRemoteHitTile(context, hit),
        ],
      ],
    );
  }

  Widget _buildRemoteHitTile(BuildContext context, SessionSearchHit hit) {
    final primary = Theme.of(context).colorScheme.primary;
    final titleColor = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final subColor = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final tertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final roleTag = hit.stepIndex == null
        ? context.l10n.sidebarSearchTagSession
        : (hit.isUser ? context.l10n.sidebarSearchTagUser : context.l10n.sidebarSearchTagAi);
    final snippetStyle = TextStyle(fontSize: 11.8, height: 1.38, color: subColor);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.025),
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            _closeIfDrawer(context);
            widget.onSelectSearchHit?.call(hit);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: hit.isUser
                            ? primary.withValues(alpha: 0.16)
                            : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        roleTag,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: hit.isUser ? primary : subColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        hit.sessionTitle.isNotEmpty ? hit.sessionTitle : context.l10n.sidebarUntitledSession,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w600, color: titleColor),
                      ),
                    ),
                    if (hit.isArchived) ...[
                      const SizedBox(width: 4),
                      Text(context.l10n.sidebarArchived, style: TextStyle(fontSize: 10, color: tertiary)),
                    ] else if (hit.projectName.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 72),
                        child: Text(
                          hit.projectName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: tertiary),
                        ),
                      ),
                    ],
                  ],
                ),
                if (hit.snippet.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text.rich(
                    buildHighlightedTextSpan(
                      text: hit.snippet,
                      query: _searchQuery,
                      baseStyle: snippetStyle,
                      isDark: isDark,
                      isFocused: false,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAssistantEntryButton(BuildContext context) {
    final isDark = widget.isDark;
    final fg = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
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
        ? (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary)
        : (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary);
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
                      color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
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
    final isDark = widget.isDark;
    final fg = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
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
    setState(() {
      _isMultiSelectMode = true;
      if (initialId != null && initialId.isNotEmpty) {
        _selectedSessionIds.add(initialId);
        _selectionAnchorId = initialId;
      }
    });
  }

  void _exitMultiSelect() {
    if (!_isMultiSelectMode && _selectedSessionIds.isEmpty) return;
    setState(() {
      _isMultiSelectMode = false;
      _selectedSessionIds.clear();
      _selectionAnchorId = null;
    });
  }

  void _toggleSelectSession(String sid, {bool range = false}) {
    setState(() {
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
    setState(() {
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
    setState(() {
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
    setState(() => _isBatchWorking = true);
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
      if (mounted) setState(() => _isBatchWorking = false);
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
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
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
    setState(() => _isBatchWorking = true);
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
      if (mounted) setState(() => _isBatchWorking = false);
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

  Widget _buildGroupBySwitcher(BuildContext context) {
    final runningCount = _collectAllEntries().where((e) => _isSessionRunning(e.session)).length;
    final trackBg = isDark ? AppColors.darkSurface : const Color(0xFFE8ECF1);
    final thumbBg = isDark ? AppColors.darkCard : Colors.white;
    final thumbBorder = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackBg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          width: 1.0,
        ),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: _groupBy == SidebarGroupBy.project
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: thumbBg,
                  borderRadius: BorderRadius.circular(6.5),
                  border: Border.all(color: thumbBorder, width: 1.0),
                  boxShadow: isDark
                      ? null
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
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
    final statusGreen = isDark ? AppColors.statusGreen(true) : const Color(0xFF10B981);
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
                  duration: const Duration(milliseconds: 160),
                  style: DefaultTextStyle.of(context).style.copyWith(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary)
                        : (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary),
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
                      color: statusGreen,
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
                    color: isDark ? Colors.white54 : Colors.black54,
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
                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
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
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (runningCount > 0) ...[
                            const SizedBox(width: 8),
                            _ProjectBreathingDot(
                              key: ValueKey('proj_breathing_${entry.key}'),
                              color: AppColors.statusGreen(isDark),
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
                            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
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
                          color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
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
                      color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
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
            style: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black45),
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

    final green = AppColors.statusGreen(isDark);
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
          leading: _ProjectBreathingDot(
            key: const ValueKey('activity_running_dot'),
            color: green,
            count: 1,
          ),
          items: running,
          defaultExpanded: true,
        ),
      if (today.isNotEmpty)
        (
          key: 'today',
          title: '${context.l10n.sidebarToday} (${today.length})',
          leading: Icon(Icons.today_rounded, size: 12.5, color: isDark ? Colors.white54 : Colors.black54),
          items: today,
          defaultExpanded: true,
        ),
      if (recent7.isNotEmpty)
        (
          key: 'recent7',
          title: '${context.l10n.sidebarLast7Days} (${recent7.length})',
          leading: Icon(Icons.date_range_rounded, size: 12.5, color: isDark ? Colors.white54 : Colors.black54),
          items: recent7,
          defaultExpanded: true,
        ),
      if (older.isNotEmpty)
        (
          key: 'older',
          title: '${context.l10n.sidebarOlder} (${older.length})',
          leading: Icon(Icons.history_rounded, size: 12.5, color: isDark ? Colors.white38 : Colors.black45),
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
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandHeader(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final searchActive = _isSearchExpanded || _searchQuery.isNotEmpty;
    final secondaryText = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    return SizedBox(
      height: widget.isPermanentSidebar ? ResponsiveLayout.desktopHeaderHeight : 48.0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
        child: Row(
          children: [
            Tooltip(
              message: searchActive ? context.l10n.sidebarCollapseSearch : context.l10n.sidebarGlobalSearch,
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
                          : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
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
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.l10n.appTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                ),
              ),
            ),
            if (widget.onCollapseSidebar != null)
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
    final railBg = isDark ? AppColors.darkRail : AppColors.lightRail;
    final railBorder = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final secondaryText = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final tertiaryText = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    final content = SafeArea(
      right: !widget.isPermanentSidebar,
      child: Column(
        children: [
          _buildBrandHeader(context),
          _buildNodeAndQuotaCard(context),
          if (widget.allowNewSession)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Material(
                          color: widget.canWrite
                              ? (isDark ? AppColors.darkNewChatBg : AppColors.lightNewChatBg)
                              : (isDark ? AppColors.darkCard : AppColors.lightCard),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                            side: BorderSide(
                              color: widget.canWrite
                                  ? (isDark
                                      ? AppColors.darkNewChatBorder
                                      : AppColors.lightNewChatBorder)
                                  : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                              width: 1.0,
                            ),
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
                                      color: widget.canWrite
                                          ? (isDark
                                              ? AppColors.darkNewChatFg
                                              : AppColors.lightNewChatFg)
                                          : secondaryText,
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
                                          color: widget.canWrite
                                              ? (isDark
                                                  ? AppColors.darkNewChatFg
                                                  : AppColors.lightNewChatFg)
                                              : secondaryText,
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
                      if (widget.canWrite && widget.onOpenNewProject != null) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: context.l10n.sidebarOpenWorkspaceTooltip,
                          child: Material(
                            color: isDark ? AppColors.darkCard : AppColors.lightCard,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                              side: BorderSide(
                                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                              ),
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
                                  size: 18,
                                  color: primary,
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
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : AppColors.lightBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.4),
                        width: 0.9,
                      ),
                    ),
                    child: TextField(
                      focusNode: _searchFocusNode,
                      controller: _searchController,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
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
                          color: isDark ? AppColors.darkSurface : const Color(0xFFE8ECF1),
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
                                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                                  width: 1.0,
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
                                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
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
        width: ResponsiveLayout.permanentSidebarWidth,
        child: Material(
          color: railBg,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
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

  ({String seriesLabel, double fraction, bool hasQuota}) _resolveSummaryQuota(
    List<QuotaGroup> groups,
    String selectedModel,
  ) {
    final nonEmpty = groups.where((g) => g.buckets.isNotEmpty).toList();
    if (nonEmpty.isEmpty) {
      return (seriesLabel: '', fraction: 0.0, hasQuota: false);
    }

    final modelLow = selectedModel.trim().toLowerCase();
    final wantClaudeOrGpt = modelLow.contains('claude') ||
        modelLow.contains('gpt') ||
        modelLow.contains('sonnet') ||
        modelLow.contains('opus') ||
        modelLow.contains('haiku') ||
        RegExp(r'\bo[134]\b').hasMatch(modelLow);

    QuotaGroup? target;
    if (wantClaudeOrGpt) {
      for (final g in nonEmpty) {
        final nameLow = g.displayName.toLowerCase();
        if (nameLow.contains('claude') || nameLow.contains('gpt')) {
          target = g;
          break;
        }
      }
    } else {
      for (final g in nonEmpty) {
        if (g.displayName.toLowerCase().contains('gemini')) {
          target = g;
          break;
        }
      }
    }
    target ??= nonEmpty.first;

    var minVal = 1.0;
    for (final b in target.buckets) {
      final f = b.remainingFraction.clamp(0.0, 1.0);
      if (f < minVal) minVal = f;
    }

    final dispLow = target.displayName.toLowerCase();
    final seriesLabel = dispLow.contains('gemini')
        ? 'Gemini'
        : ((dispLow.contains('claude') || dispLow.contains('gpt')) ? 'Claude' : '');
    return (seriesLabel: seriesLabel, fraction: minVal, hasQuota: true);
  }

  Widget _buildNodeAndQuotaCard(BuildContext context) {
    final surfaceBg = isDark ? AppColors.darkSurface : Colors.white;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final primary = Theme.of(context).colorScheme.primary;

    final groups = widget.quotaData?.groups ?? const <QuotaGroup>[];
    final accountEmail = (widget.quotaData?.accountEmail ?? '').trim();
    final accountTier = (widget.quotaData?.accountTier ?? '').trim();
    final isAgentPlatform = widget.quotaData?.isAgentPlatform ?? false;
    final tokenUsage = widget.quotaData?.tokenUsage;
    final todayUsage = tokenUsage?.today;
    final totalUsage = tokenUsage?.total;
    final showTokenOnlySummary = groups.isEmpty && (isAgentPlatform || (tokenUsage?.hasAny ?? false));
    final activeNode = widget.nodes.isEmpty
        ? null
        : widget.nodes.firstWhere(
            (n) => n.id == widget.selectedNode,
            orElse: () => widget.nodes.first,
          );

    final summary = _resolveSummaryQuota(groups, widget.selectedModel);
    final hasQuotaBucket = summary.hasQuota;
    final overallFraction = summary.fraction;

    final barColor = !hasQuotaBucket
        ? border
        : (overallFraction >= 0.5
            ? primary
            : (overallFraction >= 0.2 ? AppColors.warningAmber : AppColors.offlineRed));
    final pctSummary = !hasQuotaBucket
        ? '--'
        : (summary.seriesLabel.isNotEmpty
            ? '${summary.seriesLabel} ${(overallFraction * 100).round()}%'
            : '${(overallFraction * 100).round()}%');

    Color dotColorFor(HostNode node) {
      if (!node.isOnline) return textTertiary.withValues(alpha: 0.45);
      return node.engineAlive
          ? (isDark ? AppColors.statusGreen(true) : const Color(0xFF10B981))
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
              backgroundColor: WidgetStatePropertyAll(
                isDark ? AppColors.darkCard : Colors.white,
              ),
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
                      Icon(Icons.account_circle_outlined, size: 14, color: textTertiary),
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
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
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
                        child: CircularProgressIndicator(strokeWidth: 1.6, color: primary),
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
                  leadingIcon: Icon(Icons.switch_account_outlined, size: 15, color: textSecondary),
                  onPressed: () {
                    _closeIfDrawer(context);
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
                  leadingIcon: Icon(Icons.restart_alt_rounded, size: 15, color: textSecondary),
                  onPressed: () {
                    _closeIfDrawer(context);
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
                            child: CircularProgressIndicator(strokeWidth: 1.5, color: primary),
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
                                  _formatCompactTokenCount(todayUsage?.totalTokens ?? 0),
                                  _formatCompactTokenCount(totalUsage.totalTokens),
                                )
                              : context.l10n.sidebarTodayTokenOnly(
                                  _formatCompactTokenCount(todayUsage?.totalTokens ?? 0),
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
                                : AppColors.lightBorder,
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
                  if (groups.isEmpty && !showTokenOnlySummary)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: InkWell(
                          onTap: widget.onRequestQuota,
                          child: Text(
                            widget.isLoadingQuota
                                ? context.l10n.sidebarFetchingQuota
                                : context.l10n.sidebarSyncQuotaHint,
                            style: TextStyle(fontSize: 11.5, color: textTertiary),
                          ),
                        ),
                      ),
                    )
                  else ...[
                    if (groups.isNotEmpty)
                      Column(
                        children: [
                          for (int i = 0; i < groups.length; i++) ...[
                            if (i > 0)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Divider(color: border.withValues(alpha: 0.7), height: 1),
                              ),
                            _buildQuotaGroup(groups[i]),
                          ],
                        ],
                      ),
                    if (todayUsage != null || isAgentPlatform) ...[
                      if (groups.isNotEmpty) const SizedBox(height: 8),
                      _buildTokenUsageBlock(
                        context: context,
                        title: context.l10n.sidebarTodayTokenTitle,
                        bucket: todayUsage ?? const TokenUsageBucket(),
                      ),
                    ],
                    if (isAgentPlatform && (totalUsage != null || groups.isEmpty)) ...[
                      const SizedBox(height: 6),
                      _buildTokenUsageBlock(
                        context: context,
                        title: context.l10n.sidebarTotalTokenTitle,
                        bucket: totalUsage ?? const TokenUsageBucket(),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            crossFadeState: _isQuotaExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ],
      ),
    );
  }

  static String _formatCompactTokenCount(int count) {
    if (count <= 0) return '0';
    if (count < 1000) return '$count';
    if (count < 1000000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return '${(count / 1000000).toStringAsFixed(2)}M';
  }

  Widget _buildTokenUsageBlock({
    required BuildContext context,
    required String title,
    required TokenUsageBucket bucket,
  }) {
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final cardBg = isDark ? AppColors.darkCard.withValues(alpha: 0.55) : AppColors.lightCard;
    final cellBg = isDark ? AppColors.darkSurface : AppColors.lightBg;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final primary = Theme.of(context).colorScheme.primary;

    Widget buildCell(String label, int value) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: cellBg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: border.withValues(alpha: 0.8), width: 0.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 10, color: textTertiary),
              ),
              const SizedBox(height: 1),
              Text(
                _formatCompactTokenCount(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border.withValues(alpha: 0.85), width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
              ),
              Text(
                _formatCompactTokenCount(bucket.totalTokens),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              buildCell(context.l10n.sidebarTokenInput, bucket.inputTokens),
              const SizedBox(width: 5),
              buildCell(context.l10n.sidebarTokenCache, bucket.cacheReadTokens),
              const SizedBox(width: 5),
              buildCell(context.l10n.sidebarTokenOutput, bucket.outputTokens),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.sidebarTokenThinking(_formatCompactTokenCount(bucket.thinkingTokens)),
                  style: TextStyle(fontSize: 10.5, color: textSecondary),
                ),
              ),
              Text(
                context.l10n.sidebarTokenTurns(bucket.turns),
                style: TextStyle(
                  fontSize: 10.5,
                  color: textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuotaGroup(QuotaGroup group) {
    var groupTitle = group.displayName;
    if (groupTitle.toLowerCase().contains('gemini')) {
      groupTitle = context.l10n.sidebarQuotaGeminiSeries;
    } else if (groupTitle.toLowerCase().contains('claude')) {
      groupTitle = 'Claude & GPT';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          groupTitle,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 3),
        for (final b in group.buckets) _buildBucketProgress(b),
      ],
    );
  }

  Widget _buildBucketProgress(QuotaBucket bucket) {
    final rawId = bucket.bucketId.toLowerCase();
    final rawName = bucket.displayName.toLowerCase();
    final window = bucket.window.toLowerCase();

    var bucketLabel = context.l10n.sidebarQuotaLabel;
    if (rawId.contains('weekly') || rawName.contains('weekly') || window == 'weekly') {
      bucketLabel = context.l10n.sidebarQuotaWeeklyLabel;
    } else if (rawId.contains('5h') || rawName.contains('5h') || window == '5h') {
      bucketLabel = context.l10n.sidebarQuota5hLabel;
    }

    final fraction = bucket.remainingFraction.clamp(0.0, 1.0);
    final pctText = '${(fraction * 100).toStringAsFixed(1)}%';
    final resetText = _formatResetTime(bucket.resetTime);

    final barColor = fraction >= 0.5
        ? Theme.of(context).colorScheme.primary
        : (fraction >= 0.2 ? AppColors.warningAmber : AppColors.offlineRed);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                bucketLabel,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                ),
              ),
              Row(
                children: [
                  if (resetText.isNotEmpty) ...[
                    Text(
                      resetText,
                      style: TextStyle(
                        fontSize: 10,
                        color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    pctText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: barColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(2.5),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 4,
              backgroundColor: isDark ? AppColors.darkRail : AppColors.lightBorder,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
      ),
    );
  }

  String _formatResetTime(String resetTimeStr) {
    if (resetTimeStr.isEmpty) return '';
    try {
      final resetTime = DateTime.parse(resetTimeStr).toLocal();
      final diff = resetTime.difference(DateTime.now());
      if (diff.isNegative) return context.l10n.sidebarQuotaRefreshed;
      final days = diff.inDays;
      final hours = diff.inHours % 24;
      final minutes = diff.inMinutes % 60;
      if (days > 0) return context.l10n.sidebarQuotaResetDays(days, hours);
      if (hours > 0) return context.l10n.sidebarQuotaResetHours(hours, minutes);
      return context.l10n.sidebarQuotaResetMinutes(minutes);
    } catch (_) {
      return '';
    }
  }

  Widget _buildSessionTile(BuildContext context, SessionItem s, {required bool isIndented, String? projectTag}) {
    final isCurrent = s.id == widget.activeSessionId;
    final isInRightPane = widget.secondarySessionId != null &&
        widget.secondarySessionId!.isNotEmpty &&
        widget.secondaryNodeId == widget.selectedNode &&
        s.id == widget.secondarySessionId;
    final isRunning = widget.runningSessionIds.contains(s.id) || s.isRunning;
    final primary = Theme.of(context).colorScheme.primary;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final activeBg = isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06);

    final showTimestamp = s.updatedAt.isNotEmpty && !isRunning;
    final hasProjectTag = projectTag != null && projectTag.isNotEmpty;
    final showMetaRow = isRunning || hasProjectTag || showTimestamp;

    final isSelected = _isMultiSelectMode && _selectedSessionIds.contains(s.id);
    final canSwipePin = !widget.isPermanentSidebar &&
        !_isMultiSelectMode &&
        widget.canWrite &&
        widget.onTogglePinSession != null;
    final canSwipeArchive =
        !widget.isPermanentSidebar && !_isMultiSelectMode && widget.canDelete;

    Widget tileCard = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: isSelected
            ? primary.withValues(alpha: isDark ? 0.14 : 0.10)
            : (isCurrent ? activeBg : Colors.transparent),
        borderRadius: BorderRadius.circular(8),
        border: isSelected
            ? Border.all(color: primary.withValues(alpha: 0.38), width: 0.9)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            final isShift = widget.isPermanentSidebar && HardwareKeyboard.instance.isShiftPressed;
            final isCtrlOrMeta = widget.isPermanentSidebar &&
                (HardwareKeyboard.instance.isControlPressed ||
                    HardwareKeyboard.instance.isMetaPressed);
            if (widget.canDelete && (_isMultiSelectMode || isShift || isCtrlOrMeta)) {
              HapticFeedback.selectionClick();
              if (!_isMultiSelectMode) {
                setState(() => _isMultiSelectMode = true);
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
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 7,
                bottom: 7,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: (isCurrent && !_isMultiSelectMode) ? 1.0 : 0.0,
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
                  7.5,
                  (widget.isPermanentSidebar && !_isMultiSelectMode) ? 4 : 10,
                  7.5,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (_isMultiSelectMode) ...[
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
                                color: isDark ? Colors.black : Colors.white,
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
                                _RunningSessionPulseDot(
                                  color: isDark
                                      ? AppColors.statusGreen(true)
                                      : const Color(0xFF10B981),
                                ),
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
                                    fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isInRightPane) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: isDark ? 0.22 : 0.14),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    widget.secondaryPaneBadgeLabel,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: primary,
                                    ),
                                  ),
                                ),
                              ],
                              if (widget.widgetPinnedSessionIds.contains(s.id)) ...[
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
                                        projectTag,
                                        style: TextStyle(fontSize: 11.5, color: textTertiary),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  if (hasProjectTag && showTimestamp)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 4),
                                      child: Text(
                                        '·',
                                        style: TextStyle(fontSize: 11.5, color: textTertiary),
                                      ),
                                    ),
                                  if (showTimestamp)
                                    Text(
                                      s.updatedAt,
                                      style: TextStyle(color: textTertiary, fontSize: 11.5),
                                      maxLines: 1,
                                    ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (widget.isPermanentSidebar && !_isMultiSelectMode)
                      _buildSessionPopupMenuButton(context, s),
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
                  s.isPinned ? context.l10n.sidebarUnpin : context.l10n.sidebarPin,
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
              widget.onTogglePinSession?.call(s);
              return false;
            }
            if (dir == DismissDirection.endToStart && canSwipeArchive) {
              HapticFeedback.mediumImpact();
              if (widget.onQuickArchiveSession != null) {
                widget.onQuickArchiveSession!(s);
              } else {
                widget.onDeleteSession(s.id);
              }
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
      child: _isMultiSelectMode
          ? tileCard
          : AppContextMenuRegion(
              onOpenMenu: (pos) => _showSessionContextMenu(context, s, pos),
              child: tileCard,
            ),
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
      color: isDark ? AppColors.darkCard : AppColors.lightSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong,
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
            color: isDark ? Colors.white38 : Colors.black45,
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
      backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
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
      builder: (_) => _RenameSessionDialog(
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
          backgroundColor: isDark ? AppColors.darkCard : AppColors.lightBg,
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
          backgroundColor: isDark ? AppColors.darkCard : AppColors.lightBg,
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

class _RenameSessionDialog extends StatefulWidget {
  final String initialTitle;
  final bool isDark;
  final Future<String?> Function(String nextTitle) onSubmit;

  const _RenameSessionDialog({
    required this.initialTitle,
    required this.isDark,
    required this.onSubmit,
  });

  @override
  State<_RenameSessionDialog> createState() => _RenameSessionDialogState();
}

class _RenameSessionDialogState extends State<_RenameSessionDialog> {
  late final TextEditingController _controller;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTitle);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialTitle.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final nextTitle = _controller.text.trim();
    if (nextTitle.isEmpty) {
      setState(() => _errorText = context.l10n.sidebarRenameEmptyError);
      return;
    }
    if (nextTitle == widget.initialTitle) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = true;
      _errorText = null;
    });
    final err = await widget.onSubmit(nextTitle);
    if (!mounted) return;
    if (err != null && err.isNotEmpty) {
      setState(() {
        _saving = false;
        _errorText = err;
      });
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: isDark ? AppColors.darkCard : AppColors.lightBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(l10n.sidebarRenameTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('rename_session_input'),
            controller: _controller,
            autofocus: true,
            maxLength: 200,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: l10n.sidebarRenameHint,
              errorText: _errorText,
              counterText: '',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(l10n.commonCancel, style: TextStyle(color: isDark ? Colors.white60 : Colors.black54)),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? l10n.sidebarSaving : l10n.commonSave),
        ),
      ],
    );
  }
}

class _ProjectBreathingDot extends StatefulWidget {
  final Color color;
  final int count;

  const _ProjectBreathingDot({
    super.key,
    required this.color,
    this.count = 1,
  });

  @override
  State<_ProjectBreathingDot> createState() => _ProjectBreathingDotState();
}

class _ProjectBreathingDotState extends State<_ProjectBreathingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.sidebarProjectRunningTooltip(widget.count),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_controller.value);
              return SizedBox(
                width: 14,
                height: 14,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.scale(
                      scale: 0.75 + 0.50 * t,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.color.withValues(alpha: 0.42 - 0.28 * t),
                        ),
                      ),
                    ),
                    child!,
                  ],
                ),
              );
            },
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
                boxShadow: [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.45),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),
          if (widget.count > 1) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0.5),
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${widget.count}',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: widget.color,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RunningSessionPulseDot extends StatefulWidget {
  final Color color;

  const _RunningSessionPulseDot({required this.color});

  @override
  State<_RunningSessionPulseDot> createState() => _RunningSessionPulseDotState();
}

class _RunningSessionPulseDotState extends State<_RunningSessionPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _scaleAnim = Tween<double>(begin: 1.0, end: 2.1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    _fadeAnim = Tween<double>(begin: 0.55, end: 0.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    final isWidgetTest = WidgetsBinding.instance.runtimeType
        .toString()
        .contains('TestWidgetsFlutterBinding');
    if (!isWidgetTest) {
      _controller.repeat();
    } else {
      _controller.value = 0.35;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 10,
      height: 10,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ScaleTransition(
            scale: _scaleAnim,
            child: FadeTransition(
              opacity: _fadeAnim,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                ),
              ),
            ),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
            ),
          ),
        ],
      ),
    );
  }
}
