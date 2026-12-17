import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../models/models.dart';

class OpenWorkspaceDialog extends StatefulWidget {
  final bool isDark;
  final String nodeName;
  final Future<WorkspaceBrowseData> Function(String path, {bool showHidden}) onBrowse;
  final Future<OpenWorkspaceResult> Function(String path, {String createName}) onOpenWorkspace;

  const OpenWorkspaceDialog({
    super.key,
    required this.isDark,
    required this.nodeName,
    required this.onBrowse,
    required this.onOpenWorkspace,
  });

  static Future<OpenWorkspaceResult?> show(
    BuildContext context, {
    required bool isDark,
    required String nodeName,
    required Future<WorkspaceBrowseData> Function(String path, {bool showHidden}) onBrowse,
    required Future<OpenWorkspaceResult> Function(String path, {String createName}) onOpenWorkspace,
  }) {
    return showDialog<OpenWorkspaceResult>(
      context: context,
      builder: (_) => OpenWorkspaceDialog(
        isDark: isDark,
        nodeName: nodeName,
        onBrowse: onBrowse,
        onOpenWorkspace: onOpenWorkspace,
      ),
    );
  }

  @override
  State<OpenWorkspaceDialog> createState() => _OpenWorkspaceDialogState();
}

class _OpenWorkspaceDialogState extends State<OpenWorkspaceDialog> {
  final TextEditingController _filterController = TextEditingController();
  final TextEditingController _newFolderController = TextEditingController();

  WorkspaceBrowseData? _data;
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  bool _showCreateBar = false;
  bool _showHidden = false;

  @override
  void initState() {
    super.initState();
    _loadPath('');
  }

  @override
  void dispose() {
    _filterController.dispose();
    _newFolderController.dispose();
    super.dispose();
  }

