import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/utils/file_utils.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/context_menu_region.dart';
import '../../models/models.dart';

/// IDE-style persistent workspace file explorer for the right workspace panel.
///
/// Adapts automatically to panel width:
/// - When no file preview is open: full-width collapsible directory tree.
/// - When a file preview is open and width >= 620px: side-by-side tree + preview.
/// - When a file preview is open and width < 620px: full-width preview with a
///   compact top bar to switch back to the directory tree while preserving state.
class WorkspaceExplorerPane extends StatefulWidget {
  final String nodeId;
  final List<FileRootItem> roots;
  final String preferredRootId;
  final bool isDark;
  final bool canWrite;
  final Set<String> modifiedFilePaths;
  final String? activePreviewRootId;
  final String? activePreviewPath;
  final Widget? previewWidget;
  final VoidCallback? onClosePreview;
  final Future<List<FileRootItem>> Function() onRefreshRoots;
  final Future<FileTreeData> Function(String rootId, String subPath) onBrowse;
  final Future<void> Function(String rootId, FileItem item) onOpenFile;
  final Future<void> Function(String rootId, FileItem item) onDownloadFile;
  final Future<void> Function(String rootId, FileItem item)? onTransferFile;
  final ValueChanged<String> onInsertReference;
  final VoidCallback? onOpenNewProject;

  const WorkspaceExplorerPane({
    super.key,
    required this.nodeId,
    required this.roots,
    required this.preferredRootId,
    required this.isDark,
    required this.canWrite,
    this.modifiedFilePaths = const {},
    this.activePreviewRootId,
    this.activePreviewPath,
    this.previewWidget,
    this.onClosePreview,
    required this.onRefreshRoots,
    required this.onBrowse,
    required this.onOpenFile,
    required this.onDownloadFile,
    this.onTransferFile,
    required this.onInsertReference,
    this.onOpenNewProject,
  });

  @override
  State<WorkspaceExplorerPane> createState() => _WorkspaceExplorerPaneState();
}

class _WorkspaceExplorerPaneState extends State<WorkspaceExplorerPane> {
  final TextEditingController _filterController = TextEditingController();
  String _activeRootId = '';
  final Map<String, List<FileItem>> _dirCache = {};
  final Set<String> _expandedDirs = {};
  final Set<String> _loadingDirs = {};
  String? _rootError;
  bool _loadingRoots = false;
  bool _showTreeOnNarrow = false;
  bool _showTreeOnWide = false;

  @override
  void initState() {
    super.initState();
    _syncInitialRoot();
  }

  @override
  void didUpdateWidget(covariant WorkspaceExplorerPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nodeId != widget.nodeId) {
      _dirCache.clear();
      _expandedDirs.clear();
      _loadingDirs.clear();
      _rootError = null;
      _activeRootId = '';
      _showTreeOnNarrow = false;
      _syncInitialRoot();
      return;
    }
    if (oldWidget.activePreviewPath != widget.activePreviewPath &&
        widget.activePreviewPath != null) {
      _showTreeOnNarrow = false;
    }
    if (oldWidget.preferredRootId != widget.preferredRootId &&
        widget.preferredRootId.isNotEmpty &&
        widget.roots.any((r) => r.id == widget.preferredRootId)) {
      _selectRoot(widget.preferredRootId);
    } else if (_activeRootId.isEmpty && widget.roots.isNotEmpty) {
      _syncInitialRoot();
    }
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  void _syncInitialRoot() {
    if (widget.nodeId.isEmpty) return;
    if (widget.roots.isEmpty) {
      unawaited(_ensureRootsAndLoad());
      return;
    }
    final nextId = widget.roots.any((r) => r.id == widget.preferredRootId)
        ? widget.preferredRootId
        : widget.roots.first.id;
    _activeRootId = nextId;
    unawaited(_loadDir(nextId, ''));
  }

