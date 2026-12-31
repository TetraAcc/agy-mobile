import 'package:flutter/material.dart';

import '../theme/motion_tokens.dart';
import '../theme/surface_tokens.dart';

class SlidingSegmentOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Widget? trailing;

  const SlidingSegmentOption({
    required this.value,
    required this.label,
    this.icon,
    this.trailing,
  });
}

/// Smooth animated sliding-pill segmented control (replaces discrete jump buttons).
class SlidingSegmentedPill<T> extends StatelessWidget {
  final List<SlidingSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;
  final double fontSize;
  final bool expand;
  final EdgeInsetsGeometry itemPadding;

  const SlidingSegmentedPill({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.height = 32,
    this.fontSize = 12,
    this.expand = true,
    this.itemPadding = const EdgeInsets.symmetric(horizontal: 10),
  });

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final tokens = context.surfaces;
    final count = options.length;
    var activeIndex = options.indexWhere((o) => o.value == selected);
    if (activeIndex < 0) activeIndex = 0;

    final alignX = count == 1 ? 0.0 : -1.0 + (2.0 * activeIndex / (count - 1));

    final inner = Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.hairline, width: 0.8),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(alignX, 0),
            duration: MotionTokens.medium,
            curve: MotionTokens.curveStandard,
            child: FractionallySizedBox(
              widthFactor: 1 / count,
              heightFactor: 1.0,
              child: Container(
                decoration: BoxDecoration(
                  color: tokens.elevatedBg,
                  borderRadius: BorderRadius.circular(7.5),
                  border: Border.all(color: tokens.topRim, width: 0.8),
                  boxShadow: [
                    BoxShadow(
                      color: tokens.shadowColor.withValues(alpha: tokens.shadowColor.a * 0.4),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: options.map((opt) {
              final isSelected = opt.value == selected;
              return Expanded(
                child: InkWell(
                  onTap: () {
                    if (!isSelected) onChanged(opt.value);
                  },
                  borderRadius: BorderRadius.circular(7.5),
                  child: Padding(
                    padding: itemPadding,
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (opt.icon != null) ...[
                            Icon(
                              opt.icon,
                              size: fontSize + 2,
                              color: isSelected ? tokens.textPrimary : tokens.textSecondary,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: AnimatedDefaultTextStyle(
                              duration: MotionTokens.fast,
                              curve: MotionTokens.curveQuick,
                              style: TextStyle(
                                fontSize: fontSize,
                                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                color: isSelected ? tokens.textPrimary : tokens.textSecondary,
                              ),
                              child: Text(
                                opt.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (opt.trailing != null) ...[
                            const SizedBox(width: 5),
                            opt.trailing!,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );

    if (expand) return inner;
    return IntrinsicWidth(child: inner);
  }
}
