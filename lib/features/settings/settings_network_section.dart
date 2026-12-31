import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/notification_prefs.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/task_completion_banner.dart';
import '../auth/auth_controller.dart' show apiClientProvider, authControllerProvider;
import '../hub/hub_controller.dart';

/// Standalone Network & Notifications settings section.
/// Encapsulates all gateway URL controllers, notification channel toggles, thresholds,
/// and test dispatch state, notifying its parent of summary updates via [onSummaryChanged].
class SettingsNetworkSection extends ConsumerStatefulWidget {
  final bool isDark;
  final Color primary;
  final bool isAdmin;
  final String currentUrl;
  final Future<void> Function(String newUrl) onSaveUrl;
  final ValueChanged<String>? onSavedUrlChanged;
  final ValueChanged<String>? onSummaryChanged;

  const SettingsNetworkSection({
    super.key,
    required this.isDark,
    required this.primary,
    required this.isAdmin,
    required this.currentUrl,
    required this.onSaveUrl,
    this.onSavedUrlChanged,
    this.onSummaryChanged,
  });

  @override
  ConsumerState<SettingsNetworkSection> createState() =>
      _SettingsNetworkSectionState();
}

class _SettingsNetworkSectionState
    extends ConsumerState<SettingsNetworkSection> {
  late final TextEditingController _urlController;
  late final TextEditingController _directUrlController;
  late String _savedUrl;
  bool _savingUrl = false;

  bool _loadingNotifyStatus = true;
  bool _discordConfigured = false;
  bool _discordWebhookEnabled = true;
  bool _ntfyConfigured = false;
  bool _ntfyEnabled = true;
  List<String> _availableExternalChannels = const [];
  List<String> _externalChannels = const [];
  String _testingChannel = '';
  double _notifyMinRunSeconds = 15;
  double _notifyAskDelaySeconds = 10;
  bool _savingNotifyConfig = false;
  bool _sendingTestNotify = false;
  late final TextEditingController _minRunController;
  late final TextEditingController _askDelayController;

  @override
  void initState() {
    super.initState();
    _savedUrl = widget.currentUrl;
    _urlController = TextEditingController(text: widget.currentUrl);
    _directUrlController = TextEditingController(
      text: ref.read(authControllerProvider).serverConfig.directBaseUrl,
    );
    _minRunController = TextEditingController(text: '15');
    _askDelayController = TextEditingController(text: '10');
    unawaited(_loadNotifyStatus());
  }

  @override
  void dispose() {
    _urlController.dispose();
    _directUrlController.dispose();
    _minRunController.dispose();
    _askDelayController.dispose();
    super.dispose();
  }

  void _emitSummary() {
    final cb = widget.onSummaryChanged;
    if (cb == null || !mounted) return;
    final anyActive = (_discordConfigured && _discordWebhookEnabled) ||
        (_ntfyConfigured && _ntfyEnabled) ||
        _externalChannels.isNotEmpty;
    final notifyLabel = _loadingNotifyStatus
        ? context.l10n.settingsSummaryNotifyChecking
        : (anyActive
            ? [
                if (_externalChannels.contains('qq')) 'QQ',
                if (_externalChannels.contains('discord')) 'Discord DM',
                if (_discordConfigured && _discordWebhookEnabled)
                  'Discord Webhook',
                if (_ntfyConfigured && _ntfyEnabled) 'ntfy',
              ].join(' · ')
            : context.l10n.settingsSummaryNotifyOff);
    cb('$_savedUrl · $notifyLabel');
  }

  @override
  Widget build(BuildContext context) {
    return _buildNetworkSection(widget.isDark, widget.primary);
  }

  Future<void> _loadNotifyStatus() async {
    try {
      final st = await ref.read(apiClientProvider).getNotificationStatus();
      if (!mounted) return;
      setState(() {
        _discordConfigured = st.discordConfigured;
        _discordWebhookEnabled = st.discordWebhookEnabled;
        _ntfyConfigured = st.ntfyConfigured;
        _ntfyEnabled = st.ntfyEnabled;
        _availableExternalChannels = st.availableExternalChannels;
        _externalChannels = st.externalChannels;
        _notifyMinRunSeconds = st.minRunSeconds;
        _notifyAskDelaySeconds = st.askQuestionDelaySeconds;
        _minRunController.text = st.minRunSeconds.round().toString();
        _askDelayController.text = st.askQuestionDelaySeconds.round().toString();
        _loadingNotifyStatus = false;
      });
      _emitSummary();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingNotifyStatus = false);
    }
  }

  Future<void> _saveNotificationConfig() async {
    if (_savingNotifyConfig) return;
    final minRun = double.tryParse(_minRunController.text.trim());
    final askDelay = double.tryParse(_askDelayController.text.trim());
    if (minRun == null || minRun < 0 || minRun > 3600) {
      AppTopToast.show(context, context.l10n.settingsNotifyMinRunErr, isError: true);
      return;
    }
    if (askDelay == null || askDelay < 1 || askDelay > 600) {
      AppTopToast.show(context, context.l10n.settingsNotifyAskDelayErr, isError: true);
      return;
    }

    setState(() => _savingNotifyConfig = true);
    try {
      final res = await ref.read(apiClientProvider).updateNotificationConfig(
            minRunSeconds: minRun,
            askQuestionDelaySeconds: askDelay,
          );
      if (!mounted) return;
      setState(() {
        _discordConfigured = res.discordConfigured;
        _discordWebhookEnabled = res.discordWebhookEnabled;
        _ntfyConfigured = res.ntfyConfigured;
        _ntfyEnabled = res.ntfyEnabled;
        _externalChannels = res.externalChannels;
        _notifyMinRunSeconds = res.minRunSeconds;
        _notifyAskDelaySeconds = res.askQuestionDelaySeconds;
      });
      _emitSummary();
      AppTopToast.show(
        context,
        res.persisted ? context.l10n.settingsNotifySavedPersisted : context.l10n.settingsNotifySavedMem,
      );
    } catch (e) {
      if (!mounted) return;
      AppTopToast.show(
        context,
        context.l10n.settingsNotifySaveErr(e.toString().replaceFirst('Exception: ', '')),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _savingNotifyConfig = false);
      }
    }
  }

  Future<void> _toggleNotifyChannel({
    List<String>? externalChannels,
    bool? ntfyEnabled,
    bool? discordWebhookEnabled,
  }) async {
    if (_savingNotifyConfig) return;
    setState(() => _savingNotifyConfig = true);
    try {
      final res = await ref.read(apiClientProvider).updateNotificationConfig(
            externalChannels: externalChannels,
            ntfyEnabled: ntfyEnabled,
            discordWebhookEnabled: discordWebhookEnabled,
          );
      if (!mounted) return;
      setState(() {
        _discordConfigured = res.discordConfigured;
        _discordWebhookEnabled = res.discordWebhookEnabled;
        _ntfyConfigured = res.ntfyConfigured;
        _ntfyEnabled = res.ntfyEnabled;
        _externalChannels = res.externalChannels;
      });
      _emitSummary();
    } catch (e) {
      if (!mounted) return;
      AppTopToast.show(
        context,
        context.l10n.settingsNotifyChannelErr(e.toString().replaceFirst('Exception: ', '')),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _savingNotifyConfig = false);
      }
    }
  }

  Future<void> _sendTestNotification({String? channel}) async {
    if (_sendingTestNotify) return;
    setState(() {
      _sendingTestNotify = true;
      _testingChannel = channel ?? '';
    });
    try {
      final (ok, msg) = await ref.read(apiClientProvider).sendTestNotification(channel: channel);
      if (!mounted) return;
      AppTopToast.show(
        context,
        msg.isNotEmpty ? msg : (ok ? context.l10n.settingsTestNotifySent : context.l10n.settingsTestNotifyFail),
        isError: !ok,
      );
    } catch (e) {
      if (!mounted) return;
      AppTopToast.show(context, context.l10n.settingsTestNotifyErr('$e'), isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _sendingTestNotify = false;
          _testingChannel = '';
        });
      }
    }
  }

  Future<void> _saveGatewayUrl() async {
    final next = _urlController.text.trim();
    if (next.isEmpty || _savingUrl) return;
    setState(() => _savingUrl = true);
    try {
      await widget.onSaveUrl(next);
      await ref.read(authControllerProvider.notifier).updateServerUrl(
            next,
            directUrl: _directUrlController.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _savedUrl = next;
        _savingUrl = false;
      });
      widget.onSavedUrlChanged?.call(next);
      _emitSummary();
    } finally {
      if (mounted) {
        setState(() => _savingUrl = false);
      }
    }
  }

  Widget _buildNetworkSection(bool isDark, Color primary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.settingsGatewaySection,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
        ),
        const SizedBox(height: 8),
        if (kIsWeb)
          Text(
            widget.currentUrl,
            style: TextStyle(
              fontSize: 12.5,
              fontFamily: 'monospace',
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'https://agy.example.com',
                    hintStyle: TextStyle(color: isDark ? Colors.white24 : Colors.black26),
                    filled: true,
                    fillColor: context.surfaces.fillBg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(context.surfaces.radiusMd),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _savingUrl ? null : _saveGatewayUrl,
                child: Text(_savingUrl ? context.l10n.sidebarSaving : context.l10n.settingsSaveUrlBtn, style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _directUrlController,
            keyboardType: TextInputType.url,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 13),
            decoration: InputDecoration(
              hintText: context.l10n.settingsDirectUrlHint,
              hintStyle: TextStyle(color: isDark ? Colors.white24 : Colors.black26, fontSize: 12),
              filled: true,
              fillColor: context.surfaces.fillBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(context.surfaces.radiusMd),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        Text(
          context.l10n.settingsInAppNotifySection,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: context.surfaces.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: context.surfaces.hairline,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.settingsInAppTaskBannerTitle,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.surfaces.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.l10n.settingsInAppTaskBannerDesc,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        color: context.surfaces.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const ValueKey('settings_preview_in_app_banner_btn'),
                onPressed: () {
                  final nodeName = ref.read(hubControllerProvider).currentNode?.name.trim();
                  TaskCompletionBanner.show(
                    context,
                    notice: TaskCompletionNotice(
                      nodeId: 'preview',
                      nodeName: (nodeName != null && nodeName.isNotEmpty) ? nodeName : 'Windows PC',
                      sessionId: 'preview_${DateTime.now().millisecondsSinceEpoch}',
                      sessionTitle: context.l10n.bannerPreviewSampleTitle,
                    ),
                    statusLabel: context.l10n.bannerTaskCompleted,
                    actionLabel: context.l10n.bannerViewBtn,
                    onJump: () {},
                  );
                },
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
                child: Text(
                  context.l10n.settingsPreviewBtn,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              const SizedBox(width: 6),
              Switch.adaptive(
                key: const ValueKey('settings_switch_in_app_task_banner'),
                value: ref.watch(notificationPrefsProvider).inAppTaskDoneBannerEnabled,
                activeTrackColor: primary,
                onChanged: (val) => ref
                    .read(notificationPrefsProvider.notifier)
                    .setInAppTaskDoneBannerEnabled(val),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              context.l10n.settingsNotifySection,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
            ),
            const Spacer(),
            if (_loadingNotifyStatus)
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.6),
              )
            else if (!widget.isAdmin)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ch in _externalChannels)
                    _buildStatusBadge(
                      isDark: isDark,
                      active: true,
                      label: ch == 'qq' ? 'QQ' : (ch == 'discord' ? 'Discord DM' : ch),
                    ),
                  if (_discordConfigured && _discordWebhookEnabled)
                    _buildStatusBadge(isDark: isDark, active: true, label: 'Webhook'),
                  if (_ntfyConfigured && _ntfyEnabled)
                    _buildStatusBadge(isDark: isDark, active: true, label: 'ntfy'),
                ],
              ),
          ],
        ),
        if (widget.isAdmin) ...[
          const SizedBox(height: 10),
          for (final ch in _availableExternalChannels) ...[
            Builder(builder: (context) {
              final enabled = _externalChannels.contains(ch);
              final label = ch == 'qq' ? 'QQ' : (ch == 'discord' ? 'Discord DM' : ch);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const Spacer(),
                    OutlinedButton(
                      key: ValueKey('settings_test_channel_$ch'),
                      onPressed: (!enabled || _sendingTestNotify)
                          ? null
                          : () => _sendTestNotification(channel: ch),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      ),
                      child: Text(
                        (_sendingTestNotify && _testingChannel == ch) ? context.l10n.settingsSendingBtn : context.l10n.settingsTestBtn,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch.adaptive(
                      key: ValueKey('settings_switch_channel_$ch'),
                      value: enabled,
                      activeTrackColor: primary,
                      onChanged: _savingNotifyConfig
                          ? null
                          : (val) {
                              final next = List<String>.from(_externalChannels);
                              if (val && !next.contains(ch)) {
                                next.add(ch);
                              } else if (!val) {
                                next.remove(ch);
                              }
                              _toggleNotifyChannel(externalChannels: next);
                            },
                    ),
                  ],
                ),
              );
            }),
          ],
          if (_ntfyConfigured)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Text(
                    'ntfy',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    key: const ValueKey('settings_test_channel_ntfy'),
                    onPressed: (!_ntfyEnabled || _sendingTestNotify)
                        ? null
                        : () => _sendTestNotification(channel: 'ntfy'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    ),
                    child: Text(
                      (_sendingTestNotify && _testingChannel == 'ntfy') ? context.l10n.settingsSendingBtn : context.l10n.settingsTestBtn,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch.adaptive(
                    key: const ValueKey('settings_switch_channel_ntfy'),
                    value: _ntfyEnabled,
                    activeTrackColor: primary,
                    onChanged: _savingNotifyConfig
                        ? null
                        : (val) => _toggleNotifyChannel(ntfyEnabled: val),
                  ),
                ],
              ),
            ),
          if (_discordConfigured)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Text(
                    'Discord Webhook',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    key: const ValueKey('settings_test_channel_discord_webhook'),
                    onPressed: (!_discordWebhookEnabled || _sendingTestNotify)
                        ? null
                        : () => _sendTestNotification(channel: 'discord_webhook'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    ),
                    child: Text(
                      (_sendingTestNotify && _testingChannel == 'discord_webhook') ? context.l10n.settingsSendingBtn : context.l10n.settingsTestBtn,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch.adaptive(
                    key: const ValueKey('settings_switch_channel_discord_webhook'),
                    value: _discordWebhookEnabled,
                    activeTrackColor: primary,
                    onChanged: _savingNotifyConfig
                        ? null
                        : (val) => _toggleNotifyChannel(discordWebhookEnabled: val),
                  ),
                ],
              ),
            ),
        ],
        if (!widget.isAdmin) ...[
          const SizedBox(height: 6),
          Text(
            context.l10n.settingsNotifyThresholdSummary(_notifyMinRunSeconds.toInt(), _notifyAskDelaySeconds.toInt()),
            style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54),
          ),
        ],
        if (widget.isAdmin) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _minRunController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: InputDecoration(
                    labelText: context.l10n.settingsNotifyMinRunLabel,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _askDelayController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: InputDecoration(
                    labelText: context.l10n.settingsNotifyAskDelayLabel,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('settings_save_notify_btn'),
            onPressed: _savingNotifyConfig ? null : () => _saveNotificationConfig(),
            icon: _savingNotifyConfig
                ? const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 1.8),
                  )
                : const Icon(Icons.save_outlined, size: 15),
            label: Text(
              _savingNotifyConfig ? context.l10n.sidebarSaving : context.l10n.settingsSaveNotifyBtn,
              style: const TextStyle(fontSize: 12),
            ),
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
          ),
        ],
      ],
    );
  }

  Widget _buildStatusBadge({
    required bool isDark,
    required bool active,
    required String label,
  }) {
    final badgeColor = active
        ? AppColors.statusGreen(isDark)
        : (isDark ? Colors.white30 : Colors.black26);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: active
              ? AppColors.statusGreen(isDark)
              : (isDark ? Colors.white54 : Colors.black45),
        ),
      ),
    );
  }

}
