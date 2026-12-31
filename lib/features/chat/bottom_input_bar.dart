import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/composer_prefs.dart';
import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/platform/desktop_window_service.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/motion_tokens.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/widgets/tactile_scale.dart';
import '../../models/models.dart';
import 'attachment_preview_bar.dart';
import 'context_window_indicator.dart';
import 'model_brand_icon.dart';

class BottomInputBar extends StatefulWidget {
  final TextEditingController inputController;
  final bool isConnected;
  final bool isThinking;
  final bool canWrite;
  final bool isDark;
  final double maxContentWidth;
  final Widget? approvalBar;
  final Widget? changesBar;
  final Widget? queueBar;
  final Widget? outboxBar;
  final Widget? mentionBar;
  final Widget? quoteBar;
  final bool hasPendingQuotes;
  final String queueMode;
  final String sendKey;
  final List<UploadedAttachment> pendingAttachments;
  final ValueChanged<int> onRemoveAttachment;
  final VoidCallback onShowAddContext;
  final VoidCallback onSendMessage;
  final VoidCallback onStopTask;
  final ValueChanged<PickedLocalFile>? onInsertRichContent;
  final VoidCallback? onPasteRichFromDesktop;
  final String activeModelLabel;
  final String activeModelBrand;
  final bool isOrchestratorModel;
  final String activeModeBadge;
  final String activeEffortBadge;
  final String selectedMode;
  final ValueChanged<String>? onSelectMode;
  final bool showAcceptEditsMode;
  final bool supportsToolApproval;
  final bool isModelSwitchPending;
  final VoidCallback? onPickModel;
  final ContextWindowUsage? contextWindow;
  final VoidCallback? onRunCompact;

  const BottomInputBar({
    super.key,
    required this.inputController,
    required this.isConnected,
    required this.isThinking,
    this.canWrite = true,
    required this.isDark,
    this.maxContentWidth = 780.0,
    this.approvalBar,
    this.changesBar,
    this.queueBar,
    this.outboxBar,
    this.mentionBar,
    this.quoteBar,
    this.hasPendingQuotes = false,
    this.queueMode = ComposerPrefs.queueModeQueue,
    this.sendKey = ComposerPrefs.sendKeyEnter,
    required this.pendingAttachments,
    required this.onRemoveAttachment,
    required this.onShowAddContext,
    required this.onSendMessage,
    required this.onStopTask,
    this.onInsertRichContent,
    this.onPasteRichFromDesktop,
    this.activeModelLabel = '',
    this.activeModelBrand = '',
    this.isOrchestratorModel = false,
    this.activeModeBadge = '',
    this.activeEffortBadge = '',
    this.selectedMode = 'auto',
    this.onSelectMode,
    this.showAcceptEditsMode = false,
    this.supportsToolApproval = true,
    this.isModelSwitchPending = false,
    this.onPickModel,
    this.contextWindow,
    this.onRunCompact,
  });

  @override
  State<BottomInputBar> createState() => _BottomInputBarState();
}

