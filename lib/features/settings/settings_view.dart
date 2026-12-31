import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_runtime_config.dart';
import '../../core/config/app_update_service.dart';
import '../../core/config/composer_prefs.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/platform/android_native_bridge.dart';
import '../../core/platform/desktop_window_service.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/platform/windows_updater.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/theme/motion_tokens.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/sliding_segmented_pill.dart';
import '../../models/models.dart';
import '../auth/auth_controller.dart' show apiClientProvider, authControllerProvider;
import '../onboarding/onboarding_wizard_dialog.dart';
import '../hub/download_progress_dialog.dart';
import '../hub/hub_controller.dart';
import 'assistant_plugin_settings_section.dart';
import 'node_pairing_section.dart';
import 'settings_appearance_section.dart';
import 'settings_network_section.dart';

part 'settings_actions.dart';
part 'settings_node_section.dart';
part 'settings_portal_section.dart';
part 'settings_account_section.dart';

enum SettingsCategory {
  general,
  desktop,
  node,
  network,
  assistantPlugins,
  account,
}

class _SettingsCategoryMeta {
  final SettingsCategory category;
  final String title;
  final IconData icon;

  const _SettingsCategoryMeta({
    required this.category,
    required this.title,
    required this.icon,
  });
}

const List<_SettingsCategoryMeta> _kSettingsCategories = [
  _SettingsCategoryMeta(
    category: SettingsCategory.general,
    title: '通用',
    icon: Icons.tune_rounded,
  ),
  _SettingsCategoryMeta(
    category: SettingsCategory.desktop,
    title: '桌面与传送门',
    icon: Icons.desktop_windows_outlined,
  ),
  _SettingsCategoryMeta(
    category: SettingsCategory.node,
    title: '节点与电源',
    icon: Icons.dns_outlined,
  ),
  _SettingsCategoryMeta(
    category: SettingsCategory.network,
    title: '连接与通知',
    icon: Icons.hub_outlined,
  ),
  _SettingsCategoryMeta(
    category: SettingsCategory.assistantPlugins,
    title: '个人助理',
    icon: Icons.extension_outlined,
  ),
  _SettingsCategoryMeta(
    category: SettingsCategory.account,
    title: '账号与关于',
    icon: Icons.person_outline_rounded,
  ),
];

class SettingsView extends ConsumerStatefulWidget {
  static const double splitPaneBreakpoint = 720.0;

  final SettingsCategory? initialCategory;
  final bool isSplitPane;
  final UserProfile user;
  final String currentUrl;
  final String currentAppVersion;
  final AppReleaseInfo? initialAppUpdate;
  final ValueChanged<AppReleaseInfo?>? onUpdateBadgeChanged;
  final Future<void> Function(String newUrl) onSaveUrl;
  final VoidCallback onLogout;
  final bool showAssistantPlugins;
  final bool? autoCheckGatewayUpdate;

  const SettingsView({
    super.key,
    this.initialCategory,
    required this.isSplitPane,
    required this.user,
    required this.currentUrl,
    this.currentAppVersion = kFallbackAppVersion,
    this.initialAppUpdate,
    this.onUpdateBadgeChanged,
    required this.onSaveUrl,
    required this.onLogout,
    this.showAssistantPlugins = true,
    this.autoCheckGatewayUpdate,
  });

