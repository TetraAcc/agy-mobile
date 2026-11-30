import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/config/sidebar_prefs.dart';
import '../../core/theme/app_colors.dart';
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
  final VoidCallback onNewSession;
  final void Function(String projectName, String workspacePath, String rootId)? onNewSessionInProject;
  final Map<String, List<SessionItem>> projects;
  final List<SessionItem> generalSessions;
  final String? activeSessionId;
  final Set<String> runningSessionIds;
  final ValueChanged<SessionItem> onSwitchSession;
  final ValueChanged<SessionItem>? onTogglePinSession;
  final Future<String?> Function(SessionItem session, String newTitle)? onRenameSession;
  final ValueChanged<String> onDeleteSession;
  final ValueChanged<String>? onPermanentDeleteSession;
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
  final VoidCallback? onOpenAutomations;
  final int enabledAutomationsCount;
  final bool isAutomationsOpen;
  final VoidCallback? onOpenArchivedSessions;
  final int archivedSessionsCount;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenAccountSettings;
  final VoidCallback? onCollapseSidebar;
  final bool hasAppUpdate;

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
    required this.onNewSession,
    this.onNewSessionInProject,
    required this.projects,
    required this.generalSessions,
    required this.activeSessionId,
    this.runningSessionIds = const {},
    required this.onSwitchSession,
    this.onTogglePinSession,
    this.onRenameSession,
    required this.onDeleteSession,
    this.onPermanentDeleteSession,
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
    this.onOpenAutomations,
    this.enabledAutomationsCount = 0,
    this.isAutomationsOpen = false,
    this.onOpenArchivedSessions,
    this.archivedSessionsCount = 0,
    this.onOpenSettings,
    this.onOpenAccountSettings,
    this.onCollapseSidebar,
    this.hasAppUpdate = false,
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
  String _searchQuery = '';
  bool _isQuotaExpanded = false;
  late SidebarGroupBy _groupBy;
  final Map<String, bool> _activitySectionExpanded = {};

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
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

    if (results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded, size: 36, color: isDark ? Colors.white24 : Colors.black26),
              const SizedBox(height: 10),
              Text(
                '未找到与「$_searchQuery」相关的会话',
                style: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black45),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            '搜索结果 (${results.length})',
            style: TextStyle(
              color: isDark ? Colors.white38 : Colors.black38,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        for (final item in results)
          _buildSessionTile(context, item.session, isIndented: false, projectTag: item.projectName),
      ],
    );
  }

  Widget _buildAutomationsEntryButton(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final green = AppColors.statusGreen(isDark);
    final selected = widget.isAutomationsOpen;
    return Material(
      color: selected
          ? primary.withValues(alpha: isDark ? 0.16 : 0.10)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('sidebar_automations_entry'),
        onTap: () {
          _closeIfDrawer(context);
          widget.onOpenAutomations?.call();
        },
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? primary.withValues(alpha: 0.45) : Colors.transparent,
              width: 0.9,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 16,
                color: selected ? primary : (isDark ? Colors.white60 : Colors.black54),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '自动化',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    color: selected
                        ? (isDark ? Colors.white : primary)
                        : (isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ),
              if (widget.enabledAutomationsCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: green.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${widget.enabledAutomationsCount}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: green,
                      height: 1.2,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupBySwitcher(BuildContext context) {
    final runningCount = _collectAllEntries().where((e) => _isSessionRunning(e.session)).length;
    return Container(
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          width: 0.9,
        ),
      ),
      child: Row(
        children: [
          _buildGroupBySegment(
            context,
            key: const ValueKey('sidebar_group_by_project'),
            mode: SidebarGroupBy.project,
            icon: Icons.folder_outlined,
            label: '按项目',
          ),
          _buildGroupBySegment(
            context,
            key: const ValueKey('sidebar_group_by_activity'),
            mode: SidebarGroupBy.activity,
            icon: Icons.bolt_rounded,
            label: '按活跃',
            badgeCount: runningCount,
          ),
        ],
      ),
    );
  }

  Widget _buildGroupBySegment(
    BuildContext context, {
    required Key key,
    required SidebarGroupBy mode,
    required IconData icon,
    required String label,
    int badgeCount = 0,
  }) {
    final selected = _groupBy == mode;
    final primary = Theme.of(context).colorScheme.primary;
    final statusGreen = AppColors.statusGreen(isDark);
    return Expanded(
      child: InkWell(
        key: key,
        onTap: () => _setGroupBy(mode),
        borderRadius: BorderRadius.circular(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected ? primary.withValues(alpha: 0.4) : Colors.transparent,
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13,
                color: selected ? primary : (isDark ? Colors.white54 : Colors.black54),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    color: selected
                        ? (isDark ? Colors.white : primary)
                        : (isDark ? Colors.white60 : Colors.black54),
                  ),
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 5),
                Semantics(
                  label: '当前有 $badgeCount 个运行中会话',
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
                  '已置顶 (${pinnedEntries.length})',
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
          Divider(color: isDark ? Colors.white10 : Colors.black12, height: 16),
        ],
        if (widget.projects.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              '项目列表',
              style: TextStyle(
                color: isDark ? Colors.white38 : Colors.black38,
                fontSize: 11,
                fontWeight: FontWeight.bold,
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
                    leading: Icon(
                      Icons.folder_outlined,
                      color: Theme.of(context).colorScheme.primary,
                      size: 18,
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.key,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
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
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.canWrite && entry.value.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                            color: Theme.of(context).colorScheme.primary,
                            tooltip: '在此项目内新建会话',
                            splashRadius: 16,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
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
                          size: 18,
                          color: isDark ? Colors.white54 : Colors.black45,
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
          Divider(color: isDark ? Colors.white10 : Colors.black12, height: 16),
        ],
        if (sortedGeneral.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              '会话列表',
              style: TextStyle(
                color: isDark ? Colors.white38 : Colors.black38,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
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
            '暂无会话',
            style: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black45),
          ),
        ),
      );
    }

    final now = (widget.nowProvider ?? DateTime.now)();
    final todayStart = DateTime(now.year, now.month, now.day);
    final recent7Start = todayStart.subtract(const Duration(days: 6));

    final running = <_DrawerSessionEntry>[];
    final pinned = <_DrawerSessionEntry>[];
    final today = <_DrawerSessionEntry>[];
    final recent7 = <_DrawerSessionEntry>[];
    final older = <_DrawerSessionEntry>[];

    for (final entry in allEntries) {
      if (_isSessionRunning(entry.session)) {
        running.add(entry);
      } else if (entry.session.isPinned) {
        pinned.add(entry);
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

    running.sort((a, b) {
      final pinCmp = (b.session.isPinned ? 1 : 0).compareTo(a.session.isPinned ? 1 : 0);
      return pinCmp != 0 ? pinCmp : _compareEntriesByRecency(a, b);
    });
    pinned.sort(_compareEntriesByRecency);
    today.sort(_compareEntriesByRecency);
    recent7.sort(_compareEntriesByRecency);
    older.sort(_compareEntriesByRecency);

    final primary = Theme.of(context).colorScheme.primary;
    final green = AppColors.statusGreen(isDark);
    final olderDefaultExpanded =
        (running.isEmpty && pinned.isEmpty && today.isEmpty && recent7.isEmpty) ||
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
          title: '运行中 (${running.length})',
          leading: _ProjectBreathingDot(
            key: const ValueKey('activity_running_dot'),
            color: green,
            count: 1,
          ),
          items: running,
          defaultExpanded: true,
        ),
      if (pinned.isNotEmpty)
        (
          key: 'pinned',
          title: '已置顶 (${pinned.length})',
          leading: Icon(Icons.push_pin_rounded, size: 12, color: primary),
          items: pinned,
          defaultExpanded: true,
        ),
      if (today.isNotEmpty)
        (
          key: 'today',
          title: '今日活跃 (${today.length})',
          leading: Icon(Icons.today_rounded, size: 12.5, color: isDark ? Colors.white54 : Colors.black54),
          items: today,
          defaultExpanded: true,
        ),
      if (recent7.isNotEmpty)
        (
          key: 'recent7',
          title: '近 7 天 (${recent7.length})',
          leading: Icon(Icons.date_range_rounded, size: 12.5, color: isDark ? Colors.white54 : Colors.black54),
          items: recent7,
          defaultExpanded: true,
        ),
      if (older.isNotEmpty)
        (
          key: 'older',
          title: '更早 (${older.length})',
          leading: Icon(Icons.history_rounded, size: 12.5, color: isDark ? Colors.white38 : Colors.black45),
          items: older,
          defaultExpanded: olderDefaultExpanded,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) Divider(color: isDark ? Colors.white10 : Colors.black12, height: 14),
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

  Widget _buildDesktopBrandHeader(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: ResponsiveLayout.desktopHeaderHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: primary.withValues(alpha: isDark ? 0.36 : 0.30),
                  width: 0.9,
                ),
              ),
              child: Icon(Icons.change_history_rounded, size: 15, color: primary),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'AGY Remote',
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
                tooltip: '收起侧边栏',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.menu_open_rounded,
                  size: 19,
                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                ),
                onPressed: widget.onCollapseSidebar,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final railBg = isDark ? AppColors.darkRail : AppColors.lightRail;
    final railBorder = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final ctaFg = isDark ? const Color(0xFF06281C) : Colors.white;

    final content = SafeArea(
      right: !widget.isPermanentSidebar,
      child: Column(
        children: [
          if (widget.isPermanentSidebar) _buildDesktopBrandHeader(context),
          _buildNodeSelector(context),
          _buildQuotaCard(context),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: railBorder.withValues(alpha: 0.8), width: 0.6)),
            ),
            child: Column(
              children: [
                ElevatedButton.icon(
                  onPressed: widget.canWrite
                      ? () {
                          _closeIfDrawer(context);
                          widget.onNewSession();
                        }
                      : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.canWrite
                          ? primary
                          : (isDark ? AppColors.darkCard : AppColors.lightCard),
                      foregroundColor: widget.canWrite
                          ? ctaFg
                          : (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary),
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 36),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: Text(
                      widget.canWrite ? '新建会话' : '只读权限 (不可新建)',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (widget.onOpenAutomations != null) ...[
                    const SizedBox(height: 6),
                    _buildAutomationsEntryButton(context),
                  ],
                  const SizedBox(height: 6),
                  Container(
                    height: 33,
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkSurface : AppColors.lightBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: railBorder,
                        width: 0.9,
                      ),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: '搜索会话标题、所属工程...',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 16,
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? InkWell(
                                onTap: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                                child: Icon(
                                  Icons.clear_rounded,
                                  size: 15,
                                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                ),
                              )
                            : null,
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onChanged: (val) => setState(() => _searchQuery = val.trim()),
                    ),
                  ),
                  const SizedBox(height: 7),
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
            if (widget.onOpenArchivedSessions != null)
              Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: isDark ? Colors.white10 : Colors.black12)),
                ),
                child: InkWell(
                  key: const ValueKey('sidebar_archived_entry'),
                  onTap: () {
                    _closeIfDrawer(context);
                    widget.onOpenArchivedSessions!();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.archive_outlined,
                          size: 15,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '已归档',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                        if (widget.archivedSessionsCount > 0) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${widget.archivedSessionsCount}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                        ],
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: isDark ? Colors.white10 : Colors.black12)),
              ),
              child: Row(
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
                            CircleAvatar(
                              radius: 12,
                              backgroundColor:
                                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.18),
                              child: Icon(
                                Icons.person_rounded,
                                size: 14,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.currentDisplayName.trim().isNotEmpty
                                    ? widget.currentDisplayName.trim()
                                    : '账号',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : Colors.black87,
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
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    padding: EdgeInsets.zero,
                    tooltip: isDark ? '切换为日间模式' : '切换为夜间模式',
                    icon: Icon(
                      isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                      size: 18,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                    onPressed: () => widget.onToggleTheme(!isDark),
                  ),
                  IconButton(
                    key: const ValueKey('sidebar_footer_settings'),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    padding: EdgeInsets.zero,
                    tooltip: widget.hasAppUpdate ? '设置（有新版本可用）' : '设置',
                    icon: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.settings_outlined,
                          size: 18,
                          color: isDark ? Colors.white70 : Colors.black54,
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
            ),
          ],
        ),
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
            child: content,
          ),
        ),
      );
    }

    return Drawer(
      backgroundColor: railBg,
      child: content,
    );
  }

  Widget _buildNodeSelector(BuildContext context) {
    final surfaceBg = isDark ? AppColors.darkSurface : AppColors.lightBg;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.hub_rounded, size: 13, color: isDark ? Colors.white54 : Colors.black45),
              const SizedBox(width: 5),
              Text(
                '目标控制主机',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
              if (widget.onRefreshNodes != null) ...[
                const Spacer(),
                Tooltip(
                  message: '刷新节点状态',
                  child: InkWell(
                    onTap: widget.onRefreshNodes,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.refresh_rounded,
                        size: 13,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          if (widget.nodes.isEmpty)
            Text(
              '暂无可用节点',
              style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38),
            )
          else
            Row(
              children: widget.nodes.map((node) {
                final isSelected = node.id == widget.selectedNode;
                final isDeck = node.id == 'deck';
                return Expanded(
                  child: InkWell(
                    onTap: () => widget.onSwitchNode(node.id),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary.withValues(alpha: isDark ? 0.16 : 0.10)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.45)
                              : Colors.transparent,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isDeck ? Icons.videogame_asset_rounded : Icons.desktop_windows_rounded,
                            size: 13,
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : (isDark ? Colors.white60 : Colors.black54),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              node.name,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected
                                    ? (isDark ? Colors.white : Theme.of(context).colorScheme.primary)
                                    : (isDark ? Colors.white70 : Colors.black87),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: !node.isOnline
                                  ? (isDark ? Colors.white24 : Colors.black26)
                                  : (node.engineAlive ? Colors.greenAccent : Colors.amberAccent),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildQuotaCard(BuildContext context) {
    final groups = widget.quotaData?.groups ?? const <QuotaGroup>[];
    final surfaceBg = isDark ? AppColors.darkSurface : AppColors.lightBg;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _isQuotaExpanded = !_isQuotaExpanded),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: _isQuotaExpanded ? 8 : 6),
              child: Row(
                children: [
                  Icon(
                    Icons.speed_rounded,
                    size: 14,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _isQuotaExpanded ? '模型实时额度' : '额度',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (!_isQuotaExpanded)
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: _buildCompactQuotaBadges(groups),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  InkWell(
                    onTap: widget.isLoadingQuota ? null : widget.onRequestQuota,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(2.5),
                      child: widget.isLoadingQuota
                          ? SizedBox(
                              width: 11,
                              height: 11,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            )
                          : Icon(
                              Icons.refresh_rounded,
                              size: 13,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _isQuotaExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: groups.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: InkWell(
                          onTap: widget.onRequestQuota,
                          child: Text(
                            widget.isLoadingQuota ? '正在拉取配额...' : '点击同步官方实时配额',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                          ),
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (int i = 0; i < groups.length; i++) ...[
                          if (i > 0)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Divider(color: isDark ? Colors.white10 : Colors.black12, height: 1),
                            ),
                          _buildQuotaGroup(groups[i]),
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

  List<Widget> _buildCompactQuotaBadges(List<QuotaGroup> groups) {
    if (groups.isEmpty) {
      return [
        Text(
          widget.isLoadingQuota ? '拉取中...' : '点击展开/同步',
          style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38),
        ),
      ];
    }

    final List<Widget> badges = [];
    for (final group in groups) {
      final rawName = group.displayName;
      var name = rawName;
      if (rawName.toLowerCase().contains('gemini')) {
        name = 'Gemini';
      } else if (rawName.toLowerCase().contains('claude')) {
        name = 'Claude';
      }

      var minFraction = 1.0;
      var foundBucket = false;
      for (final b in group.buckets) {
        foundBucket = true;
        final f = b.remainingFraction.clamp(0.0, 1.0);
        if (f < minFraction) minFraction = f;
      }

      final pctText = foundBucket ? '${(minFraction * 100).toStringAsFixed(1)}%' : '--';
      final badgeColor = minFraction >= 0.5
          ? Theme.of(context).colorScheme.primary
          : (minFraction >= 0.2 ? const Color(0xFFFBBF24) : const Color(0xFFF87171));

      badges.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
          margin: const EdgeInsets.only(right: 5),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: badgeColor.withValues(alpha: 0.3), width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                pctText,
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: badgeColor),
              ),
            ],
          ),
        ),
      );
    }
    return badges;
  }

  Widget _buildQuotaGroup(QuotaGroup group) {
    var groupTitle = group.displayName;
    if (groupTitle.toLowerCase().contains('gemini')) {
      groupTitle = 'Gemini 系列';
    } else if (groupTitle.toLowerCase().contains('claude')) {
      groupTitle = 'Claude & GPT';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          groupTitle,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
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

    var bucketLabel = '额度';
    if (rawId.contains('weekly') || rawName.contains('weekly') || window == 'weekly') {
      bucketLabel = '周额度';
    } else if (rawId.contains('5h') || rawName.contains('5h') || window == '5h') {
      bucketLabel = '5小时滑动';
    }

    final fraction = bucket.remainingFraction.clamp(0.0, 1.0);
    final pctText = '${(fraction * 100).toStringAsFixed(1)}%';
    final resetText = _formatResetTime(bucket.resetTime);

    final barColor = fraction >= 0.5
        ? Theme.of(context).colorScheme.primary
        : (fraction >= 0.2 ? const Color(0xFFFBBF24) : const Color(0xFFF87171));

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
                style: TextStyle(fontSize: 10, color: isDark ? Colors.white60 : Colors.black54),
              ),
              Row(
                children: [
                  if (resetText.isNotEmpty) ...[
                    Text(
                      resetText,
                      style: TextStyle(fontSize: 9, color: isDark ? Colors.white30 : Colors.black26),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    pctText,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: barColor),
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
              backgroundColor: isDark ? const Color(0xFF111113) : const Color(0xFFE4E4E7),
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
      if (diff.isNegative) return '已刷新';
      final days = diff.inDays;
      final hours = diff.inHours % 24;
      final minutes = diff.inMinutes % 60;
      if (days > 0) return '$days天$hours时重置';
      if (hours > 0) return '$hours时$minutes分重置';
      return '$minutes分重置';
    } catch (_) {
      return '';
    }
  }

  Widget _buildSessionTile(BuildContext context, SessionItem s, {required bool isIndented, String? projectTag}) {
    final isCurrent = s.id == widget.activeSessionId;
    final isRunning = widget.runningSessionIds.contains(s.id) || s.isRunning;
    final primary = Theme.of(context).colorScheme.primary;
    final showTimestamp = s.updatedAt.isNotEmpty && !isRunning;
    final hasProjectTag = projectTag != null && projectTag.isNotEmpty;
    final showMetaRow = hasProjectTag || showTimestamp;

    return Padding(
      padding: EdgeInsets.only(left: isIndented ? 18 : 8, right: 8, bottom: 2),
      child: Material(
        color: isCurrent
            ? (isDark ? AppColors.darkCard : AppColors.lightCard)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            _closeIfDrawer(context);
            widget.onSwitchSession(s);
          },
          onLongPress: () => _showSessionActionSheet(context, s),
          child: Container(
            decoration: isCurrent
                ? BoxDecoration(
                    border: Border(
                      left: BorderSide(color: primary, width: 2.5),
                    ),
                  )
                : null,
            padding: EdgeInsets.fromLTRB(isCurrent ? 6.5 : 9, 7, widget.isPermanentSidebar ? 4 : 9, 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          isRunning
                              ? SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(primary),
                                  ),
                                )
                              : Icon(
                                  s.isPinned ? Icons.push_pin_rounded : Icons.chat_bubble_outline_rounded,
                                  size: 14,
                                  color: s.isPinned
                                      ? primary
                                      : (isCurrent
                                          ? primary
                                          : (isDark ? Colors.white38 : Colors.black38)),
                                ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              s.title,
                              style: TextStyle(
                                color: isCurrent
                                    ? primary
                                    : (isDark ? Colors.white70 : Colors.black87),
                                fontSize: 12.5,
                                fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isRunning) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4), width: 0.8),
                              ),
                              child: const Text(
                                '运行中',
                                style: TextStyle(color: Colors.redAccent, fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (showMetaRow) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const SizedBox(width: 21),
                            if (hasProjectTag) ...[
                              Icon(Icons.folder_outlined, size: 10.5, color: isDark ? Colors.white38 : Colors.black45),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  projectTag,
                                  style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : Colors.black45),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            if (hasProjectTag && showTimestamp)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: Text(
                                  '·',
                                  style: TextStyle(fontSize: 10, color: isDark ? Colors.white24 : Colors.black26),
                                ),
                              ),
                            if (showTimestamp)
                              Text(
                                s.updatedAt,
                                style: TextStyle(color: isDark ? Colors.white30 : Colors.black38, fontSize: 10),
                                maxLines: 1,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.isPermanentSidebar)
                  _buildSessionPopupMenuButton(context, s),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSessionPopupMenuButton(BuildContext context, SessionItem s) {
    final canRename = widget.canWrite && widget.onRenameSession != null;
    final canPin = widget.canWrite && widget.onTogglePinSession != null;
    final canArchive = widget.canDelete;
    final canPermDelete = widget.canDelete && widget.onPermanentDeleteSession != null;
    final iconColor = isDark ? Colors.white70 : Colors.black87;

    PopupMenuItem<String> buildItem(
      String value,
      IconData icon,
      String label, {
      bool isDanger = false,
    }) {
      final fg = isDanger ? Colors.redAccent : iconColor;
      return PopupMenuItem<String>(
        value: value,
        height: 38,
        child: Row(
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isDanger ? FontWeight.w600 : FontWeight.normal,
                color: fg,
              ),
            ),
          ],
        ),
      );
    }

    return PopupMenuButton<String>(
      key: ValueKey('session_more_${s.id}'),
      tooltip: '会话操作',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 168),
      color: isDark ? const Color(0xFF1E1E22) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
      ),
      onSelected: (action) => _handleSessionMenuAction(context, s, action),
      itemBuilder: (_) {
        final entries = <PopupMenuEntry<String>>[];
        if (canRename) {
          entries.add(buildItem('rename', Icons.edit_outlined, '重命名'));
        }
        if (canPin) {
          entries.add(
            buildItem(
              'pin',
              s.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
              s.isPinned ? '取消置顶' : '置顶',
            ),
          );
        }
        if (entries.isNotEmpty) {
          entries.add(const PopupMenuDivider(height: 8));
        }
        entries.add(buildItem('copy_title', Icons.content_copy_rounded, '复制标题'));
        entries.add(buildItem('copy_id', Icons.tag_rounded, '复制会话 ID'));
        if (canArchive || canPermDelete) {
          entries.add(const PopupMenuDivider(height: 8));
        }
        if (canArchive) {
          entries.add(buildItem('archive', Icons.archive_outlined, '归档'));
        }
        if (canPermDelete) {
          entries.add(buildItem('delete', Icons.delete_outline_rounded, '删除', isDanger: true));
        }
        return entries;
      },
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
      case 'rename':
        _showRenameSessionDialog(context, s);
        break;
      case 'pin':
        widget.onTogglePinSession?.call(s);
        break;
      case 'copy_title':
        Clipboard.setData(ClipboardData(text: s.title));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已复制会话标题'), duration: Duration(seconds: 1)),
        );
        break;
      case 'copy_id':
        Clipboard.setData(ClipboardData(text: s.id));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已复制会话 ID'), duration: Duration(seconds: 1)),
        );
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
    final canArchive = widget.canDelete;
    final canPermDelete = widget.canDelete && widget.onPermanentDeleteSession != null;
    final iconColor = isDark ? Colors.white70 : Colors.black87;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E1E22) : Colors.white,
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
                if (canRename)
                  ListTile(
                    leading: Icon(Icons.edit_outlined, color: iconColor),
                    title: const Text('重命名'),
                    onTap: () => runAction('rename'),
                  ),
                if (canPin)
                  ListTile(
                    leading: Icon(
                      s.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(s.isPinned ? '取消置顶' : '置顶'),
                    onTap: () => runAction('pin'),
                  ),
                if (canRename || canPin) const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.content_copy_rounded, color: iconColor),
                  title: const Text('复制标题'),
                  onTap: () => runAction('copy_title'),
                ),
                ListTile(
                  leading: Icon(Icons.tag_rounded, color: iconColor),
                  title: const Text('复制会话 ID'),
                  onTap: () => runAction('copy_id'),
                ),
                if (canArchive || canPermDelete) const Divider(height: 1),
                if (canArchive)
                  ListTile(
                    leading: Icon(Icons.archive_outlined, color: iconColor),
                    title: const Text('归档'),
                    onTap: () => runAction('archive'),
                  ),
                if (canPermDelete)
                  ListTile(
                    leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                    title: const Text('删除', style: TextStyle(color: Colors.redAccent)),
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
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF222226) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('归档会话？', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: Text(
            '确定要归档「${s.title}」吗？\n归档后将从会话列表隐藏，可随时在「已归档」中召回。',
            style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('取消', style: TextStyle(color: isDark ? Colors.white60 : Colors.black54)),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onDeleteSession(s.id);
              },
              child: const Text('确认归档'),
            ),
          ],
        );
      },
    );
  }

  void _confirmPermanentDeleteSession(BuildContext context, SessionItem s) {
    final onPermDelete = widget.onPermanentDeleteSession;
    if (onPermDelete == null) return;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF222226) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            '永久删除会话？',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.redAccent),
          ),
          content: Text(
            '确定要彻底删除「${s.title}」吗？\n该操作会永久移除此会话的对话记录与产物且不可恢复。若只想暂时隐藏，请改用「归档」。',
            style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('取消', style: TextStyle(color: isDark ? Colors.white60 : Colors.black54)),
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
              child: const Text('永久删除'),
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
      setState(() => _errorText = '会话标题不能为空');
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
    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF222226) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('重命名会话', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
              hintText: '输入新的会话标题',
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
          child: Text('取消', style: TextStyle(color: isDark ? Colors.white60 : Colors.black54)),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? '保存中...' : '保存'),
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
      label: '项目内有 ${widget.count} 个运行中会话',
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
