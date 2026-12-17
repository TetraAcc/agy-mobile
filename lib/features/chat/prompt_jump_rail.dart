import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/generated/app_localizations_zh.dart';
import '../../models/models.dart';

class PromptRailAnchor {
  final int msgIdx;
  final int stepIndex;
  final int turnNumber;
  final String promptText;
  final String replySnippet;
  final String timestampLabel;

  const PromptRailAnchor({
    required this.msgIdx,
    required this.stepIndex,
    required this.turnNumber,
    required this.promptText,
    required this.replySnippet,
    required this.timestampLabel,
  });
}

String _cleanPromptText(String raw, AppLocalizations l10n) {
  var s = raw.replaceAll(RegExp(r'\[用户上传图片:\s*.*?\]\n?'), '').trim();
  s = s.replaceAll(RegExp(r'\[用户上传文件:\s*.*?\]\n?'), '').trim();
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.isEmpty && (raw.contains('[用户上传图片:') || raw.contains('[用户上传文件:'))) {
    return l10n.chatJumpAttachmentPlaceholder;
  }
  return s;
}

String _cleanReplySnippet(String raw, AppLocalizations l10n) {
  return raw
      .replaceAll(RegExp(r'```[\s\S]*?```'), l10n.chatJumpCodeBlockPlaceholder)
      .replaceAll(RegExp(r'[#>*`]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String _formatAnchorTime(String rawTimestamp) {
  final trimmed = rawTimestamp.trim();
  if (trimmed.isEmpty) return '';
  final numeric = num.tryParse(trimmed);
  DateTime? dt;
  if (numeric != null && numeric > 0) {
    final millis = numeric >= 1e11 ? numeric.round() : (numeric * 1000).round();
    dt = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal();
  } else {
    dt = DateTime.tryParse(trimmed)?.toLocal();
  }
  if (dt == null) return '';
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

List<PromptRailAnchor> extractPromptRailAnchors(
  List<AgentMessage> messages, [
  AppLocalizations? l10n,
]) {
  final t = l10n ?? AppLocalizationsZh();
  final anchors = <PromptRailAnchor>[];
  var turn = 0;
  for (var i = 0; i < messages.length; i++) {
    final msg = messages[i];
    if (!msg.isUser) continue;
    final promptText = _cleanPromptText(msg.content, t);
    if (promptText.isEmpty) continue;
    turn++;

    var replySnippet = '';
    for (var j = i + 1; j < messages.length; j++) {
      final next = messages[j];
      if (next.isUser) break;
      final cleaned = _cleanReplySnippet(next.content, t);
      if (cleaned.isNotEmpty) {
        replySnippet = cleaned;
      }
    }
    if (replySnippet.isEmpty) {
      replySnippet = t.chatJumpWaiting;
    }

    anchors.add(
      PromptRailAnchor(
        msgIdx: i,
        stepIndex: msg.stepIndex,
        turnNumber: turn,
        promptText: promptText,
        replySnippet: replySnippet,
        timestampLabel: _formatAnchorTime(msg.timestamp),
      ),
    );
  }
  return anchors;
}

class PromptJumpRail extends StatefulWidget {
  final List<PromptRailAnchor> anchors;
  final int activeAnchorIndex;
  final bool hasMoreHistory;
  final bool isLoadingMore;
  final bool isDark;
  final bool isMobile;
  final bool isScrolling;
  final ValueChanged<PromptRailAnchor> onJumpToAnchor;
  final VoidCallback? onLoadMoreHistory;

  const PromptJumpRail({
    super.key,
    required this.anchors,
    required this.activeAnchorIndex,
    required this.hasMoreHistory,
    this.isLoadingMore = false,
    required this.isDark,
    required this.isMobile,
    this.isScrolling = false,
    required this.onJumpToAnchor,
    this.onLoadMoreHistory,
  });

  @override
  State<PromptJumpRail> createState() => _PromptJumpRailState();
}

class _PromptJumpRailState extends State<PromptJumpRail> {
  final GlobalKey _dotsColumnKey = GlobalKey();
  final GlobalKey _railBoxKey = GlobalKey();

  int? _previewAnchorIndex;
  bool _previewMorePill = false;
  bool _isDragging = false;
  bool _handledByGesture = false;
  bool _dragCancelled = false;
  double _previewCenterY = 0;
  ({int start, int end})? _dragLockedSlice;

  int get _maxVisibleDots => widget.isMobile ? 22 : 34;

  ({int start, int end}) _visibleSlice() {
    final n = widget.anchors.length;
    final maxDots = _maxVisibleDots;
    if (n <= maxDots) return (start: 0, end: n - 1);
    final locked = _dragLockedSlice;
    if (_isDragging &&
        locked != null &&
        locked.start >= 0 &&
        locked.end < n &&
        locked.start <= locked.end) {
      return locked;
    }
    final center = (_previewAnchorIndex ?? widget.activeAnchorIndex).clamp(0, n - 1);
    final half = maxDots ~/ 2;
    var start = (center - half).clamp(0, n - 1);
    var end = start + maxDots - 1;
    if (end >= n) {
      end = n - 1;
      start = (end - maxDots + 1).clamp(0, n - 1);
    }
    return (start: start, end: end);
  }

  void _clearPreview() {
    if (_previewAnchorIndex == null &&
        !_previewMorePill &&
        !_isDragging &&
        !_dragCancelled &&
        _dragLockedSlice == null) {
      return;
    }
    setState(() {
      _previewAnchorIndex = null;
      _previewMorePill = false;
      _isDragging = false;
      _handledByGesture = false;
      _dragCancelled = false;
      _dragLockedSlice = null;
    });
  }

  void _commitPendingJump() {
    final n = widget.anchors.length;
    final cancelled = _dragCancelled;
    final jumpMore = _previewMorePill;
    final targetIdx = _previewAnchorIndex;
    _clearPreview();
    if (cancelled) return;
    if (jumpMore) {
      HapticFeedback.lightImpact();
      widget.onLoadMoreHistory?.call();
    } else if (targetIdx != null && targetIdx >= 0 && targetIdx < n) {
      HapticFeedback.lightImpact();
      widget.onJumpToAnchor(widget.anchors[targetIdx]);
    }
  }

  void _updateScrubAtGlobalPos(Offset globalPos) {
    final railBox = _railBoxKey.currentContext?.findRenderObject() as RenderBox?;
    final dotsBox = _dotsColumnKey.currentContext?.findRenderObject() as RenderBox?;
    if (railBox == null || dotsBox == null || widget.anchors.isEmpty) return;

    final railTopLeft = railBox.localToGlobal(Offset.zero);
    // Require an intentional wide horizontal pull (>140px left of rail) to cancel,
    // so natural thumb arcs on mobile never accidentally suppress the jump.
    final cancelled = (railTopLeft.dx - globalPos.dx) > 140.0;

    final dotsTopLeft = dotsBox.localToGlobal(Offset.zero);
    final dotsHeight = dotsBox.size.height.clamp(1.0, 2000.0);
    final localY = globalPos.dy - dotsTopLeft.dy;
    final localCenterY = globalPos.dy - railTopLeft.dy;

    if (widget.hasMoreHistory && localY < -4.0) {
      if (!_previewMorePill || _dragCancelled != cancelled || (_previewCenterY - localCenterY).abs() > 2) {
        if (!_previewMorePill) HapticFeedback.selectionClick();
        setState(() {
          _previewMorePill = true;
          _previewAnchorIndex = null;
          _dragCancelled = cancelled;
          _previewCenterY = localCenterY;
        });
      }
      return;
    }

    final slice = _visibleSlice();
    final sliceSpan = (slice.end - slice.start).clamp(0, widget.anchors.length - 1);
    final ratio = (localY / dotsHeight).clamp(0.0, 1.0);
    final targetIdx = (slice.start + (ratio * sliceSpan).round())
        .clamp(0, widget.anchors.length - 1);
    if (_previewAnchorIndex != targetIdx ||
        _previewMorePill ||
        _dragCancelled != cancelled ||
        (_previewCenterY - localCenterY).abs() > 2) {
      if (_previewAnchorIndex != targetIdx) {
        HapticFeedback.selectionClick();
      }
      setState(() {
        _previewMorePill = false;
        _previewAnchorIndex = targetIdx;
        _dragCancelled = cancelled;
        _previewCenterY = localCenterY;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.anchors.length < 3) {
      return const SizedBox.shrink();
    }

    final primary = Theme.of(context).colorScheme.primary;
    final n = widget.anchors.length;
    final slice = _visibleSlice();
    final safeActive = widget.activeAnchorIndex.clamp(0, n - 1);
    final isHighlightedRail = _isDragging || _previewAnchorIndex != null || _previewMorePill || widget.isScrolling;
    final railOpacity = widget.isMobile ? (isHighlightedRail ? 1.0 : 0.34) : (isHighlightedRail ? 1.0 : 0.72);

    final dotBaseColor = widget.isDark
        ? Colors.white.withValues(alpha: 0.28)
        : Colors.black.withValues(alpha: 0.22);
    final dotActiveColor = widget.isDark ? Colors.white : const Color(0xFF0F172A);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        final maxW = constraints.maxWidth;
        final showPreview = _previewMorePill || _previewAnchorIndex != null;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: 6,
              top: 0,
              bottom: 0,
              child: Center(
                child: MouseRegion(
                  onExit: (_) {
                    if (!_isDragging) _clearPreview();
                  },
                  child: Listener(
                    key: _railBoxKey,
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) {
                      if (!widget.isMobile) return;
                      final currentSlice = _visibleSlice();
                      setState(() {
                        _isDragging = true;
                        _handledByGesture = false;
                        _dragCancelled = false;
                        _dragLockedSlice = currentSlice;
                      });
                      _updateScrubAtGlobalPos(event.position);
                    },
                    onPointerUp: (event) {
                      if (!widget.isMobile || !_isDragging) return;
                      // Fallback in case neither TapUp nor VerticalDragEnd fired
                      // (e.g., short sub-slop press released slightly outside).
                      Future.microtask(() {
                        if (!mounted || !_isDragging || _handledByGesture) return;
                        _commitPendingJump();
                      });
                    },
                    onPointerCancel: (_) {
                      if (!widget.isMobile) return;
                      _clearPreview();
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: widget.isMobile
                          ? (details) {
                              _handledByGesture = true;
                              _updateScrubAtGlobalPos(details.globalPosition);
                              _commitPendingJump();
                            }
                          : null,
                      onVerticalDragStart: (details) {
                        final currentSlice = _dragLockedSlice ?? _visibleSlice();
                        setState(() {
                          _isDragging = true;
                          _handledByGesture = false;
                          _dragCancelled = false;
                          _dragLockedSlice = currentSlice;
                        });
                        _updateScrubAtGlobalPos(details.globalPosition);
                      },
                      onVerticalDragUpdate: (details) {
                        if (!_isDragging) return;
                        _updateScrubAtGlobalPos(details.globalPosition);
                      },
                      onVerticalDragEnd: (_) {
                        if (!_isDragging) return;
                        _handledByGesture = true;
                        _commitPendingJump();
                      },
                      onVerticalDragCancel: _clearPreview,
                      child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: railOpacity,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.isMobile ? 9 : 6,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isHighlightedRail
                              ? (widget.isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.05))
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.hasMoreHistory)
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                onEnter: (ev) {
                                  if (_isDragging) return;
                                  final railBox = _railBoxKey.currentContext?.findRenderObject() as RenderBox?;
                                  final dy = railBox != null ? (ev.position.dy - railBox.localToGlobal(Offset.zero).dy) : 12.0;
                                  setState(() {
                                    _previewMorePill = true;
                                    _previewAnchorIndex = null;
                                    _previewCenterY = dy;
                                  });
                                },
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: widget.isMobile
                                      ? null
                                      : () {
                                          _clearPreview();
                                          widget.onLoadMoreHistory?.call();
                                        },
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 140),
                                      width: 4,
                                      height: _previewMorePill ? 18 : 14,
                                      decoration: BoxDecoration(
                                        color: _previewMorePill ? primary : dotBaseColor,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Column(
                              key: _dotsColumnKey,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = slice.start; i <= slice.end; i++)
                                  _buildDotItem(
                                    idx: i,
                                    isCurrent: i == safeActive,
                                    isTarget: i == _previewAnchorIndex,
                                    isEdge: (slice.start > 0 && i <= slice.start + 1) ||
                                        (slice.end < n - 1 && i >= slice.end - 1),
                                    primary: primary,
                                    dotBaseColor: dotBaseColor,
                                    dotActiveColor: dotActiveColor,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
            if (showPreview) _buildPreviewOverlay(maxH: maxH, maxW: maxW, primary: primary),
          ],
        );
      },
    );
  }

  Widget _buildDotItem({
    required int idx,
    required bool isCurrent,
    required bool isTarget,
    required bool isEdge,
    required Color primary,
    required Color dotBaseColor,
    required Color dotActiveColor,
  }) {
    final size = isTarget ? 9.0 : (isCurrent ? 7.5 : (isEdge ? 4.5 : 6.0));
    final color = isTarget ? primary : (isCurrent ? dotActiveColor : dotBaseColor);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (ev) {
        if (_isDragging) return;
        final railBox = _railBoxKey.currentContext?.findRenderObject() as RenderBox?;
        final dy = railBox != null ? (ev.position.dy - railBox.localToGlobal(Offset.zero).dy) : 40.0;
        setState(() {
          _previewMorePill = false;
          _previewAnchorIndex = idx;
          _previewCenterY = dy;
        });
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.isMobile
            ? null
            : () {
                _clearPreview();
                widget.onJumpToAnchor(widget.anchors[idx]);
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3.5, horizontal: 5),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: isTarget
                  ? [
                      BoxShadow(
                        color: primary.withValues(alpha: 0.45),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewOverlay({
    required double maxH,
    required double maxW,
    required Color primary,
  }) {
    final railBox = _railBoxKey.currentContext?.findRenderObject() as RenderBox?;
    final stackBox = context.findRenderObject() as RenderBox?;
    double anchorCenterInStack = maxH / 2;
    if (railBox != null && stackBox != null) {
      final railOriginInStack = railBox.localToGlobal(Offset.zero, ancestor: stackBox);
      anchorCenterInStack = railOriginInStack.dy + _previewCenterY;
    }

    const cardH = 128.0;
    final clampedTop = (anchorCenterInStack - cardH / 2).clamp(12.0, (maxH - cardH - 14.0).clamp(12.0, maxH));
    final cardWidth = (maxW - 56.0).clamp(180.0, 296.0);

    final bg = widget.isDark ? const Color(0xFF1E1E23) : Colors.white;
    final borderColor = _dragCancelled
        ? const Color(0xFFEF4444)
        : (widget.isDark ? Colors.white.withValues(alpha: 0.14) : Colors.black.withValues(alpha: 0.12));
    final titleColor = widget.isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final subColor = widget.isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final metaColor = widget.isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    final String promptTitle;
    final String replyBody;
    final String leftMeta;
    final String rightMeta;

    final l10n = context.l10n;
    if (_previewMorePill) {
      promptTitle = widget.isLoadingMore ? l10n.chatJumpLoadingOlder : l10n.chatJumpLoadOlder;
      replyBody = l10n.chatJumpLoadOlderDesc;
      leftMeta = l10n.chatJumpLoadedCount(widget.anchors.length);
      rightMeta = l10n.chatJumpTop;
    } else {
      final idx = (_previewAnchorIndex ?? 0).clamp(0, widget.anchors.length - 1);
      final anchor = widget.anchors[idx];
      promptTitle = anchor.promptText;
      replyBody = anchor.replySnippet;
      leftMeta = _dragCancelled ? l10n.chatJumpSwipeCancelled : '${idx + 1} / ${widget.anchors.length}';
      rightMeta = anchor.timestampLabel;
    }

    return Positioned(
      right: 40,
      top: clampedTop,
      child: IgnorePointer(
        child: Container(
          width: cardWidth,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: _dragCancelled ? 1.3 : 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: widget.isDark ? 0.52 : 0.14),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                promptTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.38,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                replyBody,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: subColor,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    leftMeta,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: _dragCancelled ? FontWeight.w600 : FontWeight.w500,
                      color: _dragCancelled ? const Color(0xFFEF4444) : metaColor,
                    ),
                  ),
                  const Spacer(),
                  if (rightMeta.isNotEmpty)
                    Text(
                      rightMeta,
                      style: TextStyle(fontSize: 11.5, color: metaColor),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