  static Future<void> open(
    BuildContext context, {
    SettingsCategory? initialCategory,
    required UserProfile user,
    required String currentUrl,
    String currentAppVersion = kFallbackAppVersion,
    AppReleaseInfo? initialAppUpdate,
    ValueChanged<AppReleaseInfo?>? onUpdateBadgeChanged,
    required Future<void> Function(String newUrl) onSaveUrl,
    required VoidCallback onLogout,
    bool showAssistantPlugins = true,
  }) {
    final size = MediaQuery.sizeOf(context);
    if (size.width >= splitPaneBreakpoint) {
      final dialogW = (size.width - 48).clamp(480.0, 780.0);
      final dialogH = (size.height - 48).clamp(420.0, 620.0);
      return MotionTokens.showSmoothDialog<void>(
        context: context,
        builder: (dCtx) {
          final tokens = dCtx.surfaces;
          return Dialog(
            backgroundColor: tokens.canvasBg,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: tokens.hairline, width: 1.0),
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: dialogW,
              height: dialogH,
              child: SettingsView(
                initialCategory: initialCategory,
                isSplitPane: true,
                user: user,
                currentUrl: currentUrl,
                currentAppVersion: currentAppVersion,
                initialAppUpdate: initialAppUpdate,
                onUpdateBadgeChanged: onUpdateBadgeChanged,
                onSaveUrl: onSaveUrl,
                onLogout: onLogout,
                showAssistantPlugins: showAssistantPlugins,
              ),
            ),
          );
        },
      );
    }

    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsView(
          initialCategory: initialCategory,
          isSplitPane: false,
          user: user,
          currentUrl: currentUrl,
          currentAppVersion: currentAppVersion,
          initialAppUpdate: initialAppUpdate,
          onUpdateBadgeChanged: onUpdateBadgeChanged,
          onSaveUrl: onSaveUrl,
          onLogout: onLogout,
          showAssistantPlugins: showAssistantPlugins,
        ),
      ),
    );
  }

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  late SettingsCategory _selectedCategory;
  late bool _showMobileDetail;
  late String _savedUrl;
  late String _networkSummary;

  late String _appVersion;
  AppReleaseInfo? _latestRelease;
  bool _checkingAppUpdate = false;
  bool _appUpdateChecked = false;
  String? _appUpdateError;
  String? _downloadedApkPath;
  bool _installingApk = false;

  bool _loadingAdminNodes = false;
  List<HostNode> _adminNodes = const [];
  bool _loadingAdminUsers = false;
  List<UserProfile> _adminUsers = const [];
  String _adminUsersError = '';
  final Set<String> _expandedUsernames = <String>{};
  final Map<String, Map<String, UserPermissionGrant>> _userDraftPerms = {};
  final Map<String, String> _userDraftDefaultNodes = {};
  final Set<String> _savingUsernames = <String>{};
  final Map<String, NodeUpdateStatus> _nodeUpdateStatuses = {};
  final Map<String, String> _nodeUpdateErrors = {};
  final Set<String> _checkingNodeIds = {};
  final Set<String> _updatingNodeIds = {};
  GatewayUpdateStatus? _gatewayUpdateStatus;
  bool _loadingGatewayUpdate = false;
  bool _applyingGatewayUpdate = false;
  bool _savingGatewayAutoUpdate = false;
  String _gatewayUpdateError = '';
  String _selectedPowerAction = 'shutdown';

  static const String _prefPortalAutoCopyText = 'tetrasync_portal_auto_copy_text';
  String _transferInboxDir = '';
  String _defaultTransferInboxDir = '';
  bool _transferInboxIsCustom = false;
  bool _loadingPortalConfig = false;
  bool _savingPortalConfig = false;
  bool _autoCopyPortalText = false;
  int _portalLogCount = 0;

  bool get _isAdmin => widget.user.role == 'admin';

  List<_SettingsCategoryMeta> get _visibleCategories => _kSettingsCategories.where((m) {
        if (m.category == SettingsCategory.account) return false;
        if (m.category == SettingsCategory.desktop && !DesktopWindowService.isWindowsDesktop) {
          return false;
        }
        if (m.category == SettingsCategory.assistantPlugins &&
            (!_isAdmin || !widget.showAssistantPlugins)) {
          return false;
        }
        return true;
      }).toList();

  @override
  void initState() {
    super.initState();
    final reqCat = widget.initialCategory ?? SettingsCategory.general;
    final blockedPlugin = reqCat == SettingsCategory.assistantPlugins &&
        (!_isAdmin || !widget.showAssistantPlugins);
    final blockedDesktop =
        reqCat == SettingsCategory.desktop && !DesktopWindowService.isWindowsDesktop;
    _selectedCategory = (blockedPlugin || blockedDesktop) ? SettingsCategory.general : reqCat;
    _showMobileDetail = !widget.isSplitPane && widget.initialCategory != null;
    _savedUrl = widget.currentUrl;
    _networkSummary = widget.currentUrl;
    _appVersion = widget.currentAppVersion;
    _latestRelease = widget.initialAppUpdate;
    _appUpdateChecked = widget.initialAppUpdate != null;

    final initialPower = ref.read(hubControllerProvider).nodePowerStatus;
    if (initialPower != null && initialPower.enabled) {
      _selectedPowerAction = initialPower.action;
    }

    unawaited(ref.read(hubControllerProvider.notifier).refreshNodePowerStatus());
    unawaited(_initAppUpdateSection());
    _loadAdminNodes();
    if (_isAdmin) {
      _loadAdminUsers();
    }
    if (DesktopWindowService.isWindowsDesktop) {
      _defaultTransferInboxDir = DesktopWindowService.instance.defaultTransferInboxDir();
      _transferInboxDir = _defaultTransferInboxDir;
      unawaited(_loadPortalSettings());
    }
  }

  bool _didProbeGatewayUpdate = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didProbeGatewayUpdate) {
      _didProbeGatewayUpdate = true;
      final allow = widget.autoCheckGatewayUpdate ??
          AppRuntimeConfig.of(context).enableBackgroundProbes;
      if (_isAdmin && allow) {
        unawaited(_loadGatewayUpdateStatus(force: false));
      }
    }
  }

  void _updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  String _categoryTitle(BuildContext context, SettingsCategory category) {
    final l10n = context.l10n;
    return switch (category) {
      SettingsCategory.general => l10n.settingsCatGeneral,
      SettingsCategory.desktop => l10n.settingsCatDesktop,
      SettingsCategory.node => l10n.settingsCatNode,
      SettingsCategory.network => l10n.settingsCatNetwork,
      SettingsCategory.assistantPlugins => l10n.settingsCatAssistant,
      SettingsCategory.account => l10n.settingsCatAccount,
    };
  }

  String _categorySummary(
    SettingsCategory category, {
    required bool isDark,
    required ThemeState themeState,
    required ComposerPrefs prefs,
    required HubState hubState,
  }) {
    switch (category) {
      case SettingsCategory.general:
        final l10n = context.l10n;
        final modeLabel = isDark ? l10n.settingsThemeDark : l10n.settingsThemeLight;
        final accentLabel = SettingsAppearanceSection.localizedAccentName(l10n, themeState.accent);
        final queueLabel = prefs.queueMode == ComposerPrefs.queueModeImmediate ? context.l10n.chatSteerTooltip : context.l10n.chatQueueTooltip;
        return '$modeLabel · $accentLabel · $queueLabel';
      case SettingsCategory.desktop:
        return DesktopWindowService.instance.closeActionNotifier.value == DesktopCloseAction.capsule
            ? context.l10n.settingsSummaryDesktopCapsule
            : context.l10n.settingsSummaryDesktopTray;
      case SettingsCategory.node:
        final node = hubState.currentNode;
        final power = hubState.nodePowerStatus;
        final nodeName = node?.name ?? hubState.selectedNodeId;
        if (power != null && power.enabled) {
          return context.l10n.settingsSummaryNodePowerArmed(nodeName, power.action == 'reboot' ? context.l10n.hubPowerActionReboot : context.l10n.hubPowerActionShutdown);
        }
        return nodeName.isNotEmpty ? nodeName : context.l10n.settingsSummaryNodePowerFallback;
      case SettingsCategory.network:
        return _networkSummary;
      case SettingsCategory.assistantPlugins:
        return context.l10n.settingsSummaryAssistant;
      case SettingsCategory.account:
        final release = _latestRelease;
        final hasNew = isPlatformAppUpdateAvailable(_appVersion, release);
        final name = widget.user.displayName.trim().isNotEmpty
            ? widget.user.displayName.trim()
            : widget.user.username;
        return context.l10n.settingsSummaryAbout(name, _appVersion, hasNew ? context.l10n.settingsHasNewVersionBadge : '');
    }
  }

  _SettingsCategoryMeta _metaFor(SettingsCategory c) {
    return _kSettingsCategories.firstWhere((m) => m.category == c);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final themeState = ref.watch(themeProvider);
    final prefs = ref.watch(composerPrefsProvider);
    final hubState = ref.watch(hubControllerProvider);

    if (widget.isSplitPane) {
      return _buildDesktopSplitPane(
        isDark: isDark,
        primary: primary,
        themeState: themeState,
        prefs: prefs,
        hubState: hubState,
      );
    }
    return _buildMobileTwoLevel(
      isDark: isDark,
      primary: primary,
      themeState: themeState,
      prefs: prefs,
      hubState: hubState,
    );
  }

  Widget _buildAccountDockCard({
    required Key cardKey,
    required bool isDark,
    required Color primary,
    required bool active,
    required bool hasUpdate,
    required VoidCallback onTap,
  }) {
    final tokens = context.surfaces;
    final border = tokens.hairline;
    final displayName = widget.user.displayName.trim().isNotEmpty
        ? widget.user.displayName.trim()
        : widget.user.username;
    final initial = displayName.isNotEmpty ? displayName.substring(0, 1).toUpperCase() : 'U';

    return InkWell(
      key: cardKey,
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: active
              ? primary.withValues(alpha: isDark ? 0.16 : 0.11)
              : tokens.cardBg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: active ? primary.withValues(alpha: 0.55) : border,
            width: 0.8,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: primary.withValues(alpha: 0.16),
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: primary,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Row(
                    children: [
                      Text(
                        'v$_appVersion',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontFamily: 'monospace',
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                      if (hasUpdate) ...[
                        const SizedBox(width: 5),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.redAccent,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopSplitPane({
    required bool isDark,
    required Color primary,
    required ThemeState themeState,
    required ComposerPrefs prefs,
    required HubState hubState,
  }) {
    final tokens = context.surfaces;
    final bg = tokens.canvasBg;
    final navBg = tokens.railBg;
    final border = tokens.hairline;
    final activeMeta = _metaFor(_selectedCategory);
    final hasUpdate = isPlatformAppUpdateAvailable(_appVersion, _latestRelease);

    return ColoredBox(
      color: bg,
      child: Row(
        children: [
          Container(
            width: 196,
            color: navBg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
                  child: Text(
                    context.l10n.settingsTitle,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    children: _visibleCategories.map((meta) {
                      final active = _selectedCategory == meta.category;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: InkWell(
                          key: ValueKey('settings_nav_${meta.category.name}'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _selectedCategory = meta.category),
                          child: AnimatedContainer(
                            duration: MotionTokens.fast,
                            curve: MotionTokens.curveQuick,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            decoration: BoxDecoration(
                              color: active ? tokens.activeBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active ? tokens.hairline : Colors.transparent,
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  meta.icon,
                                  size: 17,
                                  color: active ? primary : tokens.textSecondary,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    _categoryTitle(context, meta.category),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                      color: active ? tokens.textPrimary : tokens.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
                  child: _buildAccountDockCard(
                    cardKey: const ValueKey('settings_nav_account'),
                    isDark: isDark,
                    primary: primary,
                    active: _selectedCategory == SettingsCategory.account,
                    hasUpdate: hasUpdate,
                    onTap: () => setState(() => _selectedCategory = SettingsCategory.account),
                  ),
                ),
              ],
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: border),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                  child: Row(
                    children: [
                      Icon(activeMeta.icon, size: 18, color: primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _categoryTitle(context, activeMeta.category),
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: context.l10n.settingsCloseTip,
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: border),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: _buildCategoryContent(
                      _selectedCategory,
                      isDark: isDark,
                      primary: primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileTwoLevel({
    required bool isDark,
    required Color primary,
    required ThemeState themeState,
    required ComposerPrefs prefs,
    required HubState hubState,
  }) {
    final tokens = context.surfaces;
    final bg = tokens.canvasBg;
    final activeMeta = _metaFor(_selectedCategory);
    final hasUpdate = isPlatformAppUpdateAvailable(_appVersion, _latestRelease);

    return PopScope(
      canPop: !_showMobileDetail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showMobileDetail) {
          setState(() => _showMobileDetail = false);
        }
      },
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: _showMobileDetail ? context.l10n.settingsBackCatTip : context.l10n.settingsBackTip,
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () {
              if (_showMobileDetail) {
                setState(() => _showMobileDetail = false);
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
          title: Text(
            _showMobileDetail ? _categoryTitle(context, activeMeta.category) : context.l10n.settingsTitle,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: tokens.textPrimary,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(0.8),
            child: Container(
              height: 0.8,
              color: tokens.hairline,
            ),
          ),
        ),
        body: _showMobileDetail
            ? SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _buildCategoryContent(
                  _selectedCategory,
                  isDark: isDark,
                  primary: primary,
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  for (final meta in _visibleCategories) ...[
                    Builder(builder: (_) {
                      final summary = _categorySummary(
                        meta.category,
                        isDark: isDark,
                        themeState: themeState,
                        prefs: prefs,
                        hubState: hubState,
                      );
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: tokens.cardBg,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            key: ValueKey('settings_mobile_item_${meta.category.name}'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              setState(() {
                                _selectedCategory = meta.category;
                                _showMobileDetail = true;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: tokens.hairline,
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: primary.withValues(alpha: isDark ? 0.16 : 0.12),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Icon(meta.icon, size: 18, color: primary),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _categoryTitle(context, meta.category),
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? Colors.white : Colors.black87,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          summary,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: isDark ? Colors.white54 : Colors.black54,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 20,
                                    color: isDark ? Colors.white38 : Colors.black38,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 8),
                  _buildAccountDockCard(
                    cardKey: const ValueKey('settings_mobile_item_account'),
                    isDark: isDark,
                    primary: primary,
                    active: false,
                    hasUpdate: hasUpdate,
                    onTap: () {
                      setState(() {
                        _selectedCategory = SettingsCategory.account;
                        _showMobileDetail = true;
                      });
                    },
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildCategoryContent(
    SettingsCategory category, {
    required bool isDark,
    required Color primary,
  }) {
    switch (category) {
      case SettingsCategory.general:
        return SettingsAppearanceSection(
          isDark: isDark,
          primary: primary,
          currentUrl: _savedUrl,
        );
      case SettingsCategory.desktop:
        return _buildDesktopSection(isDark, primary);
      case SettingsCategory.node:
        return _buildNodeSection(isDark, primary);
      case SettingsCategory.network:
        return SettingsNetworkSection(
          isDark: isDark,
          primary: primary,
          isAdmin: _isAdmin,
          currentUrl: _savedUrl,
          onSaveUrl: widget.onSaveUrl,
          onSavedUrlChanged: (url) {
            if (mounted && _savedUrl != url) {
              setState(() => _savedUrl = url);
            }
          },
          onSummaryChanged: (summary) {
            if (mounted && _networkSummary != summary) {
              setState(() => _networkSummary = summary);
            }
          },
        );
      case SettingsCategory.assistantPlugins:
        return AssistantPluginSettingsSection(
          api: ref.read(apiClientProvider),
          isDark: isDark,
        );
      case SettingsCategory.account:
        return _buildAccountSection(isDark, primary);
    }
  }

  Widget _buildSegmented({
    required String title,
    String? subtitle,
    required List<({String id, String label})> options,
    required String selectedId,
    required ValueChanged<String> onSelected,
    required bool isDark,
    required Color primary,
  }) {
    final tokens = context.surfaces;
    final hasSub = subtitle != null && subtitle.trim().isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
              if (hasSub) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          fit: FlexFit.loose,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: SlidingSegmentedPill<String>(
              expand: false,
              height: 32,
              fontSize: 11.5,
              itemPadding: const EdgeInsets.symmetric(horizontal: 10),
              options: options
                  .map((o) => SlidingSegmentOption<String>(value: o.id, label: o.label))
                  .toList(),
              selected: selectedId,
              onChanged: onSelected,
            ),
          ),
        ),
      ],
    );
  }
}
