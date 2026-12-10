import 'package:flutter/material.dart';

/// Lightweight pointer-driven press-scale wrapper that adds physical tactile
/// spring feedback without competing in the gesture arena (so child InkWells,
/// Tooltips, and widget-test `tester.tap` calls behave identically).
class TactileScale extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final double pressedScale;

  const TactileScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.92,
  });

  @override
  State<TactileScale> createState() => _TactileScaleState();
}

class _TactileScaleState extends State<TactileScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled) {
      if (_pressed) setState(() => _pressed = false);
      return;
    }
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: (_pressed && widget.enabled) ? widget.pressedScale : 1.0,
        duration: Duration(milliseconds: _pressed ? 100 : 180),
        curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}
