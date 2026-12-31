import 'package:flutter/material.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../models/models.dart';
import 'remote_oauth_dialog.dart';
import '../../core/theme/surface_tokens.dart';

Future<void> showNodeExtensionsSheet(
  BuildContext context, {
  required bool isDark,
  required String nodeName,
  required bool canWrite,
  required Future<NodeExtensionsData> Function() loadExtensions,
  Future<(bool ok, String message)> Function(String serverName, bool enabled)? onToggleMcp,
  Future<(bool ok, String message)> Function()? onRefreshMcp,
  Future<RemoteOAuthStartData> Function({required String name, required String targetType})? onStartOAuth,
  Future<(bool ok, String message)> Function({
    required String name,
    required String targetType,
    required String codeOrUrl,
  })? onCompleteOAuth,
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
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
          child: _NodeExtensionsBody(
            isDark: isDark,
            nodeName: nodeName,
            canWrite: canWrite,
            loadExtensions: loadExtensions,
            onToggleMcp: onToggleMcp,
            onRefreshMcp: onRefreshMcp,
            onStartOAuth: onStartOAuth,
            onCompleteOAuth: onCompleteOAuth,
            showDragHandle: false,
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
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.82,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: _NodeExtensionsBody(
            isDark: isDark,
            nodeName: nodeName,
            canWrite: canWrite,
            loadExtensions: loadExtensions,
            onToggleMcp: onToggleMcp,
            onRefreshMcp: onRefreshMcp,
            onStartOAuth: onStartOAuth,
            onCompleteOAuth: onCompleteOAuth,
            showDragHandle: true,
          ),
        ),
      ),
    ),
  );
}

class _NodeExtensionsBody extends StatefulWidget {
  final bool isDark;
  final String nodeName;
  final bool canWrite;
  final Future<NodeExtensionsData> Function() loadExtensions;
  final Future<(bool ok, String message)> Function(String serverName, bool enabled)? onToggleMcp;
  final Future<(bool ok, String message)> Function()? onRefreshMcp;
  final Future<RemoteOAuthStartData> Function({required String name, required String targetType})? onStartOAuth;
  final Future<(bool ok, String message)> Function({
    required String name,
    required String targetType,
    required String codeOrUrl,
  })? onCompleteOAuth;
  final bool showDragHandle;

  const _NodeExtensionsBody({
    required this.isDark,
    required this.nodeName,
    required this.canWrite,
    required this.loadExtensions,
    this.onToggleMcp,
    this.onRefreshMcp,
    this.onStartOAuth,
    this.onCompleteOAuth,
    required this.showDragHandle,
  });

  @override
  State<_NodeExtensionsBody> createState() => _NodeExtensionsBodyState();
}

