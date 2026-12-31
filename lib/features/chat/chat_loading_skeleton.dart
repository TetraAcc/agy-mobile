import 'package:flutter/material.dart';

import '../../core/config/app_runtime_config.dart';
import '../../core/theme/surface_tokens.dart';

/// Soft pulsing skeleton placeholder shown while loading or switching chat sessions.
class ChatLoadingSkeleton extends StatefulWidget {
  final bool isDark;
  final double maxContentWidth;
  final String? statusText;
  final bool? enableAnimations;

  const ChatLoadingSkeleton({
    super.key,
    required this.isDark,
    this.maxContentWidth = 780.0,
    this.statusText,
    this.enableAnimations,
  });

  @override
  State<ChatLoadingSkeleton> createState() => _ChatLoadingSkeletonState();
}

class _ChatLoadingSkeletonState extends State<ChatLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
      value: 0.6,
    );
    _opacity = Tween<double>(begin: 0.42, end: 0.88).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allow = (widget.enableAnimations ?? AppRuntimeConfig.of(context).enableAmbientAnimations) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (allow) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.6;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blockColor = context.surfaces.elevatedBg;
    final surfaceColor = context.surfaces.cardBg;
    final borderColor = context.surfaces.hairline;
    final mutedText = context.surfaces.textSecondary;

    Widget bar({double? width, required double height, double radius = 6, Color? color}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: color ?? blockColor,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
    }

    return RepaintBoundary(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.maxContentWidth),
            child: AnimatedBuilder(
              animation: _opacity,
              builder: (context, child) => Opacity(opacity: _opacity.value, child: child),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: 210,
                      height: 38,
                      decoration: BoxDecoration(
                        color: blockColor,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                          bottomLeft: Radius.circular(16),
                          bottomRight: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.only(left: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: context.surfaces.hairlineStrong,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(width: 170, height: 12, color: surfaceColor),
                        const SizedBox(height: 8),
                        bar(width: 130, height: 12, color: surfaceColor),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  bar(height: 13),
                  const SizedBox(height: 8),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: 0.84,
                    child: bar(height: 13),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 86,
                    decoration: BoxDecoration(
                      color: surfaceColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor, width: 0.9),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: 164,
                      height: 36,
                      decoration: BoxDecoration(
                        color: blockColor,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                          bottomLeft: Radius.circular(16),
                          bottomRight: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: 0.92,
                    child: bar(height: 13),
                  ),
                  const SizedBox(height: 8),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: 0.62,
                    child: bar(height: 13),
                  ),
                  if (widget.statusText != null && widget.statusText!.trim().isNotEmpty) ...[
                    const SizedBox(height: 28),
                    Center(
                      child: Text(
                        widget.statusText!,
                        style: TextStyle(fontSize: 12, color: mutedText),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
