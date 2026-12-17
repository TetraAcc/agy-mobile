import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../models/host_node.dart';

/// Top status bar displayed while a node has auto-shutdown or auto-sleep armed.
class NodePowerBanner extends StatelessWidget {
  final String nodeName;
  final NodePowerStatus status;
  final bool isDark;
  final bool isUpdating;
  final double maxContentWidth;
  final VoidCallback onCancel;

  const NodePowerBanner({
    super.key,
    required this.nodeName,
    required this.status,
    required this.isDark,
    required this.isUpdating,
    required this.maxContentWidth,
    required this.onCancel,
  });

  String _summaryText(BuildContext context) {
    final l10n = context.l10n;
    final target = nodeName.isNotEmpty ? nodeName : l10n.hubPowerTargetFallback;
    final act = switch (status.action) {
      'reboot' => l10n.hubPowerActionReboot,
      'sleep' => l10n.hubPowerActionSleep,
      _ => l10n.hubPowerActionShutdown,
    };
    if (status.isExecuting) {
      return l10n.hubPowerRunning(target, act);
    }
    if (status.isCountdown) {
      return l10n.hubPowerCountdown(target, status.remainingSeconds, act);
    }
    if (status.isSettling) {
      return l10n.hubPowerDebounce(target, status.remainingSeconds, act);
    }
    if (status.isWaitingForActivity) {
      return l10n.hubPowerAfterTurn(target, act);
    }
    final parts = <String>[];
    if (status.runningSessions > 0) parts.add(l10n.hubPowerPartRunning(status.runningSessions));
    if (status.pendingApprovals > 0) parts.add(l10n.hubPowerPartApprovals(status.pendingApprovals));
    if (status.queuedMessages > 0) parts.add(l10n.hubPowerPartQueued(status.queuedMessages));
    final isZh = l10n.localeName.startsWith('zh');
    final detail = parts.isNotEmpty
        ? (isZh ? '（${parts.join('、')}）' : ' (${parts.join(', ')})')
        : '';
    return l10n.hubPowerScheduled(target, act, detail);
  }

  @override
  Widget build(BuildContext context) {
    final urgent = status.isCountdown || status.isSettling || status.isExecuting;
    final accent = urgent ? AppColors.statusRed(isDark) : AppColors.statusAmber(isDark);
    final bg = accent.withValues(alpha: isDark ? 0.14 : 0.08);
    final border = accent.withValues(alpha: 0.40);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxContentWidth),
          child: Row(
            children: [
              Icon(
                switch (status.action) {
                  'sleep' => Icons.bedtime_rounded,
                  'reboot' => Icons.restart_alt_rounded,
                  _ => Icons.power_settings_new_rounded,
                },
                size: 16,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _summaryText(context),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: isUpdating ? null : onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent.withValues(alpha: 0.65)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: isUpdating
                    ? SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: accent),
                      )
                    : Text(
                        context.l10n.commonCancel,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
