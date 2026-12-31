part of 'home_screen.dart';

extension _HomeScreenFilesExt on _HomeScreenState {
  void _showNodeExtensions(HubState hubState, HubController hubNotifier, bool isDark) {
    final nodeId = hubState.selectedNodeId;
    if (nodeId.isEmpty) return;
    final api = ref.read(apiClientProvider);
    final nodeName = hubState.currentNode?.name ?? nodeId;
    showNodeExtensionsSheet(
      context,
      isDark: isDark,
      nodeName: nodeName,
      canWrite: hubState.canWrite,
      loadExtensions: () => api.getNodeExtensions(nodeId),
      onToggleMcp: (serverName, enabled) =>
          api.toggleNodeMcp(nodeId, serverName: serverName, enabled: enabled),
      onRefreshMcp: () => api.refreshNodeMcp(nodeId),
      onStartOAuth: ({required String name, required String targetType}) =>
          api.startNodeRemoteOAuth(nodeId, name: name, targetType: targetType),
      onCompleteOAuth: ({
        required String name,
        required String targetType,
        required String codeOrUrl,
      }) =>
          api.completeNodeRemoteOAuth(
        nodeId,
        name: name,
        targetType: targetType,
        codeOrUrl: codeOrUrl,
      ),
    );
  }

  void _showModelPicker(HubState hubState, HubController hubNotifier, bool isDark) {
    unawaited(hubNotifier.fetchModels());
    Widget buildContent(BuildContext ctx) => Consumer(
        builder: (_, sheetRef, __) {
          final liveState = sheetRef.watch(hubControllerProvider);
          final models =
              liveState.availableModels.isNotEmpty ? liveState.availableModels : kAllOfficialModels;
          return ModelPickerSheet(
            isDark: isDark,
            models: models,
            activeModel: liveState.effectiveSessionModel,
            pendingModel: liveState.pendingSwitchModel,
            selectedExecutionModel: liveState.selectedExecutionModel,
            onSelectExecutionModel: (execId) => hubNotifier.setSelectedExecutionModel(execId),
            selectedEffort: liveState.selectedEffort,
            onSelectEffort: (effort) => hubNotifier.setSelectedEffort(effort),
            onSelectModel: (selectedId) {
              hubNotifier.setSessionPendingModel(selectedId);
              if (selectedId == null ||
                  selectedId.trim().isEmpty ||
                  selectedId == liveState.activeSessionModel) {
                _showSnack(
                  liveState.activeSessionId.isEmpty ? context.l10n.hubModelRestoredDefault : context.l10n.hubModelRestoredCurrent,
                );
              } else {
                final label = formatModelDisplayName(selectedId, models);
                _showSnack(
                  liveState.activeSessionId.isEmpty ? context.l10n.hubModelSelected(label) : context.l10n.chatModelPendingSwitch(label),
                );
              }
            },
          );
        },
      );
    final isWide = MediaQuery.sizeOf(context).width >= 580;
    if (isWide) {
      showDialog<void>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: isDark ? 0.48 : 0.24),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: buildContent(ctx),
        ),
      );
    } else {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: buildContent,
      );
    }
  }

  Future<String?> _readAndOpenTextFile(
    String rootId,
    String relPath, {
    int? startLine,
    int? endLine,
    Future<FileContentData> Function()? customLoader,
  }) async {
    final hub = ref.read(hubControllerProvider.notifier);
    final hubState = ref.read(hubControllerProvider);
    final useSidePanel = mounted && ResponsiveLayout.useSideWorkspacePanel(context);
    VoidCallback? externalCbFor(String rId, String pathVal) =>
        (rId != '__session__' && FileUtils.isHtmlFile(pathVal))
            ? () => _openMediaExternal(pathVal, rootId: rId)
            : null;
    Future<FileContentData> loadContent() =>
        customLoader != null ? customLoader() : hub.readFileContent(rootId, relPath);

    if (useSidePanel) {
      final reqId = ++_sidePreviewReqId;
      _updateState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 0;
        _loadingSidePreview = true;
        _sidePreviewError = null;
        _collapseSidebarIfTightForRightPanel();
      });
      try {
        final data = await loadContent();
        if (!mounted || reqId != _sidePreviewReqId) return null;
        if (data.content.contains('\x00') || FileUtils.isBinaryFile(data.name)) {
          _updateState(() {
            _loadingSidePreview = false;
            if (_sidePreviewFile == null && !_terminalMounted) {
              _rightPanelOpen = false;
            }
          });
          _showSnack(context.l10n.wsViewerBinaryRedirect(data.name));
          return await _downloadFileResult(relPath, rootId: rootId, filename: data.name);
        }
        final isReadOnlyVirtualRoot = data.rootId == '__session__';
        final isProtectedBrain = rootId == 'brain' &&
            (relPath.contains('.system_generated') || relPath.contains('.user_uploaded'));
        _updateState(() {
          _loadingSidePreview = false;
          _sidePreviewError = null;
          _sidePreviewFile = (
            data: data,
            canWrite: hubState.canWrite && !isProtectedBrain && !isReadOnlyVirtualRoot,
            isOfficePreview: false,
            pdfEmbedUrl: null,
            onOpenExternal: externalCbFor(data.rootId, data.path),
            startLine: startLine,
            endLine: endLine,
          );
        });
        return null;
      } on BinaryFileApiException {
        if (mounted && reqId == _sidePreviewReqId) {
          _updateState(() {
            _loadingSidePreview = false;
            if (_sidePreviewFile == null && !_terminalMounted) {
              _rightPanelOpen = false;
            }
          });
        }
        return await _downloadFileResult(relPath, rootId: rootId);
      } on ApiException catch (e) {
        final msg = context.l10n.hubReadFailed(e.message);
        if (mounted && reqId == _sidePreviewReqId) {
          _updateState(() {
            _loadingSidePreview = false;
            _sidePreviewError = msg;
          });
        }
        return msg;
      } catch (e) {
        final msg = context.l10n.hubReadException('$e');
        if (mounted && reqId == _sidePreviewReqId) {
          _updateState(() {
            _loadingSidePreview = false;
            _sidePreviewError = msg;
          });
        }
        return msg;
      }
    }

    try {
      final data = await loadContent();
      if (!mounted) return null;
      final isReadOnlyVirtualRoot = data.rootId == '__session__';
      final isProtectedBrain = rootId == 'brain' &&
          (relPath.contains('.system_generated') || relPath.contains('.user_uploaded'));
      FileViewerSheet.show(
        context,
        rootId: data.rootId,
        name: data.name,
        path: data.path,
        content: data.content,
        totalLines: data.totalLines,
        truncated: data.truncated,
        size: data.size,
        mtime: data.mtime,
        editable: data.editable,
        sha256: data.sha256,
        canWrite: hubState.canWrite && !isProtectedBrain && !isReadOnlyVirtualRoot,
        highlightStartLine: startLine,
        highlightEndLine: endLine,
        onOpenExternal: externalCbFor(data.rootId, data.path),
        onSaveVersioned: (newContent, expectedMtime, expectedSha256) => hub.saveFileContent(
          data.rootId,
          data.path,
          newContent,
          expectedMtime: expectedMtime,
          expectedSha256: expectedSha256,
          newline: data.newline,
          bom: data.bom,
        ),
        onInsertReference: _insertText,
        onAddQuote: _addDraftQuote,
        onDownloadFallback: (p) => _downloadFile(p, rootId: rootId, filename: data.name),
      );
      return null;
    } on BinaryFileApiException {
      return await _downloadFileResult(relPath, rootId: rootId);
    } on ApiException catch (e) {
      return context.l10n.hubReadFailed(e.message);
    } catch (e) {
      return context.l10n.hubReadException('$e');
    }
  }

  Future<String?> _openOfficePreview(
    String rootId,
    String relPath, {
    String? filename,
  }) async {
    final hub = ref.read(hubControllerProvider.notifier);
    final useSidePanel = mounted && ResponsiveLayout.useSideWorkspacePanel(context);

    if (useSidePanel) {
      final reqId = ++_sidePreviewReqId;
      _updateState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 0;
        _loadingSidePreview = true;
        _sidePreviewError = null;
        _collapseSidebarIfTightForRightPanel();
      });
      try {
        final data = await hub.previewOfficeFile(rootId, relPath);
        if (!mounted || reqId != _sidePreviewReqId) return null;
        _updateState(() {
          _loadingSidePreview = false;
          _sidePreviewError = null;
          _sidePreviewFile = (
            data: data,
            canWrite: false,
            isOfficePreview: true,
            pdfEmbedUrl: null,
            onOpenExternal: null,
            startLine: null,
            endLine: null,
          );
        });
        return null;
      } on ApiException catch (e) {
        final msg = context.l10n.hubDocPreviewFailed(e.message);
        if (mounted && reqId == _sidePreviewReqId) {
          _updateState(() {
            _loadingSidePreview = false;
            _sidePreviewError = msg;
          });
        }
        return msg;
      } catch (e) {
        final msg = context.l10n.hubDocPreviewException('$e');
        if (mounted && reqId == _sidePreviewReqId) {
          _updateState(() {
            _loadingSidePreview = false;
            _sidePreviewError = msg;
          });
        }
        return msg;
      }
    }

    try {
      final data = await hub.previewOfficeFile(rootId, relPath);
      if (!mounted) return null;
      FileViewerSheet.show(
        context,
        rootId: data.rootId,
        name: data.name,
        path: data.path,
        content: data.content,
        totalLines: data.totalLines,
        truncated: data.truncated,
        size: data.size,
        mtime: data.mtime,
        canWrite: false,
        isOfficePreview: true,
        onInsertReference: _insertText,
        onAddQuote: _addDraftQuote,
        onDownloadFallback: (p) => _downloadFile(
          p,
          rootId: data.rootId,
          filename: filename ?? data.name,
        ),
      );
      return null;
    } on ApiException catch (e) {
      return context.l10n.hubDocPreviewFailed(e.message);
    } catch (e) {
      return context.l10n.hubDocPreviewException('$e');
    }
  }

  Future<void> _openPdfInlineOrExternal(
    String cleanPath, {
    String? rootId,
    String? filename,
  }) async {
    if (!kIsWeb) {
      await _openMediaExternal(cleanPath, rootId: rootId);
      return;
    }
    final hub = ref.read(hubControllerProvider.notifier);
    final resolved = await hub.resolveFileTargetWithRefresh(cleanPath, rootId: rootId);
    if (!mounted) return;
    if (resolved == null || resolved.relPath.isEmpty) {
      await _openMediaExternal(cleanPath, rootId: rootId);
      return;
    }
    final embedUrl = hub.buildDirectMediaUrlForRoot(resolved.rootId, resolved.relPath);
    if (embedUrl == null || embedUrl.isEmpty) {
      await _openMediaExternal(cleanPath, rootId: rootId);
      return;
    }
    final displayName = (filename != null && filename.trim().isNotEmpty)
        ? filename.trim()
        : FileUtils.extractFilename(resolved.relPath);
    final data = FileContentData(
      rootId: resolved.rootId,
      path: resolved.relPath,
      name: displayName,
      content: '',
      totalLines: 0,
      truncated: false,
      size: 0,
    );
    void openExternal() => _openMediaExternal(resolved.relPath, rootId: resolved.rootId);

    if (ResponsiveLayout.useSideWorkspacePanel(context)) {
      _sidePreviewReqId++;
      _updateState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 0;
        _loadingSidePreview = false;
        _sidePreviewError = null;
        _collapseSidebarIfTightForRightPanel();
        _sidePreviewFile = (
          data: data,
          canWrite: false,
          isOfficePreview: false,
          pdfEmbedUrl: embedUrl,
          onOpenExternal: openExternal,
          startLine: null,
          endLine: null,
        );
      });
      return;
    }

    FileViewerSheet.show(
      context,
      rootId: resolved.rootId,
      name: displayName,
      path: resolved.relPath,
      content: '',
      totalLines: 0,
      truncated: false,
      size: 0,
      canWrite: false,
      pdfEmbedUrl: embedUrl,
      onOpenExternal: openExternal,
      onAddQuote: _addDraftQuote,
      onDownloadFallback: (p) => _downloadFile(
        p,
        rootId: resolved.rootId,
        filename: displayName,
      ),
    );
  }

  void _openTerminalPanel(HubState hubState) {
    if (hubState.selectedNodeId.isEmpty) {
      _showSnack(context.l10n.wsExplorerConnectFirst, isError: true);
      return;
    }
    if (!hubState.canWrite) {
      _showSnack(context.l10n.hubTerminalReadOnly, isError: true);
      return;
    }
    if (ResponsiveLayout.useSideWorkspacePanel(context)) {
      _updateState(() {
        if (_rightPanelOpen && _rightPanelTab == 2) {
          // 收起但保持后台 PTY 会话运行，不销毁终端
          _rightPanelOpen = false;
        } else {
          _rightPanelOpen = true;
          _rightPanelTab = 2;
          if (!_terminalMounted) {
            _terminalNodeId = hubState.selectedNodeId;
            _terminalNodeName = hubState.currentNode?.name ?? hubState.selectedNodeId;
          }
          _terminalMounted = true;
          _mobileTerminalOpen = false;
          _collapseSidebarIfTightForRightPanel();
        }
      });
      return;
    }
    _updateState(() {
      if (_mobileTerminalOpen) {
        // 手机端收起但保持后台 PTY 会话运行
        _mobileTerminalOpen = false;
      } else {
        _mobileTerminalOpen = true;
        if (!_terminalMounted) {
          _terminalNodeId = hubState.selectedNodeId;
          _terminalNodeName = hubState.currentNode?.name ?? hubState.selectedNodeId;
        }
        _terminalMounted = true;
        _rightPanelOpen = false;
      }
    });
  }

  void _openImagePreviewDialog(String cleanPath, {String? rootId, String? filename}) {
    final hub = ref.read(hubControllerProvider.notifier);
    final mediaUrl = hub.resolveMediaUrl(cleanPath, rootId: rootId);
    final headers = hub.mediaHeaders;
    final displayName = (filename != null && filename.trim().isNotEmpty)
        ? filename.trim()
        : FileUtils.extractFilename(cleanPath);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF141418) : Colors.white,
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960, maxHeight: 740),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.image_outlined,
                      size: 18,
                      color: isDark ? Colors.cyanAccent : Colors.blue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      tooltip: context.l10n.hubOpenExternal,
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openMediaExternal(cleanPath, rootId: rootId);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.download_rounded, size: 18),
                      tooltip: context.l10n.hubDownloadImage,
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _downloadFile(cleanPath, rootId: rootId, filename: displayName);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      tooltip: context.l10n.commonClose,
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
              ),
              Flexible(
                child: Container(
                  width: double.infinity,
                  color: isDark ? const Color(0xFF0A0A0D) : const Color(0xFFF4F4F5),
                  child: InteractiveViewer(
                    minScale: 0.4,
                    maxScale: 5.0,
                    child: Center(
                      child: Image.network(
                        mediaUrl,
                        headers: headers,
                        fit: BoxFit.contain,
                        loadingBuilder: (_, child, progress) {
                          if (progress == null) return child;
                          return const Padding(
                            padding: EdgeInsets.all(36),
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          );
                        },
                        errorBuilder: (_, __, ___) => Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.broken_image_outlined, size: 36, color: Colors.grey),
                              const SizedBox(height: 8),
                              Text(context.l10n.hubImagePreviewFailed, style: const TextStyle(fontSize: 12.5)),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  _downloadFile(cleanPath, rootId: rootId, filename: displayName);
                                },
                                icon: const Icon(Icons.download_rounded, size: 16),
                                label: Text(context.l10n.hubSwitchToDownload),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openChatFile(
    String rawPath, {
    String? rootId,
    String? filename,
  }) async {
    final target = FileUtils.parseFileLinkTarget(rawPath);
    final cleanPath = target.cleanPath.trim();
    if (cleanPath.isEmpty) return;

    if (FileUtils.isImageFile(cleanPath)) {
      _openImagePreviewDialog(cleanPath, rootId: rootId, filename: filename);
      return;
    }
    if (FileUtils.isPdfFile(cleanPath)) {
      await _openPdfInlineOrExternal(cleanPath, rootId: rootId, filename: filename);
      return;
    }
    if (FileUtils.isMediaStreamFile(cleanPath)) {
      await _openMediaExternal(cleanPath, rootId: rootId);
      return;
    }
    if (FileUtils.isOfficePreviewableFile(cleanPath)) {
      final hub = ref.read(hubControllerProvider.notifier);
      final resolved = await hub.resolveFileTargetWithRefresh(cleanPath, rootId: rootId);
      if (!mounted) return;
      if (resolved != null && resolved.relPath.isNotEmpty) {
        final err = await _openOfficePreview(
          resolved.rootId,
          resolved.relPath,
          filename: filename,
        );
        if (err != null && mounted && !ResponsiveLayout.useSideWorkspacePanel(context)) {
          _showSnack(err, isError: true);
        }
        return;
      }
      await _downloadFile(cleanPath, rootId: rootId, filename: filename);
      return;
    }
    if (FileUtils.isBinaryFile(cleanPath)) {
      await _downloadFile(cleanPath, rootId: rootId, filename: filename);
      return;
    }

    final hub = ref.read(hubControllerProvider.notifier);
    final hubState = ref.read(hubControllerProvider);
    final resolved = await hub.resolveFileTargetWithRefresh(cleanPath, rootId: rootId);
    if (!mounted) return;
    if (resolved != null && resolved.relPath.isNotEmpty) {
      final err = await _readAndOpenTextFile(
        resolved.rootId,
        resolved.relPath,
        startLine: target.startLine,
        endLine: target.endLine,
      );
      if (err != null && mounted && !ResponsiveLayout.useSideWorkspacePanel(context)) {
        _showSnack(err, isError: true);
      }
      return;
    }
    if (hubState.activeSessionId.isNotEmpty) {
      final err = await _readAndOpenTextFile(
        '__session__',
        cleanPath,
        startLine: target.startLine,
        endLine: target.endLine,
        customLoader: () => hub.readSessionFileContent(cleanPath),
      );
      if (err != null && mounted && !ResponsiveLayout.useSideWorkspacePanel(context)) {
        _showSnack(err, isError: true);
      }
      return;
    }
    await _downloadFile(cleanPath, rootId: rootId, filename: filename);
  }

  Future<void> _openWorkspaceFilePicker() async {
    final hub = ref.read(hubControllerProvider.notifier);
    final roots = await hub.refreshFileRoots();
    if (!mounted) return;
    final state = ref.read(hubControllerProvider);
    if (roots.isEmpty) {
      _showSnack(context.l10n.hubNoBrowseRoots, isError: true);
      return;
    }

    final initialRoot = roots.any((r) => r.id == state.activeRootId) ? state.activeRootId : roots.first.id;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: ResponsiveLayout.workspaceSheetConstraints(context),
      backgroundColor: context.surfaces.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => WorkspaceBrowserSheet(
        roots: roots,
        initialRootId: initialRoot,
        isDark: isDark,
        onBrowse: (rootId, subPath) => hub.browseFiles(rootId, subPath: subPath),
        onReadFile: _readAndOpenTextFile,
        onReadOfficeFile: (rootId, relPath) => _openOfficePreview(rootId, relPath),
        onOpenPdfInline: kIsWeb
            ? (rootId, relPath) {
                Navigator.of(ctx).pop();
                unawaited(_openPdfInlineOrExternal(relPath, rootId: rootId));
              }
            : null,
        onDownload: (rootId, relPath) => _downloadFileResult(relPath, rootId: rootId),
        onOpenMediaExternal: (rootId, relPath) => _openMediaExternalResult(relPath, rootId: rootId),
        buildDirectMediaUrl: (rootId, relPath) => hub.buildDirectMediaUrlForRoot(rootId, relPath),
        mediaHeaders: hub.mediaHeaders,
        onInsertRef: _insertText,
      ),
    );
  }

  void _openToolDetail(int stepIndex, ToolCallItem tool) {
    final hub = ref.read(hubControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    ToolDetailSheet.show(
      context,
      stepIndex: stepIndex,
      initialTool: tool,
      isDark: isDark,
      onLoadOutput: (idx) => hub.fetchStepToolOutput(idx),
      onAddQuote: _addDraftQuote,
    );
  }

  Future<String?> _sendPromptDirect(String prompt) async {
    final err = await ref.read(hubControllerProvider.notifier).sendMessage(prompt);
    if (err == null && mounted) {
      _scrollToBottom(nextFrame: true);
    }
    return err;
  }

  Future<String?> _submitAskQuestionReply(String prompt) async {
    final err = await ref.read(hubControllerProvider.notifier).sendMessage(
          prompt,
          deliveryMode: 'immediate',
          interrupt: true,
        );
    if (err == null && mounted) {
      _scrollToBottom(nextFrame: true);
    }
    return err;
  }

  void _openQuickCommandsSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    QuickCommandsSheet.show(
      context,
      isDark: isDark,
      onFillPrompt: (prompt) {
        final cur = _inputController.text.trim();
        _inputController.text = cur.isEmpty ? prompt : '$cur\n$prompt';
        _inputController.selection = TextSelection.collapsed(
          offset: _inputController.text.length,
        );
      },
      onSendPrompt: _sendPromptDirect,
    );
  }

  void _openSessionArtifacts() {
    final hubState = ref.read(hubControllerProvider);
    final hub = ref.read(hubControllerProvider.notifier);
    if (hubState.activeSessionId.isEmpty) {
      _showSnack(context.l10n.hubSelectSessionFirst);
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    SessionArtifactsSheet.show(
      context,
      sessionTitle: hubState.activeSessionTitle,
      isDark: isDark,
      canWrite: hubState.canWrite,
      onLoadArtifacts: () => hub.fetchSessionArtifacts(),
      onPreviewText: (item) async {
        if (mounted && ResponsiveLayout.useSideWorkspacePanel(context)) {
          Navigator.of(context).pop();
        }
        if (FileUtils.isPdfFile(item.relPath) || FileUtils.isOfficePreviewableFile(item.relPath)) {
          await _openChatFile(item.relPath, rootId: item.rootId, filename: item.name);
          return;
        }
        final err = await _readAndOpenTextFile(item.rootId, item.relPath);
        if (err != null && mounted) {
          _showSnack(err, isError: true);
        }
      },
      onPreviewImage: (item) {
        final url = hub.buildDirectMediaUrlForRoot(item.rootId, item.relPath);
        if (url == null) return;
        showDialog(
          context: context,
          builder: (ctx) => Dialog(
            backgroundColor: Colors.black87,
            insetPadding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  title: Text(item.name, style: const TextStyle(color: Colors.white, fontSize: 13)),
                  leading: IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
                Flexible(
                  child: InteractiveViewer(
                    child: Image.network(url, headers: hub.mediaHeaders, fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
      onDownload: (item) => _downloadFile(item.relPath, rootId: item.rootId, filename: item.name),
      onSendPrompt: _sendPromptDirect,
    );
  }

  void _openChangeReview({
    String? initialFilePath,
    int? initialStepIndex,
    int? initialTurnId,
    SessionChangesData? initialSessionChangesOverride,
    int initialTabIndex = 0,
    String initialScope = 'all',
  }) {
    final hubState = ref.read(hubControllerProvider);
    final hubNotifier = ref.read(hubControllerProvider.notifier);
    final sid = hubState.activeSessionId;

    if (ResponsiveLayout.useSideWorkspacePanel(context)) {
      _updateState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 1;
        _sideReviewMounted = true;
        _sideReviewReqId++;
        _sideReviewParams = (
          initialFilePath: initialFilePath,
          initialStepIndex: initialStepIndex,
          initialTurnId: initialTurnId,
          initialSessionChangesOverride: initialSessionChangesOverride ??
              (initialScope == 'latest_turn' ? hubState.sessionChanges : null),
          initialTabIndex: initialTabIndex,
          initialScope: initialScope,
        );
        _collapseSidebarIfTightForRightPanel();
      });
      return;
    }

    ChangeReviewSheet.show(
      context,
      initialSessionChanges: initialSessionChangesOverride ??
          (initialScope == 'latest_turn' ? hubState.sessionChanges : null),
      initialFilePath: initialFilePath,
      initialStepIndex: initialStepIndex,
      initialTurnId: initialTurnId,
      initialTabIndex: initialTabIndex,
      initialScope: initialScope,
      preferredRootId: hubState.activeRootId,
      canWrite: hubState.canWrite,
      initialComments: _commentsForSession(sid),
      onCommentsChanged: (next) {
        if (!mounted) return;
        _updateState(() {
          _commentSessionId = sid;
          _draftComments = List<ReviewCommentItem>.from(next);
        });
      },
      onLoadSessionChangesScoped: sid.isEmpty
          ? null
          : ({String scope = 'all', int? stepIndex, int? turnId}) =>
              hubNotifier.fetchSessionChangesDetail(
                scope: scope,
                stepIndex: stepIndex,
                turnId: turnId,
              ),
      onLoadGitRepos: () => hubNotifier.fetchGitRepos(),
      onLoadGitDiff: (rid, sub, scope) => hubNotifier.fetchGitDiff(rootId: rid, subPath: sub, scope: scope),
      onFillPrompt: _insertText,
      onAddQuote: _addDraftQuote,
      onSendPrompt: (prompt) async {
        final err = await hubNotifier.sendMessage(prompt);
        if (err == null && mounted) {
          _scrollToBottom(nextFrame: true);
        }
        return err;
      },
    );
  }

  Map<int, SessionTurnChange> _buildTurnChangesByMessageIndex(
    List<AgentMessage> messages,
    List<SessionTurnChange> turns,
  ) {
    if (messages.isEmpty || turns.isEmpty) {
      return const <int, SessionTurnChange>{};
    }

    bool isStandaloneVisibleAi(AgentMessage m) {
      if (m.content.trim().isNotEmpty) return true;
      if (m.status == 'WAITING_APPROVAL' || m.status == 'WAITING_INPUT') return true;
      return m.toolCalls.any((t) => t.name == 'ask_question');
    }

    final result = <int, SessionTurnChange>{};
    final usedTurnIds = <int>{};
    var i = 0;
    while (i < messages.length) {
      if (messages[i].isUser) {
        i++;
        continue;
      }
      final startIdx = i;
      while (i + 1 < messages.length && !messages[i + 1].isUser) {
        i++;
      }
      final endIdx = i;

      var targetMsgIdx = endIdx;
      for (var k = endIdx; k >= startIdx; k--) {
        if (isStandaloneVisibleAi(messages[k])) {
          targetMsgIdx = k;
          break;
        }
      }

      final prevUserStep = (startIdx > 0 && messages[startIdx - 1].isUser && messages[startIdx - 1].stepIndex > 0)
          ? messages[startIdx - 1].stepIndex
          : null;
      final nextUserStep = (endIdx + 1 < messages.length && messages[endIdx + 1].isUser && messages[endIdx + 1].stepIndex > 0)
          ? messages[endIdx + 1].stepIndex
          : null;

      SessionTurnChange? matched;
      if (prevUserStep != null) {
        for (final t in turns) {
          if (t.turnId == prevUserStep && !usedTurnIds.contains(t.turnId)) {
            matched = t;
            break;
          }
        }
      }
      if (matched == null) {
        final firstAiStep = messages[startIdx].stepIndex;
        final lastAiStep = messages[endIdx].stepIndex;
        for (final t in turns) {
          if (usedTurnIds.contains(t.turnId)) continue;
          final afterPrev = prevUserStep == null || t.firstStepIndex > prevUserStep;
          final beforeNext = nextUserStep == null
              ? t.firstStepIndex <= lastAiStep
              : t.lastStepIndex < nextUserStep;
          if (afterPrev && beforeNext && t.lastStepIndex >= firstAiStep) {
            matched = t;
            break;
          }
        }
      }

      if (matched != null && matched.totalFiles > 0 && matched.files.isNotEmpty) {
        usedTurnIds.add(matched.turnId);
        result[targetMsgIdx] = matched;
      }
      i++;
    }
    return result;
  }

  Widget _buildCachedSessionBanner(
    HubState hubState,
    HubController hubNotifier,
    bool isDark,
    double contentMaxWidth,
  ) {
    final nodeOnline = hubState.currentNode?.isOnline ?? false;
    final syncing = hubState.isInitializing ||
        hubState.isConnecting ||
        hubState.isConnected ||
        nodeOnline;
    final updatedAt = hubState.activeCacheUpdatedAt;
    final timeStr = updatedAt != null
        ? ' · ${updatedAt.hour.toString().padLeft(2, '0')}:${updatedAt.minute.toString().padLeft(2, '0')}'
        : '';
    final bgColor = syncing
        ? (isDark ? const Color(0xFF1A1A1F) : const Color(0xFFF4F4F6))
        : (isDark ? const Color(0xFF282114) : const Color(0xFFFFFBEB));
    final borderColor = syncing
        ? (context.surfaces.hairline)
        : (isDark ? const Color(0xFF5C461B) : const Color(0xFFFDE68A));
    final textColor = syncing
        ? (context.surfaces.textSecondary)
        : AppColors.statusAmber(isDark);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(bottom: BorderSide(color: borderColor, width: 0.7)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: contentMaxWidth),
          child: Row(
            children: [
              if (syncing)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: textColor,
                  ),
                )
              else
                Icon(Icons.cloud_off_rounded, size: 14, color: textColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  syncing
                      ? context.l10n.hubCacheSyncingBanner(timeStr)
                      : context.l10n.hubCacheOfflineBanner(timeStr),
                  style: TextStyle(fontSize: 11.5, color: textColor, fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!syncing && hubState.selectedNodeId.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => unawaited(hubNotifier.switchNode(hubState.selectedNodeId)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    child: Text(
                      context.l10n.hubReconnectBtn,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return context.l10n.hubUnknownSize;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _showAndroidDownloadCompleteSheet(DownloadedLocalFile file) async {
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      constraints: ResponsiveLayout.compactSheetConstraints(context),
      backgroundColor: context.surfaces.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.download_done_rounded,
                    color: AppColors.statusGreen(isDark),
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      file.filename,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.hubDownloadedCacheToast(_formatBytes(file.sizeBytes)),
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: Text(context.l10n.hubForwardShare),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final ok = await AndroidNativeBridge.shareLocalFile(
                          file.path,
                          mimeType: file.mimeType,
                          title: context.l10n.hubShareTitle(file.filename),
                        );
                        if (!ok && mounted) {
                          _showSnack(context.l10n.hubShareFailed, isError: true);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: Text(context.l10n.hubOpenDirect),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final ok = await AndroidNativeBridge.openLocalFile(
                          file.path,
                          mimeType: file.mimeType,
                        );
                        if (!ok && mounted) {
                          _showSnack(context.l10n.hubNoAppForFile, isError: true);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> _downloadWithAndroidSheet(
    String pathOrUri, {
    String? rootId,
    String? filename,
    bool autoOpen = false,
  }) async {
    final res = await runWithDownloadProgressDialog(
      context: context,
      autoOpen: autoOpen,
      formatBytes: _formatBytes,
      task: (onProgress, cancelToken) {
        return ref.read(hubControllerProvider.notifier).downloadFileToLocal(
              pathOrUri,
              rootId: rootId,
              filename: filename,
              onProgress: onProgress,
              cancelToken: cancelToken,
            );
      },
    );

    if (res.cancelled) {
      return null;
    }
    if (res.error != null || res.file == null) {
      return res.error ?? (mounted ? context.l10n.hubDownloadFailed : '下载失败');
    }
    final file = res.file!;
    if (autoOpen) {
      final opened = await AndroidNativeBridge.openLocalFile(
        file.path,
        mimeType: file.mimeType,
      );
      if (!opened && mounted) {
        await _showAndroidDownloadCompleteSheet(file);
      }
    } else if (mounted) {
      await _showAndroidDownloadCompleteSheet(file);
    }
    return null;
  }

  Future<String?> _downloadFileResult(String pathOrUri, {String? rootId, String? filename}) async {
    if (AndroidNativeBridge.isAndroidNative) {
      final res = await ref.read(hubControllerProvider.notifier).enqueueAndroidSystemDownload(
            pathOrUri,
            rootId: rootId,
            filename: filename,
          );
      return res.error;
    }
    return ref
        .read(hubControllerProvider.notifier)
        .downloadFile(pathOrUri, rootId: rootId, filename: filename);
  }

  Future<void> _downloadFile(String pathOrUri, {String? rootId, String? filename}) async {
    final err = await _downloadFileResult(pathOrUri, rootId: rootId, filename: filename);
    if (!mounted) return;
    if (err != null) {
      _showSnack(err, isError: true);
    } else if (AndroidNativeBridge.isAndroidNative) {
      _showSnack(context.l10n.hubSystemDownloaderToast);
    } else {
      _showSnack(context.l10n.hubSecureDownloadToast);
    }
  }

  Future<String?> _openMediaExternalResult(String rawPath, {String? rootId}) async {
    if (AndroidNativeBridge.isAndroidNative) {
      if (FileUtils.isMediaStreamFile(rawPath)) {
        final signed = await ref
            .read(hubControllerProvider.notifier)
            .createSignedMediaUrl(rawPath, rootId: rootId);
        if (signed.url != null) {
          final mime = AndroidNativeBridge.inferMimeType(signed.filename ?? rawPath);
          final opened = await AndroidNativeBridge.openRemoteMedia(
            signed.url!,
            mimeType: mime,
          );
          if (opened) {
            return null;
          }
        }
      }
      return _downloadWithAndroidSheet(
        rawPath,
        rootId: rootId,
        autoOpen: true,
      );
    }
    return ref.read(hubControllerProvider.notifier).openMediaExternal(rawPath, rootId: rootId);
  }

  Future<void> _openMediaExternal(String rawPath, {String? rootId}) async {
    final err = await _openMediaExternalResult(rawPath, rootId: rootId);
    if (err != null) {
      _showSnack(err, isError: true);
    }
  }

  void _insertText(String text) {
    final val = _inputController.value;
    final sel = val.selection;
    final oldText = val.text;
    if (!sel.isValid || sel.start < 0 || sel.end > oldText.length) {
      final nextText = '$oldText$text';
      _inputController.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
      );
      return;
    }
    final nextText = oldText.replaceRange(sel.start, sel.end, text);
    _inputController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: sel.start + text.length),
    );
  }

  HostNode? _pickWinCliTargetNode(HubState hubState) {
    final onlineWritable = hubState.nodes.where((n) => n.isOnline && n.canWrite).toList();
    if (onlineWritable.isEmpty) return null;
    for (final n in onlineWritable) {
      if (n.id == hubState.selectedNodeId) return n;
    }
    for (final n in onlineWritable) {
      final lowId = n.id.toLowerCase();
      final lowName = n.name.toLowerCase();
      if (n.engine.toLowerCase() == 'ide' ||
          lowId.contains('win') ||
          lowName.contains('win')) {
        return n;
      }
    }
    return onlineWritable.first;
  }
}
