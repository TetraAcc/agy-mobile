import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/selection_quote_area.dart';
import '../chat/markdown_message_body.dart';

class BtwMessageItem {
  final String role; // 'user' | 'assistant'
  final String content;
  final String thinking;
  final String model;
  final bool isError;
  final bool isStreaming;

  const BtwMessageItem({
    required this.role,
    required this.content,
    this.thinking = '',
    this.model = '',
    this.isError = false,
    this.isStreaming = false,
  });

  bool get isUser => role == 'user';
}

class BtwBranchItem {
  final String branchId;
  final String title;
  final double updatedAt;
  final int stepCount;
  final bool isRunning;

  const BtwBranchItem({
    required this.branchId,
    required this.title,
    this.updatedAt = 0.0,
    this.stepCount = 0,
    this.isRunning = false,
  });
}

/// Side-question (/btw) panel embedded in the desktop workspace or mobile sheet.
class BtwPanel extends StatefulWidget {
  final bool isDark;
  final bool canWrite;
  final bool isBusy;
  final List<BtwMessageItem> items;
  final Future<void> Function(String question) onSendQuestion;
  final VoidCallback onClear;
  final ValueChanged<String>? onCopyToMainInput;
  final bool supportsNativeBranches;
  final List<BtwBranchItem> branches;
  final String? activeBranchId;
  final VoidCallback? onNewBranch;
  final ValueChanged<String>? onSelectBranch;
  final ValueChanged<String>? onDeleteBranch;
  final VoidCallback? onStop;
  final QuoteDraftCallback? onAddQuote;

  const BtwPanel({
    super.key,
    required this.isDark,
    required this.canWrite,
    required this.isBusy,
    required this.items,
    required this.onSendQuestion,
    required this.onClear,
    this.onCopyToMainInput,
    this.supportsNativeBranches = false,
    this.branches = const [],
    this.activeBranchId,
    this.onNewBranch,
    this.onSelectBranch,
    this.onDeleteBranch,
    this.onStop,
    this.onAddQuote,
  });

  @override
  State<BtwPanel> createState() => _BtwPanelState();
}