  Future<void> _ensureRootsAndLoad() async {
    if (_loadingRoots) return;
    setState(() {
      _loadingRoots = true;
      _rootError = null;
    });
    try {
      final fetched = await widget.onRefreshRoots();
      if (!mounted) return;
      setState(() => _loadingRoots = false);
      if (fetched.isNotEmpty) {
        final target = fetched.any((r) => r.id == widget.preferredRootId)
            ? widget.preferredRootId
            : fetched.first.id;
        _selectRoot(target);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRoots = false;
        _rootError = context.l10n.wsExplorerLoadRootFailed('$e');
      });
    }
  }

  String _cacheKey(String rootId, String subPath) => '$rootId::$subPath';

  void _selectRoot(String rootId) {
    if (_activeRootId == rootId && _dirCache.containsKey(_cacheKey(rootId, ''))) {
      return;
    }
    setState(() {
      _activeRootId = rootId;
      _rootError = null;
    });
    unawaited(_loadDir(rootId, ''));
  }

  Future<void> _loadDir(String rootId, String subPath, {bool force = false}) async {
    final key = _cacheKey(rootId, subPath);
    if (!force && _dirCache.containsKey(key)) return;
    if (_loadingDirs.contains(key)) return;
    setState(() {
      _loadingDirs.add(key);
      if (subPath.isEmpty) _rootError = null;
    });
    try {
      final data = await widget.onBrowse(rootId, subPath);
      if (!mounted) return;
      final sorted = List<FileItem>.from(data.items)
        ..sort((a, b) {
          if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      setState(() {
        _dirCache[key] = sorted;
        _loadingDirs.remove(key);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDirs.remove(key);
        if (subPath.isEmpty) _rootError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDirs.remove(key);
        if (subPath.isEmpty) _rootError = context.l10n.wsExplorerLoadDirFailed('$e');
      });
    }
  }

  Future<void> _refreshCurrentRoot() async {
    if (_activeRootId.isEmpty) {
      await _ensureRootsAndLoad();
      return;
    }
    final prefix = '$_activeRootId::';
    final expandedToReload = _expandedDirs
        .where((k) => k.startsWith(prefix))
        .map((k) => k.substring(prefix.length))
        .toList();
    setState(() {
      _dirCache.removeWhere((k, _) => k.startsWith(prefix));
    });
    await _loadDir(_activeRootId, '', force: true);
    for (final sub in expandedToReload) {
      unawaited(_loadDir(_activeRootId, sub, force: true));
    }
  }

  void _collapseAll() {
    setState(() {
      _expandedDirs.removeWhere((k) => k.startsWith('$_activeRootId::'));
    });
  }

  void _toggleFolder(FileItem folder) {
    final key = _cacheKey(_activeRootId, folder.path);
    if (_expandedDirs.contains(key)) {
      setState(() => _expandedDirs.remove(key));
    } else {
      setState(() => _expandedDirs.add(key));
      unawaited(_loadDir(_activeRootId, folder.path));
    }
  }

  bool _isModified(String relPath) {
    if (widget.modifiedFilePaths.isEmpty) return false;
    final norm = relPath.replaceAll('\\', '/').toLowerCase();
    for (final p in widget.modifiedFilePaths) {
      final np = p.replaceAll('\\', '/').toLowerCase();
      if (np == norm || np.endsWith('/$norm')) return true;
    }
    return false;
  }

  List<_TreeDisplayRow> _buildFlattenedRows() {
    final rootItems = _dirCache[_cacheKey(_activeRootId, '')] ?? const <FileItem>[];
    final query = _filterController.text.trim().toLowerCase();
    final rows = <_TreeDisplayRow>[];

    void walk(List<FileItem> items, int depth) {
      for (final item in items) {
        final key = _cacheKey(_activeRootId, item.path);
        final isExpanded = _expandedDirs.contains(key);
        final isLoading = _loadingDirs.contains(key);

        if (query.isEmpty) {
          rows.add(_TreeDisplayRow(
            item: item,
            depth: depth,
            isExpanded: isExpanded,
            isLoading: isLoading,
            showFullPath: false,
          ));
          if (item.isDir && isExpanded) {
            final children = _dirCache[key];
            if (children != null) {
              walk(children, depth + 1);
            }
          }
        } else {
          if (item.isDir) {
            final children = _dirCache[key];
            if (children != null) {
              walk(children, depth + 1);
            }
          } else if (item.path.toLowerCase().contains(query) ||
              item.name.toLowerCase().contains(query)) {
            rows.add(_TreeDisplayRow(
              item: item,
              depth: 0,
              isExpanded: false,
              isLoading: false,
              showFullPath: true,
            ));
          }
        }
      }
    }

    walk(rootItems, 0);
    return rows;
  }

  Future<void> _openFileContextMenu(
    BuildContext context,
    Offset globalPos,
    FileItem item,
  ) async {
    final action = await showAppContextMenu<String>(
      context: context,
      globalPosition: globalPos,
      isDark: widget.isDark,
      items: [
        buildAppContextMenuItem<String>(
          value: 'open',
          icon: Icons.visibility_outlined,
          label: context.l10n.wsExplorerOpenPreview,
          isDark: widget.isDark,
        ),
        buildAppContextMenuItem<String>(
          value: 'ref',
          icon: Icons.alternate_email_rounded,
          label: context.l10n.wsExplorerQuotePath,
          isDark: widget.isDark,
        ),
        buildAppContextMenuItem<String>(
          value: 'copy',
          icon: Icons.copy_rounded,
          label: context.l10n.wsExplorerCopyRelPath,
          isDark: widget.isDark,
        ),
        buildAppContextMenuItem<String>(
          value: 'download',
          icon: Icons.download_rounded,
          label: context.l10n.wsExplorerDownloadLocal,
          isDark: widget.isDark,
        ),
        if (widget.onTransferFile != null)
          buildAppContextMenuItem<String>(
            value: 'transfer',
            icon: Icons.swap_horiz_rounded,
            label: context.l10n.wsExplorerSendToNode,
            isDark: widget.isDark,
          ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'open':
        unawaited(widget.onOpenFile(_activeRootId, item));
        break;
      case 'ref':
        widget.onInsertReference('@file:${item.path} ');
        HapticFeedback.lightImpact();
        AppTopToast.show(context, context.l10n.wsExplorerQuotedToast(item.path));
        break;
      case 'copy':
        await Clipboard.setData(ClipboardData(text: item.path));
        if (mounted) AppTopToast.show(context, context.l10n.wsExplorerCopiedPathToast(item.path));
        break;
      case 'download':
        unawaited(widget.onDownloadFile(_activeRootId, item));
        break;
      case 'transfer':
        if (widget.onTransferFile != null) {
          unawaited(widget.onTransferFile!(_activeRootId, item));
        }
        break;
    }
  }

  Widget _buildExplorerColumn(BuildContext context, {bool compact = false}) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    final rootKey = _cacheKey(_activeRootId, '');
    final isLoadingRootDir = _loadingRoots || _loadingDirs.contains(rootKey);
    final rows = _buildFlattenedRows();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: border, width: 0.8)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: widget.roots.isEmpty
                        ? Text(
                            context.l10n.wsExplorerTitle,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: textSecondary,
                            ),
                          )
                        : Container(
                            height: 28,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: border),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: widget.roots.any((r) => r.id == _activeRootId)
                                    ? _activeRootId
                                    : widget.roots.first.id,
                                isExpanded: true,
                                isDense: true,
                                dropdownColor: isDark ? AppColors.darkCard : Colors.white,
                                icon: Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: textTertiary,
                                ),
                                items: widget.roots
                                    .map(
                                      (r) => DropdownMenuItem<String>(
                                        value: r.id,
                                        child: Text(
                                          r.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: textPrimary,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) _selectRoot(val);
                                },
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 4),
                  if (widget.canWrite && widget.onOpenNewProject != null)
                    _miniIconBtn(
                      icon: Icons.create_new_folder_outlined,
                      tooltip: context.l10n.sidebarOpenWorkspaceTooltip,
                      color: primary,
                      onTap: widget.onOpenNewProject!,
                    ),
                  _miniIconBtn(
                    icon: Icons.refresh_rounded,
                    tooltip: context.l10n.wsExplorerRefreshTree,
                    color: textSecondary,
                    onTap: () => unawaited(_refreshCurrentRoot()),
                  ),
                  _miniIconBtn(
                    icon: Icons.unfold_less_rounded,
                    tooltip: context.l10n.wsExplorerCollapseAll,
                    color: textSecondary,
                    onTap: _collapseAll,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 30,
                child: TextField(
                  controller: _filterController,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontSize: 12, color: textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded, size: 14, color: textTertiary),
                    prefixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    suffixIcon: _filterController.text.isNotEmpty
                        ? InkWell(
                            onTap: () {
                              _filterController.clear();
                              setState(() {});
                            },
                            child: Icon(Icons.close_rounded, size: 13, color: textTertiary),
                          )
                        : null,
                    suffixIconConstraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                    hintText: context.l10n.wsExplorerFilterHint,
                    hintStyle: TextStyle(fontSize: 11.5, color: textTertiary),
                    filled: true,
                    fillColor: isDark ? AppColors.darkBg : AppColors.lightBg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(7),
                      borderSide: BorderSide(color: border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(7),
                      borderSide: BorderSide(color: border),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: widget.nodeId.isEmpty
              ? Center(
                  child: Text(
                    context.l10n.wsExplorerConnectFirst,
                    style: TextStyle(fontSize: 12.5, color: textTertiary),
                  ),
                )
              : isLoadingRootDir && rows.isEmpty
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : _rootError != null && rows.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _rootError!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.statusRed(isDark),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () => unawaited(_refreshCurrentRoot()),
                                  child: Text(context.l10n.commonRetry),
                                ),
                              ],
                            ),
                          ),
                        )
                      : rows.isEmpty
                          ? Center(
                              child: Text(
                                _filterController.text.trim().isNotEmpty
                                    ? context.l10n.wsExplorerNoFilterMatch
                                    : context.l10n.wsExplorerEmpty,
                                style: TextStyle(fontSize: 12, color: textTertiary),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                              itemCount: rows.length,
                              itemBuilder: (ctx, idx) {
                                final row = rows[idx];
                                final item = row.item;
                                final isSelected = !item.isDir &&
                                    widget.activePreviewRootId == _activeRootId &&
                                    widget.activePreviewPath == item.path;
                                final modified = !item.isDir && _isModified(item.path);

                                final tile = InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () {
                                    if (item.isDir) {
                                      _toggleFolder(item);
                                    } else {
                                      setState(() => _showTreeOnNarrow = false);
                                      unawaited(widget.onOpenFile(_activeRootId, item));
                                    }
                                  },
                                  child: Container(
                                    height: 28,
                                    padding: EdgeInsets.only(
                                      left: 6.0 + row.depth * (compact ? 11.0 : 14.0),
                                      right: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 16,
                                          child: item.isDir
                                              ? (row.isLoading
                                                  ? const SizedBox(
                                                      width: 10,
                                                      height: 10,
                                                      child: CircularProgressIndicator(strokeWidth: 1.5),
                                                    )
                                                  : Icon(
                                                      row.isExpanded
                                                          ? Icons.keyboard_arrow_down_rounded
                                                          : Icons.keyboard_arrow_right_rounded,
                                                      size: 15,
                                                      color: textTertiary,
                                                    ))
                                              : const SizedBox.shrink(),
                                        ),
                                        Icon(
                                          item.isDir
                                              ? (row.isExpanded
                                                  ? Icons.folder_open_rounded
                                                  : Icons.folder_rounded)
                                              : FileUtils.getFileIconData(item.name, false),
                                          size: 15,
                                          color: item.isDir
                                              ? primary.withValues(alpha: 0.85)
                                              : FileUtils.getFileIconColor(
                                                  item.name,
                                                  false,
                                                  ctx,
                                                ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            row.showFullPath ? item.path : item.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: item.isDir || isSelected
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                              color: isSelected
                                                  ? primary
                                                  : (item.isDir ? textPrimary : textSecondary),
                                            ),
                                          ),
                                        ),
                                        if (modified) ...[
                                          const SizedBox(width: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 0.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.statusAmber(isDark)
                                                  .withValues(alpha: 0.16),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              'M',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontFamily: AppFonts.codeFontFamily,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.statusAmber(isDark),
                                              ),
                                            ),
                                          ),
                                        ],
                                        if (!item.isDir && !compact) ...[
                                          const SizedBox(width: 2),
                                          Tooltip(
                                            message: context.l10n.wsViewerQuotePathTooltip,
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(4),
                                              onTap: () {
                                                widget.onInsertReference('@file:${item.path} ');
                                                HapticFeedback.lightImpact();
                                                AppTopToast.show(ctx, ctx.l10n.wsExplorerQuotedToast(item.path));
                                              },
                                              child: Padding(
                                                padding: const EdgeInsets.all(3),
                                                child: Icon(
                                                  Icons.alternate_email_rounded,
                                                  size: 13.5,
                                                  color: textTertiary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );

                                if (item.isDir) return tile;
                                return AppContextMenuRegion(
                                  onOpenMenu: (pos) => _openFileContextMenu(ctx, pos, item),
                                  child: tile,
                                );
                              },
                            ),
        ),
      ],
    );
  }

  Widget _miniIconBtn({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: SizedBox(
          width: 26,
          height: 26,
          child: Icon(icon, size: 15, color: color),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPreview = widget.previewWidget != null;
    final border = widget.isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final primary = Theme.of(context).colorScheme.primary;
    final textSecondary =
        widget.isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final canSideBySide = constraints.maxWidth >= 620.0;

        if (!hasPreview) {
          return _buildExplorerColumn(ctx);
        }

        // Narrow right panel (< 620px): switch between tree and preview while
        // keeping tree state alive.
        if (!canSideBySide && _showTreeOnNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: widget.isDark ? 0.12 : 0.08),
                  border: Border(bottom: BorderSide(color: border, width: 0.8)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.wsExplorerPreviewing(widget.activePreviewPath ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: textSecondary),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => setState(() => _showTreeOnNarrow = false),
                      icon: const Icon(Icons.article_outlined, size: 13),
                      label: Text(context.l10n.wsExplorerBackToPreview, style: const TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ),
              ),
              Expanded(child: _buildExplorerColumn(ctx)),
            ],
          );
        }

        final treeExpanded = canSideBySide ? _showTreeOnWide : _showTreeOnNarrow;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: border, width: 0.8)),
              ),
              child: Row(
                children: [
                  InkWell(
                    key: const ValueKey('workspace_tree_toggle_btn'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() {
                      if (canSideBySide) {
                        _showTreeOnWide = !_showTreeOnWide;
                      } else {
                        _showTreeOnNarrow = true;
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            treeExpanded
                                ? Icons.keyboard_double_arrow_left_rounded
                                : Icons.account_tree_outlined,
                            size: 14,
                            color: primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            treeExpanded ? context.l10n.wsExplorerCollapseTree : context.l10n.wsExplorerShowTree,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.activePreviewPath ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontFamily: AppFonts.codeFontFamily,
                        fontFamilyFallback: AppFonts.codeFallbacks,
                        color: textSecondary,
                      ),
                    ),
                  ),
                  if (widget.onClosePreview != null)
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: widget.onClosePreview,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(Icons.close_rounded, size: 15, color: textSecondary),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: canSideBySide && _showTreeOnWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 228,
                          child: _buildExplorerColumn(ctx, compact: true),
                        ),
                        VerticalDivider(width: 1, thickness: 0.8, color: border),
                        Expanded(child: widget.previewWidget!),
                      ],
                    )
                  : widget.previewWidget!,
            ),
          ],
        );
      },
    );
  }
}

class _TreeDisplayRow {
  final FileItem item;
  final int depth;
  final bool isExpanded;
  final bool isLoading;
  final bool showFullPath;

  const _TreeDisplayRow({
    required this.item,
    required this.depth,
    required this.isExpanded,
    required this.isLoading,
    required this.showFullPath,
  });
}
