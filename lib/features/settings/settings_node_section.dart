part of 'settings_view.dart';

extension _SettingsNodeExt on _SettingsViewState {
  Future<void> _loadGatewayUpdateStatus({bool force = false}) async {
    if (_loadingGatewayUpdate) return;
    _updateState(() {
      _loadingGatewayUpdate = true;
      _gatewayUpdateError = '';
    });
    try {
      final st = await ref.read(apiClientProvider).getGatewayUpdateStatus(force: force);
      if (!mounted) return;
      _updateState(() {
        _gatewayUpdateStatus = st;
        _gatewayUpdateError = st.error;
        _loadingGatewayUpdate = false;
      });
    } catch (e) {
      if (!mounted) return;
      _updateState(() {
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
    _updateState(() => _applyingGatewayUpdate = true);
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
      if (mounted) _updateState(() => _applyingGatewayUpdate = false);
    }
  }

  Future<void> _toggleGatewayAutoUpdate(bool enabled) async {
    if (_savingGatewayAutoUpdate) return;
    _updateState(() => _savingGatewayAutoUpdate = true);
    try {
      final st = await ref.read(apiClientProvider).updateGatewayAutoUpdateConfig(enabled: enabled);
      if (!mounted) return;
      _updateState(() {
        _gatewayUpdateStatus = st;
        _savingGatewayAutoUpdate = false;
      });
      AppTopToast.show(
        context,
        enabled ? context.l10n.settingsGatewayAutoOnToast : context.l10n.settingsGatewayAutoOffToast,
      );
    } catch (e) {
      if (!mounted) return;
      _updateState(() => _savingGatewayAutoUpdate = false);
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
        : _localizedGatewayUpdateNote(context, st);
    final tokens = context.surfaces;
    return Container(
      key: const ValueKey('settings_gateway_update_card'),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: tokens.cardBg,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.hairline,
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
                    color: tokens.textPrimary,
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
        if (!DesktopWindowService.isWindowsDesktop) ...[
          const SizedBox(height: 18),
          Divider(color: context.surfaces.hairline, height: 1),
          const SizedBox(height: 14),
          Container(
            key: const ValueKey('settings_web_portal_logs_card'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.surfaces.cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.surfaces.hairline),
            ),
            child: Row(
              children: [
                Icon(Icons.history_rounded, size: 17, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.settingsPortalLogTitle,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.surfaces.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.settingsPortalSection,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: context.surfaces.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const ValueKey('settings_web_portal_logs_btn'),
                  onPressed: () => unawaited(_showPortalTransferLogDialog(isDark, primary)),
                  icon: const Icon(Icons.list_alt_rounded, size: 15),
                  label: Text(
                    context.l10n.settingsPortalViewLogsBtn,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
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
            final tokens = context.surfaces;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.cardBg,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                border: Border.all(
                  color: tokens.hairline,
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
                              : tokens.textTertiary.withValues(alpha: 0.45),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '${node.name} ($versionLabel)',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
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
    final tokens = context.surfaces;
    final border = tokens.hairline;
    final cardBg = tokens.cardBg;
    final textPrimary = tokens.textPrimary;
    final textSecondary = tokens.textSecondary;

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
                          _updateState(() {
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
                              () => _updateState(() => _userDraftDefaultNodes[user.username] = isDefault ? '' : node.id),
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
    final borderColor = context.surfaces.hairline;
    final cardBg = context.surfaces.cardBg;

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
                  color: context.surfaces.cardBg,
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
                              _updateState(() => _selectedPowerAction = opt.id);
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

  String _localizedGatewayUpdateNote(BuildContext context, GatewayUpdateStatus? st) {
    final l10n = context.l10n;
    if (st == null) return l10n.settingsGatewayIdleHint;
    final lang = Localizations.localeOf(context).languageCode;
    if (lang == 'zh' && st.message.isNotEmpty) {
      return st.message;
    }
    if (st.error.isNotEmpty) return st.error;
    final cur = st.currentVersion.trim();
    final latest = st.latestVersion.trim();
    if (!st.updateAvailable) {
      if (cur.isNotEmpty) {
        return switch (lang) {
          'ja' => '最新バージョン v$cur を使用中',
          'en' => 'Already on latest version v$cur',
          _ => '当前已是最新版本 v$cur',
        };
      }
      return l10n.settingsNodeUpdateUpToDate;
    }
    if (latest.isNotEmpty) {
      return switch (lang) {
        'ja' => '新しいバージョン v$latest が利用可能です',
        'en' => 'New version v$latest available',
        _ => '发现新版本 v$latest',
      };
    }
    return st.message.isNotEmpty ? st.message : l10n.settingsGatewayIdleHint;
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

}
