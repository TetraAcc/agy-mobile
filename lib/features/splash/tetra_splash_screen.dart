import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/theme/surface_tokens.dart';

/// AGY Remote 呼吸灯启动开屏页。
///
/// - 背景严格与主界面画布色对齐（暗色 `#13171D` / 亮色 `#FFFFFF`），避免切页色差。
/// - 居中展示圆角方框（92×92）日/夜专属四面体图标。
/// - `AGY Remote` 字标左侧留一颗柔和呼吸灯圆点（无脉冲波纹、无底部进度条）。
class TetraSplashScreen extends StatefulWidget {
  final bool animate;

  const TetraSplashScreen({
    super.key,
    this.animate = true,
  });

  @override
  State<TetraSplashScreen> createState() => _TetraSplashScreenState();
}

class _TetraSplashScreenState extends State<TetraSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _breathAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _breathAnim = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );
    if (widget.animate) {
      _controller.repeat(reverse: true);
    } else {
      _controller.value = 0.85;
    }
  }

  @override
  void didUpdateWidget(covariant TetraSplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) {
      if (widget.animate) {
        _controller.repeat(reverse: true);
      } else {
        _controller.stop();
        _controller.value = 0.85;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate) {
      return _buildContent(context, 0.85);
    }
    return AnimatedBuilder(
      animation: _breathAnim,
      builder: (context, _) => _buildContent(context, _breathAnim.value),
    );
  }

  Widget _buildContent(BuildContext context, double breath) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = context.surfaces.canvasBg;
    final textColor =
        context.surfaces.textPrimary;
    final accentColor = theme.colorScheme.primary;
    final assetPath = isDark
        ? 'assets/branding/tetrasync_icon_dark.png'
        : 'assets/branding/tetrasync_icon_light.png';

    final dotAlpha = widget.animate ? (0.30 + 0.70 * breath) : 0.85;
    final dotBlur = widget.animate ? (4.0 + 8.0 * breath) : 4.0;
    final dotSpread = widget.animate ? (0.5 * breath) : 0.0;

    return ColoredBox(
      color: bgColor,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.black.withValues(alpha: 0.08),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.10),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(23),
                child: Image.asset(
                  assetPath,
                  width: 92,
                  height: 92,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accentColor.withValues(alpha: dotAlpha),
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(
                          alpha: widget.animate ? (0.45 * breath + 0.20) : 0.35,
                        ),
                        blurRadius: dotBlur,
                        spreadRadius: dotSpread,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 9),
                Text(
                  'AGY Remote',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: textColor,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
            if (kIsWeb)
              const SizedBox(
                width: 1,
                height: 1,
                child: ClipRect(
                  child: Opacity(
                    opacity: 0.001,
                    child: Text(
                      '正在加载工作台新建会话设置节点终端个人助理',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontSize: 12,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
