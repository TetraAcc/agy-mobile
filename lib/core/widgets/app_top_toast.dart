import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// Top floating capsule notification ("Dynamic Pill Toast") that never blocks
/// the bottom chat composer or action bars. Supports tap/swipe-up to dismiss
/// and an optional inline action button (e.g., Undo archive).
class AppTopToast {
  AppTopToast._();

  static OverlayEntry? _activeEntry;
  static _TopToastHandle? _activeHandle;

  static void show(
    BuildContext context,
    String message, {
    bool isError = false,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 2400),
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true) ??
        Overlay.maybeOf(context);
    if (overlay == null) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(trimmed),
          backgroundColor: isError ? Colors.redAccent.shade700 : null,
          behavior: SnackBarBehavior.floating,
          duration: duration,
        ),
      );
      return;
    }

    // Immediately replace any existing toast cleanly.
    _removeCurrentImmediate();

    final theme = Theme.of(context);
    final handle = _TopToastHandle();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _TopToastOverlayWidget(
        message: trimmed,
        isError: isError,
        actionLabel: actionLabel,
        onAction: onAction,
        duration: duration,
        theme: theme,
        handle: handle,
        onRemoved: () {
          if (_activeEntry == entry) {
            entry.remove();
            _activeEntry = null;
            _activeHandle = null;
          }
        },
      ),
    );

    _activeEntry = entry;
    _activeHandle = handle;
    overlay.insert(entry);
  }

  static void dismiss() {
    _activeHandle?.dismiss();
  }

  static void _removeCurrentImmediate() {
    final prev = _activeEntry;
    _activeEntry = null;
    _activeHandle = null;
    if (prev != null && prev.mounted) {
      prev.remove();
    }
  }
}

class _TopToastHandle {
  VoidCallback? _onDismiss;
  void dismiss() => _onDismiss?.call();
}

class _TopToastOverlayWidget extends StatefulWidget {
  final String message;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final ThemeData theme;
  final _TopToastHandle handle;
  final VoidCallback onRemoved;

  const _TopToastOverlayWidget({
    required this.message,
    required this.isError,
    required this.actionLabel,
    required this.onAction,
    required this.duration,
    required this.theme,
    required this.handle,
    required this.onRemoved,
  });

  @override
  State<_TopToastOverlayWidget> createState() => _TopToastOverlayWidgetState();
}

class _TopToastOverlayWidgetState extends State<_TopToastOverlayWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _scale;
  late final Animation<Offset> _slide;
  Timer? _autoTimer;
  double _dragOffsetY = 0.0;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    widget.handle._onDismiss = _animateOut;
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
    _scale = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.45),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    _controller.forward();
    _scheduleAutoDismiss();
  }

  void _scheduleAutoDismiss() {
    _autoTimer?.cancel();
    final effectiveDuration =
        (widget.actionLabel != null && widget.actionLabel!.isNotEmpty)
            ? Duration(
                milliseconds: widget.duration.inMilliseconds.clamp(3400, 6000),
              )
            : widget.duration;
    _autoTimer = Timer(effectiveDuration, _animateOut);
  }

  Future<void> _animateOut() async {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _autoTimer?.cancel();
    try {
      await _controller.reverse();
    } catch (_) {}
    if (mounted) {
      widget.onRemoved();
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    if (widget.handle._onDismiss == _animateOut) {
      widget.handle._onDismiss = null;
    }
    _controller.dispose();
    super.dispose();
  }

  IconData _resolveLeadingIcon() {
    if (widget.isError) return Icons.error_outline_rounded;
    final m = widget.message;
    if (m.contains('复制')) return Icons.check_rounded;
    if (m.contains('附件') || m.contains('📎') || m.contains('上传')) {
      return Icons.attach_file_rounded;
    }
    if (m.contains('归档')) return Icons.archive_outlined;
    if (m.contains('置顶')) return Icons.push_pin_rounded;
    if (m.contains('队列')) return Icons.playlist_add_check_rounded;
    return Icons.check_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.theme.brightness == Brightness.dark;
    final primary = widget.theme.colorScheme.primary;
    final topInset = MediaQuery.paddingOf(context).top;

    final cardBg = (isDark ? AppColors.darkCard : AppColors.lightSurface)
        .withValues(alpha: isDark ? 0.90 : 0.94);
    final borderColor = widget.isError
        ? AppColors.statusRed(isDark).withValues(alpha: 0.55)
        : (isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong);
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final iconColor =
        widget.isError ? AppColors.statusRed(isDark) : primary;
    final iconBg = iconColor.withValues(alpha: isDark ? 0.20 : 0.14);

    // Strip redundant leading clip emoji if we already render an icon badge.
    final cleanMsg = widget.message.startsWith('📎 ')
        ? widget.message.substring(3).trimLeft()
        : widget.message;

    return Positioned(
      top: topInset + 10,
      left: 16,
      right: 16,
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
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (widget.actionLabel == null) {
                          _animateOut();
                        }
                      },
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
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.44 : 0.12,
                                ),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                              child: Material(
                                type: MaterialType.transparency,
                                child: Container(
                                  key: const ValueKey('app_top_toast_pill'),
                                  padding: EdgeInsets.fromLTRB(
                                    10,
                                    7.5,
                                    (widget.actionLabel != null &&
                                            widget.actionLabel!.isNotEmpty)
                                        ? 8
                                        : 14,
                                    7.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: borderColor,
                                      width: 1.0,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: iconBg,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          _resolveLeadingIcon(),
                                          size: 13.5,
                                          color: iconColor,
                                        ),
                                      ),
                                      const SizedBox(width: 9),
                                      Flexible(
                                        child: Text(
                                          cleanMsg,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.8,
                                            height: 1.32,
                                            fontWeight: FontWeight.w600,
                                            color: textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (widget.actionLabel != null &&
                                          widget.actionLabel!.isNotEmpty &&
                                          widget.onAction != null) ...[
                                        const SizedBox(width: 8),
                                        InkWell(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          onTap: () {
                                            HapticFeedback.lightImpact();
                                            final cb = widget.onAction;
                                            _animateOut();
                                            cb?.call();
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: primary.withValues(
                                                alpha: isDark ? 0.22 : 0.14,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              widget.actionLabel!,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: primary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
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
    );
  }
}
