import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_client.dart';
import '../../core/platform/desktop_window_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../models/models.dart';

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
        throw Exception('写入本机 %APPDATA%\\TetraSync\\agent_config.json 失败');
      }
      if (!_localOnline) {
        await DesktopWindowService.instance.launchTrayAgentDaemon();
        await Future<void>.delayed(const Duration(milliseconds: 1400));
      }
      await _refreshLocalHostState();
      if (!mounted) return;
      widget.onNodePaired?.call();
      AppTopToast.show(context, '本机节点 ${res.name} 已完成一键配对并拉起');
    } catch (e) {
      if (mounted) {
        AppTopToast.show(
          context,
          '本机配对失败: ${e.toString().replaceFirst('Exception: ', '')}',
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
      AppTopToast.show(context, '生成配对码失败: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final green = AppColors.statusGreen(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (DesktopWindowService.isWindowsDesktop) ...[
          Row(
            children: [
              Text(
                '本机节点一体化托管',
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
                        ? '本机在线 ${_localAgentVersion.isNotEmpty ? "v$_localAgentVersion" : ""}'
                        : (_hostInfo?.hasConfig == true ? '已配对(未运行)' : '未配对'),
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
                tooltip: '刷新本机探测',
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
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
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
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: '节点 ID',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _nodeNameCtrl,
                        style: const TextStyle(fontSize: 12),
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: '显示名称',
                          border: OutlineInputBorder(),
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
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Tailscale / 内网 IP',
                          border: OutlineInputBorder(),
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
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: '端口',
                          border: OutlineInputBorder(),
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
                        _pairingSelf ? '配对并启动中...' : '一键配对并启动本机节点',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    if (!_localOnline && _hostInfo?.hasConfig == true)
                      OutlinedButton(
                        onPressed: () async {
                          final ok = await DesktopWindowService.instance.launchTrayAgentDaemon();
                          await Future<void>.delayed(const Duration(milliseconds: 1200));
                          await _refreshLocalHostState();
                          if (context.mounted) {
                            AppTopToast.show(context, ok ? '已拉起托盘守护' : '未找到守护程序', isError: !ok);
                          }
                        },
                        child: const Text('拉起托盘', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
                if (_hostInfo?.isPackaged == true) ...[
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('开机自动启动托盘守护', style: TextStyle(fontSize: 12)),
                    subtitle: Text(
                      '关闭前端窗口时保留低占用后台节点运行',
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                    value: _autostart,
                    onChanged: (v) async {
                      final ok = await DesktopWindowService.instance.setTrayAutostartEnabled(v);
                      if (!mounted) return;
                      if (ok) {
                        setState(() => _autostart = v);
                      } else {
                        AppTopToast.show(context, '修改自启注册表失败', isError: true);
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
                '生成配对码',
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
                _generatingCode ? '生成中...' : (_pairCode == null ? '生成' : '重新生成'),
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
                        '5 分钟内单次有效',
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
                        AppTopToast.show(context, '已复制配对命令');
                      },
                      child: const Text('复制命令', style: TextStyle(fontSize: 11.5)),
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
