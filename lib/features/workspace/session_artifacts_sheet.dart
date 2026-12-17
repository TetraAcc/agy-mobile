import 'package:flutter/material.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../models/models.dart';

class SessionArtifactsSheet extends StatefulWidget {
  final String sessionTitle;
  final bool isDark;
  final bool canWrite;
  final Future<List<SessionArtifactItem>> Function() onLoadArtifacts;
  final Future<void> Function(SessionArtifactItem item) onPreviewText;
  final void Function(SessionArtifactItem item) onPreviewImage;
  final Future<void> Function(SessionArtifactItem item) onDownload;
  final Future<String?> Function(String prompt) onSendPrompt;

  const SessionArtifactsSheet({
    super.key,
    required this.sessionTitle,
    required this.isDark,
    this.canWrite = true,
    required this.onLoadArtifacts,
    required this.onPreviewText,
    required this.onPreviewImage,
    required this.onDownload,
    required this.onSendPrompt,
  });

  static Future<void> show(
    BuildContext context, {
    required String sessionTitle,
    required bool isDark,
    bool canWrite = true,
    required Future<List<SessionArtifactItem>> Function() onLoadArtifacts,
    required Future<void> Function(SessionArtifactItem item) onPreviewText,
    required void Function(SessionArtifactItem item) onPreviewImage,
    required Future<void> Function(SessionArtifactItem item) onDownload,
    required Future<String?> Function(String prompt) onSendPrompt,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: ResponsiveLayout.workspaceSheetConstraints(context),
      backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SessionArtifactsSheet(
        sessionTitle: sessionTitle,
        isDark: isDark,
        canWrite: canWrite,
        onLoadArtifacts: onLoadArtifacts,
        onPreviewText: onPreviewText,
        onPreviewImage: onPreviewImage,
        onDownload: onDownload,
        onSendPrompt: onSendPrompt,
      ),
    );
  }

  @override
  State<SessionArtifactsSheet> createState() => _SessionArtifactsSheetState();
}

class _SessionArtifactsSheetState extends State<SessionArtifactsSheet> {
  List<SessionArtifactItem> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.onLoadArtifacts();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _sendArtifactReview(SessionArtifactItem item) async {
    final feedback = await showDialog<String>(
      context: context,
      builder: (_) => _ArtifactFeedbackDialog(
        artifactName: item.name,
        isDark: widget.isDark,
      ),
    );
    if (feedback == null || feedback.trim().isEmpty || !mounted) return;
    final err = await widget.onSendPrompt(
      '针对产物 `${item.name}`（`${item.relPath}`）提出修改意见：\n${feedback.trim()}',
    );
    if (!mounted) return;
    AppTopToast.show(context, err ?? context.l10n.wsArtifactsFeedbackSent, isError: err != null);
    if (err == null) Navigator.pop(context);
  }