class _NodeExtensionsBodyState extends State<_NodeExtensionsBody> {
  NodeExtensionsData? _data;
  bool _loading = true;
  bool _refreshingMcp = false;
  String? _error;
  int _tab = 0; // 0: MCP, 1: Plugins, 2: Skills
  final TextEditingController _skillSearchCtrl = TextEditingController();
  String _skillQuery = '';
  final Set<String> _togglingMcps = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _skillSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.loadExtensions();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
        if (res.mcpServers.isEmpty && _tab == 0) {
          _tab = res.plugins.isNotEmpty ? 1 : 2;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = context.l10n.wsExtLoadFailed('$e');
      });
    }
  }

  Future<void> _handleRefreshMcp() async {
    if (_refreshingMcp || widget.onRefreshMcp == null) return;
    setState(() => _refreshingMcp = true);
    try {
      final (ok, msg) = await widget.onRefreshMcp!();
      if (!mounted) return;
      if (msg.isNotEmpty) {
        AppTopToast.show(context, msg, isError: !ok);
      }
      if (ok) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        await _load();
      }
    } finally {
      if (mounted) setState(() => _refreshingMcp = false);
    }
  }

  Future<void> _handleToggleMcp(McpServerItem item, bool enabled) async {
    if (widget.onToggleMcp == null || _togglingMcps.contains(item.name)) return;
    setState(() => _togglingMcps.add(item.name));
    try {
      final (ok, msg) = await widget.onToggleMcp!(item.name, enabled);
      if (!mounted) return;
      if (!ok && msg.isNotEmpty) {
        AppTopToast.show(context, msg, isError: true);
      } else {
        await _load();
      }
    } finally {
      if (mounted) setState(() => _togglingMcps.remove(item.name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = context.surfaces.cardBg;
    final bg = context.surfaces.canvasBg;
    final border = context.surfaces.hairlineStrong;
    final hairline = context.surfaces.hairline;
    final textPrimary = context.surfaces.textPrimary;
    final textSecondary = context.surfaces.textSecondary;
    final textTertiary = context.surfaces.textTertiary;

    final data = _data;
    final mcps = data?.mcpServers ?? const <McpServerItem>[];
    final plugins = data?.plugins ?? const <NodePluginItem>[];
    final skills = data?.skills ?? const <NodeSkillItem>[];

    Widget buildTab(int idx, String label) {
      final active = _tab == idx;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _tab = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: active ? primary.withValues(alpha: isDark ? 0.16 : 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: active ? Border.all(color: primary.withValues(alpha: 0.4)) : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? primary : textSecondary,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          if (widget.showDragHandle)
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                decoration: BoxDecoration(color: border, borderRadius: BorderRadius.circular(999)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.wsExtTitle(widget.nodeName.isNotEmpty ? widget.nodeName : context.l10n.wsExtCurrentNodeFallback),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data == null
                            ? context.l10n.wsExtSyncing
                            : (data.engine == 'ide' ? context.l10n.wsExtEngineIde : context.l10n.wsExtEngineCli),
                        style: TextStyle(fontSize: 11.5, color: textSecondary),
                      ),
                    ],
                  ),
                ),
                if (data?.supportsMcpControl == true && widget.canWrite && widget.onRefreshMcp != null)
                  TextButton.icon(
                    onPressed: _refreshingMcp ? null : _handleRefreshMcp,
                    icon: _refreshingMcp
                        ? SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 1.8, color: primary),
                          )
                        : Icon(Icons.refresh_rounded, size: 15, color: textSecondary),
                    label: Text(context.l10n.wsExtReconnectMcp, style: TextStyle(fontSize: 12, color: textSecondary)),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                    ),
                  )
                else
                  IconButton(
                    onPressed: _loading ? null : _load,
                    icon: Icon(Icons.refresh_rounded, size: 18, color: textSecondary),
                    visualDensity: VisualDensity.compact,
                    tooltip: context.l10n.commonRefresh,
                  ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, size: 18, color: textTertiary),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: hairline))),
            child: Row(
              children: [
                buildTab(0, (_loading && data == null) ? 'MCP' : 'MCP (${mcps.length})'),
                const SizedBox(width: 6),
                buildTab(
                  1,
                  (_loading && data == null)
                      ? switch (Localizations.localeOf(context).languageCode) {
                          'en' => 'Plugins',
                          'ja' => 'プラグイン',
                          _ => '插件',
                        }
                      : context.l10n.wsExtPluginsTab(plugins.length),
                ),
                const SizedBox(width: 6),
                buildTab(2, (_loading && data == null) ? 'Skills' : 'Skills (${skills.length})'),
              ],
            ),
          ),
          if (_tab == 2 && !_loading)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              child: TextField(
                controller: _skillSearchCtrl,
                onChanged: (v) => setState(() => _skillQuery = v.trim().toLowerCase()),
                style: TextStyle(fontSize: 13, color: textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: context.l10n.wsExtSearchSkillsHint,
                  hintStyle: TextStyle(fontSize: 12.5, color: textTertiary),
                  prefixIcon: Icon(Icons.search_rounded, size: 17, color: textTertiary),
                  filled: true,
                  fillColor: bg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: hairline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: hairline),
                  ),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(strokeWidth: 2, color: primary))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(_error!, style: TextStyle(fontSize: 12.5, color: textSecondary)),
                        ),
                      )
                    : _tab == 0
                        ? _buildMcpList(mcps, data?.supportsMcpControl == true, isDark, primary, bg, hairline, textPrimary, textSecondary, textTertiary)
                        : _tab == 1
                            ? _buildPluginsList(plugins, isDark, primary, bg, hairline, textPrimary, textSecondary, textTertiary)
                            : _buildSkillsList(skills, isDark, primary, bg, hairline, textPrimary, textSecondary, textTertiary),
          ),
        ],
      ),
    );
  }

  Widget _buildMcpList(
    List<McpServerItem> mcps,
    bool supportsControl,
    bool isDark,
    Color primary,
    Color bg,
    Color hairline,
    Color textPrimary,
    Color textSecondary,
    Color textTertiary,
  ) {
    if (mcps.isEmpty) {
      return Center(
        child: Text(
          supportsControl ? context.l10n.wsExtNoMcp : context.l10n.wsExtCliNoMcp,
          style: TextStyle(fontSize: 12.5, color: textTertiary),
        ),
      );
    }
    final errColor = isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
    final warnColor = isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);

    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: mcps.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final item = mcps[idx];
        final isErr = item.status == 'error';
        final isReady = item.status == 'ready';
        final dotColor = isReady ? primary : (isErr ? errColor : (item.status == 'starting' ? warnColor : textTertiary));
        return Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: isErr ? errColor.withValues(alpha: isDark ? 0.08 : 0.05) : bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isErr ? errColor.withValues(alpha: 0.45) : hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
                    ),
                  ),
                  if (item.toolCount > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        context.l10n.wsExtToolCount(item.toolCount),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: primary),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (item.authRequired)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: errColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(context.l10n.wsExtAuthExpired, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: errColor)),
                    ),
                  if (supportsControl && widget.canWrite && widget.onToggleMcp != null) ...[
                    const SizedBox(width: 4),
                    SizedBox(
                      height: 24,
                      child: Switch.adaptive(
                        value: item.enabled,
                        onChanged: _togglingMcps.contains(item.name)
                            ? null
                            : (val) => _handleToggleMcp(item, val),
                      ),
                    ),
                  ],
                ],
              ),
              if (item.error.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  item.error,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                    color: isErr ? errColor : textSecondary,
                  ),
                ),
              ],
              if (isErr &&
                  widget.canWrite &&
                  widget.onStartOAuth != null &&
                  widget.onCompleteOAuth != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final ok = await showRemoteOAuthDialog(
                        context,
                        isDark: isDark,
                        title: item.name,
                        onStartOAuth: () => widget.onStartOAuth!(name: item.name, targetType: 'mcp'),
                        onCompleteOAuth: ({
                          required String targetType,
                          required String resolvedName,
                          required String codeOrUrl,
                        }) =>
                            widget.onCompleteOAuth!(
                          name: resolvedName,
                          targetType: targetType,
                          codeOrUrl: codeOrUrl,
                        ),
                      );
                      if (ok && mounted) {
                        AppTopToast.show(context, context.l10n.wsExtAuthRefreshedToast(item.name));
                        await _load();
                      }
                    },
                    icon: Icon(Icons.key_rounded, size: 14, color: primary),
                    label: Text(
                      context.l10n.wsExtRelogin,
                      style: TextStyle(fontSize: 11.5, color: textPrimary),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: primary.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      minimumSize: const Size(0, 28),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPluginsList(
    List<NodePluginItem> plugins,
    bool isDark,
    Color primary,
    Color bg,
    Color hairline,
    Color textPrimary,
    Color textSecondary,
    Color textTertiary,
  ) {
    if (plugins.isEmpty) {
      return Center(
        child: Text(context.l10n.wsExtNoPlugins, style: TextStyle(fontSize: 12.5, color: textTertiary)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: plugins.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final pl = plugins[idx];
        final initial = pl.displayName.isNotEmpty ? pl.displayName[0].toUpperCase() : 'P';
        return Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: hairline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  initial,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: primary),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pl.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
                          ),
                        ),
                        if (pl.version.isNotEmpty || pl.skillCount > 0)
                          Text(
                            [
                              if (pl.version.isNotEmpty) 'v${pl.version}',
                              if (pl.skillCount > 0) '${pl.skillCount} skills',
                            ].join(' · '),
                            style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: textTertiary),
                          ),
                        if (widget.canWrite &&
                            widget.onStartOAuth != null &&
                            widget.onCompleteOAuth != null &&
                            const {'gmail', 'gcalendar', 'gdrive', 'gdocs', 'gsheets', 'gslides'}
                                .contains(pl.name.toLowerCase())) ...[
                          const SizedBox(width: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () async {
                              final ok = await showRemoteOAuthDialog(
                                context,
                                isDark: isDark,
                                title: pl.displayName,
                                onStartOAuth: () =>
                                    widget.onStartOAuth!(name: pl.name, targetType: 'plugin'),
                                onCompleteOAuth: ({
                                  required String targetType,
                                  required String resolvedName,
                                  required String codeOrUrl,
                                }) =>
                                    widget.onCompleteOAuth!(
                                  name: resolvedName,
                                  targetType: targetType,
                                  codeOrUrl: codeOrUrl,
                                ),
                              );
                              if (ok && mounted) {
                                AppTopToast.show(context, context.l10n.wsExtPluginAuthDoneToast(pl.displayName));
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: primary.withValues(alpha: 0.35)),
                              ),
                              child: Text(context.l10n.wsExtReloginShort, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: primary)),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (pl.description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        pl.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: textSecondary, height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSkillsList(
    List<NodeSkillItem> skills,
    bool isDark,
    Color primary,
    Color bg,
    Color hairline,
    Color textPrimary,
    Color textSecondary,
    Color textTertiary,
  ) {
    final filtered = _skillQuery.isEmpty
        ? skills
        : skills
            .where((s) =>
                s.name.toLowerCase().contains(_skillQuery) ||
                s.description.toLowerCase().contains(_skillQuery))
            .toList();
    if (filtered.isEmpty) {
      return Center(
        child: Text(
          _skillQuery.isEmpty ? context.l10n.wsExtNoSkills : context.l10n.wsExtNoSkillMatch,
          style: TextStyle(fontSize: 12.5, color: textTertiary),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final sk = filtered[idx];
        final (srcLabel, srcColor) = switch (sk.source) {
          'custom' => (context.l10n.wsExtTagCustom, primary),
          'plugin' => (context.l10n.wsExtTagPlugin, const Color(0xFF60A5FA)),
          _ => (context.l10n.wsExtTagBuiltin, textTertiary),
        };
        return Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      sk.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                        color: sk.source == 'custom' ? primary : textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: srcColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(srcLabel, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: srcColor)),
                  ),
                ],
              ),
              if (sk.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  sk.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: textSecondary, height: 1.35),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
