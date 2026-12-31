part of 'home_screen.dart';

extension _HomeScreenActionsExt on _HomeScreenState {
  Future<void> _handleDesktopFileDrop(DesktopFileDropEvent evt) async {
    if (!mounted ||
        widget.isSecondaryPane ||
        DesktopWindowService.instance.modeNotifier.value != DesktopWindowMode.full ||
        evt.paths.isEmpty) {
      return;
    }
    final hubState = ref.read(hubControllerProvider);
    final nodeId = hubState.selectedNodeId;
    final api = ref.read(apiClientProvider);

    for (final path in evt.paths) {
      final meta = await DesktopWindowService.instance.statLocalFile(path);
      if (!mounted) return;
      if (meta == null) {
        _showSnack(context.l10n.hubDropFolderUnsupported, isError: true);
        continue;
      }
      if (meta.size <= 25 * 1024 * 1024) {
        final bytes = await PlatformBridge.readLocalFileBytes(path);
        if (!mounted) return;
        if (bytes != null) {
          final low = meta.filename.toLowerCase();
          final isImg = low.endsWith('.png') ||
              low.endsWith('.jpg') ||
              low.endsWith('.jpeg') ||
              low.endsWith('.gif') ||
              low.endsWith('.webp') ||
              low.endsWith('.bmp');
          await _onPickedLocalFile(
            PickedLocalFile(filename: meta.filename, bytes: bytes, isImage: isImg),
          );
          if (!mounted) return;
          continue;
        }
      }
      if (nodeId.isEmpty || !hubState.canWrite) {
        _showSnack(context.l10n.hubUploadBlocked(meta.filename), isError: true);
        continue;
      }
      _showSnack(context.l10n.hubStreamingToScratch(meta.filename));
      try {
        await api.uploadLocalFileToNodeRoot(
          nodeId: nodeId,
          rootId: 'scratch',
          filename: meta.filename,
          dataStream: DesktopWindowService.instance.openLocalFileStream(path),
          contentLength: meta.size,
        );
        if (mounted) {
          _showSnack(context.l10n.hubDeliveredToScratch(hubState.currentNode?.name ?? nodeId, meta.filename));
          unawaited(ref.read(hubControllerProvider.notifier).refreshFileRoots());
        }
      } catch (e) {
        if (mounted) {
          _showSnack(context.l10n.hubTransferFailed('$e'), isError: true);
        }
      }
    }
  }

  Future<void> _handleDesktopPaste() async {
    if (_pastingDesktopClipboard || !DesktopWindowService.isWindowsDesktop || !mounted) {
      return;
    }
    _pastingDesktopClipboard = true;
    try {
      final clip = await DesktopWindowService.instance.readClipboardAttachments();
      if (!mounted || clip == null) return;
      if (clip.imageBytes != null && clip.imageBytes!.isNotEmpty) {
        await _onPickedLocalFile(
          PickedLocalFile(
            filename: clip.filename.isNotEmpty
                ? clip.filename
                : 'clipboard_${DateTime.now().millisecondsSinceEpoch}.png',
            bytes: clip.imageBytes!,
            isImage: true,
          ),
        );
      } else if (clip.filePaths.isNotEmpty) {
        await _handleDesktopFileDrop(
          DesktopFileDropEvent(paths: clip.filePaths, x: 0, y: 0),
        );
      }
    } finally {
      _pastingDesktopClipboard = false;
    }
  }

  Future<void> _onPickedLocalFile(PickedLocalFile picked) async {
    HapticFeedback.mediumImpact();
    final err = await ref.read(hubControllerProvider.notifier).uploadAttachment(
          filename: picked.filename,
          bytes: picked.bytes,
          isImage: picked.isImage,
        );
    if (!mounted) return;
    if (err != null) {
      _showSnack(err, isError: true);
    } else {
      _showSnack(context.l10n.hubAttachReady(picked.filename));
    }
  }

