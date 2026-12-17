import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/utils/file_utils.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/selection_quote_area.dart';
import '../../models/models.dart';
import 'web_embed_frame.dart';

class FileViewerSheet extends StatefulWidget {
  final String? rootId;
  final String name;
  final String path;
  final String content;
  final int totalLines;
  final bool truncated;
  final int size;
  final double mtime;
  final bool editable;
  final String sha256;
  final bool canWrite;
  final bool isEmbedded;
  final bool isOfficePreview;
  final String? pdfEmbedUrl;
  final int? highlightStartLine;
  final int? highlightEndLine;
  final VoidCallback? onClose;
  final VoidCallback? onDownload;
  final VoidCallback? onRevealInExplorer;
  final VoidCallback? onOpenExternal;
  final Future<FileSaveResult> Function(String content, double? expectedMtime)? onSave;
  final Future<FileSaveResult> Function(String content, double? expectedMtime, String? expectedSha256)? onSaveVersioned;
  final ValueChanged<String>? onInsertReference;
  final QuoteDraftCallback? onAddQuote;

  static bool isWindowsAbsolutePath(String p) =>
      RegExp(r'^[A-Za-z]:[/\\]|^\\\\').hasMatch(p.trim());

  const FileViewerSheet({
    super.key,
    this.rootId,
    required this.name,
    required this.path,
    required this.content,
    required this.totalLines,
    required this.truncated,
    required this.size,
    this.mtime = 0.0,
    this.editable = true,
    this.sha256 = '',
    this.canWrite = false,
    this.isEmbedded = false,
    this.isOfficePreview = false,
    this.pdfEmbedUrl,
    this.highlightStartLine,
    this.highlightEndLine,
    this.onClose,
    this.onDownload,
    this.onRevealInExplorer,
    this.onOpenExternal,
    this.onSave,
    this.onSaveVersioned,
    this.onInsertReference,
    this.onAddQuote,
  });

  static void show(
    BuildContext context, {
    String? rootId,
    required String name,
    required String path,
    required String content,
    required int totalLines,
    required bool truncated,
    required int size,
    double mtime = 0.0,
    bool editable = true,
    String sha256 = '',
    bool canWrite = false,
    bool isOfficePreview = false,
    String? pdfEmbedUrl,
    int? highlightStartLine,
    int? highlightEndLine,
    Future<FileSaveResult> Function(String content, double? expectedMtime)? onSave,
    Future<FileSaveResult> Function(String content, double? expectedMtime, String? expectedSha256)? onSaveVersioned,
    ValueChanged<String>? onInsertReference,
    QuoteDraftCallback? onAddQuote,
    VoidCallback? onOpenExternal,
    required void Function(String path) onDownloadFallback,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasPdfEmbed = pdfEmbedUrl != null && pdfEmbedUrl.isNotEmpty;

    if (!isOfficePreview && !hasPdfEmbed && (content.contains('\x00') || FileUtils.isBinaryFile(name))) {
      AppTopToast.show(
        context,
        context.l10n.wsViewerBinaryRedirect(name),
        actionLabel: context.l10n.wsViewerDownloadNow,
        onAction: () => onDownloadFallback(path),
      );
      onDownloadFallback(path);
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 1080.0),
      backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => FileViewerSheet(
        rootId: rootId,
        name: name,
        path: path,
        content: content,
        totalLines: totalLines,
        truncated: truncated,
        size: size,
        mtime: mtime,
        editable: editable,
        sha256: sha256,
        canWrite: canWrite,
        isOfficePreview: isOfficePreview,
        pdfEmbedUrl: pdfEmbedUrl,
        highlightStartLine: highlightStartLine,
        highlightEndLine: highlightEndLine,
        onDownload: () => onDownloadFallback(path),
        onOpenExternal: onOpenExternal,
        onSave: onSave,
        onSaveVersioned: onSaveVersioned,
        onInsertReference: onInsertReference,
        onAddQuote: onAddQuote,
      ),
    );
  }

  @override
  State<FileViewerSheet> createState() => _FileViewerSheetState();
}

class _FileViewerSheetState extends State<FileViewerSheet> {
  late String _content;
  late int _totalLines;
  late int _size;
  late double _mtime;
  late String _sha256;
  bool _isEditing = false;
  bool _isSaving = false;
  bool _markdownPreview = false;
  bool _htmlPreview = false;
  int _embedReloadNonce = 0;
  String? _saveError;
  late final TextEditingController _editController;
  final ScrollController _verticalScroll = ScrollController();

