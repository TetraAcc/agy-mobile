part of 'home_screen.dart';

extension _HomeScreenWorkspaceExt on _HomeScreenState {
  String _btwKey(HubState hubState) => '${hubState.selectedNodeId}:${hubState.activeSessionId}';

  void _openBtwPanel(HubState hubState, bool isDark) {
    unawaited(_loadBtwBranchesForSession(hubState));
    if (mounted && ResponsiveLayout.useSideWorkspacePanel(context)) {
      _updateState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 3;
        _collapseSidebarIfTightForRightPanel();
      });
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surfaces.canvasBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => Consumer(
        builder: (_, sheetRef, __) {
          final liveState = sheetRef.watch(hubControllerProvider);
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
                  child: Row(
                    children: [
                      Text(
                        context.l10n.btwTitle,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _buildSideBtwPane(liveState, isDark)),
              ],
            ),
          );
        },
      ),
    );
  }

  void _stopBtwPoll(String key) {
    _btwPollTimersByKey.remove(key)?.cancel();
    _btwPollInFlightKeys.remove(key);
  }

  Future<void> _loadBtwBranchesForSession(
    HubState hubState, {
    bool autoSelectLatest = true,
  }) async {
    final nodeId = hubState.selectedNodeId;
    final sid = hubState.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty || sid == '_none') return;
    final key = _btwKey(hubState);
    try {
      final res = await ref.read(apiClientProvider).getBtwBranches(nodeId, sid);
      if (!mounted) return;
      final items = res.branches
          .map(
            (b) => BtwBranchItem(
              branchId: b.branchId,
              title: b.title,
              updatedAt: b.updatedAt,
              stepCount: b.stepCount,
              isRunning: b.isRunning,
            ),
          )
          .toList();
      _updateState(() {
        _btwSupportsNativeByKey[key] = res.supportsNativeBranches;
        _btwBranchesByKey[key] = items;
      });
      if (res.supportsNativeBranches &&
          autoSelectLatest &&
          (_btwActiveBranchByKey[key] == null || _btwActiveBranchByKey[key]!.isEmpty) &&
          items.isNotEmpty) {
        await _selectBtwBranch(nodeId, sid, key, items.first.branchId);
      }
    } catch (_) {}
  }

  Future<void> _selectBtwBranch(
    String nodeId,
    String sid,
    String key,
    String branchId,
  ) async {
    _stopBtwPoll(key);
    _updateState(() {
      _btwActiveBranchByKey[key] = branchId;
    });
    try {
      final res = await ref.read(apiClientProvider).getBtwBranchMessages(nodeId, sid, branchId);
      if (!mounted || _btwActiveBranchByKey[key] != branchId) return;
      final mapped = res.messages
          .map(
            (m) => BtwMessageItem(
              role: m.role,
              content: m.content,
              thinking: m.thinking,
              isStreaming: res.isRunning && m.role != 'user',
            ),
          )
          .toList();
      _updateState(() {
        _btwHistoryByKey[key] = mapped;
        if (res.isRunning) {
          _btwBusyKeys.add(key);
        } else {
          _btwBusyKeys.remove(key);
        }
      });
      if (res.isRunning) {
        _startBtwPoll(key, nodeId, sid, branchId);
      }
    } catch (_) {}
  }

  void _startBtwPoll(
    String key,
    String nodeId,
    String sid,
    String branchId, {
    int minExpectedMessages = 0,
  }) {
    _stopBtwPoll(key);
    final pollStartedAt = DateTime.now();
    var consecutiveFailures = 0;

    void scheduleNext(Duration delay) {
      if (!mounted || _btwActiveBranchByKey[key] != branchId) {
        _stopBtwPoll(key);
        return;
      }
      _btwPollTimersByKey[key] = Timer(delay, () async {
        if (!mounted || _btwActiveBranchByKey[key] != branchId) {
          _stopBtwPoll(key);
          return;
        }
        if (_btwPollInFlightKeys.contains(key)) {
          scheduleNext(const Duration(milliseconds: 1200));
          return;
        }
        _btwPollInFlightKeys.add(key);
        var shouldContinue = true;
        var nextDelay = const Duration(milliseconds: 1200);
        try {
          final res = await ref.read(apiClientProvider).getBtwBranchMessages(nodeId, sid, branchId);
          if (!mounted || _btwActiveBranchByKey[key] != branchId) {
            _stopBtwPoll(key);
            return;
          }
          consecutiveFailures = 0;
          final mapped = res.messages
              .map(
                (m) => BtwMessageItem(
                  role: m.role,
                  content: m.content,
                  thinking: m.thinking,
                  isStreaming: res.isRunning && m.role != 'user',
                ),
              )
              .toList();
          final hasExpectedReply = mapped.length >= minExpectedMessages &&
              mapped.isNotEmpty &&
              mapped.last.role == 'assistant' &&
              mapped.last.content.trim().isNotEmpty;
          final withinGrace = DateTime.now().difference(pollStartedAt) < const Duration(seconds: 6);
          final shouldStop = !res.isRunning && (hasExpectedReply || !withinGrace);

          _updateState(() {
            if (mapped.isNotEmpty) {
              _btwHistoryByKey[key] = mapped;
            }
            if (shouldStop) {
              _btwBusyKeys.remove(key);
            }
          });
          if (shouldStop) {
            shouldContinue = false;
            _stopBtwPoll(key);
            unawaited(_loadBtwBranchesForSession(ref.read(hubControllerProvider), autoSelectLatest: false));
          }
        } on ApiException catch (e) {
          if (e.statusCode == 401 || e.statusCode == 403 || e.statusCode == 404) {
            shouldContinue = false;
            _stopBtwPoll(key);
            if (mounted) {
              _updateState(() => _btwBusyKeys.remove(key));
            }
          } else {
            consecutiveFailures += 1;
            if (consecutiveFailures >= 8 ||
                DateTime.now().difference(pollStartedAt) > const Duration(minutes: 5)) {
              shouldContinue = false;
              _stopBtwPoll(key);
              if (mounted) {
                _updateState(() => _btwBusyKeys.remove(key));
              }
            } else {
              final backoffMs = (1200 * (1 << consecutiveFailures.clamp(0, 3))).clamp(1200, 9600);
              nextDelay = Duration(milliseconds: backoffMs);
            }
          }
        } catch (_) {
          consecutiveFailures += 1;
          if (consecutiveFailures >= 8 ||
              DateTime.now().difference(pollStartedAt) > const Duration(minutes: 5)) {
            shouldContinue = false;
            _stopBtwPoll(key);
            if (mounted) {
              _updateState(() => _btwBusyKeys.remove(key));
            }
          } else {
            final backoffMs = (1200 * (1 << consecutiveFailures.clamp(0, 3))).clamp(1200, 9600);
            nextDelay = Duration(milliseconds: backoffMs);
          }
        } finally {
          _btwPollInFlightKeys.remove(key);
        }
        if (shouldContinue && mounted && _btwActiveBranchByKey[key] == branchId) {
          scheduleNext(nextDelay);
        }
      });
    }

    scheduleNext(const Duration(milliseconds: 1200));
  }

  Future<void> _stopBtwQuestion() async {
    final hubState = ref.read(hubControllerProvider);
    final nodeId = hubState.selectedNodeId;
    final sid = hubState.activeSessionId;
    final key = _btwKey(hubState);
    _btwReqSeqByKey[key] = (_btwReqSeqByKey[key] ?? 0) + 1;
    _stopBtwPoll(key);
    final activeBranch = _btwActiveBranchByKey[key];

    _updateState(() {
      _btwBusyKeys.remove(key);
    });

    if (nodeId.isNotEmpty &&
        sid.isNotEmpty &&
        sid != '_none' &&
        activeBranch != null &&
        activeBranch.isNotEmpty) {
      try {
        await ref.read(apiClientProvider).stopBtwBranch(nodeId, sid, activeBranch);
        if (mounted) {
          await _selectBtwBranch(nodeId, sid, key, activeBranch);
        }
      } catch (_) {}
    } else {
      _updateState(() {
        final cur = List<BtwMessageItem>.from(_btwHistoryByKey[key] ?? const []);
        cur.add(BtwMessageItem(role: 'assistant', content: context.l10n.hubBtwStoppedMsg));
        _btwHistoryByKey[key] = cur;
      });
    }
  }

  Future<void> _deleteBtwBranch(String branchId) async {
    final hubState = ref.read(hubControllerProvider);
    final nodeId = hubState.selectedNodeId;
    final sid = hubState.activeSessionId;
    final key = _btwKey(hubState);
    if (nodeId.isEmpty || sid.isEmpty || branchId.isEmpty) return;
    _stopBtwPoll(key);
    try {
      await ref.read(apiClientProvider).deleteBtwBranch(nodeId, sid, branchId);
      if (!mounted) return;
      _updateState(() {
        if (_btwActiveBranchByKey[key] == branchId) {
          _btwActiveBranchByKey[key] = null;
          _btwHistoryByKey.remove(key);
        }
        _btwBranchesByKey[key] =
            (_btwBranchesByKey[key] ?? const []).where((b) => b.branchId != branchId).toList();
      });
    } catch (_) {}
  }

  Future<void> _submitBtwQuestion(String rawQuestion) async {
    final question = rawQuestion.trim();
    if (question.isEmpty) return;
    final hubState = ref.read(hubControllerProvider);
    final nodeId = hubState.selectedNodeId;
    if (nodeId.isEmpty) {
      _showSnack(context.l10n.hubSelectNodeFirst, isError: true);
      return;
    }
    if (!hubState.canWrite) {
      _showSnack(context.l10n.chatInputReadOnlyHint, isError: true);
      return;
    }
    final key = _btwKey(hubState);
    if (_btwBusyKeys.contains(key)) return;

    final reqSeq = (_btwReqSeqByKey[key] ?? 0) + 1;
    _btwReqSeqByKey[key] = reqSeq;
    final activeBranch = _btwActiveBranchByKey[key];
    final prevList = List<BtwMessageItem>.from(_btwHistoryByKey[key] ?? const []);
    final historyForApi = prevList
        .where((e) => !e.isError)
        .map((e) => (role: e.role, content: e.content))
        .toList();

    _updateState(() {
      _btwHistoryByKey[key] = [
        ...prevList,
        BtwMessageItem(role: 'user', content: question),
      ];
      _btwBusyKeys.add(key);
    });

    final useAsyncNative = hubState.activeSessionId.isNotEmpty &&
        hubState.activeSessionId != '_none' &&
        (_btwSupportsNativeByKey[key] ?? true);

    try {
      final res = await ref.read(apiClientProvider).askBtw(
            nodeId,
            hubState.activeSessionId,
            question: question,
            model: hubState.effectiveSessionModel,
            history: (activeBranch != null && activeBranch.isNotEmpty) ? const [] : historyForApi,
            branchId: activeBranch,
            asyncMode: useAsyncNative,
          );
      if (!mounted || (_btwReqSeqByKey[key] ?? 0) != reqSeq) return;

      if (res.isNativeBranch && res.branchId.isNotEmpty) {
        _updateState(() {
          _btwSupportsNativeByKey[key] = true;
          _btwActiveBranchByKey[key] = res.branchId;
        });
        unawaited(_loadBtwBranchesForSession(hubState, autoSelectLatest: false));
        if (res.isRunning) {
          _startBtwPoll(
            key,
            nodeId,
            hubState.activeSessionId,
            res.branchId,
            minExpectedMessages: prevList.length + 2,
          );
          return;
        }
        await _selectBtwBranch(nodeId, hubState.activeSessionId, key, res.branchId);
        return;
      }

      _updateState(() {
        if (hubState.activeSessionId.isNotEmpty && hubState.activeSessionId != '_none') {
          _btwSupportsNativeByKey[key] = false;
        }
        final cur = List<BtwMessageItem>.from(_btwHistoryByKey[key] ?? const []);
        cur.add(
          BtwMessageItem(
            role: 'assistant',
            content: res.ok
                ? res.answer
                : (res.message.isNotEmpty ? res.message : context.l10n.hubBtwEmptyResponse),
            model: res.model,
            isError: !res.ok,
          ),
        );
        _btwHistoryByKey[key] = cur;
        _btwBusyKeys.remove(key);
      });
    } catch (e) {
      if (!mounted || (_btwReqSeqByKey[key] ?? 0) != reqSeq) return;
      _updateState(() {
        final cur = List<BtwMessageItem>.from(_btwHistoryByKey[key] ?? const []);
        cur.add(
          BtwMessageItem(
            role: 'assistant',
            content: context.l10n.hubBtwFailed('$e'),
            isError: true,
          ),
        );
        _btwHistoryByKey[key] = cur;
        _btwBusyKeys.remove(key);
      });
    }
  }

  Widget _buildSideBtwPane(HubState hubState, bool isDark) {
    final key = _btwKey(hubState);
    final items = _btwHistoryByKey[key] ?? const <BtwMessageItem>[];
    final isBusy = _btwBusyKeys.contains(key);
    final supportsNative = _btwSupportsNativeByKey[key] ?? false;
    final branches = _btwBranchesByKey[key] ?? const <BtwBranchItem>[];
    final activeBranchId = _btwActiveBranchByKey[key];
    return BtwPanel(
      isDark: isDark,
      canWrite: hubState.canWrite && hubState.selectedNodeId.isNotEmpty,
      isBusy: isBusy,
      items: items,
      supportsNativeBranches: supportsNative,
      branches: branches,
      activeBranchId: activeBranchId,
      onNewBranch: () {
        _stopBtwPoll(key);
        _updateState(() {
          _btwActiveBranchByKey[key] = null;
          _btwHistoryByKey.remove(key);
          _btwBusyKeys.remove(key);
        });
      },
      onSelectBranch: (bid) {
        if (hubState.selectedNodeId.isEmpty || hubState.activeSessionId.isEmpty) return;
        unawaited(_selectBtwBranch(hubState.selectedNodeId, hubState.activeSessionId, key, bid));
      },
      onDeleteBranch: (bid) => unawaited(_deleteBtwBranch(bid)),
      onStop: () => unawaited(_stopBtwQuestion()),
      onAddQuote: _addDraftQuote,
      onSendQuestion: _submitBtwQuestion,
      onClear: () {
        _updateState(() {
          _btwHistoryByKey.remove(key);
        });
      },
      onCopyToMainInput: (answer) {
        final cur = _inputController.text.trim();
        _inputController.text = cur.isEmpty ? answer : '$cur\n$answer';
        _inputController.selection = TextSelection.collapsed(
          offset: _inputController.text.length,
        );
      },
    );
  }

  Widget _buildRightWorkspacePanel({
    required HubState hubState,
    required HubController hubNotifier,
    required bool isDark,
    required bool canUseTerminal,
  }) {
    final effectiveTab = (!canUseTerminal && _rightPanelTab == 2) ? 0 : _rightPanelTab.clamp(0, 3);
    final stackIndex = switch (effectiveTab) {
      0 => 0,
      1 => 1,
      2 => canUseTerminal ? 2 : 0,
      3 => canUseTerminal ? 3 : 2,
      _ => 0,
    };
    final primary = Theme.of(context).colorScheme.primary;
    final commentCount = _commentsForSession(hubState.activeSessionId).length;
    final hasPendingDiffs = hubState.sessionChanges.totalFiles > 0 || commentCount > 0;
    final topInset = MediaQuery.paddingOf(context).top;

    Widget buildTabChip({
      required int tabIndex,
      required IconData icon,
      required String label,
      bool showLabel = true,
      bool showStatusDot = false,
      bool statusLive = false,
      Color? customDotColor,
      int badgeCount = 0,
      String? tooltip,
    }) {
      final active = effectiveTab == tabIndex;
      return Tooltip(
        message: tooltip ?? label,
        child: InkWell(
          key: ValueKey('workspace_tab_$tabIndex'),
          onTap: () {
            _updateState(() {
              _rightPanelTab = tabIndex;
              if (tabIndex == 1) {
                _sideReviewMounted = true;
              } else if (tabIndex == 2 && canUseTerminal) {
                if (!_terminalMounted) {
                  _terminalNodeId = hubState.selectedNodeId;
                  _terminalNodeName = hubState.currentNode?.name ?? hubState.selectedNodeId;
                }
                _terminalMounted = true;
              }
            });
            if (tabIndex == 3) {
              unawaited(_loadBtwBranchesForSession(hubState));
            }
          },
          borderRadius: BorderRadius.circular(6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 28,
            padding: EdgeInsets.symmetric(horizontal: showLabel ? 9 : 7),
            decoration: BoxDecoration(
              color: active
                  ? context.surfaces.activeBg
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: active
                      ? (context.surfaces.textPrimary)
                      : (context.surfaces.textSecondary),
                ),
                if (showLabel) ...[
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active
                          ? (context.surfaces.textPrimary)
                          : (context.surfaces.textSecondary),
                    ),
                  ),
                ],
                if (badgeCount > 0) ...[
                  const SizedBox(width: 4),
                  Text(
                    '$badgeCount',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ] else if (showStatusDot) ...[
                  const SizedBox(width: 4),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: customDotColor ??
                          (statusLive ? AppColors.statusGreen(isDark) : AppColors.statusAmber(isDark)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final tokens = context.surfaces;
    final isInsetDesktop = ResponsiveLayout.usePermanentSidebar(context) && tokens.useInsetCanvas;
    final hasGlobalTopbar = ResponsiveLayout.usePermanentSidebar(context) && !widget.isSecondaryPane;
    final sheetRadius = isInsetDesktop ? tokens.canvasRadius : 0.0;
    final effectiveTopInset = (isInsetDesktop || hasGlobalTopbar) ? 0.0 : topInset;

    return AnimatedContainer(
      duration: MotionTokens.medium,
      curve: MotionTokens.curveStandard,
      margin: isInsetDesktop
          ? EdgeInsets.fromLTRB(
              0,
              hasGlobalTopbar ? 2.0 : tokens.shellPadding,
              tokens.shellPadding,
              tokens.shellPadding,
            )
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: tokens.canvasBg,
        borderRadius: BorderRadius.circular(sheetRadius),
        border: isInsetDesktop
            ? Border.all(color: tokens.hairline, width: 1.0)
            : Border(left: BorderSide(color: tokens.hairline, width: 0.8)),
        boxShadow: isInsetDesktop ? tokens.canvasShadows : const [],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(sheetRadius),
        child: Column(
        children: [
          Container(
            key: const ValueKey('right_workspace_header'),
            height: ResponsiveLayout.desktopHeaderHeight + effectiveTopInset,
            padding: EdgeInsets.fromLTRB(12, effectiveTopInset, 10, 0),
            decoration: BoxDecoration(
              color: tokens.canvasBg,
              border: Border(bottom: BorderSide(color: tokens.hairline, width: 0.8)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onPanStart: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane && !hasGlobalTopbar
                        ? (_) => DesktopWindowService.instance.startWindowDrag()
                        : null,
                    onDoubleTap: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane && !hasGlobalTopbar
                        ? () => DesktopWindowService.instance.toggleMaximizeWindow()
                        : null,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: LayoutBuilder(
                        builder: (_, tabConstraints) {
                          final w = tabConstraints.maxWidth;
                          final showAllLabels = w >= 310;
                          final showActiveLabelOnly = w >= 195 && !showAllLabels;
                          bool labelVisible(int idx) =>
                              showAllLabels || (showActiveLabelOnly && effectiveTab == idx);
                          final targetTermNodeName =
                              (_terminalMounted && _terminalNodeName.isNotEmpty)
                                  ? _terminalNodeName
                                  : (hubState.currentNode?.name.trim().isNotEmpty == true
                                      ? hubState.currentNode!.name.trim()
                                      : hubState.selectedNodeId);
                          final terminalTabTooltip = targetTermNodeName.isNotEmpty
                              ? '${context.l10n.workspaceTabTerminal} · $targetTermNodeName'
                              : context.l10n.workspaceTabTerminal;
                          final showTermNodeInline =
                              targetTermNodeName.isNotEmpty &&
                              (w >= 430 || (effectiveTab == 2 && w >= 260 && !showAllLabels));
                          final shortTermNode = targetTermNodeName.length > 12
                              ? '${targetTermNodeName.substring(0, 11)}…'
                              : targetTermNodeName;
                          final terminalTabLabel = showTermNodeInline
                              ? '${context.l10n.workspaceTabTerminal} ($shortTermNode)'
                              : context.l10n.workspaceTabTerminal;
                          return SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const ClampingScrollPhysics(),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: tokens.shellBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: tokens.hairline, width: 0.8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  buildTabChip(
                                    tabIndex: 0,
                                    icon: Icons.description_outlined,
                                    label: context.l10n.workspaceTabFiles,
                                    showLabel: labelVisible(0),
                                  ),
                                  const SizedBox(width: 2),
                                  buildTabChip(
                                    tabIndex: 1,
                                    icon: Icons.rate_review_outlined,
                                    label: context.l10n.workspaceTabReview,
                                    showLabel: labelVisible(1),
                                    badgeCount: commentCount > 0 ? commentCount : 0,
                                    showStatusDot: commentCount == 0 && hasPendingDiffs,
                                    customDotColor: primary,
                                  ),
                                  if (canUseTerminal) ...[
                                    const SizedBox(width: 2),
                                    buildTabChip(
                                      tabIndex: 2,
                                      icon: Icons.terminal_rounded,
                                      label: terminalTabLabel,
                                      tooltip: terminalTabTooltip,
                                      showLabel: labelVisible(2),
                                      showStatusDot: _terminalMounted,
                                      statusLive: _terminalLive,
                                    ),
                                  ],
                                  const SizedBox(width: 2),
                                  buildTabChip(
                                    tabIndex: 3,
                                    icon: Icons.bolt_rounded,
                                    label: context.l10n.workspaceTabBtw,
                                    showLabel: labelVisible(3),
                                    showStatusDot: _btwBusyKeys.contains(_btwKey(hubState)),
                                    statusLive: true,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                if (_terminalMounted && canUseTerminal)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    tooltip: context.l10n.hubTermReleaseTip,
                    icon: Icon(
                      Icons.power_settings_new_rounded,
                      size: 17,
                      color: AppColors.statusRed(isDark),
                    ),
                    onPressed: () {
                      _updateState(() {
                        _terminalMounted = false;
                        _terminalLive = false;
                        _terminalNodeId = '';
                        _terminalNodeName = '';
                        if (_rightPanelTab == 2 || (_sidePreviewFile == null && !_sideReviewMounted)) {
                          _rightPanelOpen = false;
                        }
                      });
                    },
                  ),
                if (hasGlobalTopbar)
                  IconButton(
                    key: const ValueKey('right_panel_close_btn'),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    padding: EdgeInsets.zero,
                    tooltip: _terminalMounted && _terminalLive
                        ? context.l10n.hubCollapseRightKeepTermTip
                        : context.l10n.workspaceToggleCollapse,
                    icon: Icon(
                      _terminalMounted
                          ? Icons.keyboard_double_arrow_right_rounded
                          : Icons.close_rounded,
                      size: _terminalMounted ? 18 : 16,
                      color: tokens.textSecondary,
                    ),
                    onPressed: () {
                      _updateState(() {
                        _rightPanelOpen = false;
                      });
                    },
                  )
                else if (DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane) ...[
                  ..._buildDesktopWindowControlWidgets(
                    hubState: hubState,
                    isDark: isDark,
                    primary: primary,
                    textSecondary:
                        context.surfaces.textSecondary,
                    includeLeadingDivider: false,
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: stackIndex,
              children: [
                _buildSideFilePreviewPane(hubState, hubNotifier, isDark),
                _buildSideReviewPane(hubState, hubNotifier),
                if (canUseTerminal)
                  _buildSideTerminalPane(hubState, hubNotifier),
                _buildSideBtwPane(hubState, isDark),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildSideReviewPane(HubState hubState, HubController hubNotifier) {
    if (!_sideReviewMounted) {
      return const SizedBox.shrink();
    }
    final sid = hubState.activeSessionId;
    return ChangeReviewSheet(
      key: ValueKey('side-review-${hubState.selectedNodeId}:$sid:$_sideReviewReqId'),
      isEmbedded: true,
      initialSessionChanges: _sideReviewParams.initialSessionChangesOverride ??
          (_sideReviewParams.initialScope == 'latest_turn' ? hubState.sessionChanges : null),
      initialFilePath: _sideReviewParams.initialFilePath,
      initialStepIndex: _sideReviewParams.initialStepIndex,
      initialTurnId: _sideReviewParams.initialTurnId,
      initialTabIndex: _sideReviewParams.initialTabIndex,
      initialScope: _sideReviewParams.initialScope,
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
      onLoadGitDiff: (rid, sub, scope) =>
          hubNotifier.fetchGitDiff(rootId: rid, subPath: sub, scope: scope),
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

  Future<void> _openNewProjectDialog() async {
    final hubState = ref.read(hubControllerProvider);
    final hubNotifier = ref.read(hubControllerProvider.notifier);
    if (hubState.selectedNodeId.isEmpty) {
      _showSnack(context.l10n.wsExplorerConnectFirst, isError: true);
      return;
    }
    if (!hubState.canWrite) {
      _showSnack(context.l10n.hubOpenWorkspaceReadOnly, isError: true);
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = await OpenWorkspaceDialog.show(
      context,
      isDark: isDark,
      nodeName: hubState.currentNode?.name ?? hubState.selectedNodeId,
      onBrowse: (path, {bool showHidden = false}) =>
          hubNotifier.browseWorkspaces(path: path, showHidden: showHidden),
      onOpenWorkspace: (path, {String createName = ''}) =>
          hubNotifier.openOrCreateWorkspace(path: path, createName: createName),
    );
    if (!mounted || result == null) return;
    if (_showAutomationsView) {
      _updateState(() => _showAutomationsView = false);
    }
    _rotateNewChatGreeting();
    hubNotifier.startNewSessionDraft(
      projectName: result.name,
      workspacePath: result.path,
      rootId: result.rootId,
    );
    if (ResponsiveLayout.useSideWorkspacePanel(context)) {
      _updateState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 0;
        _sidePreviewFile = null;
        _sidePreviewError = null;
        _loadingSidePreview = false;
        _collapseSidebarIfTightForRightPanel();
      });
    }
    _showSnack(
      result.created ? context.l10n.hubProjectCreatedToast(result.name) : context.l10n.hubProjectOpenedToast(result.name),
    );
  }

  Widget _buildSideFilePreviewPane(
    HubState hubState,
    HubController hubNotifier,
    bool isDark,
  ) {
    Widget? previewWidget;
    if (_sidePreviewFile != null) {
      final preview = _sidePreviewFile!;
      final data = preview.data;
      final viewer = FileViewerSheet(
        key: ValueKey(
          'side-file-${data.rootId}:${data.path}:${preview.isOfficePreview}:${preview.pdfEmbedUrl}:${preview.startLine}:${preview.endLine}',
        ),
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
        canWrite: preview.canWrite,
        isEmbedded: true,
        isOfficePreview: preview.isOfficePreview,
        pdfEmbedUrl: preview.pdfEmbedUrl,
        highlightStartLine: preview.startLine,
        highlightEndLine: preview.endLine,
        onOpenExternal: preview.onOpenExternal,
        onDownload: () => _downloadFile(data.path, rootId: data.rootId, filename: data.name),
        onRevealInExplorer: (DesktopWindowService.isWindowsDesktop &&
                DesktopWindowService.instance.localAgentNodeId != null &&
                DesktopWindowService.instance.localAgentNodeId == hubState.selectedNodeId &&
                FileViewerSheet.isWindowsAbsolutePath(data.path))
            ? () => DesktopWindowService.instance.revealInExplorer(data.path)
            : null,
        onSaveVersioned: (preview.isOfficePreview ||
                (preview.pdfEmbedUrl != null && preview.pdfEmbedUrl!.isNotEmpty))
            ? null
            : (newContent, expectedMtime, expectedSha256) async {
                final result = await hubNotifier.saveFileContent(
                  data.rootId,
                  data.path,
                  newContent,
                  expectedMtime: expectedMtime,
                  expectedSha256: expectedSha256,
                  newline: data.newline,
                  bom: data.bom,
                );
                if (mounted) {
                  _updateState(() {
                    _sidePreviewFile = (
                      data: FileContentData(
                        rootId: data.rootId,
                        path: data.path,
                        name: data.name,
                        content: newContent,
                        totalLines: result.totalLines,
                        truncated: false,
                        size: result.size,
                        mtime: result.mtime,
                        editable: data.editable,
                        readonlyReason: data.readonlyReason,
                        encoding: data.encoding,
                        newline: data.newline,
                        bom: data.bom,
                        sha256: result.sha256,
                      ),
                      canWrite: preview.canWrite,
                      isOfficePreview: preview.isOfficePreview,
                      pdfEmbedUrl: preview.pdfEmbedUrl,
                      onOpenExternal: preview.onOpenExternal,
                      startLine: preview.startLine,
                      endLine: preview.endLine,
                    );
                  });
                }
                return result;
              },
        onInsertReference: _insertText,
        onAddQuote: _addDraftQuote,
      );
      if (_loadingSidePreview || _sidePreviewError != null) {
        previewWidget = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_loadingSidePreview)
              const LinearProgressIndicator(minHeight: 2),
            if (_sidePreviewError != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                color: Colors.orangeAccent.withValues(alpha: 0.14),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 15, color: Colors.orangeAccent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _sidePreviewError!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => _updateState(() => _sidePreviewError = null),
                      child: const Icon(Icons.close_rounded, size: 15),
                    ),
                  ],
                ),
              ),
            Expanded(child: viewer),
          ],
        );
      } else {
        previewWidget = viewer;
      }
    } else if (_loadingSidePreview) {
      previewWidget = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(height: 10),
            Text(context.l10n.hubReadingFile, style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
          ],
        ),
      );
    } else if (_sidePreviewError != null) {
      previewWidget = Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 32, color: Colors.orangeAccent),
              const SizedBox(height: 8),
              Text(
                _sidePreviewError!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final modifiedPaths = hubState.sessionChanges.files.map((f) => f.filePath).toSet();
    final preferredRoot = hubState.activeRootId.isNotEmpty
        ? hubState.activeRootId
        : (hubState.cachedRoots.isNotEmpty ? hubState.cachedRoots.first.id : '');

    return WorkspaceExplorerPane(
      nodeId: hubState.selectedNodeId,
      roots: hubState.cachedRoots,
      preferredRootId: preferredRoot,
      isDark: isDark,
      canWrite: hubState.canWrite,
      modifiedFilePaths: modifiedPaths,
      activePreviewRootId: _sidePreviewFile?.data.rootId,
      activePreviewPath: _sidePreviewFile?.data.path,
      previewWidget: previewWidget,
      onClosePreview: () {
        _updateState(() {
          _sidePreviewFile = null;
          _sidePreviewError = null;
          _loadingSidePreview = false;
        });
      },
      onRefreshRoots: () => hubNotifier.refreshFileRoots(),
      onBrowse: (rootId, subPath) => hubNotifier.browseFiles(rootId, subPath: subPath),
      onOpenFile: (rootId, item) async {
        final path = item.path;
        if (FileUtils.isPdfFile(path)) {
          await _openPdfInlineOrExternal(path, rootId: rootId, filename: item.name);
        } else if (FileUtils.isImageFile(path) || FileUtils.isMediaStreamFile(path)) {
          await _openMediaExternal(path, rootId: rootId);
        } else if (FileUtils.isOfficePreviewableFile(path)) {
          final err = await _openOfficePreview(rootId, path, filename: item.name);
          if (err != null && mounted) _showSnack(err, isError: true);
        } else if (FileUtils.isBinaryFile(path)) {
          await _downloadFile(path, rootId: rootId, filename: item.name);
        } else {
          final err = await _readAndOpenTextFile(rootId, path);
          if (err != null && mounted) _showSnack(err, isError: true);
        }
      },
      onDownloadFile: (rootId, item) async {
        await _downloadFile(item.path, rootId: rootId, filename: item.name);
      },
      onTransferFile: (rootId, item) => _openNodeTransferDialog(rootId, item.path),
      onInsertReference: _insertText,
      onOpenNewProject: hubState.canWrite ? _openNewProjectDialog : null,
    );
  }

  Future<void> _openNodeTransferDialog(String sourceRootId, String sourcePath) async {
    final hubState = ref.read(hubControllerProvider);
    final hubNotifier = ref.read(hubControllerProvider.notifier);
    final targets = hubState.nodes
        .where((n) => n.id != hubState.selectedNodeId && n.isOnline && n.canWrite)
        .toList();
    if (targets.isEmpty) {
      _showSnack(context.l10n.wsTransferNoTarget, isError: true);
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final res = await NodeTransferDialog.show(
      context,
      isDark: isDark,
      sourceNodeName: hubState.currentNode?.name ?? hubState.selectedNodeId,
      sourcePath: sourcePath,
      targetNodes: targets,
      onLoadTargetRoots: (nodeId) => hubNotifier.fetchFileRootsForNode(nodeId),
      onTransfer: ({
        required String targetNodeId,
        required String targetRootId,
        required String targetDir,
        required bool overwrite,
      }) =>
          hubNotifier.transferFileToNode(
        sourceRootId: sourceRootId,
        sourcePath: sourcePath,
        targetNodeId: targetNodeId,
        targetRootId: targetRootId,
        targetDir: targetDir,
        overwrite: overwrite,
      ),
    );
    if (!mounted || res == null) return;
    _showSnack(context.l10n.hubTransferSentToast(res.filename, res.targetNodeId, res.targetPath));
  }

  Widget _buildSideTerminalPane(HubState hubState, HubController hubNotifier) {
    if (!_terminalMounted) {
      return const SizedBox.shrink();
    }
    return _buildPersistentTerminal(
      hubState,
      hubNotifier,
      isActive: _rightPanelOpen && _rightPanelTab == 2,
      withMobileControls: false,
    );
  }

  Widget _buildPersistentTerminal(
    HubState hubState,
    HubController hubNotifier, {
    required bool isActive,
    required bool withMobileControls,
  }) {
    final api = ref.read(apiClientProvider);
    final effectiveNodeId = _terminalNodeId.isNotEmpty ? _terminalNodeId : hubState.selectedNodeId;
    final matchedNode = hubState.nodes.where((n) => n.id == effectiveNodeId).firstOrNull;
    final effectiveNodeName = matchedNode?.name ??
        (_terminalNodeName.isNotEmpty ? _terminalNodeName : effectiveNodeId);
    final chatNodeDiffers = hubState.selectedNodeId.isNotEmpty &&
        effectiveNodeId.isNotEmpty &&
        hubState.selectedNodeId != effectiveNodeId;
    final chatNodeName = hubState.currentNode?.name ?? hubState.selectedNodeId;
    return TerminalPanel(
      key: _terminalPanelKey,
      serverConfig: api.serverConfig,
      tokenStore: api.tokenStore,
      onRefreshAuth: api.refreshSessionLocked,
      nodeId: effectiveNodeId,
      nodeName: effectiveNodeName,
      initialCwd: chatNodeDiffers ? '' : hubNotifier.activeWorkspacePath,
      activeSessionId: hubState.activeSessionId,
      isEmbedded: true,
      isActive: isActive,
      canElevate: widget.user.isAdmin && (matchedNode?.terminalElevatedAvailable ?? false),
      activeChatNodeName: chatNodeDiffers ? chatNodeName : null,
      onSwitchToChatNode: chatNodeDiffers
          ? () {
              _updateState(() {
                _terminalNodeId = hubState.selectedNodeId;
                _terminalNodeName = chatNodeName;
              });
            }
          : null,
      onMinimize: withMobileControls
          ? () {
              _updateState(() => _mobileTerminalOpen = false);
            }
          : null,
      onClose: withMobileControls
          ? () {
              _updateState(() {
                _terminalMounted = false;
                _terminalLive = false;
                _terminalNodeId = '';
                _terminalNodeName = '';
                _mobileTerminalOpen = false;
              });
            }
          : null,
      onConnectionChanged: (alive) {
        if (!mounted || _terminalLive == alive) return;
        _updateState(() => _terminalLive = alive);
      },
    );
  }

  Widget _buildMobileTerminalOverlay(
    HubState hubState,
    HubController hubNotifier,
    bool isDark,
  ) {
    final bgColor = context.surfaces.canvasBg;
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        key: const ValueKey('mobile_terminal_overlay_anim'),
        tween: Tween<double>(begin: 0.0, end: _mobileTerminalOpen ? 1.0 : 0.0),
        duration: const Duration(milliseconds: 210),
        curve: Curves.easeOutCubic,
        builder: (context, progress, sheetChild) {
          final fullyHidden = !_mobileTerminalOpen && progress <= 0.001;
          return Offstage(
            key: const ValueKey('mobile_terminal_offstage'),
            offstage: fullyHidden,
            child: IgnorePointer(
              ignoring: !_mobileTerminalOpen,
              child: Stack(
                children: [
                  Opacity(
                    opacity: progress.clamp(0.0, 1.0),
                    child: GestureDetector(
                      key: const ValueKey('mobile_terminal_scrim'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _updateState(() => _mobileTerminalOpen = false),
                      child: Container(color: Colors.black54),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionalTranslation(
                      translation: Offset(0, (1.0 - progress) * 1.06),
                      child: sheetChild,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080.0),
          child: LayoutBuilder(
            builder: (ctx, box) {
              final maxH = box.maxHeight.isFinite ? box.maxHeight : 600.0;
              final targetH =
                  (maxH * _mobileTerminalHeightFactor).clamp(180.0, maxH * 0.94);
              return Material(
                color: bgColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                clipBehavior: Clip.antiAlias,
                elevation: 16,
                child: AnimatedContainer(
                  duration: _draggingMobileTerminal
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  height: targetH,
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: context.surfaces.hairlineStrong,
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      ResizablePillHandle(
                        key: const ValueKey('mobile_terminal_resize_handle'),
                        axis: Axis.horizontal,
                        isDark: isDark,
                        hitThickness: 24.0,
                        showHairline: false,
                        tooltip: context.l10n.hubResizeTermTip,
                        onDragStateChanged: (v) {
                          if (mounted && _draggingMobileTerminal != v) {
                            _updateState(() => _draggingMobileTerminal = v);
                          }
                        },
                        onDoubleTap: () {
                          _updateState(() {
                            _mobileTerminalHeightFactor =
                                _mobileTerminalHeightFactor > 0.72 ? 0.52 : 0.88;
                          });
                        },
                        onDragUpdate: (details) {
                          if (maxH <= 0) return;
                          _updateState(() {
                            final next = _mobileTerminalHeightFactor -
                                (details.delta.dy / maxH);
                            _mobileTerminalHeightFactor = next.clamp(0.24, 0.94);
                          });
                        },
                        onDragEnd: (details) {
                          final vy = details.primaryVelocity ?? 0.0;
                          if (vy > 380 || _mobileTerminalHeightFactor < 0.30) {
                            HapticFeedback.selectionClick();
                            _updateState(() {
                              _mobileTerminalOpen = false;
                              if (_mobileTerminalHeightFactor < 0.38) {
                                _mobileTerminalHeightFactor = 0.72;
                              }
                            });
                          } else {
                            _updateState(() {
                              _mobileTerminalHeightFactor =
                                  _mobileTerminalHeightFactor.clamp(0.35, 0.93);
                            });
                          }
                        },
                      ),
                      Expanded(
                        child: TickerMode(
                          enabled: _mobileTerminalOpen,
                          child: _buildPersistentTerminal(
                            hubState,
                            hubNotifier,
                            isActive: _mobileTerminalOpen,
                            withMobileControls: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
