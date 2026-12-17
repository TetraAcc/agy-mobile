import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/utils/file_utils.dart';
import '../../models/models.dart';

class SessionChangesBar extends StatefulWidget {
  final SessionChangesData changes;
  final int pendingCommentCount;
  final bool isDark;
  final String? badgeText;
  final bool embeddedInComposer;
  final VoidCallback onOpenReview;
  final ValueChanged<SessionFileChange> onOpenFile;

  const SessionChangesBar({
    super.key,
    required this.changes,
    this.pendingCommentCount = 0,
    required this.isDark,
    this.badgeText,
    this.embeddedInComposer = false,
    required this.onOpenReview,
    required this.onOpenFile,
  });

  @override
  State<SessionChangesBar> createState() => _SessionChangesBarState();
}

class _SessionChangesBarState extends State<SessionChangesBar> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final changes = widget.changes;
    if (changes.totalFiles <= 0 || changes.files.isEmpty) {
      return const SizedBox.shrink();
    }

    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final bgColor = widget.embeddedInComposer
        ? (isDark ? AppColors.darkCard : AppColors.lightCard)
        : (isDark ? AppColors.darkSurface : AppColors.lightSurface);
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final addFg = AppColors.diffAddFg(isDark);
    final delFg = AppColors.diffDelFg(isDark);

    Widget buildExpandedFileList() {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 175),
        child: ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: changes.files.length,
          itemBuilder: (ctx, idx) {
            final f = changes.files[idx];
            return InkWell(
              onTap: () => widget.onOpenFile(f),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      FileUtils.getFileIconData(f.fileName, false),
                      size: 15,
                      color: FileUtils.getFileIconColor(f.fileName, false, context),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      f.fileName,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontFamily: AppFonts.codeFontFamily,
                        fontFamilyFallback: AppFonts.codeFallbacks,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    if (f.directory.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          f.directory,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFamily: AppFonts.codeFontFamily,
                            fontFamilyFallback: AppFonts.codeFallbacks,
                            color: textTertiary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ] else
                      const Spacer(),
                    const SizedBox(width: 8),
                    Text(
                      '+${f.addedLines}',
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: AppFonts.codeFontFamily,
                        fontFamilyFallback: AppFonts.codeFallbacks,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: addFg,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '-${f.removedLines}',
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: AppFonts.codeFontFamily,
                        fontFamilyFallback: AppFonts.codeFallbacks,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: delFg,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    }

    if (widget.embeddedInComposer) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: bgColor,
            child: InkWell(
              key: const ValueKey('composer_changes_strip'),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: borderColor, width: 1.0)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.code_rounded, size: 15, color: textSecondary),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              context.l10n.wsChangesBarTitle(changes.totalFiles),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [FontFeature.tabularFigures()],
                                color: textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '+${changes.totalAdded}',
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: AppFonts.codeFontFamily,
                              fontFamilyFallback: AppFonts.codeFallbacks,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: addFg,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '-${changes.totalRemoved}',
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: AppFonts.codeFontFamily,
                              fontFamilyFallback: AppFonts.codeFallbacks,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: delFg,
                            ),
                          ),
                          const SizedBox(width: 4),
                          AnimatedRotation(
                            turns: _expanded ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      key: const ValueKey('composer_open_review_btn'),
                      onTap: widget.onOpenReview,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        child: Text(
                          widget.pendingCommentCount > 0
                              ? context.l10n.wsChangesBarReviewCount(widget.pendingCommentCount)
                              : context.l10n.wsChangesBarReview,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: widget.pendingCommentCount > 0 ? primary : textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                        child: buildExpandedFileList(),
                      ),
                      Divider(height: 1, thickness: 1.0, color: borderColor),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(10),
              bottom: Radius.circular(_expanded ? 0 : 10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            widget.badgeText ?? context.l10n.wsReviewScopeLatest,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            context.l10n.wsChangesBarFileCount(changes.totalFiles),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '+${changes.totalAdded}',
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: AppFonts.codeFontFamily,
                            fontFamilyFallback: AppFonts.codeFallbacks,
                            fontWeight: FontWeight.bold,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: addFg,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '-${changes.totalRemoved}',
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: AppFonts.codeFontFamily,
                            fontFamilyFallback: AppFonts.codeFallbacks,
                            fontWeight: FontWeight.bold,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: delFg,
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: _expanded ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 200),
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
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: widget.onOpenReview,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      side: BorderSide(
                        color: widget.pendingCommentCount > 0 ? primary : borderColor,
                        width: 1.0,
                      ),
                      backgroundColor: widget.pendingCommentCount > 0
                          ? primary.withValues(alpha: 0.14)
                          : (isDark ? AppColors.darkCard : Colors.white),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    icon: Icon(
                      Icons.rate_review_outlined,
                      size: 14,
                      color: widget.pendingCommentCount > 0 ? primary : textSecondary,
                    ),
                    label: Text(
                      widget.pendingCommentCount > 0
                          ? context.l10n.wsChangesBarReviewCount(widget.pendingCommentCount)
                          : context.l10n.wsChangesBarReview,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: widget.pendingCommentCount > 0 ? primary : textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Divider(height: 1, thickness: 1.0, color: borderColor),
                      buildExpandedFileList(),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
