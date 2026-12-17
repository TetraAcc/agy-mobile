import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/quote_item.dart';
import '../l10n/l10n_ext.dart';
import '../theme/app_colors.dart';
import 'app_top_toast.dart';

typedef QuoteDraftCallback = void Function(QuoteDraftItem item);

/// Unified selectable wrapper that enables cross-paragraph text selection and
/// injects "引用" (Quote) and "标注" (Annotate) actions into both:
/// 1) Mobile/tablet native selection toolbar (`contextMenuBuilder`);
/// 2) Desktop/Web mouse-drag release floating capsule toolbar (`OverlayEntry`).
class SelectionQuoteArea extends StatefulWidget {
  final Widget child;
  final String sourceLabel;
  final bool isDark;
  final QuoteDraftCallback? onAddQuote;
  final bool enabled;

  const SelectionQuoteArea({
    super.key,
    required this.child,
    required this.sourceLabel,
    required this.isDark,
    this.onAddQuote,
    this.enabled = true,
  });

  @override
  State<SelectionQuoteArea> createState() => _SelectionQuoteAreaState();
}

class _SelectionQuoteAreaState extends State<SelectionQuoteArea> {
  String _selectedText = '';
  OverlayEntry? _floatingBarEntry;
  bool _pointerDraggingWithMouse = false;
  bool _hoveringFloatingBar = false;
  bool _interactingWithFloatingBar = false;
  Offset _lastPointerUpGlobal = Offset.zero;

  @override
  void dispose() {
    _removeFloatingBar();
    super.dispose();
  }

  void _removeFloatingBar() {
    _hoveringFloatingBar = false;
    _interactingWithFloatingBar = false;
    final entry = _floatingBarEntry;
    _floatingBarEntry = null;
    if (entry != null && entry.mounted) {
      entry.remove();
    }
  }

  String _makeQuoteId() =>
      'q_${DateTime.now().microsecondsSinceEpoch}_${_selectedText.hashCode}';

  void _commitQuote(String rawText, {String note = ''}) {
    final text = rawText.trim();
    if (text.isEmpty || widget.onAddQuote == null) return;
    HapticFeedback.lightImpact();
    widget.onAddQuote!(
      QuoteDraftItem(
        id: _makeQuoteId(),
        source: widget.sourceLabel,
        excerpt: text,
        note: note.trim(),
      ),
    );
    AppTopToast.show(
      context,
      note.trim().isNotEmpty ? context.l10n.chatQuoteAddedNoteToast : context.l10n.chatQuoteAddedToast,
      duration: const Duration(milliseconds: 1400),
    );
  }

