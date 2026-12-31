part of 'home_screen.dart';

extension _HomeScreenHeadersExt on _HomeScreenState {
  Widget _buildNodeSwitchButton(BuildContext context, HubState hubState, bool isDark) {
    if (hubState.nodes.isEmpty) return const SizedBox.shrink();
    final currentNode = hubState.currentNode ?? hubState.nodes.first;

    return PopupMenuButton<String>(
      tooltip: context.l10n.hubSwitchComputerTip,
      offset: const Offset(0, 45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: context.surfaces.elevatedBg,
      onOpened: () => ref.read(hubControllerProvider.notifier).refreshNodes(),
      onSelected: _handleSwitchNode,
      itemBuilder: (context) {
        return hubState.nodes.map((node) {
          final isSelected = node.id == hubState.selectedNodeId;
          final isDeck = node.id == 'deck';
          return PopupMenuItem<String>(
            value: node.id,
            child: Row(
              children: [
                Icon(
                  isDeck ? Icons.videogame_asset_rounded : Icons.desktop_windows_rounded,
                  size: 18,
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : (isDark ? Colors.white70 : Colors.black87),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        node.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      if (node.version.isNotEmpty)
                        Text(
                          'v${node.version}',
                          style: TextStyle(
                            fontSize: 10,
                            fontFamily: 'monospace',
                            color: isDark ? Colors.white38 : Colors.black45,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: !node.isOnline
                        ? (isDark ? Colors.white24 : Colors.black26)
                        : (node.engineAlive ? AppColors.statusGreen(isDark) : AppColors.statusAmber(isDark)),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  !node.isOnline ? context.l10n.hubStatusOffline : (node.engineAlive ? context.l10n.hubStatusOnline : context.l10n.hubStatusNotStarted),
                  style: TextStyle(
                    fontSize: 10,
                    color: !node.isOnline
                        ? (isDark ? Colors.white38 : Colors.black38)
                        : (node.engineAlive ? AppColors.statusGreen(isDark) : AppColors.statusAmber(isDark)),
                  ),
                ),
              ],
            ),
          );
        }).toList();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: !currentNode.isOnline
                    ? (isDark ? Colors.white24 : Colors.black26)
                    : (currentNode.engineAlive
                        ? AppColors.statusGreen(isDark)
                        : AppColors.statusAmber(isDark)),
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: ResponsiveLayout.nodeBadgeMaxWidth(context)),
              child: Text(
                currentNode.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46),
                ),
              ),
            ),
            const SizedBox(width: 1),
            Icon(
              Icons.expand_more_rounded,
              size: 15,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAutomationsBody(HubState hubState, bool isDark) {
    final api = ref.read(apiClientProvider);
    final nodeId = hubState.selectedNodeId;
    final nodeName = hubState.currentNode?.name ?? nodeId;
    return AutomationsPanel(
      nodeId: nodeId,
      nodeName: nodeName,
      isDark: isDark,
      canWrite: hubState.canWrite,
      canDelete: hubState.canDelete,
      onLoad: (nid) => api.getAutomations(nid),
      onToggle: (nid, id, enabled) => api.toggleAutomation(nid, id, enabled: enabled),
      onRunNow: (nid, id) => api.runAutomationNow(nid, id),
      onCreate: (nid, form) => api.createAutomation(
        nid,
        id: form.id,
        displayName: form.displayName,
        description: form.description,
        cronExpr: form.cronExpr,
        timezone: form.timezone,
        prompt: form.prompt,
        workspacePath: form.workspacePath,
      ),
      onUpdate: (nid, id, form) => api.updateAutomation(
        nid,
        id,
        displayName: form.displayName,
        description: form.description,
        cronExpr: form.cronExpr,
        timezone: form.timezone,
        prompt: form.prompt,
        workspacePath: form.workspacePath,
      ),
      onDelete: (nid, id) => api.deleteAutomation(nid, id),
      onLoadLogs: (nid, id) => api.getAutomationLogs(nid, id),
      onOpenSession: _openAutomationSession,
      onClose: () => _updateState(() => _showAutomationsView = false),
      onCountChanged: (count) {
        if (mounted && _enabledAutomationsCount != count) {
          _updateState(() => _enabledAutomationsCount = count);
        }
      },
    );
  }

  Widget _buildSidebar(
    HubState hubState,
    HubController hubNotifier,
    ThemeState themeState,
    bool isDark, {
    required bool isPermanent,
  }) {
    final sidebarGroupBy = ref.watch(sidebarPrefsProvider);
    final splitState = ref.watch(splitWorkspaceProvider);
    final canSplit = !widget.isSecondaryPane && splitState.canSplitByViewport;
    final allowNewSession = !widget.isSecondaryPane ||
        splitState.primaryNodeId.isEmpty ||
        hubState.selectedNodeId != splitState.primaryNodeId;
    return QuotaDrawer(
      nodes: hubState.nodes,
      selectedNode: hubState.selectedNodeId,
      onSwitchNode: _handleSwitchNode,
      onRefreshNodes: () => hubNotifier.refreshNodes(force: true),
      quotaData: hubState.quota,
      isLoadingQuota: hubState.isLoadingQuota,
      selectedModel: hubState.activeSessionModel.isNotEmpty
          ? hubState.activeSessionModel
          : hubState.selectedModel,
      onRequestQuota: () async {
        unawaited(hubNotifier.fetchModels());
        final err = await hubNotifier.fetchQuota(force: true);
        if (err != null && err.isNotEmpty && mounted) {
          _showSnack(context.l10n.hubRefreshQuotaFailed(err), isError: true);
        }
      },
      canWrite: hubState.canWrite,
      canDelete: hubState.canDelete,
      allowNewSession: allowNewSession,
      onNewSession: () {
        if (_showAutomationsView || _showAssistantView) {
          _updateState(() {
            _showAutomationsView = false;
            _showAssistantView = false;
          });
        }
        _rotateNewChatGreeting();
        ref.read(hubControllerProvider.notifier).startNewSessionDraft();
      },
      onNewSessionInProject: (projName, wsPath, rootId) {
        if (_showAutomationsView || _showAssistantView) {
          _updateState(() {
            _showAutomationsView = false;
            _showAssistantView = false;
          });
        }
        _rotateNewChatGreeting();
        ref.read(hubControllerProvider.notifier).startNewSessionDraft(
              projectName: projName,
              workspacePath: wsPath,
              rootId: rootId,
            );
      },
      onOpenNewProject:
          hubState.selectedNodeId.isEmpty ? null : _openNewProjectDialog,
      projects: hubState.projects,
      generalSessions: hubState.generalSessions,
      activeSessionId: hubState.activeSessionId,
      runningSessionIds: hubState.runningSessionIds,
      onSwitchSession: (s) {
        if (_showAutomationsView || _showAssistantView) {
          _updateState(() {
            _showAutomationsView = false;
            _showAssistantView = false;
          });
        }
        hubNotifier.selectSession(s);
      },
      onSearchHistory: (q, {includeArchived = false}) => hubNotifier.searchNodeHistory(
        q,
        includeArchived: includeArchived,
      ),
      onSelectSearchHit: _handleSelectGlobalSearchHit,
      onTogglePinSession: _handleTogglePinSession,
      widgetPinnedSessionIds: ref
          .watch(widgetPrefsProvider)
          .pinnedSessions
          .where((e) => e.nodeId == hubState.selectedNodeId)
          .map((e) => e.sessionId)
          .toSet(),
      onToggleWidgetPinSession: _handleToggleWidgetPinSession,
      onRenameSession: _handleRenameSession,
      onDeleteSession: _handleDeleteSession,
      onQuickArchiveSession: _handleQuickArchiveSession,
      onPermanentDeleteSession: _handlePermanentDeleteSession,
      onBatchArchiveSessions: _handleBatchArchiveSessions,
      onBatchPermanentDeleteSessions: _handleBatchPermanentDeleteSessions,
      isDark: isDark,
      onToggleTheme: (val) {
        HapticFeedback.lightImpact();
        ref.read(themeProvider.notifier).setDarkMode(val);
      },
      currentAccentThemeId: themeState.accent.id,
      onSelectAccentTheme: (opt) => ref.read(themeProvider.notifier).setAccentTheme(opt),
      currentDisplayName: widget.user.displayName,
      onLogout: _confirmLogout,
      isPermanentSidebar: isPermanent,
      groupBy: sidebarGroupBy,
      onGroupByChanged: (mode) {
        HapticFeedback.selectionClick();
        ref.read(sidebarPrefsProvider.notifier).setGroupBy(mode);
      },
      onOpenAssistant: _extensions.hasAssistantEntry
          ? () => _showAssistantDashboard(hubState, isDark)
          : null,
      onOpenAutomations: () {
        _updateState(() {
          _showAssistantView = false;
          _showAutomationsView = true;
        });
      },
      onOpenExtensions: hubState.selectedNodeId.isNotEmpty
          ? () => _showNodeExtensions(hubState, hubNotifier, isDark)
          : null,
      enabledAutomationsCount: _enabledAutomationsCount,
      isAutomationsOpen: _showAutomationsView,
      onOpenArchivedSessions: _showArchivedSessionsDialog,
      archivedSessionsCount: hubState.archivedSessionsCount,
      onOpenSettings: () => _showSettingsDialog(),
      onOpenAccountSettings: () => _showSettingsDialog(initialCategory: SettingsCategory.account),
      onCollapseSidebar: isPermanent
          ? () => _updateState(() => _isSidebarCollapsed = true)
          : null,
      hasAppUpdate: _availableAppUpdate != null,
      secondaryNodeId: (!widget.isSecondaryPane && splitState.isOpen)
          ? splitState.secondaryNodeId
          : null,
      secondarySessionId: (!widget.isSecondaryPane && splitState.isOpen)
          ? splitState.secondarySessionId
          : null,
      secondaryPaneBadgeLabel: splitState.isSwapped ? context.l10n.hubSecondaryPaneLeftBadge : context.l10n.hubSecondaryPaneBadge,
      onOpenInSplitPane: canSplit
          ? (session) {
              _updateState(() {
                _showAutomationsView = false;
                _rightPanelOpen = false;
              });
              final splitNotifier = ref.read(splitWorkspaceProvider.notifier);
              splitNotifier.syncPrimaryContext(
                nodeId: hubState.selectedNodeId,
                sessionId: hubState.activeSessionId,
              );
              splitNotifier.openSplit(
                    targetNodeId: hubState.selectedNodeId,
                    targetSessionId: session.id,
                    targetSessionTitle: session.title,
                    targetRootId: session.rootId,
                  );
            }
          : null,
      onSwitchAccount: (hubState.canWrite && hubState.selectedNodeId.isNotEmpty)
          ? () => _openAccountSwitchSheet(hubState, hubNotifier)
          : null,
      onRestartEngine: (hubState.canWrite &&
              hubState.selectedNodeId.isNotEmpty &&
              hubState.currentNode?.engine == 'ide')
          ? () => _confirmAndRestartNodeEngine(hubState, hubNotifier)
          : null,
      compactDesktopShell: isPermanent && !widget.isSecondaryPane,
      searchToggleNonce: _sidebarSearchToggleNonce,
      onSearchExpandedChanged: (expanded) {
        if (mounted && _isSidebarSearchExpanded != expanded) {
          _updateState(() => _isSidebarSearchExpanded = expanded);
        }
      },
    );
  }

  Future<void> _confirmAndRestartNodeEngine(
    HubState hubState,
    HubController hubNotifier,
  ) async {
    final nodeId = hubState.selectedNodeId;
    final nodeName = hubState.currentNode?.name ?? nodeId;
    if (nodeId.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.hubRestartIdeTitle),
        content: Text(context.l10n.hubRestartIdeBody(nodeName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(context.l10n.hubRestartNowBtn),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _showSnack(context.l10n.hubRestartingIdeToast(nodeName));
    final api = ref.read(apiClientProvider);
    final (ok, msg) = await api.restartNodeEngine(nodeId);
    if (!mounted) return;
    _showSnack(
      msg.isNotEmpty ? msg : (ok ? context.l10n.wsTermRestartedIde : context.l10n.wsTermRestartFailed),
      isError: !ok,
    );
    if (ok) {
      unawaited(hubNotifier.refreshNodes());
      unawaited(hubNotifier.fetchQuota(force: true));
    }
  }

  Future<void> _openAccountSwitchSheet(
    HubState hubState,
    HubController hubNotifier,
  ) async {
    final nodeId = hubState.selectedNodeId;
    final node = hubState.currentNode;
    if (nodeId.isEmpty) return;
    final api = ref.read(apiClientProvider);
    final isIde = node?.engine == 'ide';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String? completedMessage;

    final ok = await showRemoteOAuthDialog(
      context,
      isDark: isDark,
      title: context.l10n.hubOfficialSwitchTitle(node?.name ?? nodeId),
      autoLaunchBrowser: true,
      loadingMessage: context.l10n.hubOfficialSwitchLoading,
      submittingMessage: isIde
          ? context.l10n.hubOfficialSwitchCompletingRestart
          : context.l10n.hubOfficialSwitchCompletingRefresh,
      onStartOAuth: () => api.startAccountOAuthSwitch(nodeId),
      onCompleteOAuth: ({
        required String targetType,
        required String resolvedName,
        required String codeOrUrl,
      }) async {
        final res = await api.completeAccountOAuthSwitch(
          nodeId,
          codeOrUrl: codeOrUrl,
          autoRestartEngine: isIde,
        );
        if (res.$1 && res.$2.isNotEmpty) {
          completedMessage = res.$2;
        }
        return res;
      },
      onFallbackManual: () {
        if (mounted) {
          unawaited(_openManualAccountSwitchTerminal(hubState, hubNotifier));
        }
      },
    );
    if (!mounted) return;
    if (ok) {
      _showSnack(completedMessage ?? context.l10n.hubOfficialSwitchDone);
      unawaited(hubNotifier.refreshNodes());
      unawaited(hubNotifier.fetchQuota(force: true));
    }
  }

  Future<void> _openManualAccountSwitchTerminal(
    HubState hubState,
    HubController hubNotifier,
  ) async {
    final nodeId = hubState.selectedNodeId;
    final node = hubState.currentNode;
    if (nodeId.isEmpty) return;
    final api = ref.read(apiClientProvider);
    final isIde = node?.engine == 'ide';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: ResponsiveLayout.workspaceSheetConstraints(context),
      backgroundColor: const Color(0xFF0E1016),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.84,
          child: TerminalPanel(
            serverConfig: api.serverConfig,
            tokenStore: api.tokenStore,
            onRefreshAuth: api.refreshSessionLocked,
            nodeId: nodeId,
            nodeName: node?.name ?? nodeId,
            initialCwd: hubNotifier.activeWorkspacePath,
            activeSessionId: hubState.activeSessionId,
            isEmbedded: false,
            isActive: true,
            accountSwitchMode: true,
            isIdeEngine: isIde,
            onRelayOAuthCallback: (url) =>
                api.relayAccountOAuthCallback(nodeId, callbackUrl: url),
            onRestartEngine: isIde ? () => api.restartNodeEngine(nodeId) : null,
            onAccountSwitched: () {
              unawaited(hubNotifier.refreshNodes());
              unawaited(hubNotifier.fetchQuota(force: true));
            },
            onClose: () => Navigator.of(ctx).pop(),
          ),
        );
      },
    );
    if (mounted) {
      unawaited(hubNotifier.fetchQuota(force: true));
    }
  }

  Future<void> _probeGatewayExtensions() async {
    final api = ref.read(apiClientProvider);
    try {
      final status = await api.getExtensions();
      if (!mounted) return;
      _updateState(() => _extensions = status);
    } catch (_) {}
  }

  Widget _buildAssistantBody(HubState hubState, bool isDark) {
    final api = ref.read(apiClientProvider);
    final isAdmin = widget.user.role == 'admin';
    final allowSettings = _extensions.canManageAssistantSettings;
    return AssistantSheet(
      key: _assistantSheetKey,
      isDark: isDark,
      canWrite: hubState.canWrite,
      isAdmin: isAdmin,
      embedded: true,
      enabledPlugins: _extensions.assistantEnabled
          ? _extensions.assistantPlugins
          : const <String>[],
      onClose: () => _updateState(() => _showAssistantView = false),
      onOpenSettings: allowSettings
          ? () => _showSettingsDialog(initialCategory: SettingsCategory.assistantPlugins)
          : null,
      onLoad: ({bool refreshQuota = false}) => api.getAssistantOverview(refreshQuota: refreshQuota),
      onRunAction: (action, payload) => api.runAssistantAction(action, payload),
    );
  }

  void _showAssistantDashboard(HubState hubState, bool isDark) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 720.0) {
      _updateState(() {
        _showAutomationsView = false;
        _showAssistantView = true;
      });
      return;
    }
    final api = ref.read(apiClientProvider);
    final isAdmin = widget.user.role == 'admin';
    final allowSettings = _extensions.canManageAssistantSettings;
    AssistantSheet.show(
      context,
      isDark: isDark,
      canWrite: hubState.canWrite,
      isAdmin: isAdmin,
      enabledPlugins: _extensions.assistantEnabled
          ? _extensions.assistantPlugins
          : const <String>[],
      onOpenSettings: allowSettings
          ? () => _showSettingsDialog(initialCategory: SettingsCategory.assistantPlugins)
          : null,
      onLoad: ({bool refreshQuota = false}) => api.getAssistantOverview(refreshQuota: refreshQuota),
      onRunAction: (action, payload) => api.runAssistantAction(action, payload),
    );
  }

