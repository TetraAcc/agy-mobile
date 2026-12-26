import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_update_service.dart';
import '../../core/config/composer_prefs.dart';
import '../../core/config/notification_prefs.dart';
import '../../core/config/widget_prefs.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/l10n/locale_provider.dart';
import '../../core/network/api_client.dart';
import '../../core/platform/android_native_bridge.dart';
import '../../core/platform/desktop_window_service.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/platform/windows_updater.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/theme/font_loader_service.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/task_completion_banner.dart';
import '../../models/models.dart';
import '../auth/auth_controller.dart' show apiClientProvider, authControllerProvider;
import '../onboarding/onboarding_wizard_dialog.dart';
import '../hub/download_progress_dialog.dart';
import '../hub/hub_controller.dart';
import 'node_pairing_section.dart';

enum SettingsCategory {
  general,
  desktop,
  node,
  network,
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
  }) {
    final size = MediaQuery.sizeOf(context);
    if (size.width >= splitPaneBreakpoint) {
      final dialogW = (size.width - 48).clamp(480.0, 780.0);
      final dialogH = (size.height - 48).clamp(420.0, 620.0);
      return showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkBg
              : AppColors.lightBg,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
            ),
          ),
        ),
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
  bool? _ignoringBatteryOpt;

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
        return true;
      }).toList();

  @override
  void initState() {
    super.initState();
    final reqCat = widget.initialCategory ?? SettingsCategory.general;
    final blockedDesktop =
        reqCat == SettingsCategory.desktop && !DesktopWindowService.isWindowsDesktop;
    _selectedCategory = blockedDesktop ? SettingsCategory.general : reqCat;
    _showMobileDetail = !widget.isSplitPane && widget.initialCategory != null;
    _savedUrl = widget.currentUrl;
    _urlController = TextEditingController(text: widget.currentUrl);
    _directUrlController = TextEditingController(
      text: ref.read(authControllerProvider).serverConfig.directBaseUrl,
    );
    _minRunController = TextEditingController(text: '15');
    _askDelayController = TextEditingController(text: '10');
    _appVersion = widget.currentAppVersion;
    _latestRelease = widget.initialAppUpdate;
    _appUpdateChecked = widget.initialAppUpdate != null;

    final initialPower = ref.read(hubControllerProvider).nodePowerStatus;
    if (initialPower != null && initialPower.enabled) {
      _selectedPowerAction = initialPower.action;
    }

    _loadNotifyStatus();
    unawaited(ref.read(hubControllerProvider.notifier).refreshNodePowerStatus());
    unawaited(_initAppUpdateSection());
    if (AndroidNativeBridge.isAndroidNative) {
      unawaited(_preloadWidgetFonts());
    }
    _loadAdminNodes();
    if (_isAdmin) {
      _loadAdminUsers();
      if (!WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding')) {
        unawaited(_loadGatewayUpdateStatus(force: false));
      }
    }
    if (DesktopWindowService.isWindowsDesktop) {
      _defaultTransferInboxDir = DesktopWindowService.instance.defaultTransferInboxDir();
      _transferInboxDir = _defaultTransferInboxDir;
      unawaited(_loadPortalSettings());
    }
  }

  String _resolveLocalPortalNodeId() {
    final hubState = ref.read(hubControllerProvider);
    for (final n in hubState.nodes) {
      if (n.isLocal) return n.id;
    }
    for (final n in _adminNodes) {
      if (n.isLocal) return n.id;
    }
    for (final n in hubState.nodes) {
      if (n.id == 'windows') return n.id;
    }
    return hubState.selectedNodeId;
  }

  Future<void> _loadPortalSettings() async {
    if (!DesktopWindowService.isWindowsDesktop) return;
    setState(() => _loadingPortalConfig = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final autoCopy = prefs.getBool(_prefPortalAutoCopyText) ?? false;
      final nodeId = _resolveLocalPortalNodeId();
      Map<String, dynamic>? cfg;
      if (nodeId.isNotEmpty) {
        try {
          cfg = await ref.read(apiClientProvider).getPortalConfig(nodeId);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _autoCopyPortalText = autoCopy;
        if (cfg != null) {
          final cur = cfg['transfer_inbox_dir']?.toString().trim() ?? '';
          final def = cfg['default_transfer_inbox_dir']?.toString().trim() ?? '';
          if (def.isNotEmpty) _defaultTransferInboxDir = def;
          if (cur.isNotEmpty) _transferInboxDir = cur;
          _transferInboxIsCustom = cfg['is_custom'] == true;
          _portalLogCount = (cfg['log_count'] as num?)?.toInt() ?? 0;
        }
        _loadingPortalConfig = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingPortalConfig = false);
    }
  }

  Future<void> _setAutoCopyPortalText(bool value) async {
    setState(() => _autoCopyPortalText = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefPortalAutoCopyText, value);
    } catch (_) {}
  }

  Future<void> _updateTransferInboxDir(String newDir) async {
    if (_savingPortalConfig) return;
    final nodeId = _resolveLocalPortalNodeId();
    if (nodeId.isEmpty) {
      AppTopToast.show(context, context.l10n.settingsConnectLocalForDirErr, isError: true);
      return;
    }
    setState(() => _savingPortalConfig = true);
    try {
      final cfg = await ref.read(apiClientProvider).updatePortalConfig(
            nodeId,
            transferInboxDir: newDir,
          );
      if (!mounted) return;
      setState(() {
        _transferInboxDir = cfg['transfer_inbox_dir']?.toString().trim() ?? _defaultTransferInboxDir;
        _defaultTransferInboxDir =
            cfg['default_transfer_inbox_dir']?.toString().trim() ?? _defaultTransferInboxDir;
        _transferInboxIsCustom = cfg['is_custom'] == true;
        _portalLogCount = (cfg['log_count'] as num?)?.toInt() ?? _portalLogCount;
        _savingPortalConfig = false;
      });
      AppTopToast.show(
        context,
        newDir.trim().isEmpty ? context.l10n.settingsInboxResetToast : context.l10n.settingsInboxUpdatedToast,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingPortalConfig = false);
      AppTopToast.show(context, context.l10n.settingsInboxUpdateErr('$e'), isError: true);
    }
  }

  Future<void> _preloadWidgetFonts() async {
    final loadedAny = await WidgetFontPreviewLoader.ensureAllLoaded();
    final ignoring = await AndroidNativeBridge.isIgnoringBatteryOptimizations();
    if (!mounted) return;
    if (loadedAny || _ignoringBatteryOpt != ignoring) {
      setState(() => _ignoringBatteryOpt = ignoring);
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _directUrlController.dispose();
    _minRunController.dispose();
    _askDelayController.dispose();
    super.dispose();
  }

  Future<void> _initAppUpdateSection() async {
    final ver = await AppUpdateService.resolveCurrentVersion();
    if (!mounted) return;
    setState(() => _appVersion = ver);
    if (AppUpdateService.isSelfUpdateSupported &&
        (_latestRelease == null || _latestRelease!.isPlatformDownloadUrlExpiredOrExpiring())) {
      await _checkAppUpdate(force: false);
    }
  }

  Future<void> _checkAppUpdate({required bool force}) async {
    if (_checkingAppUpdate) return;
    setState(() {
      _checkingAppUpdate = true;
      _appUpdateError = null;
    });
    try {
      final info = await ref.read(apiClientProvider).getAppLatestRelease(force: force);
      if (!mounted) return;
      final hasNew = isPlatformAppUpdateAvailable(_appVersion, info);
      if (hasNew && force) {
        await AppUpdateService.clearIgnoredVersion();
      }
      setState(() {
        _latestRelease = info;
        _appUpdateChecked = true;
        _checkingAppUpdate = false;
        if (info.error.isNotEmpty && info.source == 'gateway_fallback') {
          _appUpdateError = context.l10n.settingsGithubUnreachable(info.error);
        }
      });
      widget.onUpdateBadgeChanged?.call(hasNew ? info : null);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingAppUpdate = false;
        _appUpdateChecked = true;
        _appUpdateError = context.l10n.settingsCheckUpdateErr('$e');
      });
    }
  }

  String _formatApkSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes >= 1048576) {
      return '${(bytes / 1048576).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '$bytes B';
  }

  Future<AppReleaseInfo?> _refreshSignedReleaseSilently({required bool force}) async {
    try {
      final fresh = await ref.read(apiClientProvider).getAppLatestRelease(force: force);
      if (!mounted) return fresh;
      final hasNew = isPlatformAppUpdateAvailable(_appVersion, fresh);
      setState(() {
        _latestRelease = fresh;
        _appUpdateChecked = true;
      });
      widget.onUpdateBadgeChanged?.call(hasNew ? fresh : null);
      return fresh;
    } catch (_) {
      return null;
    }
  }

  Future<void> _downloadAndInstallApk(AppReleaseInfo release) async {
    if (_installingApk) return;
    final isWin = WindowsUpdater.isWindowsNative;
    if (_downloadedApkPath != null) {
      if (isWin) {
        await _triggerInstallWindows(_downloadedApkPath!, release);
      } else {
        await _triggerInstallApk(_downloadedApkPath!, release);
      }
      return;
    }
    final initialUrl = isWin ? release.windowsUrl.trim() : release.apkUrl.trim();
    if (initialUrl.isEmpty) {
      await PlatformBridge.openExternalUrl(release.htmlUrl);
      return;
    }
    setState(() {
      _installingApk = true;
      _appUpdateError = null;
    });
    try {
      var activeRelease = release;
      if (activeRelease.isPlatformDownloadUrlExpiredOrExpiring()) {
        final refreshed = await _refreshSignedReleaseSilently(force: false);
        if (!mounted) return;
        final refreshedUrl = isWin ? (refreshed?.windowsUrl.trim() ?? '') : (refreshed?.apkUrl.trim() ?? '');
        if (refreshed != null && refreshedUrl.isNotEmpty) {
          activeRelease = refreshed;
        }
      }

      Future<({String? path, String? error, bool cancelled})> runDownload(
        AppReleaseInfo target,
      ) {
        return runWithDownloadProgressDialog<({String? path, String? error, bool cancelled})>(
          context: context,
          autoOpen: false,
          titleOverride: isWin ? context.l10n.settingsDownloadingWinUpdate : context.l10n.settingsDownloadingAppUpdate,
          formatBytes: _formatApkSize,
          task: (onProgress, cancelToken) => isWin
              ? AppUpdateService.downloadWindowsZipToTemp(
                  windowsUrl: target.windowsUrl,
                  filename: target.windowsName.isNotEmpty
                      ? target.windowsName
                      : 'tetrasync-windows-x64-v${target.latestVersion}.zip',
                  expectedSha256: target.windowsSha256,
                  onProgress: onProgress,
                  cancelToken: cancelToken,
                )
              : AppUpdateService.downloadApkToCache(
                  apkUrl: target.apkUrl,
                  filename: target.apkName.isNotEmpty
                      ? target.apkName
                      : 'tetrasync-v${target.latestVersion}.apk',
                  expectedSha256: target.apkSha256,
                  onProgress: onProgress,
                  cancelToken: cancelToken,
                ),
        );
      }

      var dl = await runDownload(activeRelease);
      if (!mounted) return;
      if (dl.cancelled) return;

      // Auto-refresh signed URL once if gateway rejected an expired/stale signature (HTTP 403).
      if ((dl.error != null || dl.path == null) &&
          (dl.error?.contains('403') ?? false)) {
        final refreshed = await _refreshSignedReleaseSilently(force: true);
        if (!mounted) return;
        final newUrl = isWin ? (refreshed?.windowsUrl.trim() ?? '') : (refreshed?.apkUrl.trim() ?? '');
        final oldUrl = isWin ? activeRelease.windowsUrl.trim() : activeRelease.apkUrl.trim();
        if (refreshed != null && newUrl.isNotEmpty && newUrl != oldUrl) {
          activeRelease = refreshed;
          dl = await runDownload(activeRelease);
          if (!mounted) return;
          if (dl.cancelled) return;
        }
      }

      if (dl.error != null || dl.path == null) {
        setState(() {
          _appUpdateError = dl.error ?? context.l10n.settingsDownloadAppErr;
        });
        return;
      }
      _downloadedApkPath = dl.path;
      if (isWin) {
        await _triggerInstallWindows(dl.path!, activeRelease);
      } else {
        await _triggerInstallApk(dl.path!, activeRelease);
      }
    } finally {
      if (mounted) {
        setState(() => _installingApk = false);
      }
    }
  }

  Future<void> _triggerInstallWindows(String zipPath, AppReleaseInfo release) async {
    final res = await WindowsUpdater.applyZipUpdateAndRestart(zipPath);
    if (!mounted) return;
    if (res.ok) {
      AppTopToast.show(context, context.l10n.settingsAutoUpdateStarted);
      return;
    }
    setState(() {
      _appUpdateError = res.error ?? context.l10n.settingsAutoUpdateErr;
    });
  }

  Future<void> _triggerInstallApk(String apkPath, AppReleaseInfo release) async {
    final res = await AndroidNativeBridge.installApk(apkPath);
    if (!mounted) return;
    if (res.ok) {
      AppTopToast.show(context, context.l10n.settingsInstallerLaunched);
      return;
    }
    setState(() {
      _appUpdateError = res.error ?? context.l10n.settingsInstallerErr;
    });
    if (res.needsPermission) {
      AppTopToast.show(
        context,
        context.l10n.settingsUnknownSourcesHint,
        duration: const Duration(seconds: 4),
      );
    } else if (release.htmlUrl.isNotEmpty) {
      AppTopToast.show(
        context,
        _appUpdateError!,
        isError: true,
        actionLabel: context.l10n.settingsBrowserDownloadBtn,
        onAction: () => PlatformBridge.openExternalUrl(release.htmlUrl),
      );
    }
  }

  Future<void> _loadAdminNodes() async {
    final sw = Stopwatch()..start();
    setState(() => _loadingAdminNodes = true);
    try {
      final list = _isAdmin
          ? await ref.read(apiClientProvider).getAdminNodes(includeAll: true)
          : (await ref.read(apiClientProvider).getNodes()).$1;
      final remaining = 350 - sw.elapsedMilliseconds;
      if (remaining > 0) {
        await Future<void>.delayed(Duration(milliseconds: remaining));
      }
      if (!mounted) return;
      setState(() {
        _adminNodes = list;
        _loadingAdminNodes = false;
      });
    } catch (_) {
      final remaining = 350 - sw.elapsedMilliseconds;
      if (remaining > 0) {
        await Future<void>.delayed(Duration(milliseconds: remaining));
      }
      if (!mounted) return;
      setState(() {
        _adminNodes = ref.read(hubControllerProvider).nodes;
        _loadingAdminNodes = false;
      });
    }
  }

  Future<void> _loadAdminUsers() async {
    if (!_isAdmin) return;
    setState(() {
      _loadingAdminUsers = true;
      _adminUsersError = '';
    });
    try {
      final users = await ref.read(apiClientProvider).getAdminUsers();
      if (!mounted) return;
      setState(() {
        _adminUsers = users;
        for (final u in users) {
          _userDraftPerms[u.username] = Map<String, UserPermissionGrant>.from(u.nodePermissions);
          _userDraftDefaultNodes[u.username] = u.defaultNode;
        }
        _loadingAdminUsers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _adminUsersError = e.toString();
        _loadingAdminUsers = false;
      });
    }
  }

  void _toggleUserDraftGrant(String username, String nodeId, String kind) {
    final map = _userDraftPerms.putIfAbsent(username, () => <String, UserPermissionGrant>{});
    final existing = map[nodeId];
    setState(() {
      if (kind == 'read') {
        if (existing != null) {
          map.remove(nodeId);
        } else {
          map[nodeId] = UserPermissionGrant(nodeId: nodeId, canWrite: false, canDelete: false);
        }
      } else if (kind == 'write') {
        final nextWrite = !(existing?.canWrite ?? false);
        if (nextWrite) {
          map[nodeId] = UserPermissionGrant(
            nodeId: nodeId,
            canWrite: true,
            canDelete: existing?.canDelete ?? false,
          );
        } else if (existing != null) {
          map[nodeId] = UserPermissionGrant(nodeId: nodeId, canWrite: false, canDelete: false);
        }
      } else if (kind == 'delete') {
        final nextDel = !(existing?.canDelete ?? false);
        if (nextDel) {
          map[nodeId] = UserPermissionGrant(nodeId: nodeId, canWrite: true, canDelete: true);
        } else if (existing != null) {
          map[nodeId] = UserPermissionGrant(nodeId: nodeId, canWrite: existing.canWrite, canDelete: false);
        }
      }
    });
  }

  Future<void> _saveUserPermissions(String username) async {
    if (_savingUsernames.contains(username)) return;
    setState(() => _savingUsernames.add(username));
    try {
      final draftMap = _userDraftPerms[username] ?? const <String, UserPermissionGrant>{};
      final defaultNode = _userDraftDefaultNodes[username] ?? '';
      final updated = await ref.read(apiClientProvider).updateAdminUserPermissions(
            username: username,
            nodes: draftMap.values.toList(),
            defaultNode: defaultNode,
          );
      if (!mounted) return;
      setState(() {
        _adminUsers = _adminUsers.map((u) => u.username == username ? updated : u).toList();
        _userDraftPerms[username] = Map<String, UserPermissionGrant>.from(updated.nodePermissions);
        _userDraftDefaultNodes[username] = updated.defaultNode;
      });
      await ref.read(hubControllerProvider.notifier).refreshNodes();
      if (!mounted) return;
      AppTopToast.show(context, context.l10n.settingsUserPermsSaved(username));
    } catch (e) {
      if (!mounted) return;
      AppTopToast.show(context, context.l10n.pluginSaveErrToast('$e'), isError: true);
    } finally {
      if (mounted) setState(() => _savingUsernames.remove(username));
    }
  }

  Future<void> _revokeUserSessions(String username) async {
    try {
      final count = await ref.read(apiClientProvider).revokeAdminUserSessions(username);
      if (!mounted) return;
      AppTopToast.show(context, context.l10n.settingsUserKicked(username, count));
    } catch (e) {
      if (!mounted) return;
      AppTopToast.show(context, context.l10n.settingsOpFailed('$e'), isError: true);
    }
  }

  Future<void> _showCreateUserDialog() async {
    final userCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final pwdCtrl = TextEditingController();
    var role = 'member';
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(context.l10n.settingsCreateUserTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: userCtrl,
                decoration: InputDecoration(labelText: context.l10n.settingsCreateUserUsername),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(labelText: context.l10n.settingsCreateUserDisplay),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: pwdCtrl,
                obscureText: true,
                decoration: InputDecoration(labelText: context.l10n.settingsCreateUserPass),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: role,
                decoration: InputDecoration(labelText: context.l10n.settingsCreateUserRole),
                items: [
                  DropdownMenuItem(value: 'member', child: Text(context.l10n.settingsRoleMember)),
                  DropdownMenuItem(value: 'admin', child: Text(context.l10n.settingsRoleAdmin)),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => role = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(ctx.l10n.commonCancel)),
            FilledButton(
              onPressed: () async {
                final u = userCtrl.text.trim();
                final p = pwdCtrl.text;
                if (u.isEmpty || p.length < 8) {
                  AppTopToast.show(ctx, ctx.l10n.settingsCreateUserValidation, isError: true);
                  return;
                }
                try {
                  await ref.read(apiClientProvider).createAdminUser(
                        username: u,
                        password: p,
                        displayName: nameCtrl.text.trim(),
                        role: role,
                      );
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } catch (e) {
                  if (ctx.mounted) {
                    AppTopToast.show(ctx, ctx.l10n.settingsCreateUserErr('$e'), isError: true);
                  }
                }
              },
              child: Text(ctx.l10n.settingsCreateBtn),
            ),
          ],
        ),
      ),
    );
    if (created == true) {
      await _loadAdminUsers();
    }
  }

  Future<void> _showRenameNodeDialog(HostNode node) async {
    final nameCtrl = TextEditingController(text: node.name);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.settingsRenameNodeTitle),
        content: TextField(
          key: const ValueKey('node_rename_input'),
          controller: nameCtrl,
          autofocus: true,
          maxLength: 64,
          decoration: InputDecoration(
            labelText: ctx.l10n.settingsRenameNodeLabel,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(ctx.l10n.commonCancel)),
          FilledButton(
            key: const ValueKey('node_rename_save_btn'),
            onPressed: () async {
              final next = nameCtrl.text.trim();
              if (next.isEmpty) {
                AppTopToast.show(ctx, ctx.l10n.settingsRenameNodeEmptyErr, isError: true);
                return;
              }
              try {
                await ref.read(apiClientProvider).renameNode(nodeId: node.id, name: next);
                if (ctx.mounted) Navigator.of(ctx).pop(true);
              } catch (e) {
                if (ctx.mounted) {
                  AppTopToast.show(ctx, ctx.l10n.settingsRenameNodeErr('$e'), isError: true);
                }
              }
            },
            child: Text(ctx.l10n.commonSave),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (saved == true && mounted) {
      AppTopToast.show(context, context.l10n.settingsRenameNodeDone);
      await _loadAdminNodes();
      await ref.read(hubControllerProvider.notifier).refreshNodes();
    }
  }

  Future<void> _showEditProfileDialog(UserProfile currentUser) async {
    final userCtrl = TextEditingController(text: currentUser.username);
    final displayCtrl = TextEditingController(text: currentUser.displayName);
    final updated = await showDialog<UserProfile>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.settingsEditProfileTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('profile_username_input'),
              controller: userCtrl,
              decoration: InputDecoration(
                labelText: ctx.l10n.settingsCreateUserUsername,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('profile_display_input'),
              controller: displayCtrl,
              decoration: InputDecoration(
                labelText: ctx.l10n.settingsCreateUserDisplay,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(ctx.l10n.commonCancel)),
          FilledButton(
            key: const ValueKey('profile_save_btn'),
            onPressed: () async {
              final nextUser = userCtrl.text.trim();
              final nextDisplay = displayCtrl.text.trim();
              if (nextUser.isEmpty) {
                AppTopToast.show(ctx, ctx.l10n.settingsEditProfileEmptyErr, isError: true);
                return;
              }
              try {
                final res = await ref.read(apiClientProvider).updateMyProfile(
                      username: nextUser,
                      displayName: nextDisplay.isEmpty ? nextUser : nextDisplay,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop(res);
              } catch (e) {
                if (ctx.mounted) {
                  AppTopToast.show(ctx, ctx.l10n.settingsEditProfileErr('$e'), isError: true);
                }
              }
            },
            child: Text(ctx.l10n.commonSave),
          ),
        ],
      ),
    );
    userCtrl.dispose();
    displayCtrl.dispose();
    if (updated != null && mounted) {
      await ref.read(authControllerProvider.notifier).updateCurrentUserProfile(updated);
      if (mounted) {
        AppTopToast.show(context, context.l10n.settingsEditProfileDone);
      }
    }
  }

  Future<void> _showChangePasswordDialog() async {
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    var obscure = true;
    final res = await showDialog<LoginResult>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(ctx.l10n.settingsChangePassTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('pwd_current_input'),
                controller: curCtrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: ctx.l10n.settingsCurrentPassLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('pwd_new_input'),
                controller: newCtrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: ctx.l10n.settingsNewPassLabel,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                    onPressed: () => setDialogState(() => obscure = !obscure),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('pwd_confirm_input'),
                controller: confirmCtrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: ctx.l10n.settingsConfirmPassLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(ctx.l10n.commonCancel)),
            FilledButton(
              key: const ValueKey('pwd_save_btn'),
              onPressed: () async {
                final cur = curCtrl.text;
                final next = newCtrl.text;
                final confirm = confirmCtrl.text;
                if (cur.isEmpty || next.length < 8) {
                  AppTopToast.show(ctx, ctx.l10n.settingsPassMinLenErr, isError: true);
                  return;
                }
                if (next != confirm) {
                  AppTopToast.show(ctx, ctx.l10n.settingsPassMismatchErr, isError: true);
                  return;
                }
                try {
                  final loginRes = await ref.read(apiClientProvider).changeMyPassword(
                        currentPassword: cur,
                        newPassword: next,
                        deviceInfo: kIsWeb ? 'flutter-web' : 'flutter-native',
                      );
                  if (ctx.mounted) Navigator.of(ctx).pop(loginRes);
                } catch (e) {
                  if (ctx.mounted) {
                    AppTopToast.show(ctx, ctx.l10n.settingsChangePassErr('$e'), isError: true);
                  }
                }
              },
              child: Text(ctx.l10n.commonSave),
            ),
          ],
        ),
      ),
    );
    curCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
    if (res != null && mounted) {
      await ref.read(authControllerProvider.notifier).updateCurrentUserProfile(res.user);
      if (mounted) {
        AppTopToast.show(context, context.l10n.settingsChangePassDone);
      }
    }
  }

  Future<void> _showResetUserPasswordDialog(String username) async {
    final pwdCtrl = TextEditingController();
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.settingsResetPassTitle(username)),
        content: TextField(
          key: const ValueKey('admin_reset_pwd_input'),
          controller: pwdCtrl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: ctx.l10n.settingsNewPassLabel,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(ctx.l10n.commonCancel)),
          FilledButton(
            key: const ValueKey('admin_reset_pwd_save_btn'),
            onPressed: () async {
              final next = pwdCtrl.text;
              if (next.length < 8) {
                AppTopToast.show(ctx, ctx.l10n.settingsPassMinLenErr, isError: true);
                return;
              }
              try {
                await ref.read(apiClientProvider).resetAdminUserPassword(
                      username: username,
                      password: next,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop(true);
              } catch (e) {
                if (ctx.mounted) {
                  AppTopToast.show(ctx, ctx.l10n.settingsResetPassErr('$e'), isError: true);
                }
              }
            },
            child: Text(ctx.l10n.commonSave),
          ),
        ],
      ),
    );
    pwdCtrl.dispose();
    if (done == true && mounted) {
      AppTopToast.show(context, context.l10n.settingsResetPassDone(username));
    }
  }

  Future<void> _checkNodeUpdate(HostNode node) async {
    if (_checkingNodeIds.contains(node.id) || _updatingNodeIds.contains(node.id)) return;
    setState(() {
      _checkingNodeIds.add(node.id);
      _nodeUpdateErrors.remove(node.id);
    });
    try {
      final st = await ref.read(apiClientProvider).getNodeUpdateStatus(
            node.id,
            fetch: true,
            adminMaintenance: _isAdmin,
          );
      if (!mounted) return;
      setState(() {
        _nodeUpdateStatuses[node.id] = st;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _nodeUpdateErrors[node.id] = e.statusCode == 404
            ? context.l10n.settingsNodeTooOldCheck
            : e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _nodeUpdateErrors[node.id] = context.l10n.settingsCheckFailed('$e');
      });
    } finally {
      if (mounted) {
        setState(() => _checkingNodeIds.remove(node.id));
      }
    }
  }

  Future<void> _applyNodeUpdate(HostNode node, {bool force = false}) async {
    if (_updatingNodeIds.contains(node.id)) return;
    setState(() {
      _updatingNodeIds.add(node.id);
      _nodeUpdateErrors.remove(node.id);
    });
    try {
      final res = await ref.read(apiClientProvider).applyNodeUpdate(
            node.id,
            force: force,
            adminMaintenance: _isAdmin,
          );
      if (!mounted) return;
      if (res.ok) {
        setState(() {
          _nodeUpdateErrors[node.id] = res.message.isNotEmpty ? res.message : context.l10n.settingsNodeUpdateSent;
          _nodeUpdateStatuses.remove(node.id);
        });
        AppTopToast.show(
          context,
          res.message.isNotEmpty ? res.message : context.l10n.settingsNodeRestartingUpdate(node.name),
        );
        if (res.restarting) {
          Future.delayed(const Duration(seconds: 7), () {
            if (!mounted) return;
            _loadAdminNodes();
            unawaited(ref.read(hubControllerProvider.notifier).refreshNodes());
          });
        }
      } else {
        setState(() {
          _nodeUpdateErrors[node.id] = res.message.isNotEmpty ? res.message : context.l10n.settingsNodeUpdateNotRun;
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _nodeUpdateErrors[node.id] = e.statusCode == 404
            ? context.l10n.settingsNodeTooOldUpdate
            : e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _nodeUpdateErrors[node.id] = context.l10n.settingsNodeUpdateErr('$e');
      });
    } finally {
      if (mounted) {
        setState(() => _updatingNodeIds.remove(node.id));
      }
    }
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
    } finally {
      if (mounted) {
        setState(() => _savingUrl = false);
      }
    }
  }

  String _categoryTitle(BuildContext context, SettingsCategory category) {
    final l10n = context.l10n;
    return switch (category) {
      SettingsCategory.general => l10n.settingsCatGeneral,
      SettingsCategory.desktop => l10n.settingsCatDesktop,
      SettingsCategory.node => l10n.settingsCatNode,
      SettingsCategory.network => l10n.settingsCatNetwork,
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
        final accentLabel = _localizedAccentName(l10n, themeState.accent);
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
        final anyActive = (_discordConfigured && _discordWebhookEnabled) ||
            (_ntfyConfigured && _ntfyEnabled) ||
            _externalChannels.isNotEmpty;
        final notifyLabel = _loadingNotifyStatus
            ? context.l10n.settingsSummaryNotifyChecking
            : (anyActive
                ? [
                    if (_externalChannels.contains('qq')) 'QQ',
                    if (_externalChannels.contains('discord')) 'Discord DM',
                    if (_discordConfigured && _discordWebhookEnabled) 'Discord Webhook',
                    if (_ntfyConfigured && _ntfyEnabled) 'ntfy',
                  ].join(' · ')
                : context.l10n.settingsSummaryNotifyOff);
        return '$_savedUrl · $notifyLabel';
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
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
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
              : (isDark ? AppColors.darkBg : Colors.white),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: active ? primary.withValues(alpha: 0.55) : border,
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
    final bg = isDark ? AppColors.darkBg : AppColors.lightBg;
    final navBg = isDark ? AppColors.darkRail : AppColors.lightRail;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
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
                      color: isDark ? Colors.white : Colors.black87,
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
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setState(() => _selectedCategory = meta.category),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            decoration: BoxDecoration(
                              color: active
                                  ? primary.withValues(alpha: isDark ? 0.16 : 0.11)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: active
                                    ? primary.withValues(alpha: 0.45)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  meta.icon,
                                  size: 17,
                                  color: active
                                      ? primary
                                      : (isDark ? Colors.white60 : Colors.black54),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    _categoryTitle(context, meta.category),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                      color: active
                                          ? (isDark ? Colors.white : Colors.black87)
                                          : (isDark ? Colors.white70 : Colors.black54),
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
    final bg = isDark ? AppColors.darkBg : AppColors.lightBg;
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
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(0.5),
            child: Container(
              height: 0.5,
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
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
                          color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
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
                                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAppearanceSection(isDark, primary),
            const SizedBox(height: 18),
            Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
            const SizedBox(height: 14),
            _buildInputSection(isDark, primary),
          ],
        );
      case SettingsCategory.desktop:
        return _buildDesktopSection(isDark, primary);
      case SettingsCategory.node:
        return _buildNodeSection(isDark, primary);
      case SettingsCategory.network:
        return _buildNetworkSection(isDark, primary);
      case SettingsCategory.account:
        return _buildAccountSection(isDark, primary);
    }
  }

  Widget _buildAppearanceSection(bool isDark, Color primary) {
    final l10n = context.l10n;
    final appLang = ref.watch(localeProvider);
    final themeState = ref.watch(themeProvider);
    final themeNotifier = ref.read(themeProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSegmented(
          title: l10n.settingsLanguageTitle,
          options: [
            (id: AppLanguageOption.system.name, label: l10n.langFollowSystem),
            (id: AppLanguageOption.zh.name, label: l10n.langZh),
            (id: AppLanguageOption.ja.name, label: l10n.langJa),
            (id: AppLanguageOption.en.name, label: l10n.langEn),
          ],
          selectedId: appLang.name,
          onSelected: (id) {
            final next = AppLanguageOption.fromStorage(id);
            unawaited(ref.read(localeProvider.notifier).setLanguage(next));
          },
          isDark: isDark,
          primary: primary,
        ),
        const SizedBox(height: 14),
        _buildSegmented(
          title: l10n.settingsThemeTitle,
          options: [
            (id: 'system', label: l10n.settingsThemeSystem),
            (id: 'light', label: l10n.settingsThemeLight),
            (id: 'dark', label: l10n.settingsThemeDark),
          ],
          selectedId: themeState.themeMode.name,
          onSelected: (id) {
            final mode = switch (id) {
              'light' => ThemeMode.light,
              'dark' => ThemeMode.dark,
              _ => ThemeMode.system,
            };
            themeNotifier.setThemeMode(mode);
          },
          isDark: isDark,
          primary: primary,
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.025),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.07),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.settingsSplashAnimTitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                  ),
                ),
              ),
              Switch.adaptive(
                value: themeState.splashAnimationEnabled,
                activeTrackColor: primary,
                onChanged: themeNotifier.setSplashAnimationEnabled,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                l10n.settingsAccentLabel,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _localizedAccentName(l10n, themeState.accent),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: primary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: AppColors.accentThemes.map((opt) {
            final isSelected = opt.id == themeState.accent.id;
            final swatch = opt.previewFor(isDark);
            return InkWell(
              onTap: () => themeNotifier.setAccentTheme(opt),
              borderRadius: BorderRadius.circular(18),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: swatch,
                  border: Border.all(
                    color: isSelected
                        ? (isDark ? Colors.white : Colors.black87)
                        : Colors.transparent,
                    width: 2,
                  ),
                  boxShadow: [
                    if (isSelected)
                      BoxShadow(
                        color: swatch.withValues(alpha: 0.4),
                        blurRadius: 6,
                        spreadRadius: 1,
                      ),
                  ],
                ),
                child: isSelected
                    ? Center(
                        child: Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: opt.onPrimaryFor(isDark),
                        ),
                      )
                    : null,
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        Builder(
          builder: (ctx) {
            final langCode = Localizations.localeOf(ctx).languageCode;
            if (langCode == 'en') {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settingsFontSingleLabel,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
                  ),
                  const SizedBox(height: 8),
                  _buildFontGrid(
                    context: ctx,
                    options: AppFonts.enOptions,
                    selectedId: themeState.latinFont.id,
                    loadingFontId: themeState.loadingFontId,
                    isDark: isDark,
                    primary: primary,
                    onSelect: (opt) => themeNotifier.setLatinFont(opt, baseUrl: widget.currentUrl),
                  ),
                ],
              );
            }
            final primaryOptions = AppFonts.primaryOptionsForLocale(langCode);
            final effectivePrimaryId = primaryOptions.any((o) => o.id == themeState.cjkFont.id)
                ? themeState.cjkFont.id
                : AppFonts.system.id;
            final effectiveLatinId =
                AppFonts.latinOptions.any((o) => o.id == themeState.latinFont.id)
                    ? themeState.latinFont.id
                    : AppFonts.inter.id;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSegmented(
                  title: l10n.settingsFontModeTitle,
                  options: [
                    (id: 'unified', label: l10n.settingsFontModeUnified),
                    (id: 'mix', label: l10n.settingsFontModeMix),
                  ],
                  selectedId: themeState.fontMode.name,
                  onSelected: (id) {
                    final nextMode =
                        id == FontPairMode.mix.name ? FontPairMode.mix : FontPairMode.unified;
                    unawaited(themeNotifier.setFontMode(nextMode, baseUrl: widget.currentUrl));
                  },
                  isDark: isDark,
                  primary: primary,
                ),
                const SizedBox(height: 14),
                Text(
                  themeState.fontMode == FontPairMode.unified
                      ? l10n.settingsFontGlobalLabel
                      : l10n.settingsFontPrimaryLabel,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
                ),
                const SizedBox(height: 8),
                _buildFontGrid(
                  context: ctx,
                  options: primaryOptions,
                  selectedId: effectivePrimaryId,
                  loadingFontId: themeState.loadingFontId,
                  isDark: isDark,
                  primary: primary,
                  onSelect: (opt) => themeNotifier.setCjkFont(opt, baseUrl: widget.currentUrl),
                ),
                if (themeState.fontMode == FontPairMode.mix) ...[
                  const SizedBox(height: 16),
                  Text(
                    l10n.settingsFontLatinLabel,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
                  ),
                  const SizedBox(height: 8),
                  _buildFontGrid(
                    context: ctx,
                    options: AppFonts.latinOptions,
                    selectedId: effectiveLatinId,
                    loadingFontId: themeState.loadingFontId,
                    isDark: isDark,
                    primary: primary,
                    onSelect: (opt) => themeNotifier.setLatinFont(opt, baseUrl: widget.currentUrl),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        Row(
          children: [
            Flexible(
              child: Text(
                l10n.settingsFontScaleLabel,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.16 : 0.10),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${(themeState.fontScale * 100).round()}%',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: primary),
              ),
            ),
            const Spacer(),
            if ((themeState.fontScale - ThemeState.defaultFontScale).abs() > 0.001)
              TextButton(
                onPressed: () => themeNotifier.resetFontScale(),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(l10n.settingsRestoreDefault, style: const TextStyle(fontSize: 11.5)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            IconButton(
              tooltip: l10n.settingsFontDecreaseTooltip,
              icon: const Icon(Icons.text_decrease_rounded, size: 18),
              visualDensity: VisualDensity.compact,
              onPressed: themeState.fontScale <= ThemeState.minFontScale + 0.001
                  ? null
                  : () => themeNotifier.stepFontScale(-ThemeState.fontScaleStep),
            ),
            Expanded(
              child: Slider(
                value: themeState.fontScale.clamp(ThemeState.minFontScale, ThemeState.maxFontScale),
                min: ThemeState.minFontScale,
                max: ThemeState.maxFontScale,
                divisions: 16,
                label: '${(themeState.fontScale * 100).round()}%',
                onChanged: (val) => themeNotifier.setFontScale(val),
              ),
            ),
            IconButton(
              tooltip: l10n.settingsFontIncreaseTooltip,
              icon: const Icon(Icons.text_increase_rounded, size: 18),
              visualDensity: VisualDensity.compact,
              onPressed: themeState.fontScale >= ThemeState.maxFontScale - 0.001
                  ? null
                  : () => themeNotifier.stepFontScale(ThemeState.fontScaleStep),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            (label: context.l10n.settingsScaleCompact, scale: 0.85),
            (label: context.l10n.settingsScaleStandard, scale: 1.00),
            (label: context.l10n.settingsScaleComfort, scale: 1.15),
            (label: context.l10n.settingsScaleLarge, scale: 1.30),
          ].map((preset) {
            final selected = (themeState.fontScale - preset.scale).abs() < 0.015;
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => themeNotifier.setFontScale(preset.scale),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: selected
                      ? primary.withValues(alpha: isDark ? 0.16 : 0.10)
                      : (isDark ? AppColors.darkSurface : AppColors.lightSurface),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected
                        ? primary.withValues(alpha: 0.7)
                        : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                    width: selected ? 1.1 : 1,
                  ),
                ),
                child: Text(
                  preset.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? primary : (isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        if (kIsWeb) ...[
          const SizedBox(height: 8),
          Text(
            context.l10n.settingsWebZoomHint,
            style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45),
          ),
        ],
        if (AndroidNativeBridge.isAndroidNative) ...[
          const SizedBox(height: 18),
          Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
          const SizedBox(height: 14),
          _buildAndroidWidgetSection(context, isDark, primary),
        ],
      ],
    );
  }

  Widget _buildAndroidWidgetSection(
    BuildContext context,
    bool isDark,
    Color primary,
  ) {
    final widgetPrefs = ref.watch(widgetPrefsProvider);
    final widgetCtrl = ref.read(widgetPrefsProvider.notifier);
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final cardBg =
        isDark ? const Color(0xFF171B22) : const Color(0xFFF6F8FA);
    final borderColor =
        isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.08);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                context.l10n.settingsAndroidWidgetTitle,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: primary,
                ),
              ),
            ),
            if (AndroidNativeBridge.isAndroidNative)
              TextButton.icon(
                onPressed: () async {
                  await AndroidNativeBridge.requestWidgetRefresh();
                  if (!context.mounted) return;
                  AppTopToast.show(
                    context,
                    context.l10n.settingsWidgetRefreshedToast,
                    duration: const Duration(milliseconds: 1600),
                  );
                },
                icon: const Icon(Icons.refresh_rounded, size: 15),
                label: Text(context.l10n.settingsWidgetRefreshBtn, style: const TextStyle(fontSize: 11.5)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          context.l10n.settingsWidgetClockFont,
          style: TextStyle(fontSize: 11.5, color: textSecondary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: WidgetClockFont.values.map((fontOpt) {
            final selected = widgetPrefs.clockFont == fontOpt;
            final loaded = WidgetFontPreviewLoader.isLoaded(fontOpt);
            final labelColor = selected ? primary : textPrimary;
            final isPixel = fontOpt == WidgetClockFont.pixel;
            return ChoiceChip(
              label: Text(
                '15:48',
                style: TextStyle(
                  fontSize: 16,
                  fontFamily: loaded
                      ? fontOpt.previewFontFamily
                      : (isPixel ? AppFonts.pixel.fontFamily : null),
                  fontFamilyFallback: !loaded && isPixel ? AppFonts.pixel.fallbacks : null,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: labelColor.withValues(alpha: 0.92),
                ),
              ),
              selected: selected,
              selectedColor: primary.withValues(alpha: isDark ? 0.20 : 0.12),
              backgroundColor: cardBg,
              side: BorderSide(
                color: selected ? primary.withValues(alpha: 0.7) : borderColor,
              ),
              onSelected: (_) => widgetCtrl.setClockFont(fontOpt),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        Text(
          context.l10n.settingsWidgetPinnedCount(widgetPrefs.pinnedSessions.length, WidgetPrefsState.maxPinnedSessions),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        if (widgetPrefs.pinnedSessions.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              context.l10n.settingsWidgetEmpty,
              style: TextStyle(fontSize: 11.5, color: textSecondary, height: 1.4),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                for (int i = 0; i < widgetPrefs.pinnedSessions.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: borderColor),
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    title: Text(
                      widgetPrefs.pinnedSessions[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      widgetPrefs.pinnedSessions[i].nodeName.isNotEmpty
                          ? widgetPrefs.pinnedSessions[i].nodeName
                          : widgetPrefs.pinnedSessions[i].nodeId,
                      style: TextStyle(fontSize: 11, color: textSecondary),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: context.l10n.settingsMoveUpTip,
                          icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: i == 0 ? null : () => widgetCtrl.movePin(i, i - 1),
                        ),
                        IconButton(
                          tooltip: context.l10n.settingsMoveDownTip,
                          icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: i == widgetPrefs.pinnedSessions.length - 1
                              ? null
                              : () => widgetCtrl.movePin(i, i + 1),
                        ),
                        IconButton(
                          tooltip: context.l10n.settingsUnpinTip,
                          icon: const Icon(Icons.close_rounded, size: 16, color: Colors.redAccent),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => widgetCtrl.removePin(
                            widgetPrefs.pinnedSessions[i].nodeId,
                            widgetPrefs.pinnedSessions[i].sessionId,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (AndroidNativeBridge.isAndroidNative) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.settingsBatteryOptTitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () async {
                    await AndroidNativeBridge.openBatteryOptimizationSettings();
                    await Future<void>.delayed(const Duration(milliseconds: 500));
                    final ignoring = await AndroidNativeBridge.isIgnoringBatteryOptimizations();
                    if (mounted) setState(() => _ignoringBatteryOpt = ignoring);
                  },
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  child: Text(
                    _ignoringBatteryOpt == true ? context.l10n.settingsBatteryAllowed : context.l10n.settingsBatteryGoSet,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _localizedFontName(AppLocalizations l10n, AppFontOption opt) {
    return switch (opt.id) {
      'system' => l10n.fontNameSystem,
      'wenkai' => l10n.fontNameWenkai,
      'pixel' || 'latin_pixel' => l10n.fontNamePixel,
      'serif' => l10n.fontNameSerif,
      'biz_udp_gothic' => l10n.fontNameBizUdpGothic,
      'shippori_mincho' => l10n.fontNameShipporiMincho,
      'inter' => l10n.fontNameInter,
      'mono' => l10n.fontNameMono,
      'latin_system' => l10n.fontNameLatinSystem,
      _ => opt.name,
    };
  }

  String _localizedAccentName(AppLocalizations l10n, AccentThemeOption opt) {
    return switch (opt.id) {
      'emerald' => l10n.accentNameEmerald,
      'amber' => l10n.accentNameAmber,
      'nord_amber' => l10n.accentNameNordAmber,
      'teal' => l10n.accentNameTeal,
      'violet' => l10n.accentNameViolet,
      'blue' => l10n.accentNameBlue,
      'sky' => l10n.accentNameSky,
      'rose' => l10n.accentNameRose,
      _ => opt.name.split(' ').first,
    };
  }

  String _localizedNodeUpdateNote(BuildContext context, NodeUpdateStatus st) {
    final l10n = context.l10n;
    if (l10n.localeName.startsWith('zh') && st.message.isNotEmpty) {
      return st.message;
    }
    if (st.dirty) return l10n.settingsNodeUpdateDirty;
    if (!st.gitAvailable) {
      if (st.branch == 'portable') {
        if (st.localCommit.isEmpty && !st.updateAvailable) {
          if (st.message.contains('失败')) return st.message;
          return l10n.settingsNodeUpdatePortableIdle(st.currentVersion);
        }
        if (!st.updateAvailable) {
          return l10n.settingsNodeUpdatePortableUpToDate(st.currentVersion);
        }
        if (!st.canUpdate) {
          return l10n.settingsNodeUpdatePortableNoAsset(st.remoteCommit);
        }
        return l10n.settingsNodeUpdatePortableAvailable(st.remoteCommit);
      }
      return l10n.settingsNodeUpdateNotGit;
    }
    if (!st.updateAvailable) {
      if (st.message.contains('失败') || st.message.contains('エラー')) {
        return st.message;
      }
      return l10n.settingsNodeUpdateUpToDate;
    }
    if (st.runningSessions > 0) {
      return l10n.settingsNodeUpdateBehindRunning(st.behindCount, st.runningSessions);
    }
    return l10n.settingsNodeUpdateBehindReady(st.behindCount);
  }

  Widget _buildFontGrid({
    required BuildContext context,
    required List<AppFontOption> options,
    required String selectedId,
    required String? loadingFontId,
    required bool isDark,
    required Color primary,
    required Future<bool> Function(AppFontOption option) onSelect,
  }) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final maxWidth = constraints.maxWidth.isFinite ? constraints.maxWidth : 440.0;
        final itemWidth = ((maxWidth - spacing) / 2).floorToDouble();
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: options.map((opt) {
            final isSelected = selectedId == opt.id;
            final isLoading = loadingFontId == opt.id;
            final fontLabel = _localizedFontName(l10n, opt);
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: loadingFontId != null
                  ? null
                  : () async {
                      final ok = await onSelect(opt);
                      if (!ok && context.mounted) {
                        final msg = switch (FontLoaderService.lastFailure) {
                          FontLoadFailure.networkError => l10n.settingsFontLoadNetworkError(fontLabel),
                          FontLoadFailure.serverUnavailable => l10n.settingsFontLoadServerUnavailable(fontLabel),
                          _ => l10n.settingsFontLoadFailed(fontLabel),
                        };
                        AppTopToast.show(
                          context,
                          msg,
                          isError: true,
                          duration: const Duration(seconds: 3),
                        );
                      }
                    },
              child: Container(
                width: itemWidth > 0 ? itemWidth : null,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? primary.withValues(alpha: isDark ? 0.14 : 0.08)
                      : (isDark ? AppColors.darkBg : AppColors.lightSurface),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? primary.withValues(alpha: 0.7)
                        : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                    width: isSelected ? 1.2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        fontLabel,
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: opt.fontFamily,
                          fontFamilyFallback: opt.fallbacks,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: isSelected
                              ? primary
                              : (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isLoading)
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: primary),
                      )
                    else if (isSelected)
                      Icon(Icons.check_rounded, size: 15, color: primary),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildDesktopSection(bool isDark, Color primary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder<DesktopCloseAction>(
          valueListenable: DesktopWindowService.instance.closeActionNotifier,
          builder: (_, closeAction, __) => _buildSegmented(
            title: context.l10n.desktopCloseTitle,
            options: [
              (id: 'capsule', label: context.l10n.desktopCloseCapsule),
              (id: 'trayExit', label: context.l10n.settingsCloseWindowTray),
              (id: 'ask', label: context.l10n.settingsCloseWindowAsk),
            ],
            selectedId: closeAction.name,
            onSelected: (id) {
              final next = switch (id) {
                'capsule' => DesktopCloseAction.capsule,
                'trayExit' => DesktopCloseAction.trayExit,
                _ => DesktopCloseAction.ask,
              };
              unawaited(DesktopWindowService.instance.setCloseAction(next));
            },
            isDark: isDark,
            primary: primary,
          ),
        ),
        const SizedBox(height: 16),
        _buildPortalSettingsCard(isDark, primary),
      ],
    );
  }

  Widget _buildInputSection(bool isDark, Color primary) {
    final prefs = ref.watch(composerPrefsProvider);
    final prefsNotifier = ref.read(composerPrefsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.settingsComposerSection,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
        ),
        const SizedBox(height: 12),
        _buildSegmented(
          title: context.l10n.settingsRunningSendPolicy,
          options: [
            (id: ComposerPrefs.queueModeQueue, label: context.l10n.chatQueueTooltip),
            (id: ComposerPrefs.queueModeImmediate, label: context.l10n.chatSteerTooltip),
          ],
          selectedId: prefs.queueMode,
          onSelected: prefsNotifier.setQueueMode,
          isDark: isDark,
          primary: primary,
        ),
        const SizedBox(height: 16),
        _buildSegmented(
          title: context.l10n.settingsSendShortcutTitle,
          subtitle: prefs.isCtrlEnterToSend ? context.l10n.settingsShortcutCtrlEnter : context.l10n.settingsShortcutEnter,
          options: const [
            (id: ComposerPrefs.sendKeyEnter, label: 'Enter'),
            (id: ComposerPrefs.sendKeyCtrlEnter, label: 'Ctrl+Enter'),
          ],
          selectedId: prefs.sendKey,
          onSelected: prefsNotifier.setSendKey,
          isDark: isDark,
          primary: primary,
        ),
      ],
    );
  }

  Future<void> _loadGatewayUpdateStatus({bool force = false}) async {
    if (_loadingGatewayUpdate) return;
    setState(() {
      _loadingGatewayUpdate = true;
      _gatewayUpdateError = '';
    });
    try {
      final st = await ref.read(apiClientProvider).getGatewayUpdateStatus(force: force);
      if (!mounted) return;
      setState(() {
        _gatewayUpdateStatus = st;
        _gatewayUpdateError = st.error;
        _loadingGatewayUpdate = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _gatewayUpdateError = e.toString();
        _loadingGatewayUpdate = false;
      });
    }
  }

  Future<void> _applyGatewayUpdate({bool force = false}) async {
    if (_applyingGatewayUpdate) return;
    if (force) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.l10n.settingsGatewayForceTitle),
          content: Text(ctx.l10n.settingsGatewayForceDesc),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(ctx.l10n.commonCancel)),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(ctx.l10n.settingsForceUpdateBtn)),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _applyingGatewayUpdate = true);
    try {
      final res = await ref.read(apiClientProvider).applyGatewayUpdate(force: force);
      if (!mounted) return;
      AppTopToast.show(context, res.message, isError: !res.ok);
      if (res.ok && res.restarting) {
        await Future<void>.delayed(const Duration(seconds: 3));
        if (mounted) {
          unawaited(_loadGatewayUpdateStatus(force: false));
        }
      }
    } catch (e) {
      if (mounted) {
        AppTopToast.show(context, context.l10n.settingsGatewayUpdateErr('$e'), isError: true);
      }
    } finally {
      if (mounted) setState(() => _applyingGatewayUpdate = false);
    }
  }

  Future<void> _toggleGatewayAutoUpdate(bool enabled) async {
    if (_savingGatewayAutoUpdate) return;
    setState(() => _savingGatewayAutoUpdate = true);
    try {
      final st = await ref.read(apiClientProvider).updateGatewayAutoUpdateConfig(enabled: enabled);
      if (!mounted) return;
      setState(() {
        _gatewayUpdateStatus = st;
        _savingGatewayAutoUpdate = false;
      });
      AppTopToast.show(
        context,
        enabled ? context.l10n.settingsGatewayAutoOnToast : context.l10n.settingsGatewayAutoOffToast,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingGatewayAutoUpdate = false);
      AppTopToast.show(context, context.l10n.settingsGatewayUpdateErr('$e'), isError: true);
    }
  }

  Widget _buildGatewayUpdateSection(bool isDark, Color primary) {
    final st = _gatewayUpdateStatus;
    final hasUpdate = st != null && st.updateAvailable && st.canUpdate;
    final versionText = st != null && st.currentVersion.isNotEmpty
        ? 'v${st.currentVersion}'
        : context.l10n.settingsNodeVersionUnknown;
    final noteText = _gatewayUpdateError.isNotEmpty
        ? _gatewayUpdateError
        : (st?.message ?? context.l10n.settingsGatewayIdleHint);
    return Container(
      key: const ValueKey('settings_gateway_update_card'),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111113) : const Color(0xFFF8F8F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF2C2C32) : const Color(0xFFE4E4E7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.system_update_alt_rounded, size: 15, color: primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${context.l10n.settingsGatewayUpdateTitle} ($versionText)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                key: const ValueKey('settings_gateway_check_btn'),
                onPressed: (_loadingGatewayUpdate || _applyingGatewayUpdate)
                    ? null
                    : () => _loadGatewayUpdateStatus(force: true),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _loadingGatewayUpdate
                      ? context.l10n.settingsCheckingBtn
                      : context.l10n.settingsCheckUpdateBtn,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              if (hasUpdate) ...[
                const SizedBox(width: 4),
                FilledButton(
                  key: const ValueKey('settings_gateway_apply_btn'),
                  onPressed: _applyingGatewayUpdate
                      ? null
                      : () => _applyGatewayUpdate(force: st.runningSessions > 0),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    _applyingGatewayUpdate
                        ? context.l10n.settingsUpdatingBtn
                        : (st.runningSessions > 0
                            ? context.l10n.settingsForceUpdateBtn
                            : context.l10n.settingsGatewayApplyBtn),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            noteText,
            style: TextStyle(
              fontSize: 11,
              color: _gatewayUpdateError.isNotEmpty
                  ? AppColors.statusAmber(isDark)
                  : (isDark ? Colors.white60 : Colors.black54),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.settingsGatewayAutoTitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      context.l10n.settingsGatewayAutoDesc,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                key: const ValueKey('settings_gateway_auto_switch'),
                value: st?.autoUpdateEnabled ?? false,
                onChanged: _savingGatewayAutoUpdate ? null : _toggleGatewayAutoUpdate,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNodeSection(bool isDark, Color primary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isAdmin) ...[
          NodePairingSection(
            api: ref.read(apiClientProvider),
            gatewayBaseUrl: _savedUrl,
            isDark: isDark,
            onNodePaired: () {
              unawaited(_loadAdminNodes());
              unawaited(ref.read(hubControllerProvider.notifier).refreshNodes());
            },
          ),
          const SizedBox(height: 18),
          Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
          const SizedBox(height: 14),
          _buildGatewayUpdateSection(isDark, primary),
          const SizedBox(height: 18),
          Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
          const SizedBox(height: 14),
        ],
        _buildNodePowerSection(isDark, primary),
        const SizedBox(height: 18),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              context.l10n.settingsNodeUpdateSection,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
            ),
            const Spacer(),
            if (_loadingAdminNodes)
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.6),
              )
            else
              InkWell(
                onTap: _loadAdminNodes,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded, size: 13, color: isDark ? Colors.white54 : Colors.black54),
                      const SizedBox(width: 3),
                      Text(
                        context.l10n.commonRefresh,
                        style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_adminNodes.isEmpty && !_loadingAdminNodes)
          Text(
            context.l10n.settingsNoRegisteredNodes,
            style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white38 : Colors.black45),
          )
        else
          ..._adminNodes.map((node) {
            final st = _nodeUpdateStatuses[node.id];
            final note = _nodeUpdateErrors[node.id] ?? (st != null ? _localizedNodeUpdateNote(context, st) : '');
            final isChecking = _checkingNodeIds.contains(node.id);
            final isUpdating = _updatingNodeIds.contains(node.id);
            final canApplyUpdate = _isAdmin || (node.canWrite && !node.isLocal);
            final canTriggerUpdate = canApplyUpdate && st != null && st.updateAvailable && st.canUpdate;
            final versionLabel = node.version.isNotEmpty ? 'v${node.version}' : context.l10n.settingsNodeVersionUnknown;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF111113) : const Color(0xFFF8F8F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? const Color(0xFF2C2C32) : const Color(0xFFE4E4E7),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: node.isOnline
                              ? AppColors.statusGreen(isDark)
                              : (isDark ? Colors.white24 : Colors.black26),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '${node.name} ($versionLabel)',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_isAdmin || node.canWrite)
                        IconButton(
                          key: ValueKey('node_rename_btn_${node.id}'),
                          tooltip: context.l10n.settingsRenameNodeTitle,
                          onPressed: () => _showRenameNodeDialog(node),
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 14.5,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (node.isOnline) ...[
                        TextButton(
                          onPressed: (isChecking || isUpdating) ? null : () => _checkNodeUpdate(node),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            isChecking ? context.l10n.settingsCheckingBtn : context.l10n.settingsCheckUpdateBtn,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                        if (canTriggerUpdate) ...[
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: isUpdating
                                ? null
                                : () => _applyNodeUpdate(
                                      node,
                                      force: st.runningSessions > 0,
                                    ),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              isUpdating
                                  ? context.l10n.settingsUpdatingBtn
                                  : (st.runningSessions > 0 ? context.l10n.settingsForceUpdateBtn : context.l10n.settingsOneClickUpdateBtn),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ] else
                        Text(
                          context.l10n.hubStatusOffline,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                    ],
                  ),
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      note,
                      style: TextStyle(
                        fontSize: 11,
                        color: st != null && st.dirty
                            ? AppColors.statusAmber(isDark)
                            : (isDark ? Colors.white60 : Colors.black54),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        if (_isAdmin) ...[
          const SizedBox(height: 18),
          _buildAdminUsersSection(isDark, primary),
        ],
      ],
    );
  }

  Widget _buildAdminUsersSection(bool isDark, Color primary) {
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.l10n.settingsUserMgmtSection,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
            ),
            IconButton(
              tooltip: context.l10n.settingsRefreshUsersTip,
              visualDensity: VisualDensity.compact,
              onPressed: _loadingAdminUsers ? null : _loadAdminUsers,
              icon: _loadingAdminUsers
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 1.8, color: primary),
                    )
                  : Icon(Icons.refresh_rounded, size: 17, color: textSecondary),
            ),
            const SizedBox(width: 4),
            FilledButton.tonalIcon(
              onPressed: _showCreateUserDialog,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 14),
              label: Text(context.l10n.settingsNewUserBtn, style: const TextStyle(fontSize: 11.5)),
            ),
          ],
        ),
        if (_adminUsersError.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            _adminUsersError,
            style: TextStyle(fontSize: 11.5, color: AppColors.statusRed(isDark)),
          ),
        ],
        const SizedBox(height: 8),
        if (_adminUsers.isEmpty && !_loadingAdminUsers)
          Text(
            context.l10n.settingsNoManageableUsers,
            style: TextStyle(fontSize: 12, color: textSecondary),
          )
        else
          ..._adminUsers.map((user) {
            final expanded = _expandedUsernames.contains(user.username);
            final draftMap = _userDraftPerms[user.username] ?? user.nodePermissions;
            final draftDefault = _userDraftDefaultNodes[user.username] ?? user.defaultNode;
            final saving = _savingUsernames.contains(user.username);

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              user.username,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: user.isAdmin
                                    ? primary.withValues(alpha: 0.14)
                                    : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05)),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                user.role,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: user.isAdmin ? primary : textSecondary,
                                ),
                              ),
                            ),
                            if (user.defaultNode.isNotEmpty)
                              Text(
                                context.l10n.settingsDefaultNodePrefix(user.defaultNode),
                                style: TextStyle(fontSize: 11, color: textSecondary),
                              ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            if (expanded) {
                              _expandedUsernames.remove(user.username);
                            } else {
                              _expandedUsernames.add(user.username);
                            }
                          });
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(expanded ? context.l10n.settingsCollapseBtn : context.l10n.settingsEditPermsBtn, style: const TextStyle(fontSize: 11.5)),
                      ),
                    ],
                  ),
                  if (expanded) ...[
                    Divider(color: border, height: 14),
                    ..._adminNodes.map((node) {
                      final grant = draftMap[node.id];
                      final hasRead = grant != null;
                      final hasWrite = grant?.canWrite ?? false;
                      final hasDelete = grant?.canDelete ?? false;
                      final isDefault = draftDefault == node.id;

                      Widget permChip(String label, bool active, VoidCallback onTap) {
                        return InkWell(
                          onTap: onTap,
                          borderRadius: BorderRadius.circular(5),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: active ? primary.withValues(alpha: 0.16) : Colors.transparent,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: active ? primary.withValues(alpha: 0.55) : border,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                                color: active ? primary : textSecondary,
                              ),
                            ),
                          ),
                        );
                      }

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                node.name,
                                style: TextStyle(fontSize: 12, color: textPrimary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            permChip(context.l10n.settingsPermRead, hasRead, () => _toggleUserDraftGrant(user.username, node.id, 'read')),
                            const SizedBox(width: 4),
                            permChip(context.l10n.settingsPermWrite, hasWrite, () => _toggleUserDraftGrant(user.username, node.id, 'write')),
                            const SizedBox(width: 4),
                            permChip(context.l10n.settingsPermDelete, hasDelete, () => _toggleUserDraftGrant(user.username, node.id, 'delete')),
                            const SizedBox(width: 4),
                            permChip(
                              context.l10n.settingsDefaultBadge,
                              isDefault,
                              () => setState(() => _userDraftDefaultNodes[user.username] = isDefault ? '' : node.id),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            OutlinedButton(
                              onPressed: () => _revokeUserSessions(user.username),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.statusRed(isDark),
                                side: BorderSide(color: AppColors.statusRed(isDark).withValues(alpha: 0.5)),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(context.l10n.settingsKickBtn, style: const TextStyle(fontSize: 11.5)),
                            ),
                            OutlinedButton(
                              key: ValueKey('admin_reset_pwd_btn_${user.username}'),
                              onPressed: () => _showResetUserPasswordDialog(user.username),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(context.l10n.settingsResetPassBtn, style: const TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                        FilledButton(
                          onPressed: saving ? null : () => _saveUserPermissions(user.username),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(saving ? context.l10n.sidebarSaving : context.l10n.settingsSavePermsBtn, style: const TextStyle(fontSize: 11.5)),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          }),
      ],
    );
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
                    fillColor: isDark ? const Color(0xFF111113) : const Color(0xFFF4F4F5),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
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
              fillColor: isDark ? const Color(0xFF111113) : const Color(0xFFF4F4F5),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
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
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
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
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.l10n.settingsInAppTaskBannerDesc,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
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
            else if (!_isAdmin)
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
        if (_isAdmin) ...[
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
        if (!_isAdmin) ...[
          const SizedBox(height: 6),
          Text(
            context.l10n.settingsNotifyThresholdSummary(_notifyMinRunSeconds.toInt(), _notifyAskDelaySeconds.toInt()),
            style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54),
          ),
        ],
        if (_isAdmin) ...[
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

  Widget _buildAccountSection(bool isDark, Color primary) {
    final currentUser = ref.watch(authControllerProvider).user ?? widget.user;
    final displayName = currentUser.displayName.trim().isNotEmpty
        ? currentUser.displayName.trim()
        : currentUser.username;
    final roleLabel = currentUser.role == 'admin' ? context.l10n.settingsRoleAdminLabel : context.l10n.settingsRoleMemberLabel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.settingsCurrentAccountSection,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: primary.withValues(alpha: 0.18),
                child: Icon(Icons.person_rounded, size: 22, color: primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: isDark ? 0.18 : 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            roleLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${currentUser.username}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontFamily: 'monospace',
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          key: const ValueKey('settings_edit_profile_btn'),
                          onPressed: () => _showEditProfileDialog(currentUser),
                          icon: const Icon(Icons.edit_outlined, size: 14),
                          label: Text(context.l10n.settingsEditProfileBtn, style: const TextStyle(fontSize: 11.5)),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('settings_change_pass_btn'),
                          onPressed: _showChangePasswordDialog,
                          icon: const Icon(Icons.lock_reset_rounded, size: 14),
                          label: Text(context.l10n.settingsChangePassBtn, style: const TextStyle(fontSize: 11.5)),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onLogout();
                },
                icon: Icon(Icons.logout_rounded, size: 15, color: Colors.redAccent.shade200),
                label: Text(
                  context.l10n.hubLogoutTitle,
                  style: TextStyle(fontSize: 12, color: Colors.redAccent.shade200),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.redAccent.shade200.withValues(alpha: 0.5)),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 14),
        _buildAppUpdateSection(isDark, primary),
        const SizedBox(height: 16),
        Divider(color: isDark ? Colors.white12 : Colors.black12, height: 1),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.onboardingSettingsTitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.l10n.onboardingSettingsSubtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              key: const ValueKey('settings_onboarding_btn'),
              onPressed: () {
                final hubState = ref.read(hubControllerProvider);
                final onlineWritable = hubState.nodes.where((n) => n.isOnline && n.canWrite).toList();
                final target = onlineWritable.isEmpty
                    ? null
                    : onlineWritable.firstWhere(
                        (n) => n.id == hubState.selectedNodeId,
                        orElse: () => onlineWritable.first,
                      );
                showOnboardingWizardDialog(
                  context,
                  allowAdminBootstrap: false,
                  onLaunchCliInstallSession: target == null
                      ? null
                      : (prompt) async {
                          final hubNotifier = ref.read(hubControllerProvider.notifier);
                          if (context.mounted) {
                            Navigator.of(context).pop();
                          }
                          if (target.id != hubState.selectedNodeId) {
                            await hubNotifier.switchNode(target.id);
                          }
                          hubNotifier.startNewSessionDraft();
                          final err = await hubNotifier.sendMessage(prompt);
                          if (err != null && err.isNotEmpty && context.mounted) {
                            AppTopToast.show(context, err, isError: true);
                          }
                        },
                );
              },
              icon: const Icon(Icons.explore_outlined, size: 15),
              label: Text(
                context.l10n.onboardingSettingsAction,
                style: const TextStyle(fontSize: 12),
              ),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAppUpdateSection(bool isDark, Color primary) {
    final release = _latestRelease;
    final hasUpdate = release != null && isPlatformAppUpdateAvailable(_appVersion, release);
    final isWin = WindowsUpdater.isWindowsNative;
    final canSelfUpdate = AppUpdateService.isSelfUpdateSupported;
    final pkgSize = release != null ? (isWin ? release.windowsSize : release.apkSize) : 0;
    final sizeText = _formatApkSize(pkgSize);
    final browserUrl = release == null
        ? ''
        : (isWin
            ? (release.windowsUrl.isNotEmpty ? release.windowsUrl : release.htmlUrl)
            : (release.apkUrl.isNotEmpty ? release.apkUrl : release.htmlUrl));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.l10n.settingsAppUpdateSection,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
            ),
            const Spacer(),
            if (canSelfUpdate)
              TextButton(
                onPressed: _checkingAppUpdate ? null : () => _checkAppUpdate(force: true),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _checkingAppUpdate ? context.l10n.settingsCheckingBtn : context.l10n.settingsCheckUpdateBtn,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(
              context.l10n.settingsCurrentVersionLabel(_appVersion),
              style: TextStyle(
                fontSize: 12.5,
                fontFamily: 'monospace',
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            if (canSelfUpdate &&
                _appUpdateChecked &&
                !hasUpdate &&
                _appUpdateError == null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.statusGreen(isDark).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  context.l10n.settingsUpToDate,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.statusGreen(isDark),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (canSelfUpdate && hasUpdate) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: isDark ? 0.12 : 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: primary.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.system_update_rounded, size: 16, color: primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        context.l10n.settingsNewVersionFound(release.latestVersion, sizeText.isNotEmpty ? ' ($sizeText)' : ''),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
                if (release.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    release.releaseNotes,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.icon(
                      onPressed: _installingApk ? null : () => _downloadAndInstallApk(release),
                      icon: Icon(
                        _downloadedApkPath != null
                            ? Icons.install_mobile_rounded
                            : Icons.download_rounded,
                        size: 14,
                      ),
                      label: Text(
                        isWin
                            ? (_downloadedApkPath != null ? context.l10n.settingsUpdateNowRestart : context.l10n.settingsDownloadAndUpdate)
                            : (_downloadedApkPath != null ? context.l10n.settingsInstallNow : context.l10n.settingsDownloadAndInstall),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    if (browserUrl.isNotEmpty)
                      OutlinedButton(
                        onPressed: () => PlatformBridge.openExternalUrl(browserUrl),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(context.l10n.settingsBrowserDownloadBtn, style: const TextStyle(fontSize: 11.5)),
                      ),
                    TextButton(
                      onPressed: () async {
                        await AppUpdateService.setIgnoredVersion(release.latestVersion);
                        if (!mounted) return;
                        setState(() => _latestRelease = null);
                        widget.onUpdateBadgeChanged?.call(null);
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        context.l10n.settingsIgnoreVersion,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (_appUpdateError != null) ...[
          const SizedBox(height: 6),
          Text(
            _appUpdateError!,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.statusAmber(isDark),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _confirmAndExecuteImmediatePower(
    String action, {
    required HostNode node,
    required HubState hubState,
    required HubController hubNotifier,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isReboot = action == 'reboot';
    final label = isReboot ? context.l10n.hubPowerActionReboot : context.l10n.hubPowerActionShutdown;
    final power = hubState.nodePowerStatus;
    final runningCount = hubState.runningSessionIds.length > (power?.runningSessions ?? 0)
        ? hubState.runningSessionIds.length
        : (power?.runningSessions ?? 0);
    final pendingApprovals = hubState.pendingApprovals.length > (power?.pendingApprovals ?? 0)
        ? hubState.pendingApprovals.length
        : (power?.pendingApprovals ?? 0);
    final queuedCount = hubState.sessionQueue.items.length > (power?.queuedMessages ?? 0)
        ? hubState.sessionQueue.items.length
        : (power?.queuedMessages ?? 0);

    final busyParts = <String>[];
    if (runningCount > 0) busyParts.add(context.l10n.settingsPowerBusyRunning(runningCount));
    if (pendingApprovals > 0) busyParts.add(context.l10n.settingsPowerBusyApprovals(pendingApprovals));
    if (queuedCount > 0) busyParts.add(context.l10n.settingsPowerBusyQueued(queuedCount));

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          context.l10n.settingsPowerConfirmTitle(label, node.name),
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (busyParts.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.statusRed(isDark).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.statusRed(isDark).withValues(alpha: 0.40),
                  ),
                ),
                child: Text(
                  context.l10n.settingsPowerBusyWarning(busyParts.join(', ')),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.statusRed(isDark),
                  ),
                ),
              ),
            ],
            Text(
              isReboot
                  ? context.l10n.settingsPowerConfirmRebootDesc(node.name)
                  : context.l10n.settingsPowerConfirmShutdownDesc(node.name),
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: isReboot
                  ? AppColors.statusAmber(isDark)
                  : AppColors.statusRed(isDark),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(context.l10n.settingsPowerConfirmBtn(label)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final err = await hubNotifier.executeNodePowerNow(action: action);
    if (!mounted) return;
    if (err != null) {
      AppTopToast.show(context, err, isError: true);
    } else {
      AppTopToast.show(context, context.l10n.settingsPowerSentToast(node.name, label));
    }
  }

  Widget _buildNodePowerSection(bool isDark, Color primary) {
    final hubState = ref.watch(hubControllerProvider);
    final hubNotifier = ref.read(hubControllerProvider.notifier);
    final node = hubState.currentNode;
    final power = hubState.nodePowerStatus;
    final armed = power != null && power.enabled;
    final activeAction = armed ? power.action : _selectedPowerAction;
    final nodeName = node?.name ?? hubState.selectedNodeId;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final cardBg = isDark ? const Color(0xFF111113) : const Color(0xFFF8F8F9);

    String actionWord(String act) => switch (act) {
          'sleep' => context.l10n.settingsPowerActionSleep,
          'reboot' => context.l10n.hubPowerActionReboot,
          _ => context.l10n.hubPowerActionShutdown,
        };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.l10n.settingsPowerSection,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary),
            ),
            const Spacer(),
            if (nodeName.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: (armed ? AppColors.statusAmber(isDark) : primary).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  armed ? context.l10n.settingsSummaryNodePowerArmed(nodeName, actionWord(power.action)) : nodeName,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: armed ? AppColors.statusAmber(isDark) : primary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (node == null)
          Text(
            context.l10n.settingsPowerNoNode,
            style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
          )
        else if (node.isLocal)
          Text(
            context.l10n.settingsPowerGatewayUnsupported(node.name),
            style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
          )
        else if (!node.canWrite)
          Text(
            context.l10n.settingsPowerReadOnly(node.name),
            style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
          )
        else if (power != null && !power.supported)
          Text(
            power.message.isNotEmpty ? power.message : context.l10n.settingsPowerNotEnabled,
            style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
          )
        else ...[
          if (armed && power.message.isNotEmpty) ...[
            Text(
              power.message,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.statusAmber(isDark),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    (id: 'shutdown', label: context.l10n.hubPowerActionShutdown),
                    (id: 'reboot', label: context.l10n.hubPowerActionReboot),
                    (id: 'sleep', label: context.l10n.settingsPowerActionSleep),
                  ].map((opt) {
                    final selected = activeAction == opt.id;
                    return InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: hubState.isUpdatingNodePower
                          ? null
                          : () async {
                              setState(() => _selectedPowerAction = opt.id);
                              if (armed && opt.id != power.action) {
                                final err = await hubNotifier.scheduleNodePower(action: opt.id);
                                if (err != null && mounted) {
                                  AppTopToast.show(context, err, isError: true);
                                }
                              }
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: selected
                              ? primary.withValues(alpha: isDark ? 0.22 : 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          opt.label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                            color: selected ? primary : (isDark ? Colors.white60 : Colors.black54),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const Spacer(),
              if (armed)
                OutlinedButton.icon(
                  onPressed: hubState.isUpdatingNodePower
                      ? null
                      : () async {
                          final err = await hubNotifier.cancelNodePower();
                          if (err != null && mounted) {
                            AppTopToast.show(context, err, isError: true);
                          }
                        },
                  icon: Icon(Icons.close_rounded, size: 15, color: AppColors.statusRed(isDark)),
                  label: Text(
                    context.l10n.settingsPowerCancelArm,
                    style: TextStyle(fontSize: 11.5, color: AppColors.statusRed(isDark)),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.statusRed(isDark).withValues(alpha: 0.6)),
                    visualDensity: VisualDensity.compact,
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: hubState.isUpdatingNodePower
                      ? null
                      : () async {
                          final err = await hubNotifier.scheduleNodePower(action: _selectedPowerAction);
                          if (err != null && mounted) {
                            AppTopToast.show(context, err, isError: true);
                          }
                        },
                  icon: Icon(
                    switch (_selectedPowerAction) {
                      'sleep' => Icons.bedtime_rounded,
                      'reboot' => Icons.restart_alt_rounded,
                      _ => Icons.power_settings_new_rounded,
                    },
                    size: 15,
                  ),
                  label: Text(
                    hubState.isUpdatingNodePower
                        ? context.l10n.settingsPowerSubmitting
                        : context.l10n.settingsPowerEnableAfter(actionWord(_selectedPowerAction)),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.settingsPowerImmediateTitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('node_power_reboot_now_btn'),
                  onPressed: hubState.isUpdatingNodePower
                      ? null
                      : () => unawaited(
                            _confirmAndExecuteImmediatePower(
                              'reboot',
                              node: node,
                              hubState: hubState,
                              hubNotifier: hubNotifier,
                            ),
                          ),
                  icon: Icon(Icons.restart_alt_rounded, size: 15, color: AppColors.statusAmber(isDark)),
                  label: Text(
                    context.l10n.settingsPowerImmediateReboot,
                    style: TextStyle(fontSize: 11.5, color: AppColors.statusAmber(isDark)),
                  ),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    backgroundColor: AppColors.statusAmber(isDark).withValues(alpha: 0.10),
                    side: BorderSide(color: AppColors.statusAmber(isDark).withValues(alpha: 0.45)),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const ValueKey('node_power_shutdown_now_btn'),
                  onPressed: hubState.isUpdatingNodePower
                      ? null
                      : () => unawaited(
                            _confirmAndExecuteImmediatePower(
                              'shutdown',
                              node: node,
                              hubState: hubState,
                              hubNotifier: hubNotifier,
                            ),
                          ),
                  icon: Icon(Icons.power_settings_new_rounded, size: 15, color: AppColors.statusRed(isDark)),
                  label: Text(
                    context.l10n.settingsPowerImmediateShutdown,
                    style: TextStyle(fontSize: 11.5, color: AppColors.statusRed(isDark)),
                  ),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    backgroundColor: AppColors.statusRed(isDark).withValues(alpha: 0.10),
                    side: BorderSide(color: AppColors.statusRed(isDark).withValues(alpha: 0.45)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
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
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              if (hasSub) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54),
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
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.lightBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: options.map((opt) {
                  final active = opt.id == selectedId;
                  return InkWell(
                    onTap: () => onSelected(opt.id),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: active ? (isDark ? AppColors.darkCard : AppColors.lightBg) : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: active && !isDark
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 3,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        opt.label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: active ? FontWeight.bold : FontWeight.normal,
                          color: active ? primary : (isDark ? Colors.white60 : Colors.black54),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPortalSettingsCard(bool isDark, Color primary) {
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final displayDir = _transferInboxDir.trim().isNotEmpty
        ? _transferInboxDir.trim()
        : (_defaultTransferInboxDir.trim().isNotEmpty
            ? _defaultTransferInboxDir.trim()
            : DesktopWindowService.instance.defaultTransferInboxDir());

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_horiz_rounded, size: 16, color: primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.l10n.settingsPortalSection,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: (_transferInboxIsCustom ? primary : AppColors.statusGreen(isDark))
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _transferInboxIsCustom ? context.l10n.settingsPortalInboxCustom : context.l10n.settingsPortalInboxDefault,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: _transferInboxIsCustom ? primary : AppColors.statusGreen(isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: displayDir.isEmpty
                ? null
                : () {
                    unawaited(Clipboard.setData(ClipboardData(text: displayDir)));
                    AppTopToast.show(context, context.l10n.settingsPortalCopiedDir);
                  },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkBg : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      displayDir.isNotEmpty ? displayDir : context.l10n.settingsPortalNoLocalDir,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: AppFonts.codeFontFamily,
                        fontFamilyFallback: AppFonts.codeFallbacks,
                        color: textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.copy_rounded, size: 14, color: textSecondary),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.tonalIcon(
                key: const ValueKey('settings_open_transfer_dir_btn'),
                onPressed: displayDir.isEmpty
                    ? null
                    : () => unawaited(DesktopWindowService.instance.openFolderInExplorer(displayDir)),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                ),
                icon: const Icon(Icons.folder_open_rounded, size: 15),
                label: Text(context.l10n.settingsPortalOpenFolder, style: const TextStyle(fontSize: 12)),
              ),
              OutlinedButton.icon(
                key: const ValueKey('settings_change_transfer_dir_btn'),
                onPressed: (_savingPortalConfig || _loadingPortalConfig)
                    ? null
                    : () async {
                        final picked = await DesktopWindowService.instance.pickLocalDirectory(
                          initialDirectory: displayDir,
                        );
                        if (picked != null && picked.trim().isNotEmpty) {
                          await _updateTransferInboxDir(picked.trim());
                        }
                      },
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                ),
                icon: _savingPortalConfig
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 1.8),
                      )
                    : const Icon(Icons.drive_file_move_outlined, size: 15),
                label: Text(context.l10n.settingsPortalChangeDir, style: const TextStyle(fontSize: 12)),
              ),
              if (_transferInboxIsCustom)
                TextButton(
                  key: const ValueKey('settings_reset_transfer_dir_btn'),
                  onPressed: _savingPortalConfig ? null : () => unawaited(_updateTransferInboxDir('')),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  ),
                  child: Text(context.l10n.settingsRestoreDefault, style: const TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: borderColor, height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.portalMenuAutoCopyText,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: textPrimary),
                ),
              ),
              Switch.adaptive(
                value: _autoCopyPortalText,
                activeTrackColor: primary,
                onChanged: (v) => unawaited(_setAutoCopyPortalText(v)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(color: borderColor, height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.settingsPortalLogTitle,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.settingsPortalLogCount(_portalLogCount),
                      style: TextStyle(fontSize: 11, color: textSecondary),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('settings_view_transfer_log_btn'),
                onPressed: () => unawaited(_showPortalTransferLogDialog(isDark, primary)),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.history_rounded, size: 15),
                label: Text(context.l10n.settingsPortalViewLogsBtn, style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatPortalLogTime(dynamic rawTs) {
    final sec = (rawTs as num?)?.toDouble() ?? 0.0;
    if (sec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch((sec * 1000).round());
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$mm-$dd $hh:$min';
  }

  String _formatPortalBytes(int bytes) {
    if (bytes < 1024) return '${bytes}B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
  }

  Future<void> _showPortalTransferLogDialog(bool isDark, Color primary) async {
    final nodeId = _resolveLocalPortalNodeId();
    if (nodeId.isEmpty) {
      AppTopToast.show(context, context.l10n.settingsPortalConnectForLogs, isError: true);
      return;
    }

    String directionFilter = '';
    bool loading = true;
    String error = '';
    List<Map<String, dynamic>> items = const [];
    String inboxDir = _transferInboxDir;
    bool initialized = false;

    Future<void> reload(StateSetter setLocalState) async {
      setLocalState(() {
        loading = true;
        error = '';
      });
      try {
        final data = await ref.read(apiClientProvider).getPortalInbox(
              nodeId,
              limit: 200,
              direction: directionFilter,
            );
        final list = (data['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        final dir = data['transfer_inbox_dir']?.toString().trim() ?? '';
        setLocalState(() {
          items = list;
          if (dir.isNotEmpty) inboxDir = dir;
          loading = false;
        });
        if (mounted && directionFilter.isEmpty) {
          setState(() => _portalLogCount = list.length);
        }
      } catch (e) {
        setLocalState(() {
          loading = false;
          error = context.l10n.settingsPortalLoadLogsErr('$e');
        });
      }
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) {
          if (!initialized) {
            initialized = true;
            unawaited(reload(setLocalState));
          }
          final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
          final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
          final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

          return Dialog(
            backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: SizedBox(
              width: 620,
              height: 500,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
                    child: Row(
                      children: [
                        Icon(Icons.history_rounded, size: 18, color: primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.l10n.settingsPortalLogTitle,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: inboxDir.isEmpty
                              ? null
                              : () => unawaited(DesktopWindowService.instance.openFolderInExplorer(inboxDir)),
                          icon: const Icon(Icons.folder_open_rounded, size: 15),
                          label: Text(context.l10n.portalOpenInboxBtn, style: const TextStyle(fontSize: 12)),
                        ),
                        IconButton(
                          tooltip: context.l10n.commonRefresh,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          onPressed: loading ? null : () => unawaited(reload(setLocalState)),
                        ),
                        IconButton(
                          tooltip: context.l10n.settingsPortalClearLogsTip,
                          icon: Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.statusRed(isDark)),
                          onPressed: items.isEmpty
                              ? null
                              : () async {
                                  final confirmed = await showDialog<bool>(
                                    context: ctx,
                                    builder: (confirmCtx) => AlertDialog(
                                      title: Text(context.l10n.settingsPortalClearLogsTitle, style: const TextStyle(fontSize: 15)),
                                      content: Text(context.l10n.settingsPortalClearLogsBody),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.of(confirmCtx).pop(false),
                                          child: Text(context.l10n.commonCancel),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.of(confirmCtx).pop(true),
                                          child: Text(context.l10n.chatQueueClear),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true) {
                                    await ref.read(apiClientProvider).clearPortalHistory(nodeId);
                                    await reload(setLocalState);
                                  }
                                },
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        for (final opt in [
                          (id: '', label: context.l10n.settingsPortalFilterAll),
                          (id: 'received', label: context.l10n.settingsPortalFilterReceived),
                          (id: 'sent', label: context.l10n.settingsPortalFilterSent),
                        ]) ...[
                          ChoiceChip(
                            label: Text(opt.label, style: const TextStyle(fontSize: 11.5)),
                            selected: directionFilter == opt.id,
                            onSelected: (_) {
                              setLocalState(() => directionFilter = opt.id);
                              unawaited(reload(setLocalState));
                            },
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  Divider(color: borderColor, height: 1),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                        : error.isNotEmpty
                            ? Center(
                                child: Text(
                                  error,
                                  style: TextStyle(fontSize: 12.5, color: AppColors.statusRed(isDark)),
                                ),
                              )
                            : items.isEmpty
                                ? Center(
                                    child: Text(
                                      context.l10n.settingsPortalNoLogs,
                                      style: TextStyle(fontSize: 13, color: textSecondary),
                                    ),
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.all(12),
                                    itemCount: items.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                                    itemBuilder: (_, idx) {
                                      final it = items[idx];
                                      final isSent = it['direction'] == 'sent';
                                      final isFile = it['kind'] == 'file';
                                      final isErr = it['status'] == 'error';
                                      final errMsg = it['error']?.toString().trim() ?? '';
                                      final badgeColor = isErr
                                          ? AppColors.statusRed(isDark)
                                          : (isFile
                                              ? AppColors.statusGreen(isDark)
                                              : AppColors.statusAmber(isDark));
                                      final dirColor = isErr
                                          ? AppColors.statusRed(isDark)
                                          : (isSent ? primary : AppColors.statusGreen(isDark));
                                      final peer = isSent
                                          ? (it['to_node']?.toString().trim() ?? '')
                                          : (it['from_node']?.toString().trim() ?? '');
                                      final sizeVal = (it['size'] as num?)?.toInt() ?? 0;
                                      final timeStr = _formatPortalLogTime(it['created_at']);
                                      final title = it['title']?.toString().trim() ?? '';
                                      final content = it['content']?.toString() ?? '';
                                      final filePath = it['file_path']?.toString() ?? '';
                                      final absPath = it['abs_path']?.toString() ?? '';
                                      final detailText = isFile
                                          ? (absPath.isNotEmpty ? absPath : (title.isNotEmpty ? title : filePath))
                                          : content;

                                      return Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: isDark ? AppColors.darkSurface : Colors.white,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                            color: isErr
                                                ? AppColors.statusRed(isDark).withValues(alpha: 0.45)
                                                : borderColor,
                                            width: 1,
                                          ),
                                        ),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: dirColor.withValues(alpha: 0.14),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                isErr ? context.l10n.settingsPortalBadgeFail : (isSent ? context.l10n.settingsPortalBadgeSent : context.l10n.settingsPortalBadgeRecv),
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: dirColor,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Text(
                                                        isFile ? 'FILE' : 'TEXT',
                                                        style: TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight: FontWeight.w700,
                                                          color: badgeColor,
                                                        ),
                                                      ),
                                                      if (peer.isNotEmpty) ...[
                                                        const SizedBox(width: 6),
                                                        Text(
                                                          isSent ? '→ $peer' : '← $peer',
                                                          style: TextStyle(fontSize: 11.5, color: textPrimary),
                                                        ),
                                                      ],
                                                      const Spacer(),
                                                      Text(
                                                        '${_formatPortalBytes(sizeVal)} · $timeStr',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          color: textSecondary,
                                                          fontFeatures: const [FontFeature.tabularFigures()],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    detailText,
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontFamily: AppFonts.codeFontFamily,
                                                      fontFamilyFallback: AppFonts.codeFallbacks,
                                                      color: textPrimary,
                                                    ),
                                                  ),
                                                  if (isErr && errMsg.isNotEmpty) ...[
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      context.l10n.settingsPortalErrReason(errMsg),
                                                      maxLines: 2,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: AppColors.statusRed(isDark),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            OutlinedButton(
                                              onPressed: () {
                                                if (isFile) {
                                                  if (absPath.isNotEmpty) {
                                                    unawaited(DesktopWindowService.instance.revealInExplorer(absPath));
                                                  } else if (inboxDir.isNotEmpty) {
                                                    unawaited(DesktopWindowService.instance.openFolderInExplorer(inboxDir));
                                                  }
                                                } else {
                                                  unawaited(Clipboard.setData(ClipboardData(text: content)));
                                                  AppTopToast.show(context, context.l10n.settingsPortalCopiedText);
                                                }
                                              },
                                              style: OutlinedButton.styleFrom(
                                                visualDensity: VisualDensity.compact,
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              ),
                                              child: Text(isFile ? context.l10n.settingsPortalLocateFile : context.l10n.settingsPortalCopyText, style: const TextStyle(fontSize: 11)),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