  Future<void> _approvePlan(SessionArtifactItem item) async {
    final err = await widget.onSendPrompt('请按照文档 `${item.name}` 的方案继续执行。');
    if (!mounted) return;
    AppTopToast.show(context, err ?? context.l10n.wsArtifactsApprovedSent, isError: err != null);
    if (err == null) Navigator.pop(context);
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_mosaic_outlined, size: 20, color: primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.wsArtifactsTitle,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        Text(
                          widget.sessionTitle,
                          style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    tooltip: context.l10n.commonRefresh,
                    onPressed: _load,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Text(
                              context.l10n.wsArtifactsLoadFailed('$_error'),
                              style: TextStyle(color: Colors.redAccent.shade200, fontSize: 12),
                            ),
                          )
                        : _items.isEmpty
                            ? Center(
                                child: Text(
                                  context.l10n.wsArtifactsEmpty,
                                  style: TextStyle(
                                    color: isDark ? Colors.white38 : Colors.black38,
                                    fontSize: 12.5,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                itemCount: _items.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 8),
                                itemBuilder: (_, idx) {
                                  final item = _items[idx];
                                  return _buildArtifactCard(item, isDark, primary);
                                },
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _resolveBadgeLabel(SessionArtifactItem item) {
    final t = item.artifactType.toLowerCase();
    final lower = item.name.toLowerCase();
    if (lower.endsWith('.html') || lower.endsWith('.htm')) return context.l10n.wsArtifactsTagPreview;
    if (t.contains('plan') || lower.contains('plan')) return context.l10n.wsArtifactsTagPlan;
    if (t.contains('walkthrough') || lower.contains('walkthrough')) return context.l10n.wsArtifactsTagWalkthrough;
    if (t.contains('task') || lower == 'task.md') return context.l10n.wsArtifactsTagTask;
    if (item.isImage) return context.l10n.wsArtifactsTagImage;
    if (item.isMarkdown) return context.l10n.wsArtifactsTagDoc;
    return context.l10n.wsArtifactsTagAttachment;
  }

  Widget _buildArtifactCard(SessionArtifactItem item, bool isDark, Color primary) {
    final isHtml = item.name.toLowerCase().endsWith('.html') || item.name.toLowerCase().endsWith('.htm');
    final IconData icon = item.isImage
        ? Icons.image_outlined
        : (isHtml
            ? Icons.web_asset_rounded
            : (item.isMarkdown ? Icons.article_outlined : Icons.description_outlined));
    final badgeLabel = _resolveBadgeLabel(item);
    final surfaceBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              if (item.isImage) {
                widget.onPreviewImage(item);
              } else {
                widget.onPreviewText(item);
              }
            },
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(icon, size: 19, color: primary),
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
                              item.name,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: isDark ? 0.14 : 0.09),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              badgeLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (item.summary.trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          item.summary.trim(),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.48,
                            color: textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        _formatSize(item.size),
                        style: TextStyle(fontSize: 11, color: textTertiary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.download_rounded, size: 18, color: textSecondary),
                  tooltip: context.l10n.chatMsgDownload,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => widget.onDownload(item),
                ),
              ],
            ),
          ),
          if (item.isMarkdown && widget.canWrite) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _sendArtifactReview(item),
                  icon: const Icon(Icons.rate_review_outlined, size: 14),
                  label: Text(context.l10n.wsArtifactsFeedbackBtn, style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
                const SizedBox(width: 6),
                ElevatedButton.icon(
                  onPressed: () => _approvePlan(item),
                  icon: const Icon(Icons.play_arrow_rounded, size: 15),
                  label: Text(context.l10n.wsArtifactsApproveBtn, style: const TextStyle(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: AppColors.accentForeground(isDark, primary),
                    elevation: 0,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ArtifactFeedbackDialog extends StatefulWidget {
  final String artifactName;
  final bool isDark;

  const _ArtifactFeedbackDialog({
    required this.artifactName,
    required this.isDark,
  });

  @override
  State<_ArtifactFeedbackDialog> createState() => _ArtifactFeedbackDialogState();
}

class _ArtifactFeedbackDialogState extends State<_ArtifactFeedbackDialog> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: widget.isDark ? const Color(0xFF18181B) : Colors.white,
      title: Text(
        context.l10n.wsArtifactsAnnotateTitle(widget.artifactName),
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: widget.isDark ? Colors.white : Colors.black87,
        ),
      ),
      content: TextField(
        controller: _ctrl,
        maxLines: 4,
        autofocus: true,
        style: TextStyle(fontSize: 13, color: widget.isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
          hintText: context.l10n.wsArtifactsAnnotateHint,
          hintStyle: TextStyle(color: widget.isDark ? Colors.white30 : Colors.black26),
          filled: true,
          fillColor: widget.isDark ? const Color(0xFF111113) : const Color(0xFFF4F4F5),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.commonCancel),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: Text(context.l10n.wsArtifactsSend),
        ),
      ],
    );
  }
}
