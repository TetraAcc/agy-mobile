part of 'settings_view.dart';

extension _SettingsActionsExt on _SettingsViewState {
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
    _updateState(() => _loadingPortalConfig = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final autoCopy = prefs.getBool(_SettingsViewState._prefPortalAutoCopyText) ?? false;
      final nodeId = _resolveLocalPortalNodeId();
      Map<String, dynamic>? cfg;
      if (nodeId.isNotEmpty) {
        try {
          cfg = await ref.read(apiClientProvider).getPortalConfig(nodeId);
        } catch (_) {}
      }
      if (!mounted) return;
      _updateState(() {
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
      if (mounted) _updateState(() => _loadingPortalConfig = false);
    }
  }

  Future<void> _setAutoCopyPortalText(bool value) async {
    _updateState(() => _autoCopyPortalText = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_SettingsViewState._prefPortalAutoCopyText, value);
    } catch (_) {}
  }

  Future<void> _updateTransferInboxDir(String newDir) async {
    if (_savingPortalConfig) return;
    final nodeId = _resolveLocalPortalNodeId();
    if (nodeId.isEmpty) {
      AppTopToast.show(context, context.l10n.settingsConnectLocalForDirErr, isError: true);
      return;
    }
    _updateState(() => _savingPortalConfig = true);
    try {
      final cfg = await ref.read(apiClientProvider).updatePortalConfig(
            nodeId,
            transferInboxDir: newDir,
          );
      if (!mounted) return;
      _updateState(() {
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
      _updateState(() => _savingPortalConfig = false);
      AppTopToast.show(context, context.l10n.settingsInboxUpdateErr('$e'), isError: true);
    }
  }

  Future<void> _initAppUpdateSection() async {
    final ver = await AppUpdateService.resolveCurrentVersion();
    if (!mounted) return;
    _updateState(() => _appVersion = ver);
    if (AppUpdateService.isSelfUpdateSupported &&
        (_latestRelease == null || _latestRelease!.isPlatformDownloadUrlExpiredOrExpiring())) {
      await _checkAppUpdate(force: false);
    }
  }

  Future<void> _checkAppUpdate({required bool force}) async {
    if (_checkingAppUpdate) return;
    _updateState(() {
      _checkingAppUpdate = true;
      _appUpdateError = null;
    });
    try {
      final info = await ref.read(apiClientProvider).getAppLatestRelease(force: force);
      if (!mounted) return;
      final hasNew = isPlatformAppUpdateAvailable(_appVersion, info);
      if (hasNew && force) {
        await AppUpdateService.clearIgnoredVersion();
        if (!mounted) return;
      }
      _updateState(() {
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
      _updateState(() {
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
      _updateState(() {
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
    _updateState(() {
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
        _updateState(() {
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
        _updateState(() => _installingApk = false);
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
    _updateState(() {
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
    _updateState(() {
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
    _updateState(() => _loadingAdminNodes = true);
    try {
      final list = _isAdmin
          ? await ref.read(apiClientProvider).getAdminNodes(includeAll: true)
          : (await ref.read(apiClientProvider).getNodes()).$1;
      final remaining = 350 - sw.elapsedMilliseconds;
      if (remaining > 0) {
        await Future<void>.delayed(Duration(milliseconds: remaining));
      }
      if (!mounted) return;
      _updateState(() {
        _adminNodes = list;
        _loadingAdminNodes = false;
      });
    } catch (_) {
      final remaining = 350 - sw.elapsedMilliseconds;
      if (remaining > 0) {
        await Future<void>.delayed(Duration(milliseconds: remaining));
      }
      if (!mounted) return;
      _updateState(() {
        _adminNodes = ref.read(hubControllerProvider).nodes;
        _loadingAdminNodes = false;
      });
    }
  }

  Future<void> _loadAdminUsers() async {
    if (!_isAdmin) return;
    _updateState(() {
      _loadingAdminUsers = true;
      _adminUsersError = '';
    });
    try {
      final users = await ref.read(apiClientProvider).getAdminUsers();
      if (!mounted) return;
      _updateState(() {
        _adminUsers = users;
        for (final u in users) {
          _userDraftPerms[u.username] = Map<String, UserPermissionGrant>.from(u.nodePermissions);
          _userDraftDefaultNodes[u.username] = u.defaultNode;
        }
        _loadingAdminUsers = false;
      });
    } catch (e) {
      if (!mounted) return;
      _updateState(() {
        _adminUsersError = e.toString();
        _loadingAdminUsers = false;
      });
    }
  }

  void _toggleUserDraftGrant(String username, String nodeId, String kind) {
    final map = _userDraftPerms.putIfAbsent(username, () => <String, UserPermissionGrant>{});
    final existing = map[nodeId];
    _updateState(() {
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
    _updateState(() => _savingUsernames.add(username));
    try {
      final draftMap = _userDraftPerms[username] ?? const <String, UserPermissionGrant>{};
      final defaultNode = _userDraftDefaultNodes[username] ?? '';
      final updated = await ref.read(apiClientProvider).updateAdminUserPermissions(
            username: username,
            nodes: draftMap.values.toList(),
            defaultNode: defaultNode,
          );
      if (!mounted) return;
      _updateState(() {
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
      if (mounted) _updateState(() => _savingUsernames.remove(username));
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
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => _CreateUserDialog(
        onSubmit: ({
          required String username,
          required String password,
          required String displayName,
          required String role,
        }) =>
            ref.read(apiClientProvider).createAdminUser(
                  username: username,
                  password: password,
                  displayName: displayName,
                  role: role,
                ),
      ),
    );
    if (!mounted) return;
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
    _updateState(() {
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
      _updateState(() {
        _nodeUpdateStatuses[node.id] = st;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      _updateState(() {
        _nodeUpdateErrors[node.id] = e.statusCode == 404
            ? context.l10n.settingsNodeTooOldCheck
            : e.message;
      });
    } catch (e) {
      if (!mounted) return;
      _updateState(() {
        _nodeUpdateErrors[node.id] = context.l10n.settingsCheckFailed('$e');
      });
    } finally {
      if (mounted) {
        _updateState(() => _checkingNodeIds.remove(node.id));
      }
    }
  }

  Future<void> _applyNodeUpdate(HostNode node, {bool force = false}) async {
    if (_updatingNodeIds.contains(node.id)) return;
    _updateState(() {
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
        _updateState(() {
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
        _updateState(() {
          _nodeUpdateErrors[node.id] = res.message.isNotEmpty ? res.message : context.l10n.settingsNodeUpdateNotRun;
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      _updateState(() {
        _nodeUpdateErrors[node.id] = e.statusCode == 404
            ? context.l10n.settingsNodeTooOldUpdate
            : e.message;
      });
    } catch (e) {
      if (!mounted) return;
      _updateState(() {
        _nodeUpdateErrors[node.id] = context.l10n.settingsNodeUpdateErr('$e');
      });
    } finally {
      if (mounted) {
        _updateState(() => _updatingNodeIds.remove(node.id));
      }
    }
  }

}