  Future<void> _loadPath(String path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.onBrowse(path, showHidden: _showHidden);
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
        _filterController.clear();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = context.l10n.wsExplorerLoadDirFailed('$e');
      });
    }
  }

  Future<void> _submitOpen(String path, {String createName = ''}) async {
    if (path.trim().isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await widget.onOpenWorkspace(path, createName: createName);
      if (!mounted) return;
      Navigator.pop(context, res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = context.l10n.wsOpenFailed('$e');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    final data = _data;
    final q = _filterController.text.trim().toLowerCase();
    final filteredDirs = (data?.directories ?? const <WorkspaceDirItem>[])
        .where((d) => q.isEmpty || d.name.toLowerCase().contains(q))
        .toList();

    return Dialog(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.create_new_folder_outlined, size: 19, color: primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.wsOpenTitle,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                        if (widget.nodeName.isNotEmpty)
                          Text(
                            context.l10n.wsOpenNodeLabel(widget.nodeName),
                            style: TextStyle(fontSize: 11.5, color: textTertiary),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 19, color: textSecondary),
                    onPressed: _submitting ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (data != null && data.quickPaths.isNotEmpty) ...[
                SizedBox(
                  height: 30,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: data.quickPaths.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final qp = data.quickPaths[idx];
                      final isCur = qp.path.toLowerCase() == data.currentPath.toLowerCase();
                      return InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: _loading || _submitting ? null : () => _loadPath(qp.path),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isCur ? primary.withValues(alpha: 0.16) : cardBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: isCur ? primary.withValues(alpha: 0.55) : border,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              qp.label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: isCur ? FontWeight.w600 : FontWeight.w500,
                                color: isCur ? primary : textSecondary,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    if (data != null && data.parentPath.isNotEmpty) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: _loading || _submitting ? null : () => _loadPath(data.parentPath),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(Icons.arrow_upward_rounded, size: 16, color: primary),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        data?.currentPath ?? context.l10n.wsOpenLoadingDir,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: AppFonts.codeFontFamily,
                          fontFamilyFallback: AppFonts.codeFallbacks,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: _showHidden ? context.l10n.wsOpenHideDotDirs : context.l10n.wsOpenShowDotDirs,
                      child: InkWell(
                        key: const ValueKey('workspace_toggle_hidden_btn'),
                        borderRadius: BorderRadius.circular(6),
                        onTap: _loading || _submitting || data == null
                            ? null
                            : () {
                                setState(() => _showHidden = !_showHidden);
                                _loadPath(data.currentPath);
                              },
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            _showHidden ? Icons.visibility_rounded : Icons.visibility_off_outlined,
                            size: 15,
                            color: _showHidden ? primary : textSecondary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: _loading || _submitting || data == null
                          ? null
                          : () => _loadPath(data.currentPath),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(Icons.refresh_rounded, size: 15, color: textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _filterController,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 12.5, color: textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded, size: 16, color: textTertiary),
                  prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  hintText: context.l10n.wsOpenFilterHint,
                  hintStyle: TextStyle(fontSize: 12, color: textTertiary),
                  filled: true,
                  fillColor: isDark ? AppColors.darkBg : AppColors.lightBg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: border),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.statusRed(isDark).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(fontSize: 12, color: AppColors.statusRed(isDark)),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: Material(
                  color: isDark ? AppColors.darkBg : AppColors.lightBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(color: border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(strokeWidth: 2.2))
                      : filteredDirs.isEmpty
                          ? Center(
                              child: Text(
                                q.isEmpty ? context.l10n.wsOpenNoSubdirs : context.l10n.wsOpenNoMatchSubdirs,
                                style: TextStyle(fontSize: 12.5, color: textTertiary),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              itemCount: filteredDirs.length,
                              separatorBuilder: (_, __) => Divider(height: 1, color: border),
                              itemBuilder: (_, idx) {
                                final dir = filteredDirs[idx];
                                return ListTile(
                                  dense: true,
                                  visualDensity: const VisualDensity(vertical: -2),
                                  leading: Icon(
                                    Icons.folder_rounded,
                                    size: 18,
                                    color: dir.isRegistered
                                        ? AppColors.statusGreen(isDark)
                                        : primary.withValues(alpha: 0.85),
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          dir.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (dir.isRegistered) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: AppColors.statusGreen(isDark).withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            context.l10n.wsOpenAddedBadge,
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: AppColors.statusGreen(isDark),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: _submitting ? null : () => _submitOpen(dir.path),
                                        child: Text(context.l10n.wsOpenSelectDir, style: const TextStyle(fontSize: 11.5)),
                                      ),
                                      Icon(Icons.chevron_right_rounded, size: 16, color: textTertiary),
                                    ],
                                  ),
                                  onTap: _submitting ? null : () => _loadPath(dir.path),
                                );
                              },
                            ),
                ),
              ),
              if (_showCreateBar) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newFolderController,
                        autofocus: true,
                        enabled: !_submitting,
                        style: TextStyle(fontSize: 13, color: textPrimary),
                        onSubmitted: (_) {
                          final name = _newFolderController.text.trim();
                          if (name.isNotEmpty && data != null) {
                            _submitOpen(data.currentPath, createName: name);
                          }
                        },
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: context.l10n.wsOpenNewFolderHint,
                          hintStyle: TextStyle(fontSize: 12, color: textTertiary),
                          filled: true,
                          fillColor: cardBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _submitting || data == null
                          ? null
                          : () {
                              final name = _newFolderController.text.trim();
                              if (name.isEmpty) {
                                setState(() => _error = context.l10n.wsOpenNameRequired);
                                return;
                              }
                              _submitOpen(data.currentPath, createName: name);
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      child: Text(context.l10n.wsOpenCreateAndOpen, style: const TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _submitting || data == null
                        ? null
                        : () => setState(() => _showCreateBar = !_showCreateBar),
                    icon: Icon(
                      _showCreateBar ? Icons.expand_less_rounded : Icons.create_new_folder_outlined,
                      size: 16,
                    ),
                    label: Text(_showCreateBar ? context.l10n.wsOpenCollapseCreate : context.l10n.wsOpenNewFolderBtn, style: const TextStyle(fontSize: 12.5)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    onPressed: _submitting || data == null
                        ? null
                        : () => _submitOpen(data.currentPath),
                    icon: _submitting
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.folder_open_rounded, size: 15),
                    label: Text(context.l10n.wsOpenCurrentDirBtn, style: const TextStyle(fontSize: 12.5)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