  bool get _isPdfMode => widget.pdfEmbedUrl != null && widget.pdfEmbedUrl!.isNotEmpty;
  bool get _isHtmlFile => !widget.isOfficePreview && !_isPdfMode && FileUtils.isHtmlFile(widget.name);
  bool get _isMarkdownFile => !widget.isOfficePreview && !_isPdfMode && FileUtils.isMarkdownFile(widget.name);
  bool get _isMarkdownMode => widget.isOfficePreview || (_isMarkdownFile && _markdownPreview);

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
    _editController = TextEditingController(text: _content);
    _scheduleScrollToHighlight();
  }

  void _syncFromWidget() {
    _content = widget.content;
    _totalLines = widget.totalLines;
    _size = widget.size;
    _mtime = widget.mtime;
    _sha256 = widget.sha256;
    _markdownPreview = (_isMarkdownFile && widget.highlightStartLine == null) || widget.isOfficePreview;
    _htmlPreview = _isHtmlFile && widget.highlightStartLine == null;
    _embedReloadNonce = 0;
  }

  @override
  void didUpdateWidget(covariant FileViewerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.content != widget.content ||
        oldWidget.pdfEmbedUrl != widget.pdfEmbedUrl ||
        oldWidget.isOfficePreview != widget.isOfficePreview ||
        oldWidget.highlightStartLine != widget.highlightStartLine) {
      _isEditing = false;
      _saveError = null;
      _syncFromWidget();
      _editController.text = _content;
      _scheduleScrollToHighlight();
    }
  }

  void _scheduleScrollToHighlight() {
    final target = widget.highlightStartLine;
    if (target == null || target <= 1 || _isMarkdownMode || (_isHtmlFile && _htmlPreview) || _isPdfMode) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_verticalScroll.hasClients) return;
      final approxOffset = ((target - 3).clamp(0, 100000) * 18.0).toDouble();
      final maxExtent = _verticalScroll.position.maxScrollExtent;
      _verticalScroll.jumpTo(approxOffset.clamp(0.0, maxExtent));
    });
  }

  @override
  void dispose() {
    _verticalScroll.dispose();
    _editController.dispose();
    super.dispose();
  }

  bool get _canEditNow =>
      !widget.isOfficePreview &&
      !_isPdfMode &&
      widget.editable &&
      widget.canWrite &&
      !widget.truncated &&
      (widget.onSaveVersioned != null || widget.onSave != null) &&
      widget.rootId != null;

  void _enterEditMode() {
    _editController.text = _content;
    setState(() {
      _isEditing = true;
      _saveError = null;
    });
  }

  void _cancelEdit() {
    _editController.text = _content;
    setState(() {
      _isEditing = false;
      _saveError = null;
    });
  }

  Future<void> _saveChanges() async {
    final onSaveVersioned = widget.onSaveVersioned;
    final onSave = widget.onSave;
    if ((onSaveVersioned == null && onSave == null) || _isSaving) return;
    final submitted = _editController.text;
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      final res = onSaveVersioned != null
          ? await onSaveVersioned(
              submitted,
              _mtime > 0 ? _mtime : null,
              _sha256.isNotEmpty ? _sha256 : null,
            )
          : await onSave!(submitted, _mtime > 0 ? _mtime : null);
      if (!mounted) return;
      setState(() {
        _content = submitted;
        _totalLines = res.totalLines;
        _size = res.size;
        _mtime = res.mtime;
        _sha256 = res.sha256;
        _isEditing = false;
        _isSaving = false;
      });
      AppTopToast.show(context, context.l10n.wsViewerSavedToast(widget.name));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = e.statusCode == 409 ? context.l10n.wsViewerConflictErr : e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = context.l10n.wsViewerSaveFailed('$e');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final lines = _content.split('\n');
    final bottomInset = widget.isEmbedded ? 0.0 : MediaQuery.of(context).viewInsets.bottom;
    final hlStart = widget.highlightStartLine;
    final hlEnd = widget.highlightEndLine ?? hlStart;

    void handleClose() {
      if (widget.onClose != null) {
        widget.onClose!();
      } else if (!widget.isEmbedded) {
        Navigator.pop(context);
      }
    }

    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final surfaceBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final codeBg = isDark ? AppColors.darkCodeBg : AppColors.lightCodeBg;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final pathWithLine = hlStart != null
        ? '${widget.path}  ·  L$hlStart${(hlEnd != null && hlEnd != hlStart) ? "-L$hlEnd" : ""}'
        : widget.path;

    List<Widget> buildToolbarActions({required bool compact}) {
      return [
        if (!_isEditing && _isHtmlFile) ...[
          IconButton(
            key: const ValueKey('file_viewer_html_toggle'),
            tooltip: _htmlPreview ? context.l10n.wsViewerHtmlSourceTooltip : context.l10n.wsViewerHtmlPreviewTooltip,
            visualDensity: VisualDensity.compact,
            constraints: compact ? const BoxConstraints(minWidth: 30, minHeight: 30) : null,
            padding: compact ? EdgeInsets.zero : null,
            icon: Icon(
              _htmlPreview ? Icons.code_rounded : Icons.web_asset_rounded,
              size: compact ? 16.5 : 18,
              color: _htmlPreview ? primary : textSecondary,
            ),
            onPressed: () => setState(() => _htmlPreview = !_htmlPreview),
          ),
          if (_htmlPreview)
            IconButton(
              tooltip: context.l10n.wsViewerRefreshPreviewTooltip,
              visualDensity: VisualDensity.compact,
              constraints: compact ? const BoxConstraints(minWidth: 30, minHeight: 30) : null,
              padding: compact ? EdgeInsets.zero : null,
              icon: Icon(Icons.refresh_rounded, size: compact ? 16.5 : 18, color: textSecondary),
              onPressed: () => setState(() => _embedReloadNonce += 1),
            ),
        ],
        if (!_isEditing && _isMarkdownFile)
          IconButton(
            tooltip: _markdownPreview ? context.l10n.wsViewerMdSourceTooltip : context.l10n.wsViewerMdPreviewTooltip,
            visualDensity: VisualDensity.compact,
            constraints: compact ? const BoxConstraints(minWidth: 30, minHeight: 30) : null,
            padding: compact ? EdgeInsets.zero : null,
            icon: Icon(
              _markdownPreview ? Icons.code_rounded : Icons.article_outlined,
              size: compact ? 16.5 : 18,
              color: _markdownPreview ? primary : textSecondary,
            ),
            onPressed: () => setState(() => _markdownPreview = !_markdownPreview),
          ),
        if (!_isEditing && widget.onOpenExternal != null && (_isHtmlFile || _isPdfMode))
          IconButton(
            tooltip: context.l10n.wsViewerOpenNewWindow,
            visualDensity: VisualDensity.compact,
            constraints: compact ? const BoxConstraints(minWidth: 30, minHeight: 30) : null,
            padding: compact ? EdgeInsets.zero : null,
            icon: Icon(Icons.open_in_new_rounded, size: compact ? 16 : 18, color: textSecondary),
            onPressed: widget.onOpenExternal,
          ),
        if (!_isEditing && widget.onInsertReference != null)
          compact
              ? IconButton(
                  tooltip: context.l10n.wsViewerQuotePathTooltip,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.alternate_email_rounded, size: 16, color: textSecondary),
                  onPressed: () => widget.onInsertReference!('`${widget.path}` '),
                )
              : TextButton.icon(
                  onPressed: () {
                    widget.onInsertReference!('`${widget.path}` ');
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.alternate_email_rounded, size: 15),
                  label: Text(context.l10n.chatQuoteAction, style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  ),
                ),
        if (!_isEditing && _canEditNow)
          compact
              ? IconButton(
                  tooltip: context.l10n.wsViewerEditTooltip,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.edit_outlined, size: 16, color: textSecondary),
                  onPressed: _enterEditMode,
                )
              : TextButton.icon(
                  onPressed: _enterEditMode,
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: Text(context.l10n.wsViewerEditLabel, style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  ),
                ),
        if (_isEditing) ...[
          TextButton(
            onPressed: _isSaving ? null : _cancelEdit,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            ),
            child: Text(context.l10n.commonCancel, style: TextStyle(fontSize: 12, color: textSecondary)),
          ),
          const SizedBox(width: 4),
          ElevatedButton.icon(
            onPressed: _isSaving ? null : _saveChanges,
            icon: _isSaving
                ? const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.save_rounded, size: 14),
            label: Text(_isSaving ? context.l10n.sidebarSaving : context.l10n.commonSave, style: const TextStyle(fontSize: 12)),
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: AppColors.accentForeground(isDark, primary),
              elevation: 0,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            ),
          ),
        ] else ...[
          if (widget.onDownload != null)
            IconButton(
              icon: Icon(Icons.download_rounded, size: compact ? 16.5 : 18, color: textSecondary),
              tooltip: context.l10n.chatMsgDownloadFileTooltip,
              visualDensity: VisualDensity.compact,
              constraints: compact ? const BoxConstraints(minWidth: 30, minHeight: 30) : null,
              padding: compact ? EdgeInsets.zero : null,
              onPressed: widget.onDownload,
            ),
          if (widget.onRevealInExplorer != null)
            IconButton(
              icon: Icon(Icons.folder_open_rounded, size: compact ? 16.5 : 18, color: textSecondary),
              tooltip: context.l10n.wsViewerShowInExplorer,
              visualDensity: VisualDensity.compact,
              constraints: compact ? const BoxConstraints(minWidth: 30, minHeight: 30) : null,
              padding: compact ? EdgeInsets.zero : null,
              onPressed: widget.onRevealInExplorer,
            ),
          if (!_isPdfMode)
            IconButton(
              icon: Icon(Icons.copy_rounded, size: compact ? 15.5 : 17, color: textSecondary),
              tooltip: context.l10n.wsViewerCopyAll,
              visualDensity: VisualDensity.compact,
              constraints: compact ? const BoxConstraints(minWidth: 30, minHeight: 30) : null,
              padding: compact ? EdgeInsets.zero : null,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _content));
                AppTopToast.show(
                  context,
                  context.l10n.wsViewerCopiedAll,
                  duration: const Duration(milliseconds: 1600),
                );
              },
            ),
          if (!widget.isEmbedded || widget.onClose != null)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 19),
              tooltip: context.l10n.wsViewerClosePreview,
              visualDensity: VisualDensity.compact,
              onPressed: handleClose,
            ),
        ],
      ];
    }

    Widget buildBodyViewport() {
      return Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: widget.isEmbedded
            ? BoxDecoration(
                color: (_isMarkdownMode || _isPdfMode || (_isHtmlFile && _htmlPreview))
                    ? surfaceBg
                    : codeBg,
              )
            : BoxDecoration(
                color: codeBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _isEditing ? primary.withValues(alpha: 0.6) : borderColor,
                ),
              ),
        child: _isPdfMode
            ? WebEmbedFrame.url(
                url: widget.pdfEmbedUrl!,
                isDark: isDark,
                reloadNonce: _embedReloadNonce,
                onOpenExternal: widget.onOpenExternal,
                onDownload: widget.onDownload,
              )
            : (_isEditing
                ? TextField(
                    controller: _editController,
                    readOnly: _isSaving,
                    maxLines: null,
                    expands: true,
                    keyboardType: TextInputType.multiline,
                    style: TextStyle(
                      fontFamily: AppFonts.codeFontFamily,
                    fontFamilyFallback: AppFonts.codeFallbacks,
                      fontSize: 12.5,
                      color: textPrimary,
                      height: 1.5,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.all(14),
                    ),
                  )
                : (_isHtmlFile && _htmlPreview
                    ? WebEmbedFrame.html(
                        htmlContent: _content,
                        isDark: isDark,
                        primaryColor: primary,
                        reloadNonce: _embedReloadNonce,
                        onOpenExternal: widget.onOpenExternal,
                        onSwitchToSource: () => setState(() => _htmlPreview = false),
                      )
                    : (_isMarkdownMode
                        ? SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: SelectionQuoteArea(
                              sourceLabel: widget.name,
                              isDark: isDark,
                              onAddQuote: widget.onAddQuote,
                              child: MarkdownBody(
                                data: _content,
                                selectable: false,
                                extensionSet: md.ExtensionSet.gitHubWeb,
                                styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                                  p: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.68,
                                    color: textPrimary,
                                  ),
                                  code: TextStyle(
                                    fontFamily: AppFonts.codeFontFamily,
                      fontFamilyFallback: AppFonts.codeFallbacks,
                                    fontSize: 12.5,
                                    backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
                                  ),
                                  tableHead: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    color: textPrimary,
                                  ),
                                  tableBody: TextStyle(
                                    fontSize: 12.5,
                                    color: textSecondary,
                                  ),
                                  tableBorder: TableBorder.all(
                                    color: borderColor,
                                    width: 0.8,
                                  ),
                                  tableCellsPadding:
                                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                ),
                              ),
                            ),
                          )
                        : SingleChildScrollView(
                            controller: _verticalScroll,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                child: SelectionQuoteArea(
                                  sourceLabel: widget.name,
                                  isDark: isDark,
                                  onAddQuote: widget.onAddQuote,
                                  child: (hlStart != null)
                                      ? Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            for (int i = 0; i < lines.length; i++)
                                              Builder(
                                                builder: (_) {
                                                  final lineNo = i + 1;
                                                  final isHl =
                                                      lineNo >= hlStart && lineNo <= (hlEnd ?? hlStart);
                                                  return Container(
                                                    color: isHl
                                                        ? primary.withValues(alpha: isDark ? 0.20 : 0.12)
                                                        : Colors.transparent,
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 4, vertical: 0.5),
                                                    child: Row(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        SelectionContainer.disabled(
                                                          child: SizedBox(
                                                            width: 40,
                                                            child: Text(
                                                              '$lineNo',
                                                              textAlign: TextAlign.right,
                                                              style: TextStyle(
                                                                fontFamily: AppFonts.codeFontFamily,
                      fontFamilyFallback: AppFonts.codeFallbacks,
                                                                fontSize: 12,
                                                                fontWeight: isHl
                                                                    ? FontWeight.bold
                                                                    : FontWeight.normal,
                                                                color: isHl ? primary : textTertiary,
                                                                height: 1.5,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(width: 12),
                                                        Text(
                                                          lines[i].isEmpty ? ' ' : lines[i],
                                                          style: TextStyle(
                                                            fontFamily: AppFonts.codeFontFamily,
                      fontFamilyFallback: AppFonts.codeFallbacks,
                                                            fontSize: 12.5,
                                                            color: textPrimary,
                                                            height: 1.5,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                },
                                              ),
                                          ],
                                        )
                                      : Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            SelectionContainer.disabled(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.end,
                                                children: [
                                                  for (int i = 1; i <= lines.length; i++)
                                                    Text(
                                                      '$i  ',
                                                      style: TextStyle(
                                                        fontFamily: AppFonts.codeFontFamily,
                      fontFamilyFallback: AppFonts.codeFallbacks,
                                                        fontSize: 12,
                                                        color: textTertiary,
                                                        height: 1.5,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              _content,
                                              style: TextStyle(
                                                fontFamily: AppFonts.codeFontFamily,
                      fontFamilyFallback: AppFonts.codeFallbacks,
                                                fontSize: 12.5,
                                                color: textPrimary,
                                                height: 1.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          )))),
      );
    }

    if (widget.isEmbedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: surfaceBg,
              border: Border(bottom: BorderSide(color: borderColor, width: 0.8)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: pathWithLine,
                    child: Text(
                      pathWithLine,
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
                ),
                const SizedBox(width: 6),
                ...buildToolbarActions(compact: true),
              ],
            ),
          ),
          if (_saveError != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: Colors.redAccent.withValues(alpha: 0.14),
              child: Text(
                _saveError!,
                style: TextStyle(fontSize: 11.5, color: Colors.redAccent.shade100),
              ),
            ),
          Expanded(child: buildBodyViewport()),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _isEditing ? Icons.edit_note_rounded : FileUtils.getFileIconData(widget.name, false),
                            color: primary,
                            size: 18,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _isEditing ? context.l10n.wsViewerEditingSuffix(widget.name) : widget.name,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pathWithLine,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: textTertiary,
                          fontFamily: AppFonts.codeFontFamily,
                    fontFamilyFallback: AppFonts.codeFallbacks,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: buildToolbarActions(compact: false),
                ),
              ],
            ),
            if (_saveError != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                ),
                child: Text(
                  _saveError!,
                  style: TextStyle(fontSize: 11.5, color: Colors.redAccent.shade100),
                ),
              ),
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isPdfMode
                          ? context.l10n.wsViewerPdfBanner
                          : (widget.isOfficePreview
                              ? (widget.truncated
                                  ? context.l10n.wsViewerOfficeTruncated
                                  : context.l10n.wsViewerOfficeBanner)
                              : (widget.truncated
                                  ? context.l10n.wsViewerLinesTruncated(_totalLines)
                                  : context.l10n.wsViewerLinesCount(_totalLines))),
                      style: TextStyle(fontSize: 11, color: textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_size > 0) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${(_size / 1024).toStringAsFixed(1)} KB',
                      style: TextStyle(fontSize: 11, color: textTertiary),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(child: buildBodyViewport()),
          ],
        ),
      ),
    );
  }
}
