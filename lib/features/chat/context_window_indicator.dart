import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/generated/app_localizations_zh.dart';
import '../../models/models.dart';

String formatTokenCount(int tokens) {
  if (tokens >= 1000000) {
    final m = tokens / 1000000.0;
    return '${m.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}M';
  }
  if (tokens >= 1000) {
    final k = tokens / 1000.0;
    if (k >= 100) return '${k.round()}k';
    return '${k.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}k';
  }
  return '$tokens';
}

Color contextUsageAccentColor(double percent, Color primary, {required bool isDark}) {
  if (percent >= 85.0) {
    return isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
  }
  if (percent >= 60.0) {
    return isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
  }
  return primary;
}

String contextUsageStatusLabel(double percent, [AppLocalizations? l10n]) {
  final t = l10n ?? AppLocalizationsZh();
  if (percent >= 85.0) return t.chatCtxStatusHigh;
  if (percent >= 60.0) return t.chatCtxStatusMid;
  return t.chatCtxStatusOk;
}

/// Maps official English token breakdown group names/types to localized labels.
String formatContextTokenGroupName(ContextTokenGroup group, [AppLocalizations? l10n]) {
  final t = l10n ?? AppLocalizationsZh();
  switch (group.tokenType) {
    case 'TOKEN_TYPE_CHAT_MESSAGES':
      return t.chatCtxCatMessages;
    case 'TOKEN_TYPE_SKILLS':
      return t.chatCtxCatSkills;
    case 'TOKEN_TYPE_TOOLS':
      return t.chatCtxCatTools;
    case 'TOKEN_TYPE_SUBAGENTS':
      return t.chatCtxCatSubagents;
    case 'TOKEN_TYPE_SYSTEM_PROMPT':
      return t.chatCtxCatSystem;
    case 'TOKEN_TYPE_RULES':
      return t.chatCtxCatUserRules;
    case 'TOKEN_TYPE_PLUGINS':
      return t.chatCtxCatPlugins;
    case 'TOKEN_TYPE_MCP_TOOLS':
      return t.chatCtxCatMcp;
  }
  switch (group.name.trim().toLowerCase()) {
    case 'chat messages':
      return t.chatCtxCatMessages;
    case 'skills':
      return t.chatCtxCatSkills;
    case 'tools':
      return t.chatCtxCatTools;
    case 'subagents':
      return t.chatCtxCatSubagents;
    case 'system prompt':
      return t.chatCtxCatSystem;
    case 'rules':
      return t.chatCtxCatUserRules;
    case 'plugins':
      return t.chatCtxCatPlugins;
    case 'mcp tools':
      return t.chatCtxCatMcp;
    default:
      return group.name;
  }
}