  Future<void> _pickAndUpload({required bool imagesOnly}) async {
    final picked = await PlatformBridge.pickFiles(imagesOnly: imagesOnly);
    if (picked.isEmpty || !mounted) return;
    if (picked.length == 1) {
      await _onPickedLocalFile(picked.single);
      return;
    }
    HapticFeedback.mediumImpact();
    final notifier = ref.read(hubControllerProvider.notifier);
    final errors = await Future.wait(
      picked.map(
        (f) => notifier.uploadAttachment(
          filename: f.filename,
          bytes: f.bytes,
          isImage: f.isImage,
        ),
      ),
    );
    if (!mounted) return;
    final failCount = errors.where((e) => e != null).length;
    final okCount = picked.length - failCount;
    if (failCount == 0) {
      _showSnack(context.l10n.hubAttachAddedCount(okCount));
    } else if (okCount > 0) {
      _showSnack(context.l10n.hubAttachPartialFail(okCount, failCount), isError: true);
    } else {
      _showSnack(errors.first ?? context.l10n.hubAttachFailed, isError: true);
    }
  }

  Future<void> _loadInitialShares() async {
    final items = await AndroidNativeBridge.consumePendingShares();
    if (!mounted || items.isEmpty) return;
    for (final item in items) {
      _enqueueIncomingShare(item);
    }
  }

  void _enqueueIncomingShare(SharedIncomingPayload payload) {
    if (!mounted || payload.isEmpty) return;
    _queuedShares.add(payload);
    if (ref.read(hubControllerProvider).selectedNodeId.isNotEmpty) {
      unawaited(_drainQueuedShares());
    }
  }

  Future<void> _drainQueuedShares() async {
    if (_drainingShares || !mounted) return;
    final hubState = ref.read(hubControllerProvider);
    if (hubState.selectedNodeId.isEmpty) return;
    _drainingShares = true;
    try {
      while (_queuedShares.isNotEmpty && mounted) {
        final payload = _queuedShares.removeAt(0);
        final sharedText = payload.text?.trim() ?? '';
        if (sharedText.isNotEmpty) {
          final prefix = _inputController.text.trim().isNotEmpty ? '\n' : '';
          _insertText('$prefix$sharedText');
          if (payload.files.isEmpty && mounted) {
            _showSnack(context.l10n.hubSharedTextFilled);
          }
        }
        if (payload.files.isNotEmpty) {
          if (!ref.read(hubControllerProvider).canWrite) {
            if (mounted) {
              _showSnack(context.l10n.hubSharedFileReadOnly, isError: true);
            }
            for (final f in payload.files) {
              unawaited(PlatformBridge.deleteLocalFile(f.path));
            }
            continue;
          }
          for (final f in payload.files) {
            final bytes = await PlatformBridge.readLocalFileBytes(f.path);
            unawaited(PlatformBridge.deleteLocalFile(f.path));
            if (bytes != null && bytes.isNotEmpty && mounted) {
              await _onPickedLocalFile(
                PickedLocalFile(
                  filename: f.name,
                  bytes: bytes,
                  isImage: f.isImage,
                ),
              );
            }
          }
        }
      }
    } finally {
      _drainingShares = false;
    }
  }

