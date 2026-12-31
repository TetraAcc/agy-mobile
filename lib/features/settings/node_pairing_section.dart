import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/platform/desktop_window_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../models/models.dart';
import '../../core/theme/surface_tokens.dart';

class NodePairingSection extends StatefulWidget {
  final ApiClient api;
  final String gatewayBaseUrl;
  final bool isDark;
  final VoidCallback? onNodePaired;

  const NodePairingSection({
    super.key,
    required this.api,
    required this.gatewayBaseUrl,
    required this.isDark,
    this.onNodePaired,
  });

  @override
  State<NodePairingSection> createState() => _NodePairingSectionState();
}

class _NodePairingSectionState extends State<NodePairingSection> {
  DesktopHostInfo? _hostInfo;
  bool _loadingHost = false;
  bool _localOnline = false;
  String _localAgentVersion = '';
  bool _autostart = false;
  bool _pairingSelf = false;
  bool _generatingCode = false;
  AdminPairCodeResult? _pairCode;
  final TextEditingController _nodeIdCtrl = TextEditingController();
  final TextEditingController _nodeNameCtrl = TextEditingController();
  final TextEditingController _ipCtrl = TextEditingController();
  final TextEditingController _portCtrl = TextEditingController(text: '8765');

  @override
  void initState() {
    super.initState();
    if (DesktopWindowService.isWindowsDesktop) {
      unawaited(_refreshLocalHostState());
    }
  }

  @override
  void dispose() {
    _nodeIdCtrl.dispose();
    _nodeNameCtrl.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  static String _sanitizeId(String raw) {
    final cleaned = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]+'), '_');
    final stripped = cleaned.replaceAll(RegExp(r'^[_-]+|[_-]+$'), '');
    if (stripped.isEmpty) return 'win_pc';
    return stripped.length > 40 ? stripped.substring(0, 40) : stripped;
  }