class _ContextRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color fillColor;
  final double strokeWidth;

  const _ContextRingPainter({
    required this.progress,
    required this.trackColor,
    required this.fillColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) return;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final clamped = progress.clamp(0.0, 1.0);
    if (clamped > 0) {
      final sweep = math.max(0.08, clamped) * math.pi * 2;
      final fillPaint = Paint()
        ..color = fillColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweep,
        false,
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ContextRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class ContextWindowRingButton extends StatelessWidget {
  final ContextWindowUsage usage;
  final bool isDark;
  final bool canCompact;
  final VoidCallback? onRunCompact;

  const ContextWindowRingButton({
    super.key,
    required this.usage,
    required this.isDark,
    this.canCompact = false,
    this.onRunCompact,
  });

  @override
  Widget build(BuildContext context) {
    if (!usage.isValid) return const SizedBox.shrink();
    final primary = Theme.of(context).colorScheme.primary;
    final fillColor = contextUsageAccentColor(usage.percent, primary, isDark: isDark);
    final trackColor = (isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong)
        .withValues(alpha: isDark ? 0.85 : 0.9);
    final pctText = '${usage.percent.toStringAsFixed(usage.percent >= 10 ? 0 : 1)}%';
    final tooltipText =
        context.l10n.chatCtxSummary(pctText, formatTokenCount(usage.usedTokens), formatTokenCount(usage.maxTokens));

    return Tooltip(
      message: tooltipText,
      child: InkWell(
        key: const ValueKey('context_window_ring_btn'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => showContextWindowBreakdown(
          context,
          usage: usage,
          isDark: isDark,
          canCompact: canCompact,
          onRunCompact: onRunCompact,
        ),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: CustomPaint(
              size: const Size(19, 19),
              painter: _ContextRingPainter(
                progress: usage.percent / 100.0,
                trackColor: trackColor,
                fillColor: fillColor,
                strokeWidth: 2.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showContextWindowBreakdown(
  BuildContext context, {
  required ContextWindowUsage usage,
  required bool isDark,
  bool canCompact = false,
  VoidCallback? onRunCompact,
}) {
  final isWide = ResponsiveLayout.useDesktopWorkbench(context);
  if (isWide) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: _ContextBreakdownCard(
            usage: usage,
            isDark: isDark,
            canCompact: canCompact,
            onRunCompact: onRunCompact,
            onClose: () => Navigator.of(ctx).pop(),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: _ContextBreakdownCard(
          usage: usage,
          isDark: isDark,
          canCompact: canCompact,
          onRunCompact: onRunCompact,
          onClose: () => Navigator.of(ctx).pop(),
          showDragHandle: true,
        ),
      ),
    ),
  );
}

class _ContextBreakdownCard extends StatelessWidget {
  final ContextWindowUsage usage;
  final bool isDark;
  final bool canCompact;
  final VoidCallback? onRunCompact;
  final VoidCallback onClose;
  final bool showDragHandle;

  const _ContextBreakdownCard({
    required this.usage,
    required this.isDark,
    required this.canCompact,
    required this.onRunCompact,
    required this.onClose,
    this.showDragHandle = false,
  });

  static const _groupPaletteDark = <Color>[
    Color(0xFF34D399),
    Color(0xFF60A5FA),
    Color(0xFFA78BFA),
    Color(0xFFF59E0B),
    Color(0xFF94A3B8),
    Color(0xFF38BDF8),
    Color(0xFFF472B6),
  ];

  static const _groupPaletteLight = <Color>[
    Color(0xFF059669),
    Color(0xFF2563EB),
    Color(0xFF7C3AED),
    Color(0xFFD97706),
    Color(0xFF64748B),
    Color(0xFF0284C7),
    Color(0xFFDB2777),
  ];

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final bg = isDark ? AppColors.darkBg : AppColors.lightBg;
    final border = isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong;
    final hairline = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    final accent = contextUsageAccentColor(usage.percent, primary, isDark: isDark);
    final statusLabel = contextUsageStatusLabel(usage.percent, context.l10n);
    final palette = isDark ? _groupPaletteDark : _groupPaletteLight;
    final pctInt = usage.percent.round().clamp(0, 100);

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showDragHandle)
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          Row(
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(40, 40),
                      painter: _ContextRingPainter(
                        progress: usage.percent / 100.0,
                        trackColor: border.withValues(alpha: 0.7),
                        fillColor: accent,
                        strokeWidth: 3.2,
                      ),
                    ),
                    Text(
                      '$pctInt%',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          context.l10n.chatCtxTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatTokenCount(usage.usedTokens)} / ${formatTokenCount(usage.maxTokens)} tokens',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: textSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: Icon(Icons.close_rounded, size: 18, color: textTertiary),
                visualDensity: VisualDensity.compact,
                tooltip: context.l10n.commonClose,
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Stacked proportion bar
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 6,
              color: bg,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final totalW = constraints.maxWidth;
                  if (usage.groups.isEmpty || usage.maxTokens <= 0) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: totalW * (usage.percent / 100.0).clamp(0.0, 1.0),
                        color: accent,
                      ),
                    );
                  }
                  return Row(
                    children: [
                      for (var i = 0; i < usage.groups.length; i++)
                        Container(
                          width: (totalW * (usage.groups[i].tokens / usage.maxTokens))
                              .clamp(2.0, totalW),
                          color: palette[i % palette.length],
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (usage.groups.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (var i = 0; i < usage.groups.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: palette[i % palette.length],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        formatContextTokenGroupName(usage.groups[i], context.l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: textPrimary),
                      ),
                    ),
                    Text(
                      formatTokenCount(usage.groups[i].tokens),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 42,
                      child: Text(
                        '${((usage.groups[i].tokens / usage.maxTokens) * 100).toStringAsFixed(1)}%',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 12,
                          color: textTertiary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (usage.lastTurn != null || (canCompact && onRunCompact != null)) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: hairline)),
              ),
              child: Row(
                children: [
                  if (usage.lastTurn != null)
                    Expanded(
                      child: Text(
                        context.l10n.chatCtxLastTurn(formatTokenCount(usage.lastTurn!.inputTokens), formatTokenCount(usage.lastTurn!.cacheReadTokens), formatTokenCount(usage.lastTurn!.outputTokens)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: textTertiary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (canCompact && onRunCompact != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () {
                        onClose();
                        onRunCompact!();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textPrimary,
                        side: BorderSide(color: border),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: const Size(0, 30),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                      child: Text(context.l10n.chatCtxCompactBtn),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
