part of 'settings_view.dart';

extension _SettingsPortalExt on _SettingsViewState {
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


  Widget _buildPortalSettingsCard(bool isDark, Color primary) {
    final borderColor = context.surfaces.hairline;
    final cardBg = context.surfaces.cardBg;
    final textPrimary = context.surfaces.textPrimary;
    final textSecondary = context.surfaces.textSecondary;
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
                color: context.surfaces.elevatedBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor, width: 0.8),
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
    final hubState = ref.read(hubControllerProvider);
    final nodeId = DesktopWindowService.isWindowsDesktop
        ? _resolveLocalPortalNodeId()
        : (hubState.selectedNodeId.isNotEmpty
            ? hubState.selectedNodeId
            : _resolveLocalPortalNodeId());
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
          _updateState(() => _portalLogCount = list.length);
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
          final tokens = ctx.surfaces;
          final borderColor = tokens.hairline;
          final textPrimary = tokens.textPrimary;
          final textSecondary = tokens.textSecondary;

          return Dialog(
            backgroundColor: tokens.canvasBg,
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
                        if (DesktopWindowService.isWindowsDesktop)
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
                                          color: tokens.cardBg,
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
                                                  if (DesktopWindowService.isWindowsDesktop) {
                                                    if (absPath.isNotEmpty) {
                                                      unawaited(DesktopWindowService.instance.revealInExplorer(absPath));
                                                    } else if (inboxDir.isNotEmpty) {
                                                      unawaited(DesktopWindowService.instance.openFolderInExplorer(inboxDir));
                                                    }
                                                  } else {
                                                    final copyVal = detailText.trim();
                                                    if (copyVal.isNotEmpty) {
                                                      unawaited(Clipboard.setData(ClipboardData(text: copyVal)));
                                                      AppTopToast.show(context, context.l10n.settingsPortalCopiedDir);
                                                    }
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
                                              child: Text(
                                                isFile
                                                    ? (DesktopWindowService.isWindowsDesktop
                                                        ? context.l10n.settingsPortalLocateFile
                                                        : context.l10n.commonCopy)
                                                    : context.l10n.settingsPortalCopyText,
                                                style: const TextStyle(fontSize: 11),
                                              ),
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