class _BtwPanelState extends State<BtwPanel> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final Set<int> _expandedThinkingIndices = <int>{};

  @override
  void didUpdateWidget(covariant BtwPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.length != oldWidget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.isBusy || !widget.canWrite) return;
    _controller.clear();
    await widget.onSendQuestion(text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = widget.isDark;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final primary = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: surface,
            border: Border(bottom: BorderSide(color: borderColor)),
          ),
          child: Row(
            children: [
              Icon(Icons.bolt_rounded, size: 15, color: primary),
              const SizedBox(width: 6),
              if (widget.supportsNativeBranches) ...[
                Expanded(
                  child: PopupMenuButton<String>(
                    tooltip: l10n.btwBranchMenuTooltip,
                    padding: EdgeInsets.zero,
                    onSelected: (bid) => widget.onSelectBranch?.call(bid),
                    itemBuilder: (_) {
                      if (widget.branches.isEmpty) {
                        return [
                          PopupMenuItem<String>(
                            enabled: false,
                            value: '',
                            child: Text(l10n.btwNoBranches, style: const TextStyle(fontSize: 12)),
                          ),
                        ];
                      }
                      return widget.branches.map((b) {
                        final isSel = b.branchId == widget.activeBranchId;
                        return PopupMenuItem<String>(
                          value: b.branchId,
                          child: Row(
                            children: [
                              Icon(
                                isSel ? Icons.check_rounded : Icons.call_split_rounded,
                                size: 14,
                                color: isSel ? primary : textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  b.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSel ? FontWeight.w600 : FontWeight.w400,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              () {
                                final active = widget.branches.where((b) => b.branchId == widget.activeBranchId).firstOrNull;
                                if (active != null) return active.title;
                                return widget.branches.isEmpty
                                    ? l10n.btwBranchNativeHint
                                    : l10n.btwBranchNewCount(widget.branches.length);
                              }(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: textPrimary),
                            ),
                          ),
                          Icon(Icons.expand_more_rounded, size: 15, color: textSecondary),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: const ValueKey('btw_new_branch_btn'),
                  tooltip: l10n.btwNewBranchTooltip,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  padding: EdgeInsets.zero,
                  onPressed: widget.isBusy ? null : widget.onNewBranch,
                  icon: Icon(Icons.add_rounded, size: 16, color: textSecondary),
                ),
                if (widget.activeBranchId != null && widget.activeBranchId!.isNotEmpty)
                  IconButton(
                    key: const ValueKey('btw_delete_branch_btn'),
                    tooltip: l10n.btwDeleteBranchTooltip,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    padding: EdgeInsets.zero,
                    onPressed: widget.isBusy
                        ? null
                        : () => widget.onDeleteBranch?.call(widget.activeBranchId!),
                    icon: Icon(Icons.delete_outline_rounded, size: 15, color: textSecondary),
                  ),
              ] else ...[
                Expanded(
                  child: Text(
                    l10n.btwNonNativeBanner,
                    style: TextStyle(fontSize: 11.5, color: textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.items.isNotEmpty)
                  TextButton(
                    onPressed: widget.isBusy ? null : widget.onClear,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(l10n.btwClear, style: const TextStyle(fontSize: 11.5)),
                  ),
              ],
            ],
          ),
        ),
        Expanded(
          child: widget.items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.forum_outlined,
                          size: 28,
                          color: isDark ? Colors.white24 : Colors.black26,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.btwEmptyTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.btwEmptyDesc,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: textSecondary, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  itemCount: widget.items.length + (widget.isBusy ? 1 : 0),
                  itemBuilder: (ctx, idx) {
                    if (idx >= widget.items.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(strokeWidth: 2, color: primary),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.btwThinkingStreaming,
                              style: TextStyle(fontSize: 12, color: textSecondary),
                            ),
                          ],
                        ),
                      );
                    }
                    final item = widget.items[idx];
                    if (item.isUser) {
                      return Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10, left: 32),
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.darkUserBubble : AppColors.lightUserBubble,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderColor),
                          ),
                          child: Text(
                            item.content,
                            style: TextStyle(fontSize: 13, color: textPrimary, height: 1.45),
                          ),
                        ),
                      );
                    }
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: item.isError
                              ? AppColors.statusRed(isDark).withValues(alpha: 0.45)
                              : borderColor,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (item.thinking.isNotEmpty) ...[
                            InkWell(
                              onTap: () {
                                setState(() {
                                  if (_expandedThinkingIndices.contains(idx)) {
                                    _expandedThinkingIndices.remove(idx);
                                  } else {
                                    _expandedThinkingIndices.add(idx);
                                  }
                                });
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _expandedThinkingIndices.contains(idx)
                                          ? Icons.expand_less_rounded
                                          : Icons.chevron_right_rounded,
                                      size: 14,
                                      color: textTertiary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      l10n.btwThinkingLabel,
                                      style: TextStyle(fontSize: 11, color: textTertiary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_expandedThinkingIndices.contains(idx))
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(top: 4, bottom: 8),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Text(
                                  item.thinking,
                                  style: TextStyle(fontSize: 11.5, color: textSecondary, height: 1.4),
                                ),
                              ),
                          ],
                          () {
                            final body = MarkdownMessageBody(
                              text: item.content.isEmpty && item.isStreaming ? l10n.btwGenerating : item.content,
                              isDark: isDark,
                              resolveMediaUrl: (p) => p,
                              onOpenUrl: (_) {},
                              onDownloadPath: (_) {},
                            );
                            if (widget.onAddQuote == null || item.content.isEmpty) return body;
                            return SelectionQuoteArea(
                              sourceLabel: context.l10n.btwTitle,
                              isDark: isDark,
                              onAddQuote: widget.onAddQuote,
                              child: body,
                            );
                          }(),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (widget.onCopyToMainInput != null && !item.isError)
                                InkWell(
                                  onTap: () => widget.onCopyToMainInput!(item.content),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    child: Text(
                                      l10n.btwCopyToMain,
                                      style: TextStyle(fontSize: 11, color: primary),
                                    ),
                                  ),
                                ),
                              InkWell(
                                onTap: () {
                                  Clipboard.setData(ClipboardData(text: item.content));
                                  AppTopToast.show(
                                    context,
                                    l10n.btwCopiedToast,
                                    duration: const Duration(milliseconds: 1500),
                                  );
                                },
                                borderRadius: BorderRadius.circular(4),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  child: Text(
                                    l10n.btwCopy,
                                    style: TextStyle(fontSize: 11, color: textTertiary),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          decoration: BoxDecoration(
            color: surface,
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('btw_panel_input'),
                  controller: _controller,
                  enabled: widget.canWrite && !widget.isBusy,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submit(),
                  style: TextStyle(fontSize: 13, color: textPrimary),
                  decoration: InputDecoration(
                    hintText: widget.canWrite ? l10n.btwHint : l10n.btwReadOnlyHint,
                    hintStyle: TextStyle(fontSize: 12.5, color: textTertiary),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    filled: true,
                    fillColor: cardBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: borderColor),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (widget.isBusy)
                IconButton.filled(
                  key: const ValueKey('btw_panel_stop_btn'),
                  tooltip: l10n.btwStopTooltip,
                  onPressed: widget.onStop,
                  icon: const Icon(Icons.stop_rounded, size: 18),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.statusRed(isDark),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(36, 36),
                    padding: EdgeInsets.zero,
                  ),
                )
              else
                IconButton.filled(
                  key: const ValueKey('btw_panel_send_btn'),
                  onPressed: widget.canWrite ? _submit : null,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(36, 36),
                    padding: EdgeInsets.zero,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
