import 'package:flutter/material.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';

Future<void> showRewindSheet(
  BuildContext context, {
  required bool isDark,
  required int stepIndex,
  required String messagePreview,
  required int trailingCount,
  required Future<RevertPreviewData> Function() loadPreview,
  required Future<String?> Function(bool conversationOnly) onConfirm,
}) {
  final isWide = ResponsiveLayout.useDesktopWorkbench(context);
  if (isWide) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: _RewindSheetBody(
            isDark: isDark,
            stepIndex: stepIndex,
            messagePreview: messagePreview,
            trailingCount: trailingCount,
            loadPreview: loadPreview,
            onConfirm: onConfirm,
            showDragHandle: false,
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: _RewindSheetBody(
          isDark: isDark,
          stepIndex: stepIndex,
          messagePreview: messagePreview,
          trailingCount: trailingCount,
          loadPreview: loadPreview,
          onConfirm: onConfirm,
          showDragHandle: true,
        ),
      ),
    ),
  );
}

class _RewindSheetBody extends StatefulWidget {
  final bool isDark;
  final int stepIndex;
  final String messagePreview;
  final int trailingCount;
  final Future<RevertPreviewData> Function() loadPreview;
  final Future<String?> Function(bool conversationOnly) onConfirm;
  final bool showDragHandle;

  const _RewindSheetBody({
    required this.isDark,
    required this.stepIndex,
    required this.messagePreview,
    required this.trailingCount,
    required this.loadPreview,
    required this.onConfirm,
    required this.showDragHandle,
  });

  @override
  State<_RewindSheetBody> createState() => _RewindSheetBodyState();
}

class _RewindSheetBodyState extends State<_RewindSheetBody> {
  bool _loadingPreview = true;
  bool _submitting = false;
  bool _conversationOnly = true;
  RevertPreviewData? _preview;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _fetchPreview();
  }

  Future<void> _fetchPreview() async {
    final res = await widget.loadPreview();
    if (!mounted) return;
    setState(() {
      _preview = res;
      _loadingPreview = false;
      if (!res.ok && res.message.isNotEmpty) {
        _errorText = res.message;
      }
    });
  }

  Future<void> _handleSubmit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final err = await widget.onConfirm(_conversationOnly);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _submitting = false;
        _errorText = err;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  String _shortFileName(String fullPath) {
    final normalized = fullPath.replaceAll('\\', '/');
    final parts = normalized.split('/').where((e) => e.isNotEmpty).toList();
    if (parts.length <= 2) return normalized;
    return '${parts[parts.length - 2]}/${parts.last}';
  }

  (String label, Color color) _actionBadge(BuildContext context, String action, bool isDark) {
    final l10n = context.l10n;
    switch (action) {
      case 'delete':
        return (l10n.chatRewindDeleteNew, isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626));
      case 'create':
        return (l10n.chatRewindRestoreDel, isDark ? const Color(0xFF34D399) : const Color(0xFF059669));
      default:
        return (l10n.chatRewindRevertMod, isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final bg = isDark ? AppColors.darkBg : AppColors.lightBg;
    final border = isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong;
    final hairline = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final warnColor = isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);

    final files = _preview?.files ?? const <RevertPreviewFile>[];
    final snippet = widget.messagePreview.trim().replaceAll(RegExp(r'\s+'), ' ');

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showDragHandle)
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: warnColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: warnColor.withValues(alpha: 0.35)),
                ),
                child: Icon(Icons.undo_rounded, size: 17, color: warnColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.chatRewindTitle,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      widget.trailingCount > 0
                          ? context.l10n.chatRewindSubtitleCount(widget.trailingCount)
                          : context.l10n.chatRewindSubtitleStep(widget.stepIndex),
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, size: 18, color: textTertiary),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (snippet.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: hairline),
              ),
              child: Text(
                snippet,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: textSecondary, height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_loadingPreview)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: primary),
                  ),
                  const SizedBox(width: 8),
                  Text(context.l10n.chatRewindCheckingFiles, style: TextStyle(fontSize: 12, color: textSecondary)),
                ],
              ),
            )
          else if (files.isNotEmpty) ...[
            Text(
              context.l10n.chatRewindAffectedFiles(files.length),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textPrimary),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 132),
              child: Container(
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: hairline),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: files.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: hairline),
                  itemBuilder: (_, idx) {
                    final f = files[idx];
                    final (badge, badgeColor) = _actionBadge(context, f.action, isDark);
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _shortFileName(f.filePath),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: 'monospace',
                                color: textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            badge,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: badgeColor,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            Text(
              context.l10n.chatRewindNoFiles,
              style: TextStyle(fontSize: 12, color: textTertiary),
            ),
            const SizedBox(height: 10),
          ],
          _buildOptionTile(
            selected: _conversationOnly,
            title: context.l10n.chatRewindConvOnlyTitle,
            subtitle: context.l10n.chatRewindConvOnlySub,
            primary: primary,
            bg: bg,
            border: border,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            onTap: _submitting ? null : () => setState(() => _conversationOnly = true),
          ),
          if (files.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildOptionTile(
              selected: !_conversationOnly,
              title: context.l10n.chatRewindWithCodeTitle,
              subtitle: context.l10n.chatRewindWithCodeSub(files.length),
              primary: warnColor,
              bg: bg,
              border: border,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              onTap: _submitting ? null : () => setState(() => _conversationOnly = false),
            ),
          ],
          if (_errorText != null && _errorText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _errorText!,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textSecondary,
                    side: BorderSide(color: border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: Text(context.l10n.commonCancel),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: _submitting ? null : _handleSubmit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _conversationOnly ? primary : warnColor,
                    foregroundColor: AppColors.accentForeground(
                      isDark,
                      _conversationOnly ? primary : warnColor,
                    ),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black54),
                        )
                      : Text(
                          _conversationOnly ? context.l10n.chatRewindConfirmConv : context.l10n.chatRewindConfirmBoth,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOptionTile({
    required bool selected,
    required String title,
    required String subtitle,
    required Color primary,
    required Color bg,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? primary.withValues(alpha: 0.10) : bg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? primary.withValues(alpha: 0.55) : border,
            width: selected ? 1.2 : 0.9,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                size: 16,
                color: selected ? primary : textSecondary,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11.5, color: textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
