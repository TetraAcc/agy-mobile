import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

class TaskCompletionNotice {
  final String nodeId;
  final String nodeName;
  final String sessionId;
  final String sessionTitle;
  final String rootId;
  final String projectName;

  const TaskCompletionNotice({
    required this.nodeId,
    required this.nodeName,
    required this.sessionId,
    required this.sessionTitle,
    this.rootId = 'scratch',
    this.projectName = '',
  });

  String get dedupKey => '$nodeId::$sessionId';
}

class _QueuedBannerRequest {
  final TaskCompletionNotice notice;
  final String statusLabel;
  final String actionLabel;
  final String dismissAllTooltip;
  final VoidCallback onJump;
  final Duration duration;
  final ThemeData theme;

  const _QueuedBannerRequest({
    required this.notice,
    required this.statusLabel,
    required this.actionLabel,
    required this.dismissAllTooltip,
    required this.onJump,
    required this.duration,
    required this.theme,
  });
}

/// Top floating in-app banner for background (non-focused) task completions.
/// Queues simultaneous completions with a `+N` badge instead of overwriting.
class TaskCompletionBanner {
  TaskCompletionBanner._();

  static OverlayEntry? _activeEntry;
  static OverlayState? _activeOverlay;
  static _BannerHandle? _activeHandle;
  static String? _activeKey;
  static final List<_QueuedBannerRequest> _queue = [];

  static void show(
    BuildContext context, {
    required TaskCompletionNotice notice,
    required String statusLabel,
    required String actionLabel,
    String? dismissAllTooltip,
    required VoidCallback onJump,
    Duration duration = const Duration(seconds: 6),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true) ??
        Overlay.maybeOf(context);
    if (overlay == null) return;
    final lang = Localizations.maybeLocaleOf(context)?.languageCode ?? 'zh';
    final effectiveDismissAll = dismissAllTooltip ??
        switch (lang) {
          'en' => 'Dismiss all',
          'ja' => 'すべて閉じる',
          _ => '关闭全部',
        };

    final key = notice.dedupKey;
    final req = _QueuedBannerRequest(
      notice: notice,
      statusLabel: statusLabel,
      actionLabel: actionLabel,
      dismissAllTooltip: effectiveDismissAll,
      onJump: onJump,
      duration: duration,
      theme: Theme.of(context),
    );

    if (_activeEntry != null) {
      if (_activeKey == key || _queue.any((q) => q.notice.dedupKey == key)) {
        return;
      }
      _queue.add(req);
      _activeHandle?.updatePendingCount(_queue.length);
      return;
    }

    _activeOverlay = overlay;
    _present(overlay, req);
  }

  static void _present(OverlayState overlay, _QueuedBannerRequest req) {
    final handle = _BannerHandle();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _TaskCompletionBannerWidget(
        notice: req.notice,
        statusLabel: req.statusLabel,
        actionLabel: req.actionLabel,
        dismissAllTooltip: req.dismissAllTooltip,
        onJump: req.onJump,
        duration: req.duration,
        theme: req.theme,
        initialPendingCount: _queue.length,
        handle: handle,
        onRemoved: () {
          if (_activeEntry == entry) {
            if (entry.mounted) entry.remove();
            _activeEntry = null;
            _activeHandle = null;
            _activeKey = null;
            if (_queue.isNotEmpty) {
              final next = _queue.removeAt(0);
              final nextOverlay = _activeOverlay;
              if (nextOverlay != null && nextOverlay.mounted) {
                _present(nextOverlay, next);
              } else {
                _queue.clear();
                _activeOverlay = null;
              }
            } else {
              _activeOverlay = null;
            }
          }
        },
      ),
    );

    _activeEntry = entry;
    _activeHandle = handle;
    _activeKey = req.notice.dedupKey;
    overlay.insert(entry);
  }

  static void clearQueue() {
    _queue.clear();
    _activeHandle?.updatePendingCount(0);
  }

  static void dismissAll() {
    _queue.clear();
    final prev = _activeEntry;
    _activeEntry = null;
    _activeHandle = null;
    _activeKey = null;
    _activeOverlay = null;
    if (prev != null && prev.mounted) {
      prev.remove();
    }
  }
}

