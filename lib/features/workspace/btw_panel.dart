import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../chat/markdown_message_body.dart';

class BtwMessageItem {
  final String role; // 'user' | 'assistant'
  final String content;
  final String model;
  final bool isError;

  const BtwMessageItem({
    required this.role,
    required this.content,
    this.model = '',
    this.isError = false,
  });

  bool get isUser => role == 'user';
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

  const BtwPanel({
    super.key,
    required this.isDark,
    required this.canWrite,
    required this.isBusy,
    required this.items,
    required this.onSendQuestion,
    required this.onClear,
    this.onCopyToMainInput,
  });

  @override
  State<BtwPanel> createState() => _BtwPanelState();
}

class _BtwPanelState extends State<BtwPanel> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: surface,
            border: Border(bottom: BorderSide(color: borderColor)),
          ),
          child: Row(
            children: [
              Icon(Icons.bolt_rounded, size: 15, color: primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '旁路提问独立执行，不打断主对话且不写入主历史',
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
                  child: const Text('清空', style: TextStyle(fontSize: 11.5)),
                ),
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
                          '顺便问一句 (/btw)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '主对话正在跑任务或不想打断当前上下文时，可在此或主输入框输入 /btw 问题，快速获得基于当前背景的简明回答。',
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
                              '正在思考旁路回答...',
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
                          MarkdownMessageBody(
                            text: item.content,
                            isDark: isDark,
                            resolveMediaUrl: (p) => p,
                            onOpenUrl: (_) {},
                            onDownloadPath: (_) {},
                          ),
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
                                      '填入主输入框',
                                      style: TextStyle(fontSize: 11, color: primary),
                                    ),
                                  ),
                                ),
                              InkWell(
                                onTap: () {
                                  Clipboard.setData(ClipboardData(text: item.content));
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      const SnackBar(
                                        content: Text('已复制旁路回答'),
                                        duration: Duration(seconds: 1),
                                      ),
                                    );
                                },
                                borderRadius: BorderRadius.circular(4),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  child: Text(
                                    '复制',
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
                    hintText: widget.canWrite ? '顺便问一句...' : '只读权限，无法提问',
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
              IconButton.filled(
                key: const ValueKey('btw_panel_send_btn'),
                onPressed: (widget.canWrite && !widget.isBusy) ? _submit : null,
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
