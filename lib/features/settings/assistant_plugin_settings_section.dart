import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/theme/surface_tokens.dart';

class AssistantPluginSettingsSection extends StatefulWidget {
  final ApiClient api;
  final bool isDark;

  const AssistantPluginSettingsSection({
    super.key,
    required this.api,
    required this.isDark,
  });

  @override
  State<AssistantPluginSettingsSection> createState() => _AssistantPluginSettingsSectionState();
}

class _AssistantPluginSettingsSectionState extends State<AssistantPluginSettingsSection> {
  int _activePlugin = 0; // 0: quota, 1: webclass, 2: mail
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, dynamic> _data = const {};

  // Quota transient inputs
  final Map<String, TextEditingController> _quotaAddCtrls = {};
  final Map<String, TextEditingController> _quotaThreshCtrls = {};

  // WebClass controllers
  final _wcUserCtrl = TextEditingController();
  final _wcPassCtrl = TextEditingController();
  final _wcEntryCtrl = TextEditingController();
  final _wcTimeCtrl = TextEditingController();
  final _wcTzCtrl = TextEditingController();
  final _wcRcloneRemoteCtrl = TextEditingController();
  final _wcRcloneRootCtrl = TextEditingController();
  final _wcStateIdCtrl = TextEditingController();
  final _wcReportIdCtrl = TextEditingController();
  bool _wcScheduleEnabled = false;

