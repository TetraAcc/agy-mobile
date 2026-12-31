import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/surface_tokens.dart';
import '../../models/models.dart';

typedef QuotaSummarySnapshot = ({
  String seriesLabel,
  double fraction,
  bool hasQuota,
});

/// Resolves the primary headline quota series (Gemini vs Claude/GPT) matching [selectedModel].
QuotaSummarySnapshot resolveSummaryQuota(
  List<QuotaGroup> groups,
  String selectedModel,
) {
  final nonEmpty = groups.where((g) => g.buckets.isNotEmpty).toList();
  if (nonEmpty.isEmpty) {
    return (seriesLabel: '', fraction: 0.0, hasQuota: false);
  }

  final modelLow = selectedModel.trim().toLowerCase();
  final wantClaudeOrGpt = modelLow.contains('claude') ||
      modelLow.contains('gpt') ||
      modelLow.contains('sonnet') ||
      modelLow.contains('opus') ||
      modelLow.contains('haiku') ||
      RegExp(r'\bo[134]\b').hasMatch(modelLow);

  QuotaGroup? target;
  if (wantClaudeOrGpt) {
    for (final g in nonEmpty) {
      final nameLow = g.displayName.toLowerCase();
      if (nameLow.contains('claude') || nameLow.contains('gpt')) {
        target = g;
        break;
      }
    }
  } else {
    for (final g in nonEmpty) {
      if (g.displayName.toLowerCase().contains('gemini')) {
        target = g;
        break;
      }
    }
  }
  target ??= nonEmpty.first;

  var minVal = 1.0;
  for (final b in target.buckets) {
    final f = b.remainingFraction.clamp(0.0, 1.0);
    if (f < minVal) minVal = f;
  }

  final dispLow = target.displayName.toLowerCase();
  final seriesLabel = dispLow.contains('gemini')
      ? 'Gemini'
      : ((dispLow.contains('claude') || dispLow.contains('gpt')) ? 'Claude' : '');
  return (seriesLabel: seriesLabel, fraction: minVal, hasQuota: true);
}

String formatCompactTokenCount(int count) {
  if (count <= 0) return '0';
  if (count < 1000) return '$count';
  if (count < 1000000) {
    return '${(count / 1000).toStringAsFixed(1)}K';
  }
  return '${(count / 1000000).toStringAsFixed(2)}M';
}

String formatQuotaResetTime(BuildContext context, String resetTimeStr) {
  if (resetTimeStr.isEmpty) return '';
  try {
    final resetTime = DateTime.parse(resetTimeStr).toLocal();
    final diff = resetTime.difference(DateTime.now());
    if (diff.isNegative) return context.l10n.sidebarQuotaRefreshed;
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final minutes = diff.inMinutes % 60;
    if (days > 0) return context.l10n.sidebarQuotaResetDays(days, hours);
    if (hours > 0) return context.l10n.sidebarQuotaResetHours(hours, minutes);
    return context.l10n.sidebarQuotaResetMinutes(minutes);
  } catch (_) {
    return '';
  }
}

/// Shared quota & token breakdown panel used by both DesktopShellTopbar and QuotaDrawer.
/// Displays per-model-family 5-hour & weekly buckets with reset countdowns, plus today/total tokens.
class QuotaDetailsPanel extends StatelessWidget {
  final QuotaData? quotaData;
  final bool isLoadingQuota;
  final bool isDark;
  final VoidCallback? onRequestQuota;

