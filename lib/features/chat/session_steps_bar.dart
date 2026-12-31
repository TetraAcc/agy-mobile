import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/motion_tokens.dart';
import '../../core/theme/surface_tokens.dart';
import '../../models/models.dart';

class SessionStepsBar extends StatefulWidget {
  final List<PlanStepItem> steps;
  final bool isDark;

  const SessionStepsBar({
    super.key,
    required this.steps,
    required this.isDark,
  });

  @override
  State<SessionStepsBar> createState() => _SessionStepsBarState();
}

class _SessionStepsBarState extends State<SessionStepsBar> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) return const SizedBox.shrink();

    final primary = Theme.of(context).colorScheme.primary;
    final doneCount = widget.steps.where((s) => s.status == 'done').length;
    final activeStep = widget.steps.firstWhere(
      (s) => s.status == 'in_progress',
      orElse: () => widget.steps.firstWhere(
        (s) => s.status == 'failed',
        orElse: () => widget.steps.last,
      ),
    );

    final tokens = context.surfaces;
    final progressFraction = widget.steps.isEmpty
        ? 0.0
        : (doneCount / widget.steps.length).clamp(0.0, 1.0);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.cardBg,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: tokens.showStructuralBorders
            ? Border.all(
                color: tokens.structuralBorder,
                width: 1.0,
              )
            : null,
        boxShadow: tokens.cardShadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(Icons.checklist_rounded, size: 15, color: primary),
                      const SizedBox(width: 6),
                      Text(
                        context.l10n.chatStepsProgress(doneCount, widget.steps.length),
                        style: tokens.metaStyle(
                          fontSize: tokens.useMonoMeta ? 12.0 : 12.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          activeStep.title,
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          Icons.expand_more_rounded,
                          size: 18,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(tokens.progressBarRadius),
                    child: SizedBox(
                      height: 3.5,
                      width: double.infinity,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ColoredBox(color: tokens.trackBg),
                          ),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: progressFraction,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: primary,
                                borderRadius: BorderRadius.circular(tokens.progressBarRadius),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: MotionTokens.medium,
            curve: MotionTokens.curveStandard,
            alignment: Alignment.topCenter,
            child: _expanded
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                      itemCount: widget.steps.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 5),
                      itemBuilder: (_, idx) => _buildStepRow(idx, widget.steps[idx], primary),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _buildStepRow(int index, PlanStepItem step, Color primary) {
    final tokens = context.surfaces;
    final (IconData icon, Color iconColor) = switch (step.status) {
      'done' => (Icons.check_circle_rounded, tokens.successColor),
      'in_progress' => (Icons.play_circle_filled_rounded, primary),
      'failed' => (Icons.cancel_rounded, AppColors.statusRed(widget.isDark)),
      'skipped' => (Icons.remove_circle_outline_rounded, tokens.textTertiary),
      _ => (Icons.radio_button_unchecked_rounded, tokens.textTertiary),
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tokens.showStepNumbers) ...[
          Padding(
            padding: const EdgeInsets.only(top: 1.5, right: 6),
            child: Text(
              (index + 1).toString().padLeft(2, '0'),
              style: tokens.metaStyle(
                fontSize: 10.5,
                color: step.status == 'in_progress' ? primary : tokens.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 1.5),
          child: Icon(icon, size: 14, color: iconColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            step.title,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              decoration: step.status == 'skipped' ? TextDecoration.lineThrough : null,
              color: step.status == 'done' ? tokens.textSecondary : tokens.textPrimary,
              fontWeight: step.status == 'in_progress' ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ],
    );
  }
}