class _BannerHandle {
  ValueChanged<int>? _onPendingChanged;
  void updatePendingCount(int count) => _onPendingChanged?.call(count);
}

class _TaskCompletionBannerWidget extends StatefulWidget {
  final TaskCompletionNotice notice;
  final String statusLabel;
  final String actionLabel;
  final String dismissAllTooltip;
  final VoidCallback onJump;
  final Duration duration;
  final ThemeData theme;
  final int initialPendingCount;
  final _BannerHandle handle;
  final VoidCallback onRemoved;

  const _TaskCompletionBannerWidget({
    required this.notice,
    required this.statusLabel,
    required this.actionLabel,
    required this.dismissAllTooltip,
    required this.onJump,
    required this.duration,
    required this.theme,
    required this.initialPendingCount,
    required this.handle,
    required this.onRemoved,
  });

  @override
  State<_TaskCompletionBannerWidget> createState() =>
      _TaskCompletionBannerWidgetState();
}

class _TaskCompletionBannerWidgetState
    extends State<_TaskCompletionBannerWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _scale;
  late final Animation<Offset> _slide;
  Timer? _autoTimer;
  double _dragOffsetY = 0.0;
  bool _dismissing = false;
  bool _hovering = false;
  late int _pendingCount;

  @override
  void initState() {
    super.initState();
    _pendingCount = widget.initialPendingCount;
    widget.handle._onPendingChanged = (count) {
      if (mounted && _pendingCount != count) {
        setState(() => _pendingCount = count);
      }
    };
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 160),
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _scale = Tween<double>(begin: 0.95, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _controller.forward();
    _scheduleAutoDismiss();
  }

  void _scheduleAutoDismiss() {
    _autoTimer?.cancel();
    if (_hovering || _dismissing) return;
    _autoTimer = Timer(widget.duration, _animateOut);
  }

  void _pauseAutoDismiss() {
    _hovering = true;
    _autoTimer?.cancel();
  }

  void _resumeAutoDismiss() {
    _hovering = false;
    _scheduleAutoDismiss();
  }

  Future<void> _animateOut({VoidCallback? afterDismiss}) async {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _autoTimer?.cancel();
    try {
      await _controller.reverse();
    } catch (_) {}
    if (mounted) {
      widget.onRemoved();
      afterDismiss?.call();
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    widget.handle._onPendingChanged = null;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.theme.brightness == Brightness.dark;
    final primary = widget.theme.colorScheme.primary;
    final emerald = AppColors.statusGreen(isDark);
    final topInset = MediaQuery.paddingOf(context).top;

    final surfaceBg = (isDark ? AppColors.darkCard : Colors.white)
        .withValues(alpha: isDark ? 0.92 : 0.95);
    final borderColor = emerald.withValues(alpha: isDark ? 0.36 : 0.28);
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textMuted =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final iconBg = emerald.withValues(alpha: isDark ? 0.16 : 0.12);
    final nodeName = widget.notice.nodeName.trim();

    return Positioned(
      top: topInset + 10,
      left: 12,
      right: 12,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: Theme(
            data: widget.theme,
            child: SlideTransition(
              position: _slide,
              child: FadeTransition(
                opacity: _opacity,
                child: ScaleTransition(
                  scale: _scale,
                  child: Transform.translate(
                    offset: Offset(0, _dragOffsetY),
                    child: MouseRegion(
                      onEnter: (_) => _pauseAutoDismiss(),
                      onExit: (_) => _resumeAutoDismiss(),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragUpdate: (details) {
                          setState(() {
                            _dragOffsetY = (_dragOffsetY + details.delta.dy)
                                .clamp(-80.0, 14.0);
                          });
                        },
                        onVerticalDragEnd: (details) {
                          final vy = details.primaryVelocity ?? 0;
                          if (_dragOffsetY < -14 || vy < -220) {
                            HapticFeedback.selectionClick();
                            _animateOut();
                          } else {
                            setState(() => _dragOffsetY = 0);
                          }
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.50 : 0.12,
                                  ),
                                  blurRadius: isDark ? 30 : 26,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: Container(
                                    key: const ValueKey(
                                      'task_completion_banner_card',
                                    ),
                                    decoration: BoxDecoration(
                                      color: surfaceBg,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: borderColor,
                                        width: 1.0,
                                      ),
                                    ),
                                    child: IntrinsicHeight(
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Container(width: 3, color: emerald),
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.fromLTRB(
                                                10,
                                                10,
                                                6,
                                                10,
                                              ),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    width: 30,
                                                    height: 30,
                                                    decoration: BoxDecoration(
                                                      color: iconBg,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        10,
                                                      ),
                                                    ),
                                                    child: Icon(
                                                      Icons.check_rounded,
                                                      size: 17,
                                                      color: emerald,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Text(
                                                              widget.statusLabel,
                                                              maxLines: 1,
                                                              softWrap: false,
                                                              style: TextStyle(
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: emerald,
                                                                height: 1.25,
                                                              ),
                                                            ),
                                                            if (nodeName
                                                                .isNotEmpty)
                                                              Flexible(
                                                                child: Text(
                                                                  ' · $nodeName',
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize: 11,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w500,
                                                                    color:
                                                                        textMuted,
                                                                    height: 1.25,
                                                                  ),
                                                                ),
                                                              ),
                                                            if (_pendingCount >
                                                                0) ...[
                                                              const SizedBox(
                                                                width: 5,
                                                              ),
                                                              Container(
                                                                key: const ValueKey(
                                                                  'task_completion_banner_queue_badge',
                                                                ),
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                  horizontal: 5,
                                                                  vertical: 0.5,
                                                                ),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: primary
                                                                      .withValues(
                                                                    alpha: isDark
                                                                        ? 0.20
                                                                        : 0.14,
                                                                  ),
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                    999,
                                                                  ),
                                                                ),
                                                                child: Text(
                                                                  '+$_pendingCount',
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize: 10,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color:
                                                                        primary,
                                                                    height: 1.2,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                        const SizedBox(height: 1),
                                                        Text(
                                                          widget.notice
                                                              .sessionTitle,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: textPrimary,
                                                            height: 1.3,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  InkWell(
                                                    key: const ValueKey(
                                                      'task_completion_banner_jump_btn',
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      999,
                                                    ),
                                                    onTap: () {
                                                      HapticFeedback
                                                          .lightImpact();
                                                      final cb = widget.onJump;
                                                      _animateOut(
                                                        afterDismiss: cb,
                                                      );
                                                    },
                                                    child: Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 11,
                                                        vertical: 5,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            primary.withValues(
                                                          alpha: isDark
                                                              ? 0.18
                                                              : 0.12,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(999),
                                                      ),
                                                      child: Text(
                                                        widget.actionLabel,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: primary,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 2),
                                                  if (_pendingCount > 0)
                                                    IconButton(
                                                      key: const ValueKey(
                                                        'task_completion_banner_dismiss_all_btn',
                                                      ),
                                                      tooltip: widget
                                                          .dismissAllTooltip,
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                      padding: EdgeInsets.zero,
                                                      constraints:
                                                          const BoxConstraints(
                                                        minWidth: 26,
                                                        minHeight: 26,
                                                      ),
                                                      icon: Icon(
                                                        Icons.clear_all_rounded,
                                                        size: 17,
                                                        color: isDark
                                                            ? AppColors
                                                                .darkTextTertiary
                                                            : AppColors
                                                                .lightTextTertiary,
                                                      ),
                                                      onPressed: () {
                                                        HapticFeedback
                                                            .lightImpact();
                                                        TaskCompletionBanner
                                                            .clearQueue();
                                                        _animateOut();
                                                      },
                                                    ),
                                                  IconButton(
                                                    key: const ValueKey(
                                                      'task_completion_banner_close_btn',
                                                    ),
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    padding: EdgeInsets.zero,
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 26,
                                                      minHeight: 26,
                                                    ),
                                                    icon: Icon(
                                                      Icons.close_rounded,
                                                      size: 16,
                                                      color: isDark
                                                          ? AppColors
                                                              .darkTextTertiary
                                                          : AppColors
                                                              .lightTextTertiary,
                                                    ),
                                                    onPressed: () =>
                                                        _animateOut(),
                                                  ),
                                                ],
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
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