  Future<void> _captureAndUploadPhoto() async {
    final photo = await AndroidNativeBridge.capturePhoto();
    if (photo == null || !mounted) return;
    final bytes = await PlatformBridge.readLocalFileBytes(photo.path);
    unawaited(PlatformBridge.deleteLocalFile(photo.path));
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _showSnack(context.l10n.hubPhotoReadFailed, isError: true);
      return;
    }
    await _onPickedLocalFile(
      PickedLocalFile(
        filename: photo.name,
        bytes: bytes,
        isImage: true,
      ),
    );
  }

  Future<void> _handleSendMessage() async {
    final text = _inputController.text;
    final hubState = ref.read(hubControllerProvider);
    final trimmed = text.trim();
    final activeQuotes = List<QuoteDraftItem>.from(
      _quotesForSession(hubState.activeSessionId),
    );
    final btwMatch = RegExp(r'^/btw(?:\s+([\s\S]*))?$', caseSensitive: false).firstMatch(trimmed);
    if (btwMatch != null && hubState.pendingAttachments.isEmpty && activeQuotes.isEmpty) {
      final q = (btwMatch.group(1) ?? '').trim();
      _inputController.clear();
      final isDark = Theme.of(context).brightness == Brightness.dark;
      _openBtwPanel(hubState, isDark);
      if (q.isNotEmpty) {
        await _submitBtwQuestion(q);
      }
      return;
    }
    if (trimmed.isEmpty && hubState.pendingAttachments.isEmpty && activeQuotes.isEmpty) {
      return;
    }
    final payloadText = activeQuotes.isEmpty
        ? text
        : QuoteDraftItem.formatForPrompt(activeQuotes, userMessage: text);
    final prefs = ref.read(composerPrefsProvider);
    final expectQueue = prefs.isQueueEnabled &&
        (hubState.isActiveSessionRunning || hubState.sessionQueue.items.isNotEmpty);

    final rawInputText = _inputController.text;
    _inputController.clear();
    if (activeQuotes.isNotEmpty) {
      _updateState(() => _draftQuotes = const []);
    }
    if (_scrollController.hasClients) {
      _scrollToBottom(nextFrame: true);
    }
    final err = await ref.read(hubControllerProvider.notifier).sendMessage(
          payloadText,
          deliveryMode: prefs.queueMode,
        );
    if (!mounted) return;
    if (err != null) {
      if (_inputController.text.isEmpty && rawInputText.isNotEmpty) {
        _inputController.text = rawInputText;
        _inputController.selection = TextSelection.collapsed(offset: rawInputText.length);
      }
      if (activeQuotes.isNotEmpty) {
        _updateState(() {
          _quoteSessionId = hubState.activeSessionId;
          _draftQuotes = activeQuotes;
        });
      }
      _showSnack(err, isError: true);
    } else {
      HapticFeedback.lightImpact();
      if (expectQueue) {
        _showSnack(context.l10n.hubQueuedToast);
      }
    }
  }

  Future<void> _handleStopTask() async {
    HapticFeedback.heavyImpact();
    final err = await ref.read(hubControllerProvider.notifier).stopActiveSession();
    if (!mounted) return;
    if (err != null) {
      _showSnack(err, isError: true);
    } else {
      _showSnack(context.l10n.hubStopSentToast);
    }
  }

  Future<void> _refreshAutomationsCount([String? nodeIdOverride]) async {
    final targetNode = nodeIdOverride ?? ref.read(hubControllerProvider).selectedNodeId;
    if (targetNode.isEmpty) {
      if (mounted && _enabledAutomationsCount != 0) {
        _updateState(() => _enabledAutomationsCount = 0);
      }
      return;
    }
    final reqId = ++_automationsCountReqId;
    try {
      final resp = await ref.read(apiClientProvider).getAutomations(targetNode);
      if (!mounted || reqId != _automationsCountReqId) return;
      final currentNode = ref.read(hubControllerProvider).selectedNodeId;
      if (currentNode != targetNode) return;
      final count = resp.items.where((e) => e.enabled).length;
      if (_enabledAutomationsCount != count) {
        _updateState(() => _enabledAutomationsCount = count);
      }
    } catch (_) {
      if (!mounted || reqId != _automationsCountReqId) return;
      if (_enabledAutomationsCount != 0) {
        _updateState(() => _enabledAutomationsCount = 0);
      }
    }
  }

  Future<void> _openAutomationSession(String sessionId, String title) async {
    if (sessionId.isEmpty) return;
    final hubState = ref.read(hubControllerProvider);
    final hubNotifier = ref.read(hubControllerProvider.notifier);
    SessionItem? found;
    for (final list in hubState.projects.values) {
      for (final s in list) {
        if (s.id == sessionId) {
          found = s;
          break;
        }
      }
      if (found != null) break;
    }
    found ??= hubState.generalSessions.cast<SessionItem?>().firstWhere(
          (s) => s?.id == sessionId,
          orElse: () => null,
        );
    final target = found ?? SessionItem(id: sessionId, title: title.isNotEmpty ? title : context.l10n.hubAutomationTask);
    if (mounted && _showAutomationsView) {
      _updateState(() => _showAutomationsView = false);
    }
    await hubNotifier.selectSession(target);
    unawaited(hubNotifier.refreshSessionTree());
  }

  Future<void> _handleSwitchNode(String nodeId) async {
    if (mounted && _showAutomationsView) {
      _updateState(() => _showAutomationsView = false);
    }
    final err = await ref.read(hubControllerProvider.notifier).switchNode(nodeId);
    if (err != null) {
      _showSnack(err, isError: true);
    } else {
      unawaited(_refreshAutomationsCount(nodeId));
    }
  }

  Future<void> _handleDeleteSession(String sessionId) async {
    final err = await ref.read(hubControllerProvider.notifier).deleteSession(sessionId);
    if (!mounted) return;
    if (err != null) {
      _showSnack(err, isError: true);
    } else {
      ref.read(splitWorkspaceProvider.notifier).closeIfSecondaryMatches(sessionId);
      _showSnack(
        context.l10n.hubArchivedToast,
        actionLabel: context.l10n.hubUndo,
        onAction: () async {
          final restoreErr =
              await ref.read(hubControllerProvider.notifier).restoreSession(sessionId);
          if (!mounted) return;
          if (restoreErr != null) {
            _showSnack(restoreErr, isError: true);
          } else {
            _showSnack(context.l10n.hubUndoneArchiveToast);
          }
        },
      );
    }
  }

  Future<void> _handleQuickArchiveSession(SessionItem session) async {
    final err = await ref.read(hubControllerProvider.notifier).deleteSession(session.id);
    if (!mounted) return;
    if (err != null) {
      _showSnack(err, isError: true);
      return;
    }
    ref.read(splitWorkspaceProvider.notifier).closeIfSecondaryMatches(session.id);
    _showSnack(
      context.l10n.hubArchivedNamedToast(session.title),
      actionLabel: context.l10n.hubUndo,
      onAction: () async {
        final restoreErr =
            await ref.read(hubControllerProvider.notifier).restoreSession(session.id);
        if (!mounted) return;
        if (restoreErr != null) {
          _showSnack(restoreErr, isError: true);
        } else {
          _showSnack(context.l10n.hubRestoredNamedToast(session.title));
        }
      },
    );
  }

  Future<void> _handlePermanentDeleteSession(String sessionId) async {
    final err = await ref.read(hubControllerProvider.notifier).deleteSession(
          sessionId,
          purgeDisk: true,
        );
    if (!mounted) return;
    if (err != null) {
      _showSnack(err, isError: true);
    } else {
      _showSnack(context.l10n.hubDeletedPermToast);
    }
  }

  Future<void> _handleBatchArchiveSessions(List<SessionItem> sessions) async {
    final ids = sessions.map((s) => s.id).toList();
    if (ids.isEmpty) return;
    final res = await ref.read(hubControllerProvider.notifier).batchDeleteSessions(
          ids,
          purgeDisk: false,
        );
    if (!mounted) return;
    for (final sid in res.succeededIds) {
      ref.read(splitWorkspaceProvider.notifier).closeIfSecondaryMatches(sid);
    }
    if (res.failedCount > 0 && res.succeededIds.isEmpty) {
      _showSnack(res.firstError ?? context.l10n.hubArchiveFailedFallback, isError: true);
      return;
    }
    final succeededIds = List<String>.from(res.succeededIds);
    _showSnack(
      context.l10n.hubBatchArchivedToast(succeededIds.length),
      actionLabel: context.l10n.hubUndo,
      onAction: () async {
        final restoreRes =
            await ref.read(hubControllerProvider.notifier).batchRestoreSessions(succeededIds);
        if (!mounted) return;
        if (restoreRes.failedCount > 0 && restoreRes.restoredCount == 0) {
          _showSnack(restoreRes.firstError ?? '', isError: true);
        } else {
          _showSnack(context.l10n.hubBatchRestoredToast(restoreRes.restoredCount));
        }
      },
    );
  }

  Future<void> _handleBatchPermanentDeleteSessions(List<SessionItem> sessions) async {
    final ids = sessions.map((s) => s.id).toList();
    if (ids.isEmpty) return;
    final res = await ref.read(hubControllerProvider.notifier).batchDeleteSessions(
          ids,
          purgeDisk: true,
        );
    if (!mounted) return;
    for (final sid in res.succeededIds) {
      ref.read(splitWorkspaceProvider.notifier).closeIfSecondaryMatches(sid);
    }
    if (res.failedCount > 0 && res.succeededIds.isEmpty) {
      _showSnack(res.firstError ?? '', isError: true);
      return;
    }
    _showSnack(context.l10n.hubBatchDeletedToast(res.succeededIds.length));
  }

  Future<String?> _handleRenameSession(SessionItem session, String newTitle) async {
    final res = await ref.read(hubControllerProvider.notifier).renameSession(session, newTitle);
    if (res.error != null) {
      return res.error;
    }
    if (res.message.isNotEmpty) {
      _showSnack(res.message);
    }
    return null;
  }

  void _showArchivedSessionsDialog() {
    final hubState = ref.read(hubControllerProvider);
    final nodeId = hubState.selectedNodeId;
    if (nodeId.isEmpty) {
      _showSnack(context.l10n.hubNoNodeSelected);
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final api = ref.read(apiClientProvider);
    final hubNotifier = ref.read(hubControllerProvider.notifier);

    showDialog<void>(
      context: context,
      builder: (ctx) => ArchivedSessionsDialog(
        isDark: isDark,
        canWrite: hubState.canWrite,
        onLoad: () => api.getArchivedSessions(nodeId),
        onRestore: (item) => hubNotifier.restoreSession(item.id),
        onOpenSession: (item) {
          if (mounted && _showAutomationsView) {
            _updateState(() => _showAutomationsView = false);
          }
          hubNotifier.selectSession(item.toSessionItem());
        },
      ),
    );
  }

  Future<void> _handleTogglePinSession(SessionItem session) async {
    HapticFeedback.lightImpact();
    final res = await ref.read(hubControllerProvider.notifier).toggleSessionPin(session);
    if (!mounted) return;
    if (res.error != null) {
      _showSnack(res.error!, isError: true);
    } else if (res.message.isNotEmpty) {
      _showSnack(res.message);
    }
  }

  Future<void> _handleToggleWidgetPinSession(SessionItem session) async {
    HapticFeedback.lightImpact();
    final hubState = ref.read(hubControllerProvider);
    final nodeId = hubState.selectedNodeId;
    if (nodeId.isEmpty) {
      _showSnack(context.l10n.hubSelectTargetNode, isError: true);
      return;
    }
    final nodeName = hubState.currentNode?.name ?? nodeId;
    final entry = PinnedWidgetSession(
      nodeId: nodeId,
      nodeName: nodeName,
      sessionId: session.id,
      title: session.title,
      status: hubState.runningSessionIds.contains(session.id) ? 'running' : 'idle',
      updatedAt: session.updatedAt,
    );
    final res = await ref.read(widgetPrefsProvider.notifier).togglePin(entry);
    if (!mounted) return;
    if (res == null) {
      _showSnack(
        context.l10n.hubWidgetPinLimit(WidgetPrefsState.maxPinnedSessions),
        isError: true,
      );
      return;
    }
    _showSnack(res ? context.l10n.hubWidgetPinnedToast : context.l10n.hubWidgetUnpinnedToast);
    _scheduleSyncWidgetSnapshot(immediate: true);
  }

  Future<void> _loadInitialWidgetActions() async {
    final actions = await AndroidNativeBridge.consumePendingWidgetActions();
    if (!mounted || actions.isEmpty) return;
    for (final act in actions) {
      await _handleWidgetAction(act);
    }
  }

  Future<void> _handleWidgetAction(WidgetActionEvent evt) async {
    if (!mounted) return;
    if (evt.action == 'manage_widgets') {
      _showSettingsDialog(initialCategory: SettingsCategory.general);
      return;
    }
    if (evt.action == 'open_node' && evt.nodeId.isNotEmpty) {
      if (_showAutomationsView) {
        _updateState(() => _showAutomationsView = false);
      }
      await ref.read(hubControllerProvider.notifier).switchNode(evt.nodeId);
      return;
    }
    if (evt.action == 'open_session' && evt.sessionId.isNotEmpty) {
      if (_showAutomationsView) {
        _updateState(() => _showAutomationsView = false);
      }
      final hubNotifier = ref.read(hubControllerProvider.notifier);
      var hubState = ref.read(hubControllerProvider);
      if (evt.nodeId.isNotEmpty && hubState.selectedNodeId != evt.nodeId) {
        await hubNotifier.switchNode(evt.nodeId);
        if (!mounted) return;
        hubState = ref.read(hubControllerProvider);
      }
      SessionItem? matched;
      for (final s in hubState.generalSessions) {
        if (s.id == evt.sessionId) {
          matched = s;
          break;
        }
      }
      if (matched == null) {
        for (final list in hubState.projects.values) {
          for (final s in list) {
            if (s.id == evt.sessionId) {
              matched = s;
              break;
            }
          }
          if (matched != null) break;
        }
      }
      matched ??= SessionItem(
        id: evt.sessionId,
        title: context.l10n.hubPinnedSessionsTitle,
        updatedAt: '',
        lastModified: '',
      );
      await hubNotifier.selectSession(matched);
    }
  }

  void _scheduleSyncWidgetSnapshot({bool immediate = false}) {
    if (!AndroidNativeBridge.isAndroidNative) return;
    _widgetSyncTimer?.cancel();
    _widgetSyncTimer = Timer(
      Duration(milliseconds: immediate ? 150 : 900),
      () => unawaited(_syncWidgetSnapshotNow(forceSummary: immediate)),
    );
  }

  Future<void> _syncWidgetSnapshotNow({bool forceSummary = false}) async {
    if (!mounted || !AndroidNativeBridge.isAndroidNative || _syncingWidgetSnapshot) {
      return;
    }
    _syncingWidgetSnapshot = true;
    try {
      final authState = ref.read(authControllerProvider);
      final tokenStore = ref.read(tokenStoreProvider);
      final access = tokenStore.accessToken ?? '';
      final refresh = await tokenStore.readRefreshToken() ?? '';
      if (access.isNotEmpty) {
        await AndroidNativeBridge.syncWidgetAuth(
          gatewayUrl: authState.serverConfig.baseUrl,
          accessToken: access,
          refreshToken: refresh,
          username: widget.user.username,
          displayName: widget.user.displayName,
        );
      }
      final widgetPrefs = ref.read(widgetPrefsProvider);
      final pinnedPayload = widgetPrefs.pinnedSessions.map((e) => e.toJson()).toList();

      Map<String, dynamic>? summaryJson;
      final now = DateTime.now();
      final shouldFetchSummary = forceSummary ||
          _lastWidgetSummaryAt == null ||
          now.difference(_lastWidgetSummaryAt!).inSeconds >= 25;
      if (shouldFetchSummary) {
        _lastWidgetSummaryAt = now;
        summaryJson = await ref.read(apiClientProvider).getWidgetSummary(pinnedPayload);
        if (summaryJson != null && summaryJson['pinned_sessions'] is List) {
          final rawPinned = summaryJson['pinned_sessions'] as List;
          final updates = <PinnedWidgetSession>[];
          for (final item in rawPinned) {
            if (item is Map) {
              updates.add(
                PinnedWidgetSession.fromJson(
                  item.map((k, v) => MapEntry(k.toString(), v)),
                ),
              );
            }
          }
          if (updates.isNotEmpty) {
            await ref.read(widgetPrefsProvider.notifier).updateCachedSessionsMeta(updates);
          }
        }
      }

      final latestPrefs = ref.read(widgetPrefsProvider);
      final latestTheme = ref.read(themeProvider);
      await AndroidNativeBridge.syncWidgetState(
        clockFont: latestPrefs.clockFont.id,
        pinnedSessions: latestPrefs.pinnedSessions.map((e) => e.toJson()).toList(),
        summaryJson: summaryJson,
        themeConfig: buildWidgetThemePayload(
          visualStyle: latestTheme.visualStyle,
          themeMode: latestTheme.themeMode,
          accent: latestTheme.accent,
        ),
      );
    } catch (_) {
    } finally {
      _syncingWidgetSnapshot = false;
    }
  }

  Future<void> _launchWinCliInstallSession(String prompt) async {
    final hubNotifier = ref.read(hubControllerProvider.notifier);
    final hubState = ref.read(hubControllerProvider);
    final target = _pickWinCliTargetNode(hubState);
    if (target == null) return;
    if (target.id != hubState.selectedNodeId) {
      await _handleSwitchNode(target.id);
    }
    hubNotifier.startNewSessionDraft();
    final err = await hubNotifier.sendMessage(prompt);
    if (err != null && err.isNotEmpty && mounted) {
      _showSnack(err, isError: true);
    }
  }

  void _showSettingsDialog({SettingsCategory? initialCategory}) {
    final auth = ref.read(authControllerProvider);
    SettingsView.open(
      context,
      initialCategory: initialCategory,
      user: widget.user,
      currentUrl: auth.serverConfig.baseUrl,
      currentAppVersion: _currentAppVersion,
      initialAppUpdate: _availableAppUpdate,
      onUpdateBadgeChanged: (nextUpdate) {
        if (mounted) {
          _updateState(() => _availableAppUpdate = nextUpdate);
        }
      },
      onSaveUrl: (newUrl) async {
        await ref.read(authControllerProvider.notifier).updateServerUrl(newUrl);
        if (mounted) {
          _showSnack(context.l10n.hubGatewaySavedToast(newUrl));
        }
      },
      onLogout: _confirmLogout,
      showAssistantPlugins: _extensions.canManageAssistantSettings,
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.hubLogoutTitle),
        content: Text(context.l10n.hubLogoutConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.l10n.commonCancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: Text(context.l10n.hubLogoutBtn),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await AndroidNativeBridge.clearWidgetAuth();
    await ref.read(hubControllerProvider.notifier).reset();
    await ref.read(authControllerProvider.notifier).logout();
  }

  Future<void> _confirmAndRetryTurn(
    BuildContext context, {
    required HubController hubNotifier,
    required bool isDark,
    required AgentMessage userMsg,
  }) async {
    bool conversationOnly = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          backgroundColor: context.surfaces.elevatedBg,
          title: Text(context.l10n.hubRegenerateTitle, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.hubRegenerateBody(userMsg.stepIndex),
                style: TextStyle(
                  fontSize: 13,
                  color: context.surfaces.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: !conversationOnly,
                onChanged: (v) => setDialogState(() => conversationOnly = !(v ?? false)),
                title: Text(context.l10n.hubRegenerateRevertCode, style: const TextStyle(fontSize: 13)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(false),
              child: Text(context.l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dCtx).pop(true),
              child: Text(context.l10n.hubRegenerateConfirm),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final revertErr = await hubNotifier.revertSessionToStep(
      userMsg.stepIndex,
      conversationOnly: conversationOnly,
    );
    if (!mounted) return;
    if (revertErr != null) {
      _showSnack(revertErr, isError: true);
      return;
    }
    final draft = extractComposerDraftFromMessage(userMsg);
    hubNotifier.restorePendingAttachments(draft.attachments);
    final sendErr = await hubNotifier.sendMessage(
      draft.text,
      deliveryMode: 'immediate',
    );
    if (sendErr != null && mounted) {
      _showSnack(sendErr, isError: true);
    }
  }
}