  Future<void> _refreshLocalHostState() async {
    if (_loadingHost) return;
    setState(() => _loadingHost = true);
    try {
      final info = await DesktopWindowService.instance.detectHostInfo();
      final port = int.tryParse(_portCtrl.text.trim()) ?? 8765;
      final health = await DesktopWindowService.instance.probeLocalAgentHealth(
        host: info?.advertiseIp ?? '127.0.0.1',
        port: port,
      );
      final autostart = await DesktopWindowService.instance.isTrayAutostartEnabled();
      if (!mounted) return;
      setState(() {
        _hostInfo = info;
        if (info != null) {
          if (_nodeIdCtrl.text.trim().isEmpty) {
            _nodeIdCtrl.text = _sanitizeId(info.hostname);
          }
          if (_nodeNameCtrl.text.trim().isEmpty) {
            _nodeNameCtrl.text = info.hostname;
          }
          if (_ipCtrl.text.trim().isEmpty) {
            _ipCtrl.text = info.advertiseIp;
          }
        }
        _localOnline = health != null && health['status'] == 'healthy';
        _localAgentVersion = health?['version']?.toString() ?? '';
        _autostart = autostart;
        _loadingHost = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingHost = false);
    }
  }

  Future<void> _pairSelfAndStart() async {
    if (_pairingSelf) return;
    final nid = _sanitizeId(_nodeIdCtrl.text);
    final name = _nodeNameCtrl.text.trim().isEmpty ? nid : _nodeNameCtrl.text.trim();
    final ip = _ipCtrl.text.trim().isEmpty ? '127.0.0.1' : _ipCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 8765;
    final baseUrl = 'http://$ip:$port';

    final configWriteErrMsg = context.l10n.pairingConfigWriteErr;
    setState(() => _pairingSelf = true);
    try {
      final res = await widget.api.pairAdminNode(
        nodeId: nid,
        name: name,
        baseUrl: baseUrl,
      );
      final okWrite = await DesktopWindowService.instance.writeLocalAgentConfig(
        host: ip,
        port: port,
        internalSecret: res.internalSecret,
      );
      if (!okWrite) {
        throw Exception(configWriteErrMsg);
      }
      if (!_localOnline) {
        await DesktopWindowService.instance.launchTrayAgentDaemon();
        await Future<void>.delayed(const Duration(milliseconds: 1400));
      }
      await _refreshLocalHostState();
      if (!mounted) return;
      widget.onNodePaired?.call();
      AppTopToast.show(context, context.l10n.pairingSelfDoneToast(res.name));
    } catch (e) {
      if (mounted) {
        AppTopToast.show(
          context,
          context.l10n.pairingSelfFailedToast(e.toString().replaceFirst('Exception: ', '')),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _pairingSelf = false);
    }
  }

  Future<void> _generateCode() async {
    if (_generatingCode) return;
    setState(() => _generatingCode = true);
    try {
      final res = await widget.api.createAdminPairCode(ttlSeconds: 300);
      if (!mounted) return;
      setState(() {
        _pairCode = res;
        _generatingCode = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _generatingCode = false);
      AppTopToast.show(context, context.l10n.pairingCodeGenFailed('$e'), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final muted = context.surfaces.textSecondary;
    final border = context.surfaces.hairline;
    final green = AppColors.statusGreen(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (DesktopWindowService.isWindowsDesktop) ...[
          Row(
            children: [
              Text(
                context.l10n.pairingHostTitle,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: (_localOnline ? green : muted).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _localOnline
                        ? context.l10n.pairingStatusOnline(_localAgentVersion.isNotEmpty ? 'v$_localAgentVersion' : '')
                        : (_hostInfo?.hasConfig == true ? context.l10n.pairingStatusStopped : context.l10n.pairingStatusUnpaired),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: _localOnline ? green : muted,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: context.l10n.pairingRefreshTip,
                onPressed: _loadingHost ? null : _refreshLocalHostState,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.surfaces.cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nodeIdCtrl,
                        style: const TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: context.l10n.pairingNodeIdLabel,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _nodeNameCtrl,
                        style: const TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: context.l10n.pairingDisplayNameLabel,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _ipCtrl,
                        style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: context.l10n.pairingIpLabel,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: _portCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: context.l10n.pairingPortLabel,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _pairingSelf ? null : _pairSelfAndStart,
                      icon: const Icon(Icons.link_rounded, size: 15),
                      label: Text(
                        _pairingSelf ? context.l10n.pairingSelfBtnBusy : context.l10n.pairingSelfBtn,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    if (!_localOnline && _hostInfo?.hasConfig == true)
                      OutlinedButton(
                        onPressed: () async {
                          final startedToast = context.l10n.pairingTrayStartedToast;
                          final notFoundToast = context.l10n.pairingTrayNotFoundToast;
                          final ok = await DesktopWindowService.instance.launchTrayAgentDaemon();
                          await Future<void>.delayed(const Duration(milliseconds: 1200));
                          await _refreshLocalHostState();
                          if (mounted) {
                            AppTopToast.show(this.context, ok ? startedToast : notFoundToast, isError: !ok);
                          }
                        },
                        child: Text(context.l10n.pairingLaunchTrayBtn, style: const TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
                if (_hostInfo?.isPackaged == true) ...[
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(context.l10n.pairingAutoStartTitle, style: const TextStyle(fontSize: 12)),
                    value: _autostart,
                    onChanged: (v) async {
                      final errToast = context.l10n.pairingAutoStartErr;
                      final ok = await DesktopWindowService.instance.setTrayAutostartEnabled(v);
                      if (!mounted) return;
                      if (ok) {
                        setState(() => _autostart = v);
                      } else {
                        AppTopToast.show(this.context, errToast, isError: true);
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                context.l10n.pairingGenCodeTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _generatingCode ? null : _generateCode,
              icon: const Icon(Icons.key_rounded, size: 14),
              label: Text(
                _generatingCode ? context.l10n.pairingGenerating : (_pairCode == null ? context.l10n.pairingGenerateBtn : context.l10n.pairingRegenerateBtn),
                style: const TextStyle(fontSize: 11.5),
              ),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
          ],
        ),
        if (_pairCode != null) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: isDark ? 0.12 : 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: primary.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _pairCode!.code,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 4,
                        fontFamily: 'monospace',
                        color: primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.l10n.pairingCodeValid5Min,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        final cmd =
                            'python -m agy_hub.agent.pair_cli --gateway ${widget.gatewayBaseUrl} --code ${_pairCode!.code}';
                        Clipboard.setData(ClipboardData(text: cmd));
                        AppTopToast.show(context, context.l10n.pairingCopiedCmdToast);
                      },
                      child: Text(context.l10n.pairingCopyCmdBtn, style: const TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ),
                SelectableText(
                  'python -m agy_hub.agent.pair_cli --gateway ${widget.gatewayBaseUrl} --code ${_pairCode!.code}',
                  style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: muted),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