class _BottomInputBarState extends State<BottomInputBar> {
  late final FocusNode _focusNode;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(onKeyEvent: _handleKeyEvent);
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (_isFocused != _focusNode.hasFocus) {
      setState(() => _isFocused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  bool get _hasDraft =>
      widget.inputController.text.trim().isNotEmpty ||
      widget.pendingAttachments.isNotEmpty ||
      widget.hasPendingQuotes;

  bool get _isCtrlEnter => widget.sendKey == ComposerPrefs.sendKeyCtrlEnter;

  bool get _isTouchMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  String _extFromMime(String mimeType) {
    final lower = mimeType.toLowerCase();
    if (lower.contains('jpeg') || lower.contains('jpg')) return 'jpg';
    if (lower.contains('webp')) return 'webp';
    if (lower.contains('gif')) return 'gif';
    return 'png';
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (!widget.isConnected || !widget.canWrite) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final kb = HardwareKeyboard.instance;
    final shift = kb.isShiftPressed;
    final ctrl = kb.isControlPressed || kb.isMetaPressed;
    final alt = kb.isAltPressed;

    if (DesktopWindowService.isWindowsDesktop &&
        event.logicalKey == LogicalKeyboardKey.keyV &&
        ctrl &&
        !shift &&
        !alt) {
      widget.onPasteRichFromDesktop?.call();
      return KeyEventResult.ignored;
    }

    if (event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }

    // Never intercept Enter while CJK/IME composition is active (confirming candidates).
    final composing = widget.inputController.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }

    final shouldSend = _isCtrlEnter ? (ctrl && !alt) : (!shift && !ctrl && !alt);
    if (shouldSend) {
      if (_hasDraft) {
        widget.onSendMessage();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final inputEnabled = widget.isConnected && widget.canWrite;
    final isQueueMode = widget.queueMode != ComposerPrefs.queueModeImmediate;
    final primary = Theme.of(context).colorScheme.primary;

    final isWide = ResponsiveLayout.useDesktopWorkbench(context);

    final l10n = context.l10n;
    final String hintText;
    if (!widget.isConnected) {
      hintText = l10n.chatInputConnectNodeHint;
    } else if (!widget.canWrite) {
      hintText = l10n.chatInputReadOnlyHint;
    } else if (widget.isThinking) {
      hintText = isQueueMode ? l10n.chatInputRunningQueueHint : l10n.chatInputRunningSteerHint;
    } else if (_isCtrlEnter && !_isTouchMobile) {
      hintText = l10n.chatInputCtrlEnterHint;
    } else if (isWide && !_isTouchMobile) {
      hintText = l10n.chatInputEnterHint;
    } else {
      hintText = l10n.chatInputDefaultHint;
    }

    final tokens = context.surfaces;
    final composerBg = tokens.elevatedBg;
    final composerBorder = _isFocused
        ? primary.withValues(alpha: isDark ? 0.55 : 0.50)
        : tokens.hairline;
    final isCompactKeyboard = ResponsiveLayout.isCompactHeightKeyboardOpen(context);
    final textPrimary = tokens.textPrimary;
    final textSecondary = tokens.textSecondary;
    final textTertiary = tokens.textTertiary;
    final hairlineBorder = tokens.hairline;

    return Container(
      color: tokens.canvasBg,
      padding: isCompactKeyboard
          ? const EdgeInsets.fromLTRB(12, 2, 12, 4)
          : (isWide
              ? const EdgeInsets.fromLTRB(20, 6, 20, 16)
              : const EdgeInsets.fromLTRB(12, 4, 12, 10)),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.maxContentWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: MotionTokens.medium,
                  curve: MotionTokens.curveStandard,
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.approvalBar != null) widget.approvalBar!,
                      if (widget.mentionBar != null) widget.mentionBar!,
                      if (widget.queueBar != null) widget.queueBar!,
                      if (widget.outboxBar != null) widget.outboxBar!,
                      if (widget.quoteBar != null) widget.quoteBar!,
                      if (widget.pendingAttachments.isNotEmpty)
                        AttachmentPreviewBar(
                          attachments: widget.pendingAttachments,
                          onRemove: widget.onRemoveAttachment,
                          isDark: isDark,
                        ),
                    ],
                  ),
                ),
                AnimatedContainer(
                  duration: MotionTokens.medium,
                  curve: MotionTokens.curveStandard,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: composerBg,
                    borderRadius: BorderRadius.circular(tokens.radiusLg),
                    border: Border.all(color: composerBorder, width: 1.0),
                    boxShadow: [
                      if (isWide) ...tokens.composerShadows,
                      if (_isFocused)
                        BoxShadow(
                          color: tokens.focusRingColor,
                          spreadRadius: tokens.focusRingSpread,
                          blurRadius: 0,
                        ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSize(
                        duration: MotionTokens.medium,
                        curve: MotionTokens.curveStandard,
                        alignment: Alignment.topCenter,
                        child: widget.changesBar ?? const SizedBox(width: double.infinity),
                      ),
                      Padding(
                        padding: isCompactKeyboard
                            ? const EdgeInsets.fromLTRB(14, 7, 10, 6)
                            : const EdgeInsets.fromLTRB(16, 12, 12, 10),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(
                              focusNode: _focusNode,
                              controller: widget.inputController,
                              enabled: inputEnabled,
                              minLines: 1,
                              maxLines: isCompactKeyboard ? 3 : 6,
                              keyboardType: TextInputType.multiline,
                              textInputAction: (_isTouchMobile || _isCtrlEnter)
                                  ? TextInputAction.newline
                                  : TextInputAction.send,
                              contentInsertionConfiguration:
                                  (widget.onInsertRichContent != null && inputEnabled)
                                      ? ContentInsertionConfiguration(
                                          allowedMimeTypes: const <String>[
                                            'image/png',
                                            'image/jpeg',
                                            'image/webp',
                                            'image/gif',
                                          ],
                                          onContentInserted: (KeyboardInsertedContent content) {
                                            final data = content.data;
                                            if (data == null || data.isEmpty) return;
                                            final ext = _extFromMime(content.mimeType);
                                            widget.onInsertRichContent!(
                                              PickedLocalFile(
                                                filename:
                                                    'ime_image_${DateTime.now().millisecondsSinceEpoch}.$ext',
                                                bytes: data,
                                                isImage: true,
                                              ),
                                            );
                                          },
                                        )
                                      : null,
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: tokens.bodyFontSize,
                                height: tokens.bodyLineHeight,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: hintText,
                                hintStyle: TextStyle(
                                  color: textTertiary,
                                  fontSize: tokens.bodyFontSize - 0.5,
                                ),
                                filled: false,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                              ),
                              onSubmitted: (_) {
                                if (!_isTouchMobile && inputEnabled && !_isCtrlEnter && _hasDraft) {
                                  widget.onSendMessage();
                                }
                              },
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                TactileScale(
                                  enabled: widget.isConnected,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: widget.isConnected
                                        ? () {
                                            HapticFeedback.selectionClick();
                                            widget.onShowAddContext();
                                          }
                                        : null,
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        color: Colors.transparent,
                                      ),
                                      child: Icon(
                                        Icons.add_rounded,
                                        color: widget.isConnected
                                            ? textSecondary
                                            : textTertiary.withValues(alpha: 0.45),
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                                if (widget.onPickModel != null && widget.isConnected) ...[
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Tooltip(
                                        message: widget.isModelSwitchPending
                                            ? l10n.chatModelPendingSwitch(widget.activeModelLabel)
                                            : (widget.activeModelLabel.isNotEmpty
                                                ? l10n.chatModelCurrentTooltip(widget.activeModelLabel)
                                                : l10n.chatModelSelectTooltip),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: widget.onPickModel,
                                          child: Container(
                                            height: 32,
                                            padding: const EdgeInsets.symmetric(horizontal: 10),
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(8),
                                              color: widget.isModelSwitchPending
                                                  ? primary.withValues(alpha: isDark ? 0.14 : 0.10)
                                                  : tokens.cardBg,
                                              border: Border.all(
                                                color: widget.isModelSwitchPending
                                                    ? primary.withValues(alpha: 0.5)
                                                    : hairlineBorder,
                                                width: 0.9,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (widget.isModelSwitchPending) ...[
                                                  Icon(
                                                    Icons.swap_horiz_rounded,
                                                    size: 13,
                                                    color: primary,
                                                  ),
                                                  const SizedBox(width: 5),
                                                ] else if (widget.activeModelBrand.isNotEmpty) ...[
                                                  ModelBrandIcon(
                                                    brand: widget.activeModelBrand,
                                                    size: 14,
                                                    isOrchestrator: widget.isOrchestratorModel,
                                                  ),
                                                  const SizedBox(width: 5),
                                                ],
                                                Flexible(
                                                  child: Text(
                                                    widget.isModelSwitchPending
                                                        ? l10n.chatModelSwitchChip(widget.activeModelLabel)
                                                        : (widget.activeModelLabel.isNotEmpty
                                                            ? widget.activeModelLabel
                                                            : l10n.chatModelSwitchLabel),
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w500,
                                                      color: widget.isModelSwitchPending
                                                          ? primary
                                                          : textSecondary,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (widget.activeModeBadge.isNotEmpty) ...[
                                                  const SizedBox(width: 5),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: primary.withValues(alpha: isDark ? 0.16 : 0.12),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      widget.activeModeBadge,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: primary,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                if (widget.activeEffortBadge.isNotEmpty) ...[
                                                  const SizedBox(width: 4),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: primary.withValues(alpha: isDark ? 0.16 : 0.11),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      widget.activeEffortBadge,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: primary,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                const SizedBox(width: 4),
                                                Icon(
                                                  Icons.keyboard_arrow_down_rounded,
                                                  size: 15,
                                                  color: widget.isModelSwitchPending
                                                      ? primary
                                                      : textTertiary,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ] else
                                  const Spacer(),
                                if (widget.onSelectMode != null && widget.isConnected) ...[
                                  Builder(
                                    builder: (_) {
                                      final effectiveMode = (!widget.showAcceptEditsMode &&
                                              widget.selectedMode == 'accept-edits')
                                          ? 'auto'
                                          : widget.selectedMode;
                                      final lang = Localizations.localeOf(context).languageCode;
                                      final autoMenuLabel = !widget.supportsToolApproval
                                          ? switch (lang) {
                                              'zh' => '自动 (Auto · 仅沙箱内)',
                                              'ja' => '自動 (Auto · サンドボックス内のみ)',
                                              _ => 'Auto (Sandbox only)',
                                            }
                                          : l10n.chatModelModeAuto;
                                      final turboMenuLabel = !widget.supportsToolApproval
                                          ? switch (lang) {
                                              'zh' => '极速 (Turbo · 允许沙箱外)',
                                              'ja' => 'ターボ (Turbo · サンドボックス外許可)',
                                              _ => 'Turbo (Allow unsandboxed)',
                                            }
                                          : switch (lang) {
                                              'zh' => '极速 (Turbo · 自动执行命令)',
                                              'ja' => 'ターボ (Turbo · コマンド自動実行)',
                                              _ => 'Turbo (Auto-run commands)',
                                            };
                                      final modeTooltip = (!widget.supportsToolApproval && effectiveMode == 'auto')
                                          ? switch (lang) {
                                              'zh' => '当前节点无交互审批，沙箱外命令会自动拒绝；需执行系统命令请切 Turbo',
                                              'ja' => '対話承認に非対応のためサンドボックス外コマンドは自動拒否されます（Turbo で許可）',
                                              _ => 'No interactive approval on this node; unsandboxed commands auto-deny in Auto mode (use Turbo)',
                                            }
                                          : l10n.hubSelectExecModeTip;
                                      final accentColor = effectiveMode == 'turbo'
                                          ? AppColors.statusAmber(isDark)
                                          : primary;
                                      return PopupMenuButton<String>(
                                        key: const ValueKey('composer_mode_picker'),
                                        tooltip: modeTooltip,
                                        onSelected: widget.onSelectMode,
                                        itemBuilder: (_) => [
                                          PopupMenuItem<String>(
                                            value: 'auto',
                                            child: Text(autoMenuLabel),
                                          ),
                                          PopupMenuItem<String>(
                                            value: 'turbo',
                                            child: Text(turboMenuLabel),
                                          ),
                                          if (widget.showAcceptEditsMode)
                                            PopupMenuItem<String>(
                                              value: 'accept-edits',
                                              child: Text(l10n.chatModelModeAcceptEdits),
                                            ),
                                          PopupMenuItem<String>(
                                            value: 'plan',
                                            child: Text(l10n.chatModelModePlan),
                                          ),
                                        ],
                                        child: Container(
                                          height: 32,
                                          padding: const EdgeInsets.symmetric(horizontal: 10),
                                          decoration: BoxDecoration(
                                            color: effectiveMode != 'auto'
                                                ? accentColor.withValues(alpha: isDark ? 0.16 : 0.10)
                                                : tokens.cardBg,
                                            borderRadius: BorderRadius.circular(tokens.pillRadius),
                                            border: Border.all(
                                              color: effectiveMode != 'auto'
                                                  ? accentColor.withValues(alpha: 0.45)
                                                  : tokens.hairline,
                                              width: 0.9,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                effectiveMode == 'turbo'
                                                    ? Icons.bolt_rounded
                                                    : (effectiveMode == 'plan'
                                                        ? Icons.assignment_outlined
                                                        : (effectiveMode == 'accept-edits'
                                                            ? Icons.edit_note_rounded
                                                            : Icons.auto_awesome_rounded)),
                                                size: 13.5,
                                                color: effectiveMode != 'auto'
                                                    ? accentColor
                                                    : textSecondary,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                switch (effectiveMode) {
                                                  'turbo' => 'Turbo',
                                                  'plan' => l10n.chatModelModePlan,
                                                  'accept-edits' => l10n.chatModelModeAcceptEdits,
                                                  _ => l10n.chatModelModeAuto,
                                                },
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: effectiveMode != 'auto'
                                                      ? accentColor
                                                      : textSecondary,
                                                ),
                                              ),
                                              const SizedBox(width: 2),
                                              Icon(
                                                Icons.keyboard_arrow_down_rounded,
                                                size: 14,
                                                color: effectiveMode != 'auto'
                                                    ? accentColor
                                                    : textTertiary,
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                if (widget.contextWindow != null && widget.contextWindow!.isValid) ...[
                                  ContextWindowRingButton(
                                    usage: widget.contextWindow!,
                                    isDark: isDark,
                                    canCompact: inputEnabled,
                                    onRunCompact: widget.onRunCompact,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: widget.inputController,
                                  builder: (_, val, __) {
                                    final hasTextOrAttach =
                                        val.text.trim().isNotEmpty ||
                                        widget.pendingAttachments.isNotEmpty ||
                                        widget.hasPendingQuotes;
                                    final canSendNow = inputEnabled && hasTextOrAttach;
                                    return AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 200),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeInCubic,
                                      transitionBuilder: (child, anim) => FadeTransition(
                                        opacity: anim,
                                        child: ScaleTransition(
                                          scale: Tween<double>(begin: 0.88, end: 1.0).animate(anim),
                                          child: child,
                                        ),
                                      ),
                                      child: !widget.isThinking
                                          ? KeyedSubtree(
                                              key: const ValueKey('composer_idle_send'),
                                              child: TactileScale(
                                                enabled: canSendNow,
                                                child: Tooltip(
                                                  message: _isCtrlEnter ? l10n.chatSendCtrlEnterTooltip : l10n.chatSendTooltip,
                                                  child: InkWell(
                                                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                                                    onTap: canSendNow ? widget.onSendMessage : null,
                                                    child: AnimatedContainer(
                                                      duration: const Duration(milliseconds: 150),
                                                      curve: Curves.easeOutCubic,
                                                      height: 34,
                                                      padding: isWide
                                                          ? const EdgeInsets.symmetric(horizontal: 16)
                                                          : null,
                                                      width: isWide ? null : 36,
                                                      decoration: BoxDecoration(
                                                        borderRadius: BorderRadius.circular(tokens.radiusMd),
                                                        color: canSendNow
                                                            ? primary
                                                            : (inputEnabled
                                                                ? primary.withValues(alpha: isDark ? 0.16 : 0.11)
                                                                : tokens.cardBg),
                                                        border: canSendNow
                                                            ? null
                                                            : Border.all(
                                                                color: inputEnabled
                                                                    ? primary.withValues(alpha: isDark ? 0.36 : 0.28)
                                                                    : tokens.hairline,
                                                                width: 1.0,
                                                              ),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        mainAxisAlignment: MainAxisAlignment.center,
                                                        children: [
                                                          if (isWide) ...[
                                                            Text(
                                                              l10n.chatSendTooltip,
                                                              style: TextStyle(
                                                                fontSize: 13.5,
                                                                fontWeight: FontWeight.w600,
                                                                color: canSendNow
                                                                    ? tokens.onAccent
                                                                    : (inputEnabled
                                                                        ? primary
                                                                        : textTertiary.withValues(alpha: 0.6)),
                                                              ),
                                                            ),
                                                            const SizedBox(width: 5),
                                                          ],
                                                          AnimatedSlide(
                                                            duration: const Duration(milliseconds: 150),
                                                            curve: Curves.easeOutCubic,
                                                            offset: Offset(0, canSendNow ? -0.05 : 0.0),
                                                            child: Icon(
                                                              Icons.arrow_upward_rounded,
                                                              size: isWide ? 16 : 18,
                                                              color: canSendNow
                                                                  ? tokens.onAccent
                                                                  : (inputEnabled
                                                                      ? primary
                                                                      : textTertiary.withValues(alpha: 0.6)),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            )
                                          : KeyedSubtree(
                                              key: const ValueKey('composer_running_actions'),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (inputEnabled && hasTextOrAttach) ...[
                                                    TactileScale(
                                                      child: Tooltip(
                                                        message: isQueueMode ? l10n.chatQueueTooltip : l10n.chatSteerTooltip,
                                                        child: InkWell(
                                                          borderRadius: BorderRadius.circular(16),
                                                          onTap: widget.onSendMessage,
                                                          child: Container(
                                                            width: 32,
                                                            height: 32,
                                                            decoration: BoxDecoration(
                                                              shape: BoxShape.circle,
                                                              color: primary.withValues(alpha: 0.16),
                                                            ),
                                                            child: Icon(
                                                              isQueueMode
                                                                  ? Icons.playlist_add_rounded
                                                                  : Icons.send_rounded,
                                                              size: 17,
                                                              color: primary,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                  ],
                                                  TactileScale(
                                                    enabled: inputEnabled,
                                                    child: Tooltip(
                                                      message: l10n.chatStopTaskTooltip,
                                                      child: InkWell(
                                                        borderRadius: BorderRadius.circular(999),
                                                        onTap: inputEnabled ? widget.onStopTask : null,
                                                        child: Container(
                                                          width: 32,
                                                          height: 32,
                                                          decoration: BoxDecoration(
                                                            color: isDark
                                                                ? Colors.white.withValues(alpha: 0.06)
                                                                : Colors.black.withValues(alpha: 0.04),
                                                            shape: BoxShape.circle,
                                                            border: Border.all(
                                                              color: isDark
                                                                  ? tokens.hairlineStrong
                                                                  : tokens.textSecondary,
                                                              width: 1.2,
                                                            ),
                                                          ),
                                                          child: Center(
                                                            child: Icon(
                                                              Icons.stop_rounded,
                                                              color: context.surfaces.textPrimary,
                                                              size: 16,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