  // Mail controllers
  final _mailTimeCtrl = TextEditingController();
  final _mailTzCtrl = TextEditingController();
  final _mailLookbackCtrl = TextEditingController();
  final _mailOverlapCtrl = TextEditingController();
  final _mailPriorityCtrl = TextEditingController();
  final _mailBackupRemoteCtrl = TextEditingController();
  bool _mailDryRun = false;
  bool _mailTrashEnabled = true;
  bool _mailDeliveryEnabled = false;
  bool _mailBackupEnabled = false;
  List<Map<String, dynamic>> _mailAccounts = [];
  final Map<String, TextEditingController> _mailAccountEmailCtrls = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _quotaAddCtrls.values) {
      c.dispose();
    }
    for (final c in _quotaThreshCtrls.values) {
      c.dispose();
    }
    _wcUserCtrl.dispose();
    _wcPassCtrl.dispose();
    _wcEntryCtrl.dispose();
    _wcTimeCtrl.dispose();
    _wcTzCtrl.dispose();
    _wcRcloneRemoteCtrl.dispose();
    _wcRcloneRootCtrl.dispose();
    _wcStateIdCtrl.dispose();
    _wcReportIdCtrl.dispose();
    _mailTimeCtrl.dispose();
    _mailTzCtrl.dispose();
    _mailLookbackCtrl.dispose();
    _mailOverlapCtrl.dispose();
    _mailPriorityCtrl.dispose();
    _mailBackupRemoteCtrl.dispose();
    for (final c in _mailAccountEmailCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.getAssistantSettings();
      if (!mounted) return;
      _applyData(res);
      setState(() {
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _applyData(Map<String, dynamic> raw) {
    _data = raw;
    // Quota
    final quota = raw['quota'] is Map ? Map<String, dynamic>.from(raw['quota'] as Map) : const <String, dynamic>{};
    final services = (quota['services'] as List?) ?? const [];
    for (final item in services) {
      if (item is! Map) continue;
      final svc = item['service']?.toString() ?? '';
      if (svc.isEmpty) continue;
      _quotaAddCtrls.putIfAbsent(svc, () => TextEditingController());
      final tCtrl = _quotaThreshCtrls.putIfAbsent(svc, () => TextEditingController());
      tCtrl.text = (item['threshold'] ?? '').toString();
    }

    // WebClass
    final wc = raw['webclass'] is Map ? Map<String, dynamic>.from(raw['webclass'] as Map) : const <String, dynamic>{};
    _wcUserCtrl.text = wc['username']?.toString() ?? '';
    _wcPassCtrl.clear();
    _wcEntryCtrl.text = wc['webclass_entry']?.toString() ?? '';
    _wcTimeCtrl.text = wc['daily_time']?.toString() ?? '19:00';
    _wcTzCtrl.text = wc['timezone']?.toString() ?? 'Asia/Tokyo';
    _wcRcloneRemoteCtrl.text = wc['rclone_remote']?.toString() ?? '';
    _wcRcloneRootCtrl.text = wc['rclone_root_folder_id']?.toString() ?? '';
    _wcStateIdCtrl.text = wc['shared_state_id']?.toString() ?? '';
    _wcReportIdCtrl.text = wc['shared_report_id']?.toString() ?? '';
    _wcScheduleEnabled = wc['enable_schedule_after_acceptance'] == true;

    // Mail
    final mail = raw['mail'] is Map ? Map<String, dynamic>.from(raw['mail'] as Map) : const <String, dynamic>{};
    _mailTimeCtrl.text = mail['daily_time']?.toString() ?? '09:00';
    _mailTzCtrl.text = mail['timezone']?.toString() ?? 'Asia/Tokyo';
    _mailLookbackCtrl.text = (mail['initial_lookback_days'] ?? 7).toString();
    _mailOverlapCtrl.text = (mail['incremental_overlap_hours'] ?? 48).toString();
    _mailPriorityCtrl.text = (mail['priority_hours'] ?? 72).toString();
    _mailBackupRemoteCtrl.text = mail['backup_remote']?.toString() ?? '';
    _mailDryRun = mail['dry_run'] == true;
    _mailTrashEnabled = mail['trash_enabled'] != false;
    _mailDeliveryEnabled = mail['delivery_enabled'] == true;
    _mailBackupEnabled = mail['backup_enabled'] == true;
    final rawAccs = (mail['accounts'] as List?) ?? const [];
    _mailAccounts = rawAccs
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    for (final acc in _mailAccounts) {
      final name = acc['name']?.toString() ?? '';
      if (name.isEmpty) continue;
      final ctrl = _mailAccountEmailCtrls.putIfAbsent(name, () => TextEditingController());
      ctrl.text = acc['email']?.toString() ?? '';
    }
  }

  Future<void> _savePlugin(String plugin, Map<String, dynamic> payload) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final res = await widget.api.updateAssistantSettings(plugin: plugin, data: payload);
      if (!mounted) return;
      if (res.ok) {
        if (res.settings != null) {
          _applyData(res.settings!);
        }
        AppTopToast.show(context, res.message.isNotEmpty ? res.message : context.l10n.pluginSavedToast);
      } else {
        AppTopToast.show(context, res.message.isNotEmpty ? res.message : context.l10n.pluginSaveFailedToast, isError: true);
      }
    } catch (e) {
      if (mounted) {
        AppTopToast.show(context, context.l10n.pluginSaveErrToast('$e'), isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _card({required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.surfaces.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.surfaces.hairline,
          width: 0.9,
        ),
      ),
      child: child,
    );
  }

  Widget _field(String label, TextEditingController ctrl, {bool obscure = false, String? hint}) {
    final muted = context.surfaces.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: muted)),
          const SizedBox(height: 5),
          TextField(
            controller: ctrl,
            obscureText: obscure,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuotaTab() {
    final quota = _data['quota'] is Map ? Map<String, dynamic>.from(_data['quota'] as Map) : const <String, dynamic>{};
    final services = (quota['services'] as List?) ?? const [];
    final muted = context.surfaces.textSecondary;
    final green = AppColors.statusGreen(widget.isDark);

    if (quota['available'] != true) {
      return _card(child: Text(context.l10n.pluginNoQuotaTool, style: TextStyle(color: muted, fontSize: 13)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.pluginConfigPathLabel('${quota['config_path'] ?? ''}'),
                  style: TextStyle(fontSize: 11.5, color: muted),
                ),
              ),
              FilledButton.icon(
                onPressed: _saving
                    ? null
                    : () {
                        final thresholds = <String, double>{};
                        for (final item in services) {
                          if (item is! Map) continue;
                          final svc = item['service']?.toString() ?? '';
                          final tKey = item['threshold_key']?.toString() ?? '';
                          final val = double.tryParse(_quotaThreshCtrls[svc]?.text.trim() ?? '');
                          if (tKey.isNotEmpty && val != null) {
                            thresholds[tKey] = val;
                          }
                        }
                        _savePlugin('quota', {'thresholds': thresholds});
                      },
                icon: const Icon(Icons.save_outlined, size: 15),
                label: Text(context.l10n.pluginSaveThresholdBtn, style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        for (final raw in services)
          if (raw is Map) _buildSingleQuotaServiceCard(Map<String, dynamic>.from(raw), green, muted),
      ],
    );
  }

  Widget _buildSingleQuotaServiceCard(Map<String, dynamic> item, Color green, Color muted) {
    final svc = item['service']?.toString() ?? '';
    final label = item['label']?.toString() ?? svc;
    final unit = item['unit']?.toString() ?? '';
    final keys = (item['keys'] as List?) ?? const [];
    final addCtrl = _quotaAddCtrls.putIfAbsent(svc, () => TextEditingController());
    final threshCtrl = _quotaThreshCtrls.putIfAbsent(svc, () => TextEditingController());

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: green.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('${keys.length} Key', style: TextStyle(fontSize: 11, color: green, fontWeight: FontWeight.w600)),
              ),
              const Spacer(),
              Text(context.l10n.pluginAlertThresholdLabel(unit), style: TextStyle(fontSize: 11.5, color: muted)),
              const SizedBox(width: 6),
              SizedBox(
                width: 78,
                child: TextField(
                  controller: threshCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(7)),
                  ),
                ),
              ),
            ],
          ),
          if (keys.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final k in keys)
                  if (k is Map)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        k['masked']?.toString() ?? '***',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                      ),
                      deleteIcon: const Icon(Icons.close_rounded, size: 15),
                      onDeleted: _saving
                          ? null
                          : () {
                              final kid = k['id']?.toString() ?? '';
                              if (kid.isEmpty) return;
                              _savePlugin('quota', {
                                'remove_key_ids': {
                                  svc: [kid],
                                },
                              });
                            },
                    ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: addCtrl,
                  obscureText: true,
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: context.l10n.pluginPasteKeyHint(label),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _saving
                    ? null
                    : () async {
                        final rawKey = addCtrl.text.trim();
                        if (rawKey.isEmpty) return;
                        addCtrl.clear();
                        await _savePlugin('quota', {
                          'add_keys': {
                            svc: [rawKey],
                          },
                        });
                      },
                child: Text(context.l10n.pluginAddKeyBtn, style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWebClassTab() {
    final wc = _data['webclass'] is Map ? Map<String, dynamic>.from(_data['webclass'] as Map) : const <String, dynamic>{};
    final muted = context.surfaces.textSecondary;
    if (wc['available'] != true) {
      return _card(child: Text(context.l10n.pluginNoWebclassConfig, style: TextStyle(color: muted, fontSize: 13)));
    }
    final hasPass = wc['has_password'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.pluginWcAccountSection, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              _field(context.l10n.pluginWcUserLabel, _wcUserCtrl),
              _field(
                context.l10n.pluginWcPassLabel,
                _wcPassCtrl,
                obscure: true,
                hint: hasPass ? context.l10n.pluginWcPassSetHint : context.l10n.pluginWcPassUnsetHint,
              ),
              _field(context.l10n.pluginWcUrlLabel, _wcEntryCtrl),
            ],
          ),
        ),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.pluginWcScheduleSection, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _field(context.l10n.pluginWcDailyTimeLabel, _wcTimeCtrl)),
                  const SizedBox(width: 10),
                  Expanded(child: _field(context.l10n.pluginWcTzLabel, _wcTzCtrl)),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(context.l10n.pluginWcEnableSchedule, style: const TextStyle(fontSize: 12.5)),
                value: _wcScheduleEnabled,
                onChanged: (v) => setState(() => _wcScheduleEnabled = v),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: _field(context.l10n.pluginWcRcloneRemote, _wcRcloneRemoteCtrl)),
                  const SizedBox(width: 10),
                  Expanded(child: _field(context.l10n.pluginWcRootId, _wcRcloneRootCtrl)),
                ],
              ),
              Row(
                children: [
                  Expanded(child: _field(context.l10n.pluginWcStateId, _wcStateIdCtrl)),
                  const SizedBox(width: 10),
                  Expanded(child: _field(context.l10n.pluginWcReportId, _wcReportIdCtrl)),
                ],
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _saving
                ? null
                : () => _savePlugin('webclass', {
                      'username': _wcUserCtrl.text.trim(),
                      if (_wcPassCtrl.text.trim().isNotEmpty) 'password': _wcPassCtrl.text.trim(),
                      'webclass_entry': _wcEntryCtrl.text.trim(),
                      'daily_time': _wcTimeCtrl.text.trim(),
                      'timezone': _wcTzCtrl.text.trim(),
                      'enable_schedule_after_acceptance': _wcScheduleEnabled,
                      'rclone_remote': _wcRcloneRemoteCtrl.text.trim(),
                      'rclone_root_folder_id': _wcRcloneRootCtrl.text.trim(),
                      'shared_state_id': _wcStateIdCtrl.text.trim(),
                      'shared_report_id': _wcReportIdCtrl.text.trim(),
                    }),
            icon: const Icon(Icons.save_outlined, size: 16),
            label: Text(context.l10n.pluginWcSaveBtn),
          ),
        ),
      ],
    );
  }

  Widget _buildMailTab() {
    final mail = _data['mail'] is Map ? Map<String, dynamic>.from(_data['mail'] as Map) : const <String, dynamic>{};
    final muted = context.surfaces.textSecondary;
    final green = AppColors.statusGreen(widget.isDark);
    final red = AppColors.statusRed(widget.isDark);

    if (mail['available'] != true) {
      return _card(child: Text(context.l10n.pluginNoMailConfig, style: TextStyle(color: muted, fontSize: 13)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.pluginMailAccountSection, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (int i = 0; i < _mailAccounts.length; i++) ...[
                Builder(
                  builder: (_) {
                    final acc = _mailAccounts[i];
                    final name = acc['name']?.toString() ?? '';
                    final ready = acc['token_ready'] == true;
                    final enabled = acc['enabled'] != false;
                    final ctrl = _mailAccountEmailCtrls.putIfAbsent(name, () => TextEditingController());
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 82,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                Text(
                                  ready ? context.l10n.pluginMailTokenReady : context.l10n.pluginMailTokenMissing,
                                  style: TextStyle(fontSize: 10.5, color: ready ? green : red),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: ctrl,
                              style: const TextStyle(fontSize: 12.5),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: context.l10n.pluginMailAddressHint,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: enabled,
                            onChanged: (v) {
                              setState(() {
                                _mailAccounts[i] = {...acc, 'enabled': v};
                              });
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.pluginMailPolicySection, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(context.l10n.pluginMailDryRun, style: const TextStyle(fontSize: 12.5)),
                value: _mailDryRun,
                onChanged: (v) => setState(() => _mailDryRun = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(context.l10n.pluginMailAllowTrash, style: const TextStyle(fontSize: 12.5)),
                value: _mailTrashEnabled,
                onChanged: (v) => setState(() => _mailTrashEnabled = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(context.l10n.pluginMailEnableDigest, style: const TextStyle(fontSize: 12.5)),
                value: _mailDeliveryEnabled,
                onChanged: (v) => setState(() => _mailDeliveryEnabled = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(context.l10n.pluginMailEnableBackup, style: const TextStyle(fontSize: 12.5)),
                value: _mailBackupEnabled,
                onChanged: (v) => setState(() => _mailBackupEnabled = v),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: _field(context.l10n.pluginMailDailyTime, _mailTimeCtrl)),
                  const SizedBox(width: 8),
                  Expanded(child: _field(context.l10n.pluginWcTzLabel, _mailTzCtrl)),
                  const SizedBox(width: 8),
                  Expanded(child: _field(context.l10n.pluginMailBackupRemote, _mailBackupRemoteCtrl)),
                ],
              ),
              Row(
                children: [
                  Expanded(child: _field(context.l10n.pluginMailLookbackDays, _mailLookbackCtrl)),
                  const SizedBox(width: 8),
                  Expanded(child: _field(context.l10n.pluginMailOverlapHours, _mailOverlapCtrl)),
                  const SizedBox(width: 8),
                  Expanded(child: _field(context.l10n.pluginMailPriorityHours, _mailPriorityCtrl)),
                ],
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _saving
                ? null
                : () => _savePlugin('mail', {
                      'daily_time': _mailTimeCtrl.text.trim(),
                      'timezone': _mailTzCtrl.text.trim(),
                      'dry_run': _mailDryRun,
                      'trash_enabled': _mailTrashEnabled,
                      'delivery_enabled': _mailDeliveryEnabled,
                      'backup_enabled': _mailBackupEnabled,
                      'backup_remote': _mailBackupRemoteCtrl.text.trim(),
                      'initial_lookback_days': int.tryParse(_mailLookbackCtrl.text.trim()) ?? 7,
                      'incremental_overlap_hours': int.tryParse(_mailOverlapCtrl.text.trim()) ?? 48,
                      'priority_hours': int.tryParse(_mailPriorityCtrl.text.trim()) ?? 72,
                      'accounts': [
                        for (final acc in _mailAccounts)
                          {
                            'name': acc['name'],
                            'email': _mailAccountEmailCtrls[acc['name']?.toString() ?? '']?.text.trim() ?? '',
                            'enabled': acc['enabled'] != false,
                          },
                      ],
                    }),
            icon: const Icon(Icons.save_outlined, size: 16),
            label: Text(context.l10n.pluginMailSaveBtn),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = context.surfaces.textSecondary;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.pluginLoadFailed(_error!), style: TextStyle(color: muted, fontSize: 12.5)),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: Text(context.l10n.commonRetry),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<int>(
                segments: [
                  ButtonSegment<int>(value: 0, label: Text(context.l10n.wsAssistantQuotaTitle, style: const TextStyle(fontSize: 12))),
                  const ButtonSegment<int>(value: 1, label: Text('WebClass', style: TextStyle(fontSize: 12))),
                  ButtonSegment<int>(value: 2, label: Text(context.l10n.wsAssistantMailTitle, style: const TextStyle(fontSize: 12))),
                ],
                selected: {_activePlugin},
                onSelectionChanged: (s) {
                  if (s.isNotEmpty) setState(() => _activePlugin = s.first);
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: context.l10n.pluginReloadTip,
              onPressed: _saving ? null : _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_activePlugin == 0) _buildQuotaTab(),
        if (_activePlugin == 1) _buildWebClassTab(),
        if (_activePlugin == 2) _buildMailTab(),
      ],
    );
  }
}
