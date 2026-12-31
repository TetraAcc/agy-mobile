import 'package:flutter/material.dart';

/// Unified TetraSync motion curves, durations, and smooth dialog/transition helpers.
class MotionTokens {
  MotionTokens._();

  /// Silky ease-out-expo deceleration curve for panels, sheets, modals, and layout shifts.
  static const Curve curveStandard = Cubic(0.16, 1.0, 0.3, 1.0);

  /// Snappy deceleration for hover highlights, icon swaps, and small chips.
  static const Curve curveQuick = Curves.easeOutCubic;

  /// Subtle tactile spring overshoot for press-release and pill settle.
  static const Curve curveSpring = Cubic(0.22, 1.12, 0.36, 1.0);

  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 340);

  /// Presents a dialog with a refined fade + micro-scale (0.965 -> 1.0) + 10px upward glide.
  static Future<T?> showSmoothDialog<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    String? barrierLabel,
    Color? barrierColor,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierLabel ?? MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: barrierColor ??
          (isDark ? const Color(0x9E04060A) : const Color(0x520F172A)),
      transitionDuration: medium,
      pageBuilder: (dialogCtx, _, __) => builder(dialogCtx),
      transitionBuilder: (dialogCtx, anim, secondaryAnim, child) {
        final disableAnims = MediaQuery.maybeDisableAnimationsOf(dialogCtx) ?? false;
        if (disableAnims) return child;
        final curved = CurvedAnimation(
          parent: anim,
          curve: curveStandard,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.965, end: 1.0).animate(curved),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.018),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