  const QuotaDetailsPanel({
    super.key,
    required this.quotaData,
    required this.isLoadingQuota,
    required this.isDark,
    this.onRequestQuota,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.surfaces;
    final primary = Theme.of(context).colorScheme.primary;
    final groups = quotaData?.groups ?? const <QuotaGroup>[];
    final isAgentPlatform = quotaData?.isAgentPlatform ?? false;
    final tokenUsage = quotaData?.tokenUsage;
    final todayUsage = tokenUsage?.today;
    final totalUsage = tokenUsage?.total;
    final showTokenOnlySummary =
        groups.isEmpty && (isAgentPlatform || (tokenUsage?.hasAny ?? false));

    if (groups.isEmpty && !showTokenOnlySummary) {
      final hint = Text(
        isLoadingQuota
            ? context.l10n.sidebarFetchingQuota
            : context.l10n.sidebarSyncQuotaHint,
        style: TextStyle(fontSize: 11.5, color: tokens.textTertiary),
      );
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: onRequestQuota != null
              ? InkWell(onTap: onRequestQuota, child: hint)
              : hint,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (groups.isNotEmpty)
          Column(
            children: [
              for (int i = 0; i < groups.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Divider(
                      color: tokens.hairline.withValues(alpha: 0.75),
                      height: 1,
                    ),
                  ),
                _buildQuotaGroup(context, groups[i], primary, tokens),
              ],
            ],
          ),
        if (todayUsage != null || isAgentPlatform) ...[
          if (groups.isNotEmpty) const SizedBox(height: 8),
          _buildTokenUsageBlock(
            context: context,
            title: context.l10n.sidebarTodayTokenTitle,
            bucket: todayUsage ?? const TokenUsageBucket(),
            primary: primary,
            tokens: tokens,
          ),
        ],
        if (isAgentPlatform && (totalUsage != null || groups.isEmpty)) ...[
          const SizedBox(height: 6),
          _buildTokenUsageBlock(
            context: context,
            title: context.l10n.sidebarTotalTokenTitle,
            bucket: totalUsage ?? const TokenUsageBucket(),
            primary: primary,
            tokens: tokens,
          ),
        ],
      ],
    );
  }

  Widget _buildQuotaGroup(
    BuildContext context,
    QuotaGroup group,
    Color primary,
    AppSurfaceTokens tokens,
  ) {
    var groupTitle = group.displayName;
    if (groupTitle.toLowerCase().contains('gemini')) {
      groupTitle = context.l10n.sidebarQuotaGeminiSeries;
    } else if (groupTitle.toLowerCase().contains('claude')) {
      groupTitle = 'Claude & GPT';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          groupTitle,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: 3.5),
        for (final b in group.buckets)
          _buildBucketProgress(context, b, primary, tokens),
      ],
    );
  }

  Widget _buildBucketProgress(
    BuildContext context,
    QuotaBucket bucket,
    Color primary,
    AppSurfaceTokens tokens,
  ) {
    final rawId = bucket.bucketId.toLowerCase();
    final rawName = bucket.displayName.toLowerCase();
    final window = bucket.window.toLowerCase();

    var bucketLabel = context.l10n.sidebarQuotaLabel;
    if (rawId.contains('weekly') ||
        rawName.contains('weekly') ||
        window == 'weekly') {
      bucketLabel = context.l10n.sidebarQuotaWeeklyLabel;
    } else if (rawId.contains('5h') ||
        rawName.contains('5h') ||
        window == '5h') {
      bucketLabel = context.l10n.sidebarQuota5hLabel;
    }

    final fraction = bucket.remainingFraction.clamp(0.0, 1.0);
    final pctText = '${(fraction * 100).toStringAsFixed(1)}%';
    final resetText = formatQuotaResetTime(context, bucket.resetTime);

    final barColor = fraction >= 0.5
        ? primary
        : (fraction >= 0.2
            ? AppColors.statusAmber(isDark)
            : AppColors.statusRed(isDark));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                bucketLabel,
                style: TextStyle(fontSize: 11, color: tokens.textSecondary),
              ),
              Row(
                children: [
                  if (resetText.isNotEmpty) ...[
                    Text(
                      resetText,
                      style:
                          TextStyle(fontSize: 10, color: tokens.textTertiary),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    pctText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: barColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 2.5),
          ClipRRect(
            borderRadius: BorderRadius.circular(2.5),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 4,
              backgroundColor: tokens.shellBg,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTokenUsageBlock({
    required BuildContext context,
    required String title,
    required TokenUsageBucket bucket,
    required Color primary,
    required AppSurfaceTokens tokens,
  }) {
    Widget buildCell(String label, int value) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: tokens.canvasBg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: tokens.hairline.withValues(alpha: 0.8),
              width: 0.6,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 9.5, color: tokens.textTertiary),
              ),
              const SizedBox(height: 1),
              Text(
                formatCompactTokenCount(value),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: tokens.cardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.hairline, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              Text(
                formatCompactTokenCount(bucket.totalTokens),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              buildCell(context.l10n.sidebarTokenInput, bucket.inputTokens),
              const SizedBox(width: 5),
              buildCell(context.l10n.sidebarTokenOutput, bucket.outputTokens),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.sidebarTokenThinking(
                    formatCompactTokenCount(bucket.thinkingTokens),
                  ),
                  style: TextStyle(fontSize: 10.5, color: tokens.textSecondary),
                ),
              ),
              Text(
                context.l10n.sidebarTokenTurns(bucket.turns),
                style: TextStyle(
                  fontSize: 10.5,
                  color: tokens.textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