  void _collapseSidebarIfTightForRightPanel() {
    if (!mounted) return;
    final screenW = MediaQuery.sizeOf(context).width;
    if (screenW < 1320.0 && !_isSidebarCollapsed) {
      _isSidebarCollapsed = true;
    }
  }

  double _computeMaxRightPanelWidth(double screenW, {required bool sidebarVisible}) {
    final sidebarW = sidebarVisible
        ? (widget.isSecondaryPane
            ? ResponsiveLayout.permanentSidebarWidth
            : ResponsiveLayout.compactSidebarWidth)
        : 0.0;
    final byRatio = screenW * 0.72;
    final byCenterMin = screenW - sidebarW - 360.0;
    return math.max(280.0, math.min(byRatio, byCenterMin));
  }

  void _toggleDesktopWorkspacePanel(HubState hubState, {required bool canUseTerminal}) {
    if (_rightPanelOpen) {
      _updateState(() => _rightPanelOpen = false);
    } else if (_rightPanelTab == 3) {
      _updateState(() {
        _rightPanelOpen = true;
        _collapseSidebarIfTightForRightPanel();
      });
    } else if (_rightPanelTab == 1) {
      _updateState(() {
        _rightPanelOpen = true;
        _sideReviewMounted = true;
        _collapseSidebarIfTightForRightPanel();
      });
    } else if (_sidePreviewFile != null && _rightPanelTab == 0) {
      _updateState(() {
        _rightPanelOpen = true;
        _collapseSidebarIfTightForRightPanel();
      });
    } else if (hubState.sessionChanges.totalFiles > 0) {
      _openChangeReview(initialScope: 'latest_turn');
    } else {
      // Never auto-open Terminal and auto-connect a remote PTY on generic Workspace toggle.
      _updateState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 0;
        _collapseSidebarIfTightForRightPanel();
      });
    }
  }

  List<Widget> _buildDesktopWindowControlWidgets({
    required HubState hubState,
    required bool isDark,
    required Color primary,
    required Color textSecondary,
    bool includeLeadingDivider = true,
    bool includeUtilityButtons = true,
  }) {
    if (!DesktopWindowService.isWindowsDesktop || widget.isSecondaryPane) {
      return const [];
    }
    return [
      if (includeLeadingDivider) ...[
        const SizedBox(width: 4),
        Container(
          width: 1,
          height: 16,
          color: context.surfaces.hairline,
        ),
        const SizedBox(width: 4),
      ],
      if (includeUtilityButtons) ...[
        ValueListenableBuilder<bool>(
          valueListenable: DesktopWindowService.instance.alwaysOnTopNotifier,
          builder: (_, pinned, __) => IconButton(
            key: const ValueKey('desktop_always_on_top_btn'),
            visualDensity: VisualDensity.compact,
            tooltip: pinned ? context.l10n.hubWinUnpinTip : context.l10n.hubWinPinTip,
            icon: Icon(
              pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              size: 18,
              color: pinned ? primary : textSecondary,
            ),
            onPressed: () => DesktopWindowService.instance.setAlwaysOnTop(!pinned),
          ),
        ),
        IconButton(
          key: const ValueKey('desktop_portal_capsule_btn'),
          visualDensity: VisualDensity.compact,
          tooltip: context.l10n.hubWinCapsuleTip,
          icon: Icon(
            Icons.picture_in_picture_alt_rounded,
            size: 18,
            color: textSecondary,
          ),
          onPressed: () => DesktopWindowService.instance.enterCapsuleMode(
            defaultNodeId: hubState.selectedNodeId,
          ),
        ),
        const SizedBox(width: 4),
      ],
      _DesktopCaptionButton(
        key: const ValueKey('desktop_win_minimize_btn'),
        tooltip: context.l10n.hubWinMinimizeTip,
        icon: Icons.remove_rounded,
        iconColor: textSecondary,
        isDark: isDark,
        onTap: () => DesktopWindowService.instance.minimizeWindow(),
      ),
      ValueListenableBuilder<bool>(
        valueListenable: DesktopWindowService.instance.maximizedNotifier,
        builder: (_, maximized, __) => _DesktopCaptionButton(
          key: const ValueKey('desktop_win_maximize_btn'),
          tooltip: maximized ? context.l10n.hubWinRestoreTip : context.l10n.hubWinMaximizeTip,
          icon: maximized
              ? Icons.filter_none_rounded
              : Icons.crop_square_rounded,
          iconSize: maximized ? 13 : 15,
          iconColor: textSecondary,
          isDark: isDark,
          onTap: () => DesktopWindowService.instance.toggleMaximizeWindow(),
        ),
      ),
      _DesktopCaptionButton(
        key: const ValueKey('desktop_win_close_btn'),
        tooltip: context.l10n.hubWinCloseTip,
        icon: Icons.close_rounded,
        iconColor: textSecondary,
        isDark: isDark,
        isClose: true,
        onTap: () => DesktopWindowService.instance.closeWindow(),
      ),
    ];
  }

  String _resolveActiveProjectName(HubState hubState) {
    final sid = hubState.activeSessionId;
    if (sid.isEmpty) return '';
    for (final entry in hubState.projects.entries) {
      if (entry.value.any((s) => s.id == sid)) {
        return entry.key;
      }
    }
    return '';
  }

  String _displaySessionTitle(BuildContext context, String rawTitle) {
    final trimmed = rawTitle.trim();
    final lang = Localizations.localeOf(context).languageCode;
    if (trimmed.isEmpty || lang == 'zh') return trimmed;
    if (trimmed == '新对话') {
      return lang == 'ja' ? '新しいセッション' : 'New session';
    }
    if (trimmed.startsWith('新对话 · ')) {
      final proj = trimmed.substring('新对话 · '.length);
      return lang == 'ja' ? '新しいセッション · $proj' : 'New session · $proj';
    }
    if (trimmed.startsWith('正在接入 ') && trimmed.endsWith('...')) {
      final node = trimmed.substring('正在接入 '.length, trimmed.length - 3);
      return lang == 'ja' ? '$node に接続中...' : 'Connecting to $node...';
    }
    if (trimmed == '当前会话') {
      return lang == 'ja' ? '現在のセッション' : 'Current session';
    }
    if (trimmed == '暂无会话') {
      return lang == 'ja' ? 'セッションなし' : 'No sessions';
    }
    if (trimmed == '暂无缓存会话') {
      return lang == 'ja' ? 'キャッシュされたセッションなし' : 'No cached sessions';
    }
    if (trimmed == '请选择会话或新建') {
      return lang == 'ja' ? 'セッションを選択または新規作成' : 'Select or start a session';
    }
    if (trimmed == '未命名会话') {
      return lang == 'ja' ? '無題のセッション' : 'Untitled session';
    }
    if (trimmed == '新任务') {
      return lang == 'ja' ? '新しいタスク' : 'New task';
    }
    return trimmed;
  }

  Widget _buildDesktopSessionHeader({
    required BuildContext context,
    required HubState hubState,
    required bool isDark,
    required bool canUseTerminal,
    required bool useSideWorkspacePanel,
    required bool useSplitPane,
    required bool isSplitPaneOpen,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    final tokens = context.surfaces;
    final borderColor = tokens.hairline;
    final textPrimary = tokens.textPrimary;
    final textSecondary = tokens.textSecondary;
    final projectName = _showAutomationsView ? '' : _resolveActiveProjectName(hubState);
    final hasWorkspaceContent = useSideWorkspacePanel &&
        (canUseTerminal ||
            _sidePreviewFile != null ||
            hubState.sessionChanges.totalFiles > 0 ||
            _sideReviewMounted ||
            hubState.selectedNodeId.isNotEmpty);
    final terminalBgActive = _terminalMounted && !(_rightPanelOpen && _rightPanelTab == 2);
    final isInsetDesktop = ResponsiveLayout.usePermanentSidebar(context) && tokens.useInsetCanvas;
    final hasGlobalTopbar = ResponsiveLayout.usePermanentSidebar(context) && !widget.isSecondaryPane;
    final topInset = (isInsetDesktop || hasGlobalTopbar) ? 0.0 : MediaQuery.paddingOf(context).top;
    final rawEffectiveModel = hubState.effectiveSessionModel.trim();
    final activeModelLabel = rawEffectiveModel.isNotEmpty
        ? formatCompactModelName(rawEffectiveModel, hubState.availableModels)
        : '';

    return AnimatedContainer(
      key: const ValueKey('desktop_session_header'),
      duration: MotionTokens.fast,
      curve: MotionTokens.curveQuick,
      height: ResponsiveLayout.desktopHeaderHeight + topInset,
      padding: EdgeInsets.fromLTRB(18, topInset, 14, 0),
      decoration: BoxDecoration(
        color: tokens.canvasBg,
        border: Border(
          bottom: BorderSide(
            color: (_isChatScrolledFromTop || _showAutomationsView || _showAssistantView)
                ? borderColor
                : Colors.transparent,
            width: 0.8,
          ),
        ),
      ),
      child: Row(
        children: [
          if (_isSidebarCollapsed && !hasGlobalTopbar) ...[
            IconButton(
              key: const ValueKey('desktop_expand_sidebar_btn'),
              tooltip: context.l10n.sidebarExpand,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              icon: Icon(Icons.menu_rounded, size: 20, color: textSecondary),
              onPressed: () {
                final screenW = MediaQuery.sizeOf(context).width;
                _updateState(() {
                  _isSidebarCollapsed = false;
                  if (screenW < 1320.0 && _rightPanelOpen) {
                    _rightPanelOpen = false;
                  }
                });
              },
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane && !hasGlobalTopbar
                  ? (_) => DesktopWindowService.instance.startWindowDrag()
                  : null,
              onDoubleTap: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane && !hasGlobalTopbar
                  ? () => DesktopWindowService.instance.toggleMaximizeWindow()
                  : null,
              child: LayoutBuilder(
                builder: (context, headerConstraints) {
                  final tightHeader = headerConstraints.maxWidth < 180;
                  return Row(
                    children: [
                      Flexible(
                        child: Text(
                          _showAutomationsView
                              ? context.l10n.hubAutomationTask
                              : (_showAssistantView
                                  ? context.l10n.wsAssistantTitle
                                  : _displaySessionTitle(context, hubState.activeSessionTitle)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.headingStyle(
                            TextStyle(
                              fontSize: tokens.isEditorial ? 16 : 15,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                              color: textPrimary,
                            ),
                            Theme.of(context),
                          ),
                        ),
                      ),
                      if (hasGlobalTopbar &&
                          !_showAutomationsView &&
                          !_showAssistantView &&
                          activeModelLabel.isNotEmpty &&
                          !tightHeader) ...[
                        const SizedBox(width: 10),
                        Tooltip(
                          message: rawEffectiveModel,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Text(
                              activeModelLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.metaStyle(
                                fontWeight: FontWeight.w500,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ] else if (!hasGlobalTopbar && projectName.isNotEmpty && !tightHeader) ...[
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(
                            projectName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.metaStyle(
                              color: textSecondary,
                            ),
                          ),
                        ),
                      ],
                      if (!hasGlobalTopbar &&
                          !hubState.isConnected &&
                          (!tightHeader || headerConstraints.maxWidth >= 16)) ...[
                        SizedBox(width: tightHeader ? 6 : 10),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hubState.isConnecting
                                ? primary.withValues(alpha: 0.72)
                                : AppColors.statusRed(isDark),
                          ),
                        ),
                        if (!tightHeader) ...[
                          const SizedBox(width: 5),
                          Text(
                            hubState.isConnecting ? context.l10n.hubConnecting : context.l10n.hubDisconnected,
                            style: TextStyle(fontSize: 12, color: textSecondary),
                          ),
                        ],
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (_isSidebarCollapsed && !hasGlobalTopbar) ...[
            _buildNodeSwitchButton(context, hubState, isDark),
            const SizedBox(width: 4),
          ],
          if (!_showAutomationsView && hubState.activeSessionId.isNotEmpty) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              padding: EdgeInsets.zero,
              icon: Icon(
                _isChatSearching ? Icons.search_off_rounded : Icons.search_rounded,
                size: 18,
                color: _isChatSearching ? primary : textSecondary,
              ),
              tooltip: context.l10n.hubSearchInChatTip,
              onPressed: () {
                if (_isChatSearching) {
                  _closeChatSearch();
                } else {
                  _updateState(() => _isChatSearching = true);
                }
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              padding: EdgeInsets.zero,
              icon: Icon(Icons.auto_awesome_mosaic_outlined, size: 18, color: textSecondary),
              tooltip: context.l10n.chatMenuArtifacts,
              onPressed: _openSessionArtifacts,
            ),
          ],
          if (!hasGlobalTopbar) ...[
            if (((_isSidebarCollapsed) ||
                    (!_showAutomationsView && hubState.activeSessionId.isNotEmpty)) &&
                ((useSplitPane && !_showAutomationsView && hubState.nodes.isNotEmpty) ||
                    hasWorkspaceContent))
              Container(
                width: 1.0,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: borderColor,
              ),
            if (useSplitPane && !_showAutomationsView && hubState.nodes.isNotEmpty) ...[
              if (widget.isSecondaryPane)
                IconButton(
                  key: const ValueKey('split_pane_close_btn'),
                  visualDensity: VisualDensity.compact,
                  tooltip: context.l10n.hubCloseSplitTip,
                  icon: Icon(Icons.close_rounded, size: 19, color: textSecondary),
                  onPressed: () =>
                      ref.read(splitWorkspaceProvider.notifier).closeSplit(),
                )
              else if (isSplitPaneOpen) ...[
                Tooltip(
                  message: ref.watch(splitWorkspaceProvider).splitAxis == Axis.vertical
                      ? context.l10n.hubSplitToHorizontalTip
                      : context.l10n.hubSplitToVerticalTip,
                  child: InkWell(
                    key: const ValueKey('split_pane_axis_btn'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () =>
                        ref.read(splitWorkspaceProvider.notifier).toggleSplitAxis(),
                    child: Container(
                      height: 32,
                      width: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.16 : 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: primary.withValues(alpha: isDark ? 0.42 : 0.36),
                          width: 1.0,
                        ),
                      ),
                      child: Icon(
                        ref.watch(splitWorkspaceProvider).splitAxis == Axis.vertical
                            ? Icons.vertical_split_rounded
                            : Icons.horizontal_split_rounded,
                        size: 16,
                        color: primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: ref.watch(splitWorkspaceProvider).splitAxis == Axis.vertical
                      ? context.l10n.hubSwapVerticalSplitTip
                      : context.l10n.hubSwapSplitTip,
                  child: InkWell(
                    key: const ValueKey('split_pane_swap_btn'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () =>
                        ref.read(splitWorkspaceProvider.notifier).toggleSwapSides(),
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.16 : 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: primary.withValues(alpha: isDark ? 0.42 : 0.36),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.swap_horiz_rounded,
                            size: 16,
                            color: primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            context.l10n.workspaceSplitView,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ]
              else
                Tooltip(
                  message: context.l10n.hubOpenSplitTip,
                  child: InkWell(
                    key: const ValueKey('desktop_split_pane_toggle_btn'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      _updateState(() {
                        _showAutomationsView = false;
                        _rightPanelOpen = false;
                      });
                      final splitNotifier =
                          ref.read(splitWorkspaceProvider.notifier);
                      splitNotifier.syncPrimaryContext(
                        nodeId: hubState.selectedNodeId,
                        sessionId: hubState.activeSessionId,
                      );
                      splitNotifier.openSplit();
                    },
                    child: AnimatedContainer(
                      duration: MotionTokens.fast,
                      curve: MotionTokens.curveQuick,
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: tokens.cardBg,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: tokens.hairline, width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.view_column_outlined,
                            size: 15,
                            color: textSecondary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            context.l10n.workspaceSplitView,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
            if (hasWorkspaceContent) ...[
              const SizedBox(width: 6),
              Builder(
                builder: (context) {
                  final targetNode = (_terminalMounted && _terminalNodeName.isNotEmpty)
                      ? _terminalNodeName
                      : (hubState.currentNode?.name.trim().isNotEmpty == true
                          ? hubState.currentNode!.name.trim()
                          : hubState.selectedNodeId);
                  final baseTip = _rightPanelOpen
                      ? context.l10n.workspaceToggleCollapse
                      : context.l10n.hubExpandWorkspaceTip;
                  final tip = targetNode.isNotEmpty ? '$baseTip · $targetNode' : baseTip;
                  return Tooltip(
                    message: tip,
                    child: InkWell(
                  key: const ValueKey('desktop_workspace_toggle_btn'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _toggleDesktopWorkspacePanel(hubState, canUseTerminal: canUseTerminal),
                  child: AnimatedContainer(
                    duration: MotionTokens.fast,
                    curve: MotionTokens.curveQuick,
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: _rightPanelOpen
                          ? primary.withValues(alpha: isDark ? 0.16 : 0.12)
                          : tokens.cardBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: _rightPanelOpen
                            ? primary.withValues(alpha: isDark ? 0.42 : 0.36)
                            : tokens.hairline,
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              Icons.vertical_split_rounded,
                              size: 16,
                              color: _rightPanelOpen ? primary : textSecondary,
                            ),
                            if (terminalBgActive)
                              Positioned(
                                right: -2,
                                top: -2,
                                child: Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _terminalLive
                                        ? AppColors.statusGreen(isDark)
                                        : AppColors.statusAmber(isDark),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        Text(
                          context.l10n.workspacePanel,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: _rightPanelOpen ? FontWeight.w600 : FontWeight.w500,
                            color: _rightPanelOpen ? primary : textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
                },
              ),
            ] else if (canUseTerminal) ...[
              Builder(
                builder: (context) {
                  final targetNode = (_terminalMounted && _terminalNodeName.isNotEmpty)
                      ? _terminalNodeName
                      : (hubState.currentNode?.name.trim().isNotEmpty == true
                          ? hubState.currentNode!.name.trim()
                          : hubState.selectedNodeId);
                  final tip = targetNode.isNotEmpty
                      ? '${context.l10n.hubTerminalTabTip} · $targetNode'
                      : context.l10n.hubTerminalTabTip;
                  return IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: tip,
                    icon: Icon(
                      Icons.terminal_rounded,
                      size: 19,
                      color: _mobileTerminalOpen ? primary : textSecondary,
                    ),
                    onPressed: () => _openTerminalPanel(hubState),
                  );
                },
              ),
            ],
            if (useSideWorkspacePanel && _rightPanelOpen) ...[
              const SizedBox(width: 4),
              Container(width: 1, height: 16, color: borderColor),
              const SizedBox(width: 2),
              IconButton(
                key: const ValueKey('center_collapse_workspace_btn'),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                tooltip: _terminalMounted && _terminalLive
                    ? context.l10n.hubCollapseRightKeepTermTip
                    : context.l10n.workspaceToggleCollapse,
                icon: Icon(
                  Icons.keyboard_double_arrow_right_rounded,
                  size: 19,
                  color: textSecondary,
                ),
                onPressed: () {
                  _updateState(() {
                    _rightPanelOpen = false;
                  });
                },
              ),
            ] else
              ..._buildDesktopWindowControlWidgets(
                hubState: hubState,
                isDark: isDark,
                primary: primary,
                textSecondary: textSecondary,
                includeLeadingDivider: false,
              ),
          ],
        ],
      ),
    );
  }
}

class _DesktopCaptionButton extends StatefulWidget {
  const _DesktopCaptionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.iconColor,
    required this.isDark,
    required this.onTap,
    this.iconSize = 16,
    this.isClose = false,
  });

  final String tooltip;
  final IconData icon;
  final Color iconColor;
  final bool isDark;
  final VoidCallback onTap;
  final double iconSize;
  final bool isClose;

  @override
  State<_DesktopCaptionButton> createState() => _DesktopCaptionButtonState();
}

class _DesktopCaptionButtonState extends State<_DesktopCaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final hoverBg = widget.isClose
        ? const Color(0xFFE81123)
        : (widget.isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.06));
    final fg = (widget.isClose && _hovered) ? Colors.white : widget.iconColor;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 40,
            height: 32,
            decoration: BoxDecoration(
              color: _hovered ? hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Icon(widget.icon, size: widget.iconSize, color: fg),
          ),
        ),
      ),
    );
  }
}