  Future<void> _openAnnotateDialog(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || widget.onAddQuote == null) return;
    final note = await showQuoteAnnotationDialog(
      context,
      source: widget.sourceLabel,
      excerpt: text,
      isDark: widget.isDark,
    );
    if (note == null || !mounted) return;
    _commitQuote(text, note: note);
  }

  void _showDesktopFloatingBar(Offset globalPos) {
    _removeFloatingBar();
    final text = _selectedText.trim();
    if (text.isEmpty || widget.onAddQuote == null || !mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true) ??
        Overlay.maybeOf(context);
    if (overlay == null) return;

    final theme = Theme.of(context);
    final isDark = widget.isDark;
    final primary = theme.colorScheme.primary;
    final onPrimary = AppColors.accentForeground(isDark, primary);
    final screenSize = MediaQuery.sizeOf(context);

    const barWidth = 196.0;
    const barHeight = 36.0;
    final left =
        (globalPos.dx - barWidth / 2).clamp(12.0, (screenSize.width - barWidth - 12.0).clamp(12.0, screenSize.width));
    final top = (globalPos.dy - barHeight - 14.0).clamp(
      MediaQuery.paddingOf(context).top + 10.0,
      (screenSize.height - barHeight - 16.0).clamp(10.0, screenSize.height),
    );

    final entry = OverlayEntry(
      builder: (ctx) {
        return Positioned(
          left: left,
          top: top,
          child: MouseRegion(
            onEnter: (_) => _hoveringFloatingBar = true,
            onExit: (_) {
              _hoveringFloatingBar = false;
              if (_selectedText.trim().isEmpty && !_interactingWithFloatingBar) {
                _removeFloatingBar();
              }
            },
            child: Listener(
              onPointerDown: (_) => _interactingWithFloatingBar = true,
              onPointerUp: (_) {
                Future<void>.delayed(const Duration(milliseconds: 120), () {
                  _interactingWithFloatingBar = false;
                });
              },
              child: Theme(
                data: theme,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    key: const ValueKey('selection_quote_floating_bar'),
                    height: barHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkCard : AppColors.lightSurface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: isDark
                            ? AppColors.darkBorderStrong
                            : AppColors.lightBorderStrong,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          key: const ValueKey('selection_quote_action_btn'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            final snapshot = text;
                            _removeFloatingBar();
                            _commitQuote(snapshot);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: primary,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.format_quote_rounded, size: 13.5, color: onPrimary),
                                const SizedBox(width: 4),
                                Text(
                                  context.l10n.chatQuoteAction,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: onPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          key: const ValueKey('selection_annotate_action_btn'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            final snapshot = text;
                            _removeFloatingBar();
                            unawaited(_openAnnotateDialog(snapshot));
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: isDark ? 0.18 : 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.edit_note_rounded, size: 14, color: primary),
                                const SizedBox(width: 3),
                                Text(
                                  context.l10n.chatQuoteAnnotateAction,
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
                        const SizedBox(width: 2),
                        InkWell(
                          key: const ValueKey('selection_copy_action_btn'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: text));
                            _removeFloatingBar();
                            AppTopToast.show(
                              context,
                              context.l10n.chatQuoteCopiedToast,
                              duration: const Duration(milliseconds: 1400),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            child: Text(
                              context.l10n.commonCopy,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.lightTextSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    _floatingBarEntry = entry;
    overlay.insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _removeFloatingBar();
        _pointerDraggingWithMouse = event.kind == PointerDeviceKind.mouse ||
            event.kind == PointerDeviceKind.trackpad;
      },
      onPointerUp: (event) {
        if (!_pointerDraggingWithMouse) return;
        _pointerDraggingWithMouse = false;
        _lastPointerUpGlobal = event.position;
        if (event.buttons != 0) return;
        Future<void>.delayed(const Duration(milliseconds: 40), () {
          if (!mounted) return;
          if (_selectedText.trim().isNotEmpty && widget.onAddQuote != null) {
            _showDesktopFloatingBar(_lastPointerUpGlobal);
          }
        });
      },
      child: SelectionArea(
        onSelectionChanged: (content) {
          final next = content?.plainText.trim() ?? '';
          _selectedText = next;
          if (next.isEmpty && !_hoveringFloatingBar && !_interactingWithFloatingBar) {
            _removeFloatingBar();
          }
        },
        contextMenuBuilder: (ctx, selectableRegionState) {
          final baseItems = selectableRegionState.contextMenuButtonItems;
          final currentText = _selectedText.trim();
          final customItems = <ContextMenuButtonItem>[
            if (widget.onAddQuote != null && currentText.isNotEmpty) ...[
              ContextMenuButtonItem(
                label: context.l10n.chatQuoteAction,
                onPressed: () {
                  final snapshot = currentText;
                  selectableRegionState.hideToolbar();
                  selectableRegionState.clearSelection();
                  _removeFloatingBar();
                  _commitQuote(snapshot);
                },
              ),
              ContextMenuButtonItem(
                label: context.l10n.chatQuoteAnnotateAction,
                onPressed: () {
                  final snapshot = currentText;
                  selectableRegionState.hideToolbar();
                  selectableRegionState.clearSelection();
                  _removeFloatingBar();
                  unawaited(_openAnnotateDialog(snapshot));
                },
              ),
            ],
            ...baseItems,
          ];
          return AdaptiveTextSelectionToolbar.buttonItems(
            anchors: selectableRegionState.contextMenuAnchors,
            buttonItems: customItems,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Compact dialog for writing an annotation note attached to a quoted excerpt.
Future<String?> showQuoteAnnotationDialog(
  BuildContext context, {
  required String source,
  required String excerpt,
  required bool isDark,
  String initialNote = '',
}) async {
  final controller = TextEditingController(text: initialNote);
  final primary = Theme.of(context).colorScheme.primary;
  final onPrimary = AppColors.accentForeground(isDark, primary);
  final bg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
  final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
  final border = isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong;
  final textPrimary =
      isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
  final textSecondary =
      isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

  final result = await showDialog<String>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        backgroundColor: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
        titlePadding: const EdgeInsets.fromLTRB(18, 16, 14, 8),
        contentPadding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        title: Row(
          children: [
            Icon(Icons.edit_note_rounded, size: 19, color: primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                source.trim().isNotEmpty ? context.l10n.chatQuoteDialogTitleWithSource(source) : context.l10n.chatQuoteDialogTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border(
                    left: BorderSide(color: primary, width: 3),
                  ),
                ),
                child: Text(
                  excerpt.trim(),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('quote_annotation_input'),
                controller: controller,
                autofocus: true,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.done,
                style: TextStyle(fontSize: 13.5, color: textPrimary),
                decoration: InputDecoration(
                  hintText: context.l10n.chatQuoteDialogHint,
                  hintStyle: TextStyle(
                    fontSize: 12.5,
                    color: isDark
                        ? AppColors.darkTextTertiary
                        : AppColors.lightTextTertiary,
                  ),
                  filled: true,
                  fillColor: isDark ? AppColors.darkBg : AppColors.lightBg,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: primary, width: 1.3),
                  ),
                ),
                onSubmitted: (val) => Navigator.of(ctx).pop(val.trim()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('quote_annotation_confirm_btn'),
            style: FilledButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: onPrimary,
            ),
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(context.l10n.chatQuoteDialogConfirm),
          ),
        ],
      );
    },
  );
  controller.dispose();
  return result;
}
