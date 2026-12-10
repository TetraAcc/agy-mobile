import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// Interactive resize divider with a subtle 1px hairline and a centered
/// rounded capsule ("pill") grip that illuminates in the active accent color
/// on hover or drag. Supports both vertical (left/right panes) and horizontal
/// (top/bottom sheets) orientations, plus double-tap reset.
class ResizablePillHandle extends StatefulWidget {
  final Axis axis;
  final bool isDark;
  final double hitThickness;
  final bool showHairline;
  final String? tooltip;
  final GestureDragUpdateCallback? onDragUpdate;
  final GestureDragEndCallback? onDragEnd;
  final ValueChanged<bool>? onDragStateChanged;
  final VoidCallback? onDoubleTap;

  const ResizablePillHandle({
    super.key,
    this.axis = Axis.vertical,
    required this.isDark,
    this.hitThickness = 8.0,
    this.showHairline = true,
    this.tooltip,
    this.onDragUpdate,
    this.onDragEnd,
    this.onDragStateChanged,
    this.onDoubleTap,
  });

  @override
  State<ResizablePillHandle> createState() => _ResizablePillHandleState();
}

class _ResizablePillHandleState extends State<ResizablePillHandle> {
  bool _hovering = false;
  bool _dragging = false;

  void _setDragging(bool value) {
    if (_dragging == value) return;
    setState(() => _dragging = value);
    widget.onDragStateChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final isVertical = widget.axis == Axis.vertical;
    final active = _hovering || _dragging;
    final primary = Theme.of(context).colorScheme.primary;
    final idleLine = widget.isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final idlePill =
        widget.isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong;

    final lineColor = active ? primary.withValues(alpha: 0.85) : idleLine;
    final pillColor = active ? primary : idlePill;

    Widget body = SizedBox(
      width: isVertical ? widget.hitThickness : double.infinity,
      height: isVertical ? double.infinity : widget.hitThickness,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.showHairline)
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              width: isVertical ? (active ? 2.0 : 1.0) : double.infinity,
              height: isVertical ? double.infinity : (active ? 2.0 : 1.0),
              color: lineColor,
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutBack,
            width: isVertical ? (active ? 4.5 : 3.5) : (active ? 44.0 : 36.0),
            height: isVertical ? (active ? 34.0 : 26.0) : (active ? 5.0 : 4.0),
            decoration: BoxDecoration(
              color: pillColor,
              borderRadius: BorderRadius.circular(999),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: primary.withValues(alpha: 0.38),
                        blurRadius: 8,
                      ),
                    ]
                  : null,
            ),
          ),
        ],
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      body = Tooltip(
        message: widget.tooltip!,
        waitDuration: const Duration(milliseconds: 500),
        child: body,
      );
    }

    return MouseRegion(
      cursor: isVertical
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTap: widget.onDoubleTap != null
            ? () {
                HapticFeedback.lightImpact();
                widget.onDoubleTap!();
              }
            : null,
        onHorizontalDragStart: isVertical ? (_) => _setDragging(true) : null,
        onHorizontalDragUpdate: isVertical ? widget.onDragUpdate : null,
        onHorizontalDragEnd: isVertical
            ? (d) {
                _setDragging(false);
                widget.onDragEnd?.call(d);
              }
            : null,
        onHorizontalDragCancel: isVertical ? () => _setDragging(false) : null,
        onVerticalDragStart: !isVertical ? (_) => _setDragging(true) : null,
        onVerticalDragUpdate: !isVertical ? widget.onDragUpdate : null,
        onVerticalDragEnd: !isVertical
            ? (d) {
                _setDragging(false);
                widget.onDragEnd?.call(d);
              }
            : null,
        onVerticalDragCancel: !isVertical ? () => _setDragging(false) : null,
        child: body,
      ),
    );
  }
}
