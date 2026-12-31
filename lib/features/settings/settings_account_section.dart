part of 'settings_view.dart';

extension _SettingsAccountExt on _SettingsViewState {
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
            color: context.surfaces.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: context.surfaces.hairline,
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
                          if (err != null && err.isNotEmpty && mounted) {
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
                        _updateState(() => _latestRelease = null);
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
}

class _CreateUserDialog extends StatefulWidget {
  final Future<void> Function({
    required String username,
    required String password,
    required String displayName,
    required String role,
  }) onSubmit;

  const _CreateUserDialog({required this.onSubmit});

  @override
  State<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends State<_CreateUserDialog> {
  final _userCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();
  String _role = 'member';
  bool _submitting = false;

  @override
  void dispose() {
    _userCtrl.dispose();
    _nameCtrl.dispose();
    _pwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final u = _userCtrl.text.trim();
    final p = _pwdCtrl.text;
    if (u.isEmpty || p.length < 8) {
      AppTopToast.show(context, context.l10n.settingsCreateUserValidation, isError: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      await widget.onSubmit(
        username: u,
        password: p,
        displayName: _nameCtrl.text.trim(),
        role: _role,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        AppTopToast.show(context, context.l10n.settingsCreateUserErr('$e'), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.settingsCreateUserTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _userCtrl,
            decoration: InputDecoration(labelText: context.l10n.settingsCreateUserUsername),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nameCtrl,
            decoration: InputDecoration(labelText: context.l10n.settingsCreateUserDisplay),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _pwdCtrl,
            obscureText: true,
            decoration: InputDecoration(labelText: context.l10n.settingsCreateUserPass),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _role,
            decoration: InputDecoration(labelText: context.l10n.settingsCreateUserRole),
            items: [
              DropdownMenuItem(value: 'member', child: Text(context.l10n.settingsRoleMember)),
              DropdownMenuItem(value: 'admin', child: Text(context.l10n.settingsRoleAdmin)),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _role = v);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(context.l10n.settingsCreateBtn),
        ),
      ],
    );
  }
}
