import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/utils/file_utils.dart';
import '../../core/widgets/selection_quote_area.dart';
import '../../models/models.dart';
import '../../core/theme/surface_tokens.dart';

class ChangeReviewSheet extends StatefulWidget {
  final SessionChangesData? initialSessionChanges;
  final String? initialFilePath;
  final int? initialStepIndex;
  final int? initialTurnId;
  final int initialTabIndex;
  final String initialScope;
  final String? preferredRootId;
  final bool canWrite;
  final bool isEmbedded;
  final List<ReviewCommentItem> initialComments;
  final ValueChanged<List<ReviewCommentItem>>? onCommentsChanged;
  final Future<SessionChangesData> Function()? onLoadSessionChanges;
  final Future<SessionChangesData> Function({String scope, int? stepIndex, int? turnId})? onLoadSessionChangesScoped;
  final Future<List<GitRepoItem>> Function()? onLoadGitRepos;
  final Future<GitDiffData> Function(String rootId, String subPath, String scope)? onLoadGitDiff;
  final ValueChanged<String> onFillPrompt;
  final Future<String?> Function(String prompt) onSendPrompt;
  final QuoteDraftCallback? onAddQuote;

  const ChangeReviewSheet({
    super.key,
    this.initialSessionChanges,
    this.initialFilePath,
    this.initialStepIndex,
    this.initialTurnId,
    this.initialTabIndex = 0,
    this.initialScope = 'all',
    this.preferredRootId,
    this.canWrite = true,
    this.isEmbedded = false,
    this.initialComments = const [],
    this.onCommentsChanged,
    this.onLoadSessionChanges,
    this.onLoadSessionChangesScoped,
    this.onLoadGitRepos,
    this.onLoadGitDiff,
    required this.onFillPrompt,
    required this.onSendPrompt,
    this.onAddQuote,
  });

  static List<({String title, int added, int removed, String body})>
      splitGitDiffSections(String diffText) {
    if (diffText.trim().isEmpty) return const [];
    final lines = diffText.split('\n');
    final sections = <({String title, int added, int removed, String body})>[];
    var currentTitle = 'Diff';
    var added = 0;
    var removed = 0;
    var inHunk = false;
    final buf = <String>[];

    void flush() {
      if (buf.isEmpty) return;
      sections.add((
        title: currentTitle,
        added: added,
        removed: removed,
        body: buf.join('\n'),
      ));
      buf.clear();
      added = 0;
      removed = 0;
      inHunk = false;
    }

    for (final line in lines) {
      if (line.startsWith('diff --git ')) {
        flush();
        final m = RegExp(r'^diff --git a/.+? b/(.+)$').firstMatch(line);
        currentTitle = m != null ? m.group(1)!.trim() : line.substring(11).trim();
      } else if (line.startsWith('@@ ')) {
        inHunk = true;
      } else if (inHunk && line.startsWith('+')) {
        added++;
      } else if (inHunk && line.startsWith('-')) {
        removed++;
      }
      buf.add(line);
    }
    flush();
    return sections;
  }

  static void show(
    BuildContext context, {
    SessionChangesData? initialSessionChanges,
    String? initialFilePath,
    int? initialStepIndex,
    int? initialTurnId,
    int initialTabIndex = 0,
    String initialScope = 'all',
    String? preferredRootId,
    bool canWrite = true,
    List<ReviewCommentItem> initialComments = const [],
    ValueChanged<List<ReviewCommentItem>>? onCommentsChanged,
    Future<SessionChangesData> Function()? onLoadSessionChanges,
    Future<SessionChangesData> Function({String scope, int? stepIndex, int? turnId})? onLoadSessionChangesScoped,
    Future<List<GitRepoItem>> Function()? onLoadGitRepos,
    Future<GitDiffData> Function(String rootId, String subPath, String scope)? onLoadGitDiff,
    required ValueChanged<String> onFillPrompt,
    required Future<String?> Function(String prompt) onSendPrompt,
    QuoteDraftCallback? onAddQuote,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 1080.0),
      backgroundColor: context.surfaces.canvasBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => ChangeReviewSheet(
        initialSessionChanges: initialSessionChanges,
        initialFilePath: initialFilePath,
        initialStepIndex: initialStepIndex,
        initialTurnId: initialTurnId,
        initialTabIndex: initialTabIndex,
        initialScope: initialScope,
        preferredRootId: preferredRootId,
        canWrite: canWrite,
        initialComments: initialComments,
        onCommentsChanged: onCommentsChanged,
        onLoadSessionChanges: onLoadSessionChanges,
        onLoadSessionChangesScoped: onLoadSessionChangesScoped,
        onLoadGitRepos: onLoadGitRepos,
        onLoadGitDiff: onLoadGitDiff,
        onFillPrompt: onFillPrompt,
        onSendPrompt: onSendPrompt,
        onAddQuote: onAddQuote,
      ),
    );
  }

  @override
  State<ChangeReviewSheet> createState() => _ChangeReviewSheetState();
}

