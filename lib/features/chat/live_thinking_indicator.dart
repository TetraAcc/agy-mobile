import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/config/app_runtime_config.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/utils/duration_utils.dart';

class LiveThinkingIndicator extends StatefulWidget {
  final bool isDark;
  final String focusText;
  final DateTime? startedAt;
  final bool? enableAnimations;

  const LiveThinkingIndicator({
    super.key,
    required this.isDark,
    required this.focusText,
    required this.startedAt,
    this.enableAnimations,
  });

  @override
  State<LiveThinkingIndicator> createState() => _LiveThinkingIndicatorState();
}

class _LiveThinkingIndicatorState extends State<LiveThinkingIndicator>
    with SingleTickerProviderStateMixin {
  Timer? _ticker;
  late DateTime _anchorTime;
  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _syncAnchor();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
      value: 0.5,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allow = (widget.enableAnimations ?? AppRuntimeConfig.of(context).enableAmbientAnimations) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (allow) {
      if (!_animController.isAnimating) {
        _animController.repeat();
      }
    } else {
      if (_animController.isAnimating) {
        _animController.stop();
      }
      _animController.value = 0.5;
    }
  }

  @override
  void didUpdateWidget(covariant LiveThinkingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.startedAt != widget.startedAt) {
      _syncAnchor();
    }
  }

  void _syncAnchor() {
    final s = widget.startedAt;
    if (s != null && !DateTime.now().difference(s).isNegative) {
      _anchorTime = s;
    } else {
      _anchorTime = DateTime.now();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseLabel = widget.focusText.trim().isNotEmpty
        ? widget.focusText.trim()
        : context.l10n.chatThinkingDefault;
    final elapsed = DateTime.now().difference(_anchorTime);
    final elapsedText = formatLiveElapsed(elapsed);
    final primary = Theme.of(context).colorScheme.primary;
    final tokens = context.surfaces;
    final surfaceBg = tokens.cardBg;
    final chipBg = tokens.elevatedBg;
    final borderColor = tokens.hairline;
    final mutedColor = tokens.textSecondary;
    final peakColor = tokens.textPrimary;

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16, top: 2),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: surfaceBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor, width: 0.9),
          ),
          child: AnimatedBuilder(
            animation: _animController,
            builder: (context, _) {
              final t = _animController.value;
              final pulse = 0.5 - 0.5 * math.cos(t * 2 * math.pi);
              final dotAlpha = 0.35 + 0.65 * pulse;
              final shimmerShift = -1.0 + t * 3.0;

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary.withValues(alpha: dotAlpha),
                      boxShadow: [
                        BoxShadow(
                          color: primary.withValues(alpha: 0.45 * pulse + 0.15),
                          blurRadius: 4 + 5 * pulse,
                          spreadRadius: 0.4 * pulse,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (bounds) {
                        return LinearGradient(
                          begin: Alignment(shimmerShift - 0.65, 0),
                          end: Alignment(shimmerShift + 0.65, 0),
                          colors: [mutedColor, peakColor, mutedColor],
                          stops: const [0.0, 0.5, 1.0],
                        ).createShader(bounds);
                      },
                      child: Text(
                        baseLabel,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: chipBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      elapsedText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: mutedColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
