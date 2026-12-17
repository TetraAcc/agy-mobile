import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';

class AtMentionCandidate {
  final String category; // 'file' | 'session'
  final String title;
  final String subtitle;
  final String insertText;

  const AtMentionCandidate({
    required this.category,
    required this.title,
    this.subtitle = '',
    required this.insertText,
  });
}

class AtMentionPopup extends StatelessWidget {
  final bool isDark;
  final String query;
  final String selectedCategory;
  final ValueChanged<String> onCategoryChanged;
  final List<AtMentionCandidate> items;
  final ValueChanged<AtMentionCandidate> onSelect;
  final VoidCallback onDismiss;

  const AtMentionPopup({
    super.key,
    required this.isDark,
    required this.query,
    required this.selectedCategory,
    required this.onCategoryChanged,
    required this.items,
    required this.onSelect,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final elevated = isDark ? AppColors.darkBg : AppColors.lightBg;
    final border = isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong;
    final hairline = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    Widget buildTab(String id, String label) {
      final active = selectedCategory == id;
      return InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => onCategoryChanged(id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: active ? primary.withValues(alpha: isDark ? 0.16 : 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? primary : textSecondary,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: elevated,
              border: Border(bottom: BorderSide(color: hairline)),
            ),
            child: Row(
              children: [
                buildTab('all', context.l10n.chatMentionAll),
                const SizedBox(width: 4),
                buildTab('file', context.l10n.chatMentionFiles),
                const SizedBox(width: 4),
                buildTab('session', context.l10n.chatMentionSessions),
                const Spacer(),
                if (query.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      '@$query',
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: textTertiary,
                      ),
                    ),
                  ),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: onDismiss,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close_rounded, size: 14, color: textTertiary),
                  ),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Text(
                query.isEmpty ? context.l10n.chatMentionHint : context.l10n.chatMentionNoMatch(query),
                style: TextStyle(fontSize: 12, color: textTertiary),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 184),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: items.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: hairline),
                itemBuilder: (_, idx) {
                  final item = items[idx];
                  final isSession = item.category == 'session';
                  return InkWell(
                    onTap: () => onSelect(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                      child: Row(
                        children: [
                          Icon(
                            isSession ? Icons.chat_bubble_outline_rounded : Icons.description_outlined,
                            size: 14,
                            color: isSession ? const Color(0xFF60A5FA) : primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontFamily: isSession ? null : 'monospace',
                                color: textPrimary,
                              ),
                            ),
                          ),
                          if (item.subtitle.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 130),
                              child: Text(
                                item.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: textTertiary),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