class _ChangeReviewSheetState extends State<ChangeReviewSheet> {
  late int _tabIndex;

  // Session changes state
  late String _activeScope;
  SessionChangesData _sessionChanges = const SessionChangesData();
  bool _loadingSession = false;
  String? _sessionError;
  String? _selectedFilePath;
  bool _inlineWordMode = true;
  bool _wrapDiffLines = true;

  // Git state
  List<GitRepoItem> _gitRepos = const [];
  GitRepoItem? _selectedRepo;
  GitDiffData? _gitDiff;
  String _gitScope = 'uncommitted';
  bool _loadingGitRepos = false;
  bool _loadingGitDiff = false;
  String? _gitError;
  bool _gitLoadedOnce = false;
  final Set<int> _expandedGitFileIndices = {0};
  final Set<String> _expandedFullDiffKeys = {};
  static const int _maxCollapsedDiffLines = 300;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex;
    _activeScope = widget.initialScope;
    _sessionChanges = widget.initialSessionChanges ?? const SessionChangesData();
    var matched = _matchFilePath(_sessionChanges.files, widget.initialFilePath);
    if (matched == null && widget.isEmbedded && _sessionChanges.files.length == 1) {
      matched = _sessionChanges.files.first.filePath;
    }
    _selectedFilePath = matched;
    if (_selectedFilePath != null) {
      _inlineWordMode = _defaultInlineMode(_selectedFilePath!);
    }
    if (widget.onLoadSessionChangesScoped != null || widget.onLoadSessionChanges != null) {
      unawaited(_loadSessionChanges());
    }
    if (_tabIndex == 1 && widget.onLoadGitRepos != null) {
      unawaited(_loadGitRepos());
    }
  }

  @override
  void didUpdateWidget(covariant ChangeReviewSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    final triggerChanged = oldWidget.initialFilePath != widget.initialFilePath ||
        oldWidget.initialStepIndex != widget.initialStepIndex ||
        oldWidget.initialTurnId != widget.initialTurnId ||
        oldWidget.initialScope != widget.initialScope ||
        oldWidget.initialTabIndex != widget.initialTabIndex;

    if (triggerChanged) {
      _tabIndex = widget.initialTabIndex;
      _activeScope = widget.initialScope;
      if (widget.initialSessionChanges != null) {
        _sessionChanges = widget.initialSessionChanges!;
      }
      var matched = _matchFilePath(_sessionChanges.files, widget.initialFilePath);
      if (matched == null && widget.isEmbedded && _sessionChanges.files.length == 1) {
        matched = _sessionChanges.files.first.filePath;
      }
      _selectedFilePath = matched;
      if (matched != null) {
        _inlineWordMode = _defaultInlineMode(matched);
      }
      if (widget.onLoadSessionChangesScoped != null || widget.onLoadSessionChanges != null) {
        unawaited(_loadSessionChanges());
      }
      if (_tabIndex == 1 && !_gitLoadedOnce && widget.onLoadGitRepos != null) {
        unawaited(_loadGitRepos());
      }
    }
  }

  static String _normPath(String p) => p.trim().replaceAll('\\', '/').toLowerCase();

  String? _matchFilePath(List<SessionFileChange> files, String? target) {
    if (target == null || target.trim().isEmpty || files.isEmpty) return null;
    final normTarget = _normPath(target);
    for (final f in files) {
      if (_normPath(f.filePath) == normTarget) return f.filePath;
    }
    final targetName = normTarget.split('/').last;
    for (final f in files) {
      if (_normPath(f.fileName) == targetName) return f.filePath;
    }
    return null;
  }

  bool _defaultInlineMode(String filePath) {
    final lower = filePath.toLowerCase();
    const proseExts = {'.md', '.txt', '.tex', '.rst', '.org', '.csv', '.markdown'};
    return proseExts.any(lower.endsWith) || !lower.split('/').last.contains('.');
  }

  int _sessionLoadSeq = 0;
  int _gitDiffLoadSeq = 0;

  Future<void> _loadSessionChanges() async {
    final scopedLoader = widget.onLoadSessionChangesScoped;
    final legacyLoader = widget.onLoadSessionChanges;
    if (scopedLoader == null && legacyLoader == null) return;
    final seq = ++_sessionLoadSeq;
    setState(() {
      _loadingSession = true;
      _sessionError = null;
    });
    try {
      final SessionChangesData data;
      if (scopedLoader != null) {
        if (_activeScope == 'step' && widget.initialStepIndex != null) {
          data = await scopedLoader(scope: 'all', stepIndex: widget.initialStepIndex);
        } else if (_activeScope == 'turn' && widget.initialTurnId != null) {
          data = await scopedLoader(scope: 'all', turnId: widget.initialTurnId);
        } else if (_activeScope == 'latest_turn') {
          data = await scopedLoader(scope: 'latest_turn');
        } else {
          data = await scopedLoader(scope: 'all');
        }
      } else {
        data = await legacyLoader!();
      }
      if (!mounted || seq != _sessionLoadSeq) return;
      var matched = _matchFilePath(data.files, _selectedFilePath ?? widget.initialFilePath);
      if (matched == null && widget.isEmbedded && data.files.length == 1) {
        matched = data.files.first.filePath;
      }
      setState(() {
        _sessionChanges = data;
        _selectedFilePath = matched;
        if (matched != null) {
          _inlineWordMode = _defaultInlineMode(matched);
        }
        _loadingSession = false;
      });
    } catch (e) {
      if (!mounted || seq != _sessionLoadSeq) return;
      setState(() {
        _loadingSession = false;
        _sessionError = context.l10n.wsReviewLoadSessionFailed('$e');
      });
    }
  }

  void _switchSessionScope(String nextScope) {
    if (_activeScope == nextScope) return;
    setState(() {
      _activeScope = nextScope;
    });
    unawaited(_loadSessionChanges());
  }

  Future<void> _loadGitRepos() async {
    final loader = widget.onLoadGitRepos;
    if (loader == null) return;
    _gitLoadedOnce = true;
    setState(() {
      _loadingGitRepos = true;
      _gitError = null;
    });
    try {
      final repos = await loader();
      if (!mounted) return;
      GitRepoItem? initialRepo;
      if (repos.isNotEmpty) {
        if (widget.preferredRootId != null && widget.preferredRootId!.isNotEmpty) {
          for (final r in repos) {
            if (r.rootId == widget.preferredRootId) {
              initialRepo = r;
              break;
            }
          }
        }
        initialRepo ??= repos.firstWhere((r) => r.changeCount > 0, orElse: () => repos.first);
      }
      setState(() {
        _gitRepos = repos;
        _selectedRepo = initialRepo;
        _loadingGitRepos = false;
      });
      if (initialRepo != null) {
        await _loadGitDiff(initialRepo, _gitScope);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingGitRepos = false;
        _gitError = context.l10n.wsReviewScanGitFailed('$e');
      });
    }
  }

  Future<void> _loadGitDiff(GitRepoItem repo, String scope) async {
    final loader = widget.onLoadGitDiff;
    if (loader == null) return;
    final seq = ++_gitDiffLoadSeq;
    setState(() {
      _selectedRepo = repo;
      _gitScope = scope;
      _loadingGitDiff = true;
      _gitError = null;
      _expandedGitFileIndices
        ..clear()
        ..add(0);
      _expandedFullDiffKeys.clear();
    });
    try {
      final data = await loader(repo.rootId, repo.subPath, scope);
      if (!mounted || seq != _gitDiffLoadSeq) return;
      setState(() {
        _gitDiff = data;
        _loadingGitDiff = false;
      });
    } catch (e) {
      if (!mounted || seq != _gitDiffLoadSeq) return;
      if (!mounted) return;
      setState(() {
        _loadingGitDiff = false;
        _gitError = context.l10n.wsReviewLoadGitFailed('$e');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final borderColor = context.surfaces.hairline;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.isEmbedded) ...[
          Row(
            children: [
              Icon(Icons.rate_review_outlined, color: primary, size: 20),
              const SizedBox(width: 8),
              Text(
                context.l10n.wsReviewTitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: context.surfaces.textPrimary,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            _buildTabButton(0, context.l10n.wsReviewSessionTab(_sessionChanges.totalFiles), isDark, primary),
            const SizedBox(width: 8),
            _buildTabButton(1, context.l10n.wsReviewGitTab, isDark, primary),
          ],
        ),
        const SizedBox(height: 10),
        Divider(height: 1, color: borderColor),
        const SizedBox(height: 10),
        Expanded(
          child: _tabIndex == 0
              ? _buildSessionTab(isDark, primary, borderColor)
              : _buildGitTab(isDark, primary, borderColor),
        ),
      ],
    );

    if (widget.isEmbedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: body,
      );
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: body,
    );
  }

  Widget _buildTabButton(int idx, String label, bool isDark, Color primary) {
    final selected = _tabIndex == idx;
    return InkWell(
      onTap: () {
        setState(() => _tabIndex = idx);
        if (idx == 1 && !_gitLoadedOnce && widget.onLoadGitRepos != null) {
          unawaited(_loadGitRepos());
        }
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? primary.withValues(alpha: isDark ? 0.2 : 0.12)
              : (isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? primary : (isDark ? Colors.white12 : Colors.black12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected ? primary : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildScopeChip({
    required String label,
    required String scopeValue,
    required bool isDark,
    required Color primary,
    required Color borderColor,
  }) {
    final selected = _activeScope == scopeValue;
    return InkWell(
      onTap: () => _switchSessionScope(scopeValue),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? primary.withValues(alpha: 0.16)
              : (isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5)),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? primary : borderColor),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildScopeSelectorRow(bool isDark, Color primary, Color borderColor) {
    final hasLoader = widget.onLoadSessionChangesScoped != null || widget.onLoadSessionChanges != null;
    final hasStep = widget.initialStepIndex != null;
    final hasTurn = widget.initialTurnId != null;
    if (!hasLoader && !hasStep && !hasTurn && widget.initialScope == 'all') {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.l10n.wsReviewScopeLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.surfaces.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (hasStep) ...[
                    _buildScopeChip(
                      label: context.l10n.wsReviewScopeStep(widget.initialStepIndex!),
                      scopeValue: 'step',
                      isDark: isDark,
                      primary: primary,
                      borderColor: borderColor,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (hasTurn) ...[
                    _buildScopeChip(
                      label: context.l10n.wsReviewScopeTurn,
                      scopeValue: 'turn',
                      isDark: isDark,
                      primary: primary,
                      borderColor: borderColor,
                    ),
                    const SizedBox(width: 6),
                  ],
                  _buildScopeChip(
                    label: context.l10n.wsReviewScopeLatest,
                    scopeValue: 'latest_turn',
                    isDark: isDark,
                    primary: primary,
                    borderColor: borderColor,
                  ),
                  const SizedBox(width: 6),
                  _buildScopeChip(
                    label: context.l10n.wsReviewScopeAll,
                    scopeValue: 'all',
                    isDark: isDark,
                    primary: primary,
                    borderColor: borderColor,
                  ),
                ],
              ),
            ),
          ),
          if (hasLoader)
            IconButton(
              tooltip: context.l10n.wsReviewRefreshTooltip,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              icon: _loadingSession
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded, size: 17),
              onPressed: _loadingSession ? null : _loadSessionChanges,
            ),
        ],
      ),
    );
  }

  Widget _buildSessionTab(bool isDark, Color primary, Color borderColor) {
    final scopeBar = _buildScopeSelectorRow(isDark, primary, borderColor);
    if (_loadingSession && _sessionChanges.files.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          scopeBar,
          const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      );
    }
    if (_sessionError != null && _sessionChanges.files.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          scopeBar,
          Expanded(
            child: Center(
              child: Text(_sessionError!, style: TextStyle(color: AppColors.statusRed(isDark), fontSize: 13)),
            ),
          ),
        ],
      );
    }
    if (_sessionChanges.files.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          scopeBar,
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.fact_check_outlined, size: 46, color: isDark ? Colors.white24 : Colors.black26),
                  const SizedBox(height: 10),
                  Text(
                    context.l10n.wsReviewEmptyScope,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : Colors.black87),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.wsReviewEmptyScopeHint,
                    style: TextStyle(fontSize: 12, color: context.surfaces.textTertiary),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    SessionFileChange? selectedFile;
    if (_selectedFilePath != null) {
      for (final f in _sessionChanges.files) {
        if (_normPath(f.filePath) == _normPath(_selectedFilePath!)) {
          selectedFile = f;
          break;
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        scopeBar,
        Expanded(
          child: selectedFile == null
              ? _buildSessionFileList(isDark, primary, borderColor)
              : _buildSessionFileDetail(selectedFile, isDark, primary, borderColor),
        ),
      ],
    );
  }

  Widget _buildSessionFileList(bool isDark, Color primary, Color borderColor) {
    final files = _sessionChanges.files;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Text(
                context.l10n.wsReviewTotalFiles(files.length),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: isDark ? Colors.white70 : Colors.black87),
              ),
              const SizedBox(width: 8),
              Text(
                '+${_sessionChanges.totalAdded}',
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: Color(0xFF4ADE80)),
              ),
              const SizedBox(width: 4),
              Text(
                '-${_sessionChanges.totalRemoved}',
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: Color(0xFFF87171)),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: files.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (ctx, idx) {
              final f = files[idx];
              return InkWell(
                onTap: () {
                  setState(() {
                    _selectedFilePath = f.filePath;
                    _inlineWordMode = _defaultInlineMode(f.filePath);
                  });
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF18181B) : const Color(0xFFF8F8F9),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        FileUtils.getFileIconData(f.fileName, false),
                        size: 18,
                        color: FileUtils.getFileIconColor(f.fileName, false, context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    f.fileName,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? Colors.white : Colors.black87,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  context.l10n.wsReviewEditCount(f.editCount),
                                  style: TextStyle(fontSize: 10.5, color: context.surfaces.textTertiary),
                                ),
                              ],
                            ),
                            if (f.directory.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  f.directory,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontFamily: AppFonts.codeFontFamily,
            fontFamilyFallback: AppFonts.codeFallbacks,
                                    color: context.surfaces.textTertiary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '+${f.addedLines}',
                        style: TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: AppColors.diffAddFg(isDark)),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '-${f.removedLines}',
                        style: TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: AppColors.diffDelFg(isDark)),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, size: 18, color: context.surfaces.textTertiary),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSessionFileDetail(SessionFileChange file, bool isDark, Color primary, Color borderColor) {
    var hunks = List<SessionEditHunk>.from(file.hunks);
    if (_activeScope == 'step' && widget.initialStepIndex != null) {
      final stepOnly = hunks.where((h) => h.stepIndex == widget.initialStepIndex).toList();
      if (stepOnly.isNotEmpty) {
        hunks = stepOnly;
      }
    } else if (widget.initialStepIndex != null) {
      hunks.sort((a, b) {
        final aMatch = a.stepIndex == widget.initialStepIndex ? 0 : 1;
        final bMatch = b.stepIndex == widget.initialStepIndex ? 0 : 1;
        if (aMatch != bMatch) return aMatch.compareTo(bMatch);
        return a.stepIndex.compareTo(b.stepIndex);
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => setState(() => _selectedFilePath = null),
                icon: const Icon(Icons.arrow_back_rounded, size: 16),
                label: Text(context.l10n.wsReviewAllFilesChip(_sessionChanges.files.length), style: const TextStyle(fontSize: 12)),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (!_inlineWordMode) _buildWrapToggleButton(isDark, primary, borderColor),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment<bool>(value: true, label: Text(context.l10n.wsReviewWordDiff, style: const TextStyle(fontSize: 11.5))),
                      ButtonSegment<bool>(value: false, label: Text(context.l10n.wsReviewLineDiff, style: const TextStyle(fontSize: 11.5))),
                    ],
                    selected: {_inlineWordMode},
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 10)),
                    ),
                    onSelectionChanged: (sel) {
                      if (sel.isNotEmpty) setState(() => _inlineWordMode = sel.first);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                file.filePath,
                style: TextStyle(
                  fontSize: 11.5,
                  fontFamily: AppFonts.codeFontFamily,
            fontFamilyFallback: AppFonts.codeFallbacks,
                  color: context.surfaces.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '+${file.addedLines}',
              style: TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: AppColors.diffAddFg(isDark)),
            ),
            const SizedBox(width: 4),
            Text(
              '-${file.removedLines}',
              style: TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: AppColors.diffDelFg(isDark)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: (_loadingSession && hunks.isEmpty)
              ? const Center(child: CircularProgressIndicator())
              : (hunks.isEmpty
                  ? Center(
                      child: Text(
                        context.l10n.wsReviewNoFileDetail,
                        style: TextStyle(fontSize: 13, color: context.surfaces.textSecondary),
                      ),
                    )
                  : ListView.separated(
                      itemCount: hunks.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (ctx, idx) => _buildHunkCard(file, hunks[idx], isDark, primary, borderColor),
                    )),
        ),
      ],
    );
  }

  Widget _buildHunkCard(
    SessionFileChange file,
    SessionEditHunk hunk,
    bool isDark,
    Color primary,
    Color borderColor,
  ) {
    final isHighlightedStep = widget.initialStepIndex != null && hunk.stepIndex == widget.initialStepIndex;
    final quoteSource = 'Diff · ${file.fileName}${hunk.lineLabel.isNotEmpty ? ' (${hunk.lineLabel})' : ''}';

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF090D16) : const Color(0xFFF8F8F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isHighlightedStep ? primary.withValues(alpha: 0.7) : borderColor,
          width: isHighlightedStep ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${hunk.lineLabel} (${hunk.toolName})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFamily: AppFonts.codeFontFamily,
            fontFamilyFallback: AppFonts.codeFallbacks,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '+${hunk.addedLines}',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: Color(0xFF4ADE80)),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '-${hunk.removedLines}',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: Color(0xFFF87171)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: SelectionQuoteArea(
              sourceLabel: quoteSource,
              isDark: isDark,
              onAddQuote: widget.onAddQuote,
              child: _inlineWordMode
                  ? _buildInlineRichDiff(hunk, isDark)
                  : _buildUnifiedDiffLines(
                      hunk.unifiedDiff,
                      isDark: isDark,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInlineRichDiff(SessionEditHunk hunk, bool isDark) {
    if (hunk.inlineSegments.isEmpty) {
      return Text(
        hunk.afterText.isNotEmpty ? hunk.afterText : hunk.beforeText,
        style: TextStyle(fontSize: 13.5, height: 1.65, color: isDark ? const Color(0xFFE4E4E7) : const Color(0xFF222226)),
      );
    }
    final baseStyle = TextStyle(
      fontSize: 13.5,
      height: 1.7,
      color: isDark ? const Color(0xFFE4E4E7) : const Color(0xFF222226),
    );
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: hunk.inlineSegments.map((seg) {
          if (seg.kind == 'delete') {
            return TextSpan(
              text: seg.text,
              style: baseStyle.copyWith(
                backgroundColor: const Color(0x38EF4444),
                color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                decoration: TextDecoration.lineThrough,
                decorationColor: const Color(0xFFEF4444),
              ),
            );
          }
          if (seg.kind == 'insert') {
            return TextSpan(
              text: seg.text,
              style: baseStyle.copyWith(
                backgroundColor: const Color(0x3822C55E),
                color: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                fontWeight: FontWeight.w500,
              ),
            );
          }
          return TextSpan(text: seg.text, style: baseStyle);
        }).toList(),
      ),
    );
  }

  Widget _buildWrapToggleButton(bool isDark, Color primary, Color borderColor) {
    return Tooltip(
      message: _wrapDiffLines ? context.l10n.wsReviewWrapTooltipOn : context.l10n.wsReviewWrapTooltipOff,
      child: InkWell(
        onTap: () => setState(() => _wrapDiffLines = !_wrapDiffLines),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: _wrapDiffLines
                ? primary.withValues(alpha: isDark ? 0.16 : 0.10)
                : (isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5)),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: _wrapDiffLines ? primary.withValues(alpha: 0.6) : borderColor,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.wrap_text_rounded,
                size: 13.5,
                color: _wrapDiffLines ? primary : (isDark ? Colors.white60 : Colors.black54),
              ),
              const SizedBox(width: 4),
              Text(
                _wrapDiffLines ? context.l10n.wsReviewWrapLabel : context.l10n.wsReviewScrollLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: _wrapDiffLines ? FontWeight.w600 : FontWeight.w500,
                  color: _wrapDiffLines ? primary : (isDark ? Colors.white70 : Colors.black87),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnifiedDiffLines(
    String diffText, {
    required bool isDark,
    String? diffKey,
  }) {
    final allLines = diffText.isEmpty ? <String>[] : diffText.split('\n');
    final isFullExpanded =
        diffKey == null || _expandedFullDiffKeys.contains(diffKey);
    final isTruncated =
        !isFullExpanded && allLines.length > _maxCollapsedDiffLines;
    final lines = isTruncated
        ? allLines.sublist(0, _maxCollapsedDiffLines)
        : allLines;
    final List<Widget> lineWidgets = lines.map<Widget>((line) {
      Color? bgColor;
      var textColor = isDark ? const Color(0xFFE4E4E7) : const Color(0xFF222226);
      var fontWeight = FontWeight.normal;

      if (line.startsWith('+') && !line.startsWith('+++')) {
        bgColor = const Color(0x2822C55E);
        textColor = isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
      } else if (line.startsWith('-') && !line.startsWith('---')) {
        bgColor = const Color(0x28EF4444);
        textColor = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
      } else if (line.startsWith('@@')) {
        bgColor = const Color(0x1F38BDF8);
        textColor = const Color(0xFF38BDF8);
        fontWeight = FontWeight.bold;
      } else if (line.startsWith('diff --git')) {
        textColor = Theme.of(context).colorScheme.primary;
        fontWeight = FontWeight.bold;
      }

      return Container(
        width: _wrapDiffLines ? double.infinity : null,
        color: bgColor,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          line,
          softWrap: _wrapDiffLines,
          style: TextStyle(
            fontFamily: AppFonts.codeFontFamily,
            fontFamilyFallback: AppFonts.codeFallbacks,
            fontSize: 11.5,
            color: textColor,
            fontWeight: fontWeight,
            height: 1.48,
          ),
        ),
      );
    }).toList();

    if (isTruncated) {
      final remaining = allLines.length - _maxCollapsedDiffLines;
      lineWidgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextButton.icon(
            onPressed: () => setState(() => _expandedFullDiffKeys.add(diffKey)),
            icon: const Icon(Icons.unfold_more_rounded, size: 16),
            label: Text(context.l10n.wsReviewExpandDiff(remaining, allLines.length)),
          ),
        ),
      );
    }

    if (_wrapDiffLines) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: lineWidgets,
      );
    }

    return LayoutBuilder(
      builder: (ctx, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: lineWidgets,
            ),
          ),
        );
      },
    );
  }

  Widget _buildGitTab(bool isDark, Color primary, Color borderColor) {
    if (_loadingGitRepos) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_gitError != null && _gitRepos.isEmpty) {
      return Center(child: Text(_gitError!, style: TextStyle(color: AppColors.statusRed(isDark), fontSize: 13)));
    }
    if (_gitRepos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.source_outlined, size: 46, color: isDark ? Colors.white24 : Colors.black26),
            const SizedBox(height: 10),
            Text(
              context.l10n.wsReviewNoGitRepo,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : Colors.black87),
            ),
            const SizedBox(height: 4),
            Text(
              context.l10n.wsReviewNoGitRepoHint,
              style: TextStyle(fontSize: 12, color: context.surfaces.textTertiary),
            ),
          ],
        ),
      );
    }

    final diffText = (_gitDiff?.diff ?? '').trim();
    final statusLines = (_gitDiff?.status ?? '').trim().isEmpty
        ? <String>[]
        : _gitDiff!.status.split('\n').where((s) => s.trim().isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 160, maxWidth: 320),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedRepo?.id,
                      isExpanded: true,
                      isDense: true,
                      dropdownColor: isDark ? const Color(0xFF222226) : Colors.white,
                      items: _gitRepos
                          .map(
                            (r) => DropdownMenuItem<String>(
                              value: r.id,
                              child: Text(
                                r.displayLabel,
                                style: TextStyle(fontSize: 12.5, color: isDark ? Colors.white : Colors.black87),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        final target = _gitRepos.firstWhere((r) => r.id == val);
                        unawaited(_loadGitDiff(target, _gitScope));
                      },
                    ),
                  ),
                ),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  _buildWrapToggleButton(isDark, primary, borderColor),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment<String>(value: 'uncommitted', label: Text(context.l10n.wsReviewGitUncommitted, style: const TextStyle(fontSize: 11.5))),
                      ButtonSegment<String>(value: 'head', label: Text(context.l10n.wsReviewGitHead, style: const TextStyle(fontSize: 11.5))),
                    ],
                    selected: {_gitScope},
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 10)),
                    ),
                    onSelectionChanged: (sel) {
                      if (sel.isNotEmpty && _selectedRepo != null) {
                        unawaited(_loadGitDiff(_selectedRepo!, sel.first));
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (statusLines.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: statusLines.map((s) {
              final isModified = s.contains('M');
              final isAdded = s.contains('A') || s.contains('?');
              final isDeleted = s.contains('D');
              final color = isModified
                  ? const Color(0xFFF59E0B)
                  : (isAdded ? const Color(0xFF10B981) : (isDeleted ? const Color(0xFFEF4444) : Colors.blueGrey));
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Text(
                  s.trim(),
                  style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: color, fontWeight: FontWeight.bold),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
        ],
        Expanded(
          child: _loadingGitDiff
              ? const Center(child: CircularProgressIndicator())
              : (_gitError != null)
                  ? Center(child: Text(_gitError!, style: TextStyle(color: AppColors.statusRed(isDark), fontSize: 13)))
                  : (diffText.isEmpty || diffText == 'No commits yet')
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline_rounded, color: AppColors.statusGreen(isDark), size: 42),
                              const SizedBox(height: 8),
                              Text(
                                diffText == 'No commits yet'
                                    ? context.l10n.wsReviewGitNoCommits
                                    : (statusLines.isEmpty ? context.l10n.wsReviewGitClean : context.l10n.wsReviewGitUntrackedOnly),
                                style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white70 : Colors.black87),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.l10n.wsReviewGitHint,
                                style: TextStyle(fontSize: 11.5, color: context.surfaces.textTertiary),
                              ),
                            ],
                          ),
                        )
                      : _buildGitDiffBody(
                          diffText,
                          isDark: isDark,
                          borderColor: borderColor,
                        ),
        ),
      ],
    );
  }

  Widget _buildGitDiffBody(
    String diffText, {
    required bool isDark,
    required Color borderColor,
  }) {
    final sections = ChangeReviewSheet.splitGitDiffSections(diffText);
    if (sections.length <= 1) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF090D16) : const Color(0xFFF8F8F9),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor),
        ),
        child: SingleChildScrollView(
          child: SelectionQuoteArea(
            sourceLabel: context.l10n.wsReviewGitSource(_selectedRepo?.name ?? ''),
            isDark: isDark,
            onAddQuote: widget.onAddQuote,
            child: _buildUnifiedDiffLines(
              diffText,
              isDark: isDark,
              diffKey: 'git-single:${_selectedRepo?.id ?? ''}:$_gitScope',
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      itemCount: sections.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, idx) {
        final sec = sections[idx];
        final isExpanded = _expandedGitFileIndices.contains(idx);
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF090D16) : const Color(0xFFF8F8F9),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  setState(() {
                    if (isExpanded) {
                      _expandedGitFileIndices.remove(idx);
                    } else {
                      _expandedGitFileIndices.add(idx);
                    }
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        isExpanded
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_right_rounded,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          sec.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: AppFonts.codeFontFamily,
                            fontFamilyFallback: AppFonts.codeFallbacks,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                      if (sec.added > 0) ...[
                        const SizedBox(width: 8),
                        Text(
                          '+${sec.added}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF4ADE80),
                          ),
                        ),
                      ],
                      if (sec.removed > 0) ...[
                        const SizedBox(width: 4),
                        Text(
                          '-${sec.removed}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFF87171),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (isExpanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: SelectionQuoteArea(
                    sourceLabel: 'Git Diff · ${sec.title}',
                    isDark: isDark,
                    onAddQuote: widget.onAddQuote,
                    child: _buildUnifiedDiffLines(
                      sec.body,
                      isDark: isDark,
                      diffKey: 'git-$idx:${sec.title}',
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
