import 'package:flutter/material.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../models/models.dart';

enum AssistantPluginTab {
  webclass,
  mail,
  quota,
}

class AssistantSheet extends StatefulWidget {
  final bool isDark;
  final bool canWrite;
  final bool isAdmin;
  final bool embedded;
  final List<String> enabledPlugins;
  final AssistantPluginTab? initialTab;
  final VoidCallback? onClose;
  final VoidCallback? onOpenSettings;
  final Future<AssistantOverview> Function({bool refreshQuota}) onLoad;
  final Future<(bool ok, String message)> Function(String action, Map<String, dynamic>? payload)
      onRunAction;

  const AssistantSheet({
    super.key,
    required this.isDark,
    required this.canWrite,
    this.isAdmin = false,
    this.embedded = false,
    this.enabledPlugins = const ['webclass', 'mail', 'quota'],
    this.initialTab,
    this.onClose,
    this.onOpenSettings,
    required this.onLoad,
    required this.onRunAction,
  });

  static Future<void> show(
    BuildContext context, {
    required bool isDark,
    required bool canWrite,
    bool isAdmin = false,
    List<String> enabledPlugins = const ['webclass', 'mail', 'quota'],
    AssistantPluginTab? initialTab,
    VoidCallback? onOpenSettings,
    required Future<AssistantOverview> Function({bool refreshQuota}) onLoad,
    required Future<(bool ok, String message)> Function(String action, Map<String, dynamic>? payload)
        onRunAction,
  }) {
    final tokens = context.surfaces;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: ResponsiveLayout.compactSheetConstraints(context),
      backgroundColor: tokens.canvasBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => AssistantSheet(
        isDark: isDark,
        canWrite: canWrite,
        isAdmin: isAdmin,
        embedded: false,
        enabledPlugins: enabledPlugins,
        initialTab: initialTab,
        onOpenSettings: onOpenSettings,
        onLoad: onLoad,
        onRunAction: onRunAction,
      ),
    );
  }

  @override
  State<AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<AssistantSheet> {
  late AssistantPluginTab _activeTab;
  bool _loadingOverview = true;
  bool _busyAction = false;
  String? _overviewError;
  AssistantOverview? _data;

  bool get isDark => widget.isDark;
  bool get _hasWebclassTab => widget.enabledPlugins.contains('webclass');
  bool get _hasMailTab => widget.enabledPlugins.contains('mail');
  bool get _hasQuotaTab => widget.enabledPlugins.contains('quota');
  bool get _hasAnyAssistantPlugin => _hasWebclassTab || _hasMailTab || _hasQuotaTab;

  List<AssistantPluginTab> get _availableTabs => [
        if (_hasWebclassTab) AssistantPluginTab.webclass,
        if (_hasMailTab) AssistantPluginTab.mail,
        if (_hasQuotaTab) AssistantPluginTab.quota,
      ];

  @override
  void initState() {
    super.initState();
    final tabs = _availableTabs;
    final req = widget.initialTab;
    if (req != null && tabs.contains(req)) {
      _activeTab = req;
    } else if (tabs.isNotEmpty) {
      _activeTab = tabs.first;
    } else {
      _activeTab = AssistantPluginTab.webclass;
    }
    if (_hasAnyAssistantPlugin) {
      _loadOverview(refreshQuota: false);
    } else {
      _loadingOverview = false;
    }
  }

  Future<void> _loadOverview({required bool refreshQuota}) async {
    setState(() {
      _loadingOverview = true;
      _overviewError = null;
    });
    try {
      final res = await widget.onLoad(refreshQuota: refreshQuota);
      if (!mounted) return;
      setState(() {
        _data = res;
        _loadingOverview = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingOverview = false;
        _overviewError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _tr(String zh, String en, String ja) {
    final lang = Localizations.localeOf(context).languageCode;
    return switch (lang) {
      'en' => en,
      'ja' => ja,
      _ => zh,
    };
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    AppTopToast.show(context, msg, isError: isError);
  }

  Future<void> _triggerAction(
    String action, {
    Map<String, dynamic>? payload,
    bool showReportDialog = false,
  }) async {
    if (_busyAction) return;
    setState(() => _busyAction = true);
    try {
      final (ok, msg) = await widget.onRunAction(action, payload);
      if (!mounted) return;
      if (!ok) {
        _showSnack(msg.isEmpty ? context.l10n.wsAssistantFailedToast : msg, isError: true);
      } else if (showReportDialog) {
        final tokens = context.surfaces;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: tokens.canvasBg,
            title: Text(
              context.l10n.wsAssistantMailDigestDialog,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tokens.textPrimary),
            ),
            content: SingleChildScrollView(
              child: SelectableText(
                msg,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: tokens.textSecondary,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(context.l10n.commonClose),
              ),
            ],
          ),
        );
      } else {
        _showSnack(msg.isEmpty ? context.l10n.wsAssistantDoneToast : msg);
        if (action == 'mail_organize') {
          _loadOverview(refreshQuota: false);
        }
      }
    } catch (e) {
      if (mounted) _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }

  Widget _badgeCount(int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
      constraints: const BoxConstraints(minWidth: 17),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color, height: 1.2),
      ),
    );
  }

  Widget _cardWrap({required Widget child}) {
    final tokens = context.surfaces;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: tokens.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.hairline, width: 0.9),
      ),
      child: child,
    );
  }

  ButtonStyle _primaryCtaStyle(AppSurfaceTokens tokens, Color primary, {EdgeInsetsGeometry? padding}) {
    final bg = tokens.useMonochromePrimaryCta ? tokens.editorialCtaBg : primary;
    final fg = tokens.useMonochromePrimaryCta
        ? tokens.editorialCtaFg
        : AppColors.accentForeground(isDark, primary);
    return FilledButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }

  Widget _buildPluginTabChip({
    required AssistantPluginTab tab,
    required IconData icon,
    required String label,
    Widget? trailing,
  }) {
    final tokens = context.surfaces;
    final active = _activeTab == tab;
    final primary = Theme.of(context).colorScheme.primary;
    final bg = active
        ? (tokens.useMonochromePrimaryCta
            ? tokens.activeBg
            : primary.withValues(alpha: isDark ? 0.16 : 0.12))
        : tokens.cardBg;
    final border = active
        ? (tokens.useMonochromePrimaryCta ? tokens.hairlineStrong : primary.withValues(alpha: 0.48))
        : tokens.hairline;
    final fg = active
        ? (tokens.useMonochromePrimaryCta ? tokens.textPrimary : primary)
        : tokens.textSecondary;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: ValueKey('assistant_tab_${tab.name}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _activeTab = tab),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border, width: 0.9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14.5, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                trailing,
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.surfaces;
    final primary = Theme.of(context).colorScheme.primary;
    final green = AppColors.statusGreen(isDark);
    final red = AppColors.statusRed(isDark);
    final amber = AppColors.statusAmber(isDark);
    final muted = tokens.textSecondary;
    final textPrimary = tokens.textPrimary;
    final data = _data;

    final header = Container(
      padding: EdgeInsets.fromLTRB(widget.embedded ? 20 : 16, 12, 12, 10),
      decoration: BoxDecoration(
        color: widget.embedded ? tokens.railBg : null,
        border: Border(
          bottom: BorderSide(color: tokens.hairline),
        ),
      ),
      child: Row(
        children: [
          if (widget.embedded && widget.onClose != null) ...[
            OutlinedButton.icon(
              onPressed: widget.onClose,
              icon: const Icon(Icons.arrow_back_rounded, size: 16),
              label: Text(context.l10n.wsAssistantBackToChat, style: const TextStyle(fontSize: 12.5)),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Text(
            context.l10n.wsAssistantTitle,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textPrimary),
          ),
          const Spacer(),
          if (widget.onOpenSettings != null) ...[
            OutlinedButton.icon(
              onPressed: () {
                if (!widget.embedded) {
                  Navigator.of(context).pop();
                }
                widget.onOpenSettings?.call();
              },
              icon: const Icon(Icons.tune_rounded, size: 15),
              label: Text(context.l10n.wsAssistantPluginSettings, style: const TextStyle(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
            const SizedBox(width: 6),
          ],
          IconButton(
            tooltip: context.l10n.wsAssistantRefreshAll,
            icon: const Icon(Icons.refresh_rounded, size: 19),
            onPressed: _loadingOverview ? null : () => _loadOverview(refreshQuota: true),
          ),
          if (!widget.embedded)
            IconButton(
              tooltip: context.l10n.commonClose,
              icon: const Icon(Icons.close_rounded, size: 19),
              onPressed: () => Navigator.of(context).pop(),
            ),
        ],
      ),
    );

    final lang = Localizations.localeOf(context).languageCode;
    final tabWebclassLabel = switch (lang) {
      'en' => 'Courses',
      'ja' => '講義・予定',
      _ => '学业日程',
    };
    final tabMailLabel = switch (lang) {
      'en' => 'Mail',
      'ja' => 'メール',
      _ => '多邮箱',
    };
    final tabQuotaLabel = switch (lang) {
      'en' => 'API Quota',
      'ja' => 'API 残高',
      _ => 'API 额度',
    };

    final tabStrip = Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: widget.embedded ? 20 : 12, vertical: 8),
      decoration: BoxDecoration(
        color: widget.embedded ? tokens.railBg : null,
        border: Border(
          bottom: BorderSide(color: tokens.hairline),
        ),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (_hasWebclassTab)
            _buildPluginTabChip(
              tab: AssistantPluginTab.webclass,
              icon: Icons.school_outlined,
              label: tabWebclassLabel,
              trailing: (data != null && data.webclassCount > 0)
                  ? _badgeCount(data.webclassCount, red)
                  : null,
            ),
          if (_hasMailTab)
            _buildPluginTabChip(
              tab: AssistantPluginTab.mail,
              icon: Icons.mail_outline_rounded,
              label: tabMailLabel,
              trailing: (data != null && data.mailActiveTodos > 0)
                  ? _badgeCount(data.mailActiveTodos, primary)
                  : null,
            ),
          if (_hasQuotaTab)
            _buildPluginTabChip(
              tab: AssistantPluginTab.quota,
              icon: Icons.analytics_outlined,
              label: tabQuotaLabel,
              trailing: (data != null && data.quotaAlertsCount > 0)
                  ? _badgeCount(data.quotaAlertsCount, amber)
                  : null,
            ),
        ],
      ),
    );

    Widget wrapContent(Widget child) {
      if (widget.embedded) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: child,
            ),
          ),
        );
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: child,
      );
    }

    Widget buildActiveTab() {
      if (_loadingOverview) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (_overviewError != null) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_overviewError!, style: TextStyle(fontSize: 12.5, color: muted)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _loadOverview(refreshQuota: false),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(context.l10n.commonRetry),
                ),
              ],
            ),
          ),
        );
      }
      if (data == null || !data.available) {
        return Padding(
          padding: const EdgeInsets.all(28),
          child: Center(
            child: Text(context.l10n.wsAssistantNoTools, style: TextStyle(fontSize: 13, color: muted)),
          ),
        );
      }

      switch (_activeTab) {
        case AssistantPluginTab.webclass:
          if (!data.webclassAvailable && data.events.isEmpty) {
            return wrapContent(_cardWrap(
              child: Text(
                _tr(
                  '当前未检测到 WebClass 或近期日程数据',
                  'No WebClass assignments or upcoming events detected',
                  'WebClass 課題または直近の予定データが見つかりません',
                ),
                style: TextStyle(fontSize: 12.5, color: muted),
              ),
            ));
          }
          return wrapContent(_buildWebClassAndEventsPane(data, primary, green, red, muted, textPrimary));
        case AssistantPluginTab.mail:
          if (!data.mailAvailable) {
            return wrapContent(_cardWrap(
              child: Text(
                _tr(
                  '当前未启用多邮箱整理插件',
                  'Multi-mail organizer plugin is not enabled',
                  'マルチメール整理プラグインは無効です',
                ),
                style: TextStyle(fontSize: 12.5, color: muted),
              ),
            ));
          }
          return wrapContent(_buildMailCard(data, primary, green, muted, textPrimary));
        case AssistantPluginTab.quota:
          if (!data.quotaAvailable || data.quotaItems.isEmpty) {
            return wrapContent(_cardWrap(
              child: Text(
                _tr(
                  '暂无 API 额度监控数据',
                  'No API quota monitoring data available',
                  'API 残高監視データはありません',
                ),
                style: TextStyle(fontSize: 12.5, color: muted),
              ),
            ));
          }
          return wrapContent(_buildQuotaCard(data, green, amber, red, muted, textPrimary));
      }
    }

    if (widget.embedded) {
      return Container(
        color: tokens.canvasBg,
        child: Column(
          children: [
            header,
            tabStrip,
            Expanded(child: buildActiveTab()),
          ],
        ),
      );
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            tabStrip,
            Flexible(child: buildActiveTab()),
          ],
        ),
      ),
    );
  }

  Widget _buildWebClassAndEventsPane(
    AssistantOverview data,
    Color primary,
    Color green,
    Color red,
    Color muted,
    Color textPrimary,
  ) {
    final pendingCount = data.webclassCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cardWrap(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    context.l10n.wsAssistantWebclassTitle,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textPrimary),
                  ),
                  const Spacer(),
                  _pill(
                    context.l10n.wsAssistantWebclassPending(pendingCount),
                    pendingCount == 0 ? green : red,
                  ),
                  if (widget.canWrite && data.webclassAvailable) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 26,
                      child: OutlinedButton(
                        onPressed: _busyAction
                            ? null
                            : () async {
                                await _triggerAction('webclass_sync');
                                if (mounted) _loadOverview(refreshQuota: false);
                              },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: Text(context.l10n.wsAssistantScanBtn, style: const TextStyle(fontSize: 11.5)),
                      ),
                    ),
                  ],
                ],
              ),
              if (data.webclassPending.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final w in data.webclassPending)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Text(
                          w.remaining.isNotEmpty ? w.remaining : w.deadline,
                          style: TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: red),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '[${w.course}] ${w.title}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
              ] else ...[
                const SizedBox(height: 10),
                Text(context.l10n.wsAssistantNoTodos, style: TextStyle(fontSize: 12.5, color: muted)),
              ],
            ],
          ),
        ),
        if (data.events.isNotEmpty) ...[
          const SizedBox(height: 12),
          _cardWrap(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr('近期日程', 'Upcoming Events', '直近の予定'),
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textPrimary),
                ),
                const SizedBox(height: 8),
                for (final ev in data.events)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: context.surfaces.hairline,
                          width: 0.6,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 88,
                          child: Text(
                            ev.shortTimeLabel,
                            style: TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: primary),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            ev.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMailCard(
    AssistantOverview data,
    Color primary,
    Color green,
    Color muted,
    Color textPrimary,
  ) {
    final tokens = context.surfaces;
    final chipBg = tokens.elevatedBg;
    final border = tokens.hairline;
    return _cardWrap(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                context.l10n.wsAssistantMailTitle,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textPrimary),
              ),
              const Spacer(),
              _pill(context.l10n.wsAssistantMailTodoBadge(data.mailActiveTodos), primary),
            ],
          ),
          if (data.mailAccounts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < data.mailAccounts.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                      decoration: BoxDecoration(
                        color: chipBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: border, width: 0.7),
                      ),
                      child: Column(
                        children: [
                          Text(
                            data.mailAccounts[i].account,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textPrimary),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            data.mailAccounts[i].shortStatusForLang(
                              Localizations.localeOf(context).languageCode,
                            ),
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: green),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busyAction
                      ? null
                      : () => _triggerAction('mail_report', showReportDialog: true),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text(context.l10n.wsAssistantMailViewDigest),
                ),
              ),
              if (widget.canWrite) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _busyAction ? null : () => _triggerAction('mail_organize'),
                    style: _primaryCtaStyle(
                      tokens,
                      primary,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: Text(
                      context.l10n.wsAssistantMailOrganizeNow,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuotaCard(
    AssistantOverview data,
    Color green,
    Color amber,
    Color red,
    Color muted,
    Color textPrimary,
  ) {
    final tokens = context.surfaces;
    final chipBg = tokens.elevatedBg;
    final border = tokens.hairline;
    return _cardWrap(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                context.l10n.wsAssistantQuotaTitle,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textPrimary),
              ),
              const Spacer(),
              if (data.quotaAlertsCount > 0)
                _pill(context.l10n.wsAssistantQuotaLowBadge(data.quotaAlertsCount), amber),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 680 ? 4 : 2;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 9,
                  mainAxisSpacing: 9,
                  childAspectRatio: cols == 4 ? 2.1 : 2.55,
                ),
                itemCount: data.quotaItems.length,
                itemBuilder: (_, idx) {
                  final q = data.quotaItems[idx];
                  final isBad = q.status == 'danger' || q.status == 'error';
                  final dotColor = isBad ? red : (q.status == 'warn' ? amber : green);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: isBad && isDark ? const Color(0xFF1C1214) : chipBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isBad ? red.withValues(alpha: 0.55) : border,
                        width: 0.8,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                q.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: muted),
                              ),
                            ),
                            Container(
                              width: 6.5,
                              height: 6.5,
                              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          q.primaryMetric,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
