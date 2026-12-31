part of 'home_screen.dart';

extension _HomeScreenSearchScrollExt on _HomeScreenState {
  void _ensureMessagesDerivedMemo(List<AgentMessage> messages) {
    if (identical(_memoMessagesRef, messages)) return;
    _memoMessagesRef = messages;
    _memoPlanSteps = PlanStepItem.extractLatestSteps(messages);
    _memoActiveFocus = PlanStepItem.extractLatestFocus(messages);
    _memoTurnDurations = computeTurnDurationsByMsgIdx(messages);
    _memoActiveTurnStartedAt = findActiveTurnStartTime(messages);
    _memoPromptAnchors = extractPromptRailAnchors(messages);
  }

  TurnProcessInfo _getMemoizedTurnProcessInfo(
    List<AgentMessage> messages, {
    bool isActiveSessionRunning = false,
  }) {
    if (_memoTurnProcessInfo != null &&
        identical(_memoProcessMessagesRef, messages) &&
        _memoProcessRunning == isActiveSessionRunning) {
      return _memoTurnProcessInfo!;
    }
    final computed = computeTurnProcessInfo(
      messages,
      isActiveSessionRunning: isActiveSessionRunning,
    );
    _memoProcessMessagesRef = messages;
    _memoProcessRunning = isActiveSessionRunning;
    _memoTurnProcessInfo = computed;
    return computed;
  }

  Map<int, SessionTurnChange> _getMemoizedTurnChanges(
    List<AgentMessage> messages,
    List<SessionTurnChange> turns,
  ) {
    if (identical(_memoChangesMessagesRef, messages) && identical(_memoTurnsRef, turns)) {
      return _memoTurnChangesByMsgIdx;
    }
    final computed = _buildTurnChangesByMessageIndex(messages, turns);
    _memoChangesMessagesRef = messages;
    _memoTurnsRef = turns;
    _memoTurnChangesByMsgIdx = computed;
    return computed;
  }

  ({Set<int> headIndices, Map<int, String> modelByHeadIdx}) _getMemoizedAiTurnHeaders(
    List<AgentMessage> messages,
    TurnProcessInfo turnProcessInfo,
    Map<int, SessionTurnChange> turnChangesByMsgIdx,
  ) {
    if (identical(_memoAiHeaderMessagesRef, messages) &&
        identical(_memoAiHeaderProcessRef, turnProcessInfo) &&
        identical(_memoAiHeaderChangesRef, turnChangesByMsgIdx)) {
      return (
        headIndices: _memoAiTurnHeadIndices,
        modelByHeadIdx: _memoAiTurnModelByHeadIdx,
      );
    }

    final headIndices = <int>{};
    final modelByHeadIdx = <int, String>{};
    int? currentHeadIdx;
    String currentTurnModel = '';

    void flushTurn() {
      final head = currentHeadIdx;
      if (head != null && currentTurnModel.isNotEmpty) {
        modelByHeadIdx[head] = currentTurnModel;
      }
      currentHeadIdx = null;
      currentTurnModel = '';
    }

    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      if (m.isUser) {
        flushTurn();
        continue;
      }
      final isVisible = turnProcessInfo.groupsByLeadIdx.containsKey(i) ||
          (!turnProcessInfo.isProcessStep(i) &&
              (m.content.trim().isNotEmpty ||
                  m.toolCalls.isNotEmpty ||
                  m.thinking.trim().isNotEmpty ||
                  (turnChangesByMsgIdx[i]?.totalFiles ?? 0) > 0 ||
                  m.status == 'WAITING_APPROVAL' ||
                  m.status == 'WAITING_INPUT'));
      final trimmedModel = m.model.trim();
      if (isVisible && currentHeadIdx == null) {
        currentHeadIdx = i;
        headIndices.add(i);
        if (trimmedModel.isNotEmpty) {
          currentTurnModel = trimmedModel;
        }
      } else if (currentTurnModel.isEmpty && trimmedModel.isNotEmpty) {
        currentTurnModel = trimmedModel;
      }
    }
    flushTurn();

    _memoAiHeaderMessagesRef = messages;
    _memoAiHeaderProcessRef = turnProcessInfo;
    _memoAiHeaderChangesRef = turnChangesByMsgIdx;
    _memoAiTurnHeadIndices = headIndices;
    _memoAiTurnModelByHeadIdx = modelByHeadIdx;
    return (
      headIndices: headIndices,
      modelByHeadIdx: modelByHeadIdx,
    );
  }

  Future<void> _ensureNodeSlashSkillsLoaded(String nodeId) async {
    if (nodeId.isEmpty ||
        _nodeSlashSkillsCache.containsKey(nodeId) ||
        _loadingSlashSkillsNodes.contains(nodeId)) {
      return;
    }
    _loadingSlashSkillsNodes.add(nodeId);
    try {
      final ext = await ref.read(apiClientProvider).getNodeExtensions(nodeId);
      if (!mounted) return;
      final options = ext.skills
          .where((sk) => sk.name.trim().isNotEmpty)
          .map(
            (sk) => SlashCommandOption(
              command: '/${sk.name.trim()}',
              title: sk.name.trim(),
              description: sk.description.trim().isNotEmpty ? sk.description.trim() : context.l10n.hubRunSkillDesc(sk.name),
              icon: Icons.auto_awesome_outlined,
              isSkill: true,
              expandedPrompt: '请使用 ${sk.name.trim()} 技能：',
            ),
          )
          .toList();
      _updateState(() {
        _nodeSlashSkillsCache[nodeId] = options;
      });
    } catch (_) {
      // 节点能力查询失败时静默回退为仅展示内置工作流
    } finally {
      _loadingSlashSkillsNodes.remove(nodeId);
    }
  }

  List<ReviewCommentItem> _commentsForSession(String sessionId) {
    if (sessionId.isEmpty || sessionId != _commentSessionId) return const [];
    return _draftComments;
  }

  List<QuoteDraftItem> _quotesForSession(String sessionId) {
    if (sessionId != _quoteSessionId) return const [];
    return _draftQuotes;
  }

  void _addDraftQuote(QuoteDraftItem item) {
    if (!mounted) return;
    final sid = ref.read(hubControllerProvider).activeSessionId;
    _updateState(() {
      if (_quoteSessionId != sid) {
        _quoteSessionId = sid;
        _draftQuotes = [item];
      } else {
        _draftQuotes = [..._draftQuotes, item];
      }
    });
    _showSnack(item.hasNote ? context.l10n.hubAddedNoteToast : context.l10n.hubAddedQuoteToast);
  }

  Future<void> _editDraftQuote(QuoteDraftItem item) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final updated = await showQuoteAnnotationDialog(
      context,
      source: item.source,
      excerpt: item.excerpt,
      isDark: isDark,
      initialNote: item.note,
    );
    if (!mounted || updated == null) return;
    _updateState(() {
      _draftQuotes = _draftQuotes
          .map((q) => q.id == item.id ? q.copyWith(note: updated) : q)
          .toList();
    });
  }

  void _removeDraftQuote(String id) {
    if (!mounted) return;
    _updateState(() {
      _draftQuotes = _draftQuotes.where((q) => q.id != id).toList();
    });
  }

  void _clearDraftQuotes() {
    if (!mounted) return;
    _updateState(() {
      _draftQuotes = const [];
    });
  }

  GlobalKey _messageKeyFor(String messageKey) {
    return _messageItemKeys.putIfAbsent(messageKey, () => GlobalKey());
  }

  List<int> _collectMatchedMessageIndices(List<AgentMessage> allMessages, String rawQuery) {
    final query = rawQuery.trim();
    if (query.isEmpty) return const [];
    final matched = <int>[];
    for (var i = 0; i < allMessages.length; i++) {
      if (messageMatchesSearchQuery(allMessages[i], query)) {
        matched.add(i);
      }
    }
    return matched;
  }

  void _closeChatSearch() {
    _updateState(() {
      _isChatSearching = false;
      _chatSearchQuery = '';
      _activeSearchMatchPos = -1;
      _searchJumpSeq++;
      _chatSearchController.clear();
    });
  }

  void _onChatSearchQueryChanged(String val, List<AgentMessage> allMessages, bool hasThinking, bool hasLoadMore) {
    final matched = _collectMatchedMessageIndices(allMessages, val);
    final nextPos = matched.isEmpty ? -1 : matched.length - 1;
    _updateState(() {
      _chatSearchQuery = val;
      _activeSearchMatchPos = nextPos;
    });
    if (nextPos >= 0) {
      _scrollToMatchedMessage(
        allMessages: allMessages,
        msgIdx: matched[nextPos],
        hasThinking: hasThinking,
        hasLoadMore: hasLoadMore,
      );
    }
  }

  void _stepSearchMatch({
    required int delta,
    required List<AgentMessage> allMessages,
    required List<int> matchedIndices,
    required bool hasThinking,
    required bool hasLoadMore,
  }) {
    if (matchedIndices.isEmpty) return;
    final len = matchedIndices.length;
    final current = (_activeSearchMatchPos >= 0 && _activeSearchMatchPos < len)
        ? _activeSearchMatchPos
        : len - 1;
    final nextPos = (current + delta) % len;
    final normalizedPos = nextPos < 0 ? nextPos + len : nextPos;
    _updateState(() {
      _activeSearchMatchPos = normalizedPos;
    });
    _scrollToMatchedMessage(
      allMessages: allMessages,
      msgIdx: matchedIndices[normalizedPos],
      hasThinking: hasThinking,
      hasLoadMore: hasLoadMore,
    );
  }

  void _flashJumpHighlight(String msgKey) {
    _jumpHighlightTimer?.cancel();
    _updateState(() => _jumpHighlightedMsgKey = msgKey);
    _jumpHighlightTimer = Timer(const Duration(milliseconds: 750), () {
      if (!mounted) return;
      if (_jumpHighlightedMsgKey == msgKey) {
        _updateState(() => _jumpHighlightedMsgKey = '');
      }
    });
  }

  void _jumpToPromptAnchor({
    required List<AgentMessage> messages,
    required List<PromptRailAnchor> promptAnchors,
    required PromptRailAnchor anchor,
    required bool hasThinking,
    required bool hasLoadMore,
    bool highlightJump = true,
    bool animated = true,
  }) {
    final anchorIdx = promptAnchors.indexWhere((a) => a.msgIdx == anchor.msgIdx);
    if (anchorIdx >= 0 && mounted && _activePromptAnchorIdx != anchorIdx) {
      _updateState(() => _activePromptAnchorIdx = anchorIdx);
    }
    _scrollToMatchedMessage(
      allMessages: messages,
      msgIdx: anchor.msgIdx,
      hasThinking: hasThinking,
      hasLoadMore: hasLoadMore,
      alignment: 0.06,
      highlightJump: highlightJump,
      animated: animated,
    );
  }

  void _scrollToMatchedMessage({
    required List<AgentMessage> allMessages,
    required int msgIdx,
    required bool hasThinking,
    required bool hasLoadMore,
    int attempt = 0,
    int? seq,
    double? searchLowOffset,
    double? searchHighOffset,
    double alignment = 0.35,
    bool highlightJump = false,
    bool animated = true,
    bool refined = false,
  }) {
    if (msgIdx < 0 || msgIdx >= allMessages.length) return;
    final hubSnapshot = ref.read(hubControllerProvider);
    final isRunning = hubSnapshot.isActiveSessionRunning;
    final sid = hubSnapshot.activeSessionId;
    final processInfo = _getMemoizedTurnProcessInfo(
      allMessages,
      isActiveSessionRunning: isRunning,
    );
    final hitGroup = processInfo.groupsByMsgIdx[msgIdx];
    if (hitGroup != null) {
      final groupId = '$sid:${chatMessageIdentity(allMessages[hitGroup.leadIdx])}';
      if (_processGroupExpandOverrides[groupId] != true) {
        _updateState(() {
          _processGroupExpandOverrides[groupId] = true;
        });
      }
    }
    final jumpSeq = seq ?? ++_searchJumpSeq;
    final msgKey = chatMessageIdentity(allMessages[msgIdx]);
    final targetKey = _messageKeyFor(msgKey);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || jumpSeq != _searchJumpSeq) return;
      final ctx = targetKey.currentContext;
      if (ctx != null) {
        if (animated) {
          Scrollable.ensureVisible(
            ctx,
            duration: Duration(milliseconds: attempt == 0 ? 220 : 150),
            alignment: alignment,
            curve: Curves.easeOutCubic,
          ).whenComplete(() {
            if (mounted && jumpSeq == _searchJumpSeq) {
              _syncScrollIndicators();
              _syncActivePromptAnchor();
            }
          });
          if (highlightJump) _flashJumpHighlight(msgKey);
          return;
        }
        Scrollable.ensureVisible(
          ctx,
          duration: Duration.zero,
          alignment: alignment,
        );
        if (highlightJump) _flashJumpHighlight(msgKey);
        if (!refined) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || jumpSeq != _searchJumpSeq) return;
            final ctx2 = targetKey.currentContext;
            if (ctx2 != null) {
              Scrollable.ensureVisible(
                ctx2,
                duration: Duration.zero,
                alignment: alignment,
              );
            }
            _syncScrollIndicators();
            _syncActivePromptAnchor();
          });
        } else {
          _syncScrollIndicators();
          _syncActivePromptAnchor();
        }
        return;
      }
      if (!_scrollController.hasClients || attempt >= 16) return;

      final pos = _scrollController.position;
      final maxExtent = pos.maxScrollExtent;
      if (maxExtent <= 0) {
        if (attempt < 3) {
          _scrollToMatchedMessage(
            allMessages: allMessages,
            msgIdx: msgIdx,
            hasThinking: hasThinking,
            hasLoadMore: hasLoadMore,
            attempt: attempt + 1,
            seq: jumpSeq,
            alignment: alignment,
            highlightJump: highlightJump,
            animated: animated,
            refined: refined,
          );
        } else {
          _syncScrollIndicators();
        }
        return;
      }
      final vpExtent = pos.viewportDimension.clamp(120.0, 4000.0);

      // Locate currently mounted message index range in the live viewport/cache
      int? minMountedIdx;
      int? maxMountedIdx;
      for (var i = 0; i < allMessages.length; i++) {
        final key = _messageItemKeys[chatMessageIdentity(allMessages[i])];
        final ro = key?.currentContext?.findRenderObject() as RenderBox?;
        if (ro != null && ro.attached && ro.hasSize) {
          minMountedIdx ??= i;
          maxMountedIdx = i;
        }
      }

      var low = (searchLowOffset ?? 0.0).clamp(0.0, maxExtent);
      var high = (searchHighOffset ?? maxExtent).clamp(0.0, maxExtent);
      if (high < low) {
        low = 0.0;
        high = maxExtent;
      }

      double targetOffset;
      if (attempt == 0) {
        // Count only top-level visible rows (skipping collapsed 0-px process steps)
        // so the initial jump lands much closer to the true target.
        var visibleBeforeTarget = hasLoadMore ? 1 : 0;
        var totalVisibleRows = (hasLoadMore ? 1 : 0) + (hasThinking ? 1 : 0);
        for (var i = 0; i < allMessages.length; i++) {
          final leadGroup = processInfo.groupsByLeadIdx[i];
          final isHiddenProcessStep =
              leadGroup == null && processInfo.isProcessStep(i);
          if (isHiddenProcessStep) continue;
          if (i < msgIdx) visibleBeforeTarget++;
          totalVisibleRows++;
        }
        final denom = math.max(1, totalVisibleRows - 1);
        final visRatio = (visibleBeforeTarget / denom).clamp(0.0, 1.0);

        if (minMountedIdx != null && msgIdx < minMountedIdx) {
          high = pos.pixels.clamp(0.0, maxExtent);
          targetOffset = (msgIdx == 0 && !hasLoadMore)
              ? 0.0
              : (high * visRatio).clamp(0.0, high);
        } else if (maxMountedIdx != null && msgIdx > maxMountedIdx) {
          low = pos.pixels.clamp(0.0, maxExtent);
          targetOffset =
              (low + (maxExtent - low) * visRatio).clamp(low, maxExtent);
        } else {
          targetOffset = (maxExtent * visRatio).clamp(0.0, maxExtent);
        }
      } else {
        if (minMountedIdx != null && msgIdx < minMountedIdx) {
          high = math.min(high, pos.pixels).clamp(0.0, maxExtent);
          if (low >= high) low = 0.0;
          final span = high - low;
          targetOffset = span <= vpExtent * 1.1
              ? (pos.pixels - vpExtent * 0.82).clamp(0.0, maxExtent)
              : (low + high) * 0.5;
        } else if (maxMountedIdx != null && msgIdx > maxMountedIdx) {
          low = math.max(low, pos.pixels).clamp(0.0, maxExtent);
          // Re-expand upper bound if ListView grew maxScrollExtent after laying out tall items
          if (high <= low || (maxExtent > high && high >= pos.pixels - 1)) {
            high = maxExtent;
          }
          final span = high - low;
          targetOffset = span <= vpExtent * 1.1
              ? (pos.pixels + vpExtent * 0.82).clamp(0.0, maxExtent)
              : (low + high) * 0.5;
        } else {
          // Fallback step if no message render boxes were attached in this frame
          targetOffset = msgIdx * 2 < allMessages.length
              ? (pos.pixels - vpExtent * 0.8).clamp(0.0, maxExtent)
              : (pos.pixels + vpExtent * 0.8).clamp(0.0, maxExtent);
        }
      }

      if ((targetOffset - pos.pixels).abs() < 1.0) {
        // Nudge by viewport fraction so we never stall at an identical offset
        if (minMountedIdx != null && msgIdx < minMountedIdx && pos.pixels > 0) {
          targetOffset = (pos.pixels - vpExtent * 0.75).clamp(0.0, maxExtent);
        } else if (maxMountedIdx != null &&
            msgIdx > maxMountedIdx &&
            pos.pixels < maxExtent) {
          targetOffset = (pos.pixels + vpExtent * 0.75).clamp(0.0, maxExtent);
        } else {
          return;
        }
      }

      _scrollController.jumpTo(targetOffset);
      _scrollToMatchedMessage(
        allMessages: allMessages,
        msgIdx: msgIdx,
        hasThinking: hasThinking,
        hasLoadMore: hasLoadMore,
        attempt: attempt + 1,
        seq: jumpSeq,
        searchLowOffset: low,
        searchHighOffset: high,
        alignment: alignment,
        highlightJump: highlightJump,
        animated: animated,
        refined: refined,
      );
    });
  }

  Future<void> _handleSearchEarlierInChat({
    required String query,
    required HubController hubNotifier,
    required HubState hubState,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || _isSearchingEarlierInChat) return;
    _updateState(() => _isSearchingEarlierInChat = true);
    try {
      final res = await hubNotifier.searchNodeHistory(
        trimmed,
        sessionId: hubState.activeSessionId,
        limit: 50,
      );
      if (!mounted) return;
      final loadedSteps = hubState.messages.map((m) => m.stepIndex).toSet();
      final olderHits = res.hits
          .where((h) => h.stepIndex != null && !loadedSteps.contains(h.stepIndex))
          .toList();
      final targetHit = olderHits.isNotEmpty
          ? olderHits.first
          : res.hits.where((h) => h.stepIndex != null).firstOrNull;
      if (targetHit == null || targetHit.stepIndex == null) {
        _showSnack(context.l10n.hubOlderSearchNoMatch(trimmed));
        return;
      }
      final ok = await hubNotifier.ensureStepLoaded(targetHit.stepIndex!);
      if (!mounted || !ok) return;
      final updated = ref.read(hubControllerProvider);
      final idx = updated.messages.indexWhere((m) => m.stepIndex == targetHit.stepIndex);
      if (idx >= 0) {
        final matches = _collectMatchedMessageIndices(updated.messages, trimmed);
        final matchPos = matches.indexOf(idx);
        _updateState(() {
          if (matchPos >= 0) _activeSearchMatchPos = matchPos;
        });
        _scrollToMatchedMessage(
          allMessages: updated.messages,
          msgIdx: idx,
          hasThinking: updated.isActiveSessionRunning,
          hasLoadMore: updated.hasMoreMessages,
          highlightJump: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(context.l10n.hubOlderSearchFailed('$e'), isError: true);
    } finally {
      if (mounted) _updateState(() => _isSearchingEarlierInChat = false);
    }
  }

  Future<void> _handleSelectGlobalSearchHit(SessionSearchHit hit) async {
    if (_showAutomationsView) {
      _updateState(() => _showAutomationsView = false);
    }
    final hubNotifier = ref.read(hubControllerProvider.notifier);
    final hubState = ref.read(hubControllerProvider);

    SessionItem? targetSession;
    for (final list in hubState.projects.values) {
      for (final s in list) {
        if (s.id == hit.sessionId) {
          targetSession = s;
          break;
        }
      }
      if (targetSession != null) break;
    }
    targetSession ??= hubState.generalSessions.where((s) => s.id == hit.sessionId).firstOrNull;
    targetSession ??= SessionItem(
      id: hit.sessionId,
      title: hit.sessionTitle.isNotEmpty ? hit.sessionTitle : context.l10n.hubSessionFallback(hit.sessionId),
      preview: hit.snippet,
      updatedAt: hit.updatedAt,
      workspacePath: hit.workspacePath,
      rootId: hit.rootId,
    );

    if (hubState.activeSessionId != hit.sessionId) {
      await hubNotifier.selectSession(targetSession, includeStep: hit.stepIndex);
    } else if (hit.stepIndex != null) {
      await hubNotifier.ensureStepLoaded(hit.stepIndex!);
    }

    if (!mounted) return;
    final latestState = ref.read(hubControllerProvider);
    if (latestState.activeSessionId != hit.sessionId || hit.stepIndex == null) return;
    final msgIdx = latestState.messages.indexWhere((m) => m.stepIndex == hit.stepIndex);
    if (msgIdx >= 0) {
      _scrollToMatchedMessage(
        allMessages: latestState.messages,
        msgIdx: msgIdx,
        hasThinking: latestState.isActiveSessionRunning,
        hasLoadMore: latestState.hasMoreMessages,
        alignment: 0.25,
        highlightJump: true,
      );
    }
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    _syncScrollIndicators(_scrollController.position);
    if (!_isRailScrolling) {
      _updateState(() => _isRailScrolling = true);
    }
    _railScrollTimer?.cancel();
    _railScrollTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && _isRailScrolling) {
        _updateState(() => _isRailScrolling = false);
      }
    });
    _syncActivePromptAnchor();
  }

  void _syncActivePromptAnchor() {
    if (!mounted) return;
    final vpBox = _chatListViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (vpBox == null) return;
    final messages = ref.read(hubControllerProvider).messages;
    _ensureMessagesDerivedMemo(messages);
    final anchors = _memoPromptAnchors;
    if (anchors.length < 3) return;
    final vpTopY = vpBox.localToGlobal(Offset.zero).dy + 48.0;
    var bestIdx = _activePromptAnchorIdx.clamp(0, anchors.length - 1);
    var foundVisible = false;
    for (var i = 0; i < anchors.length; i++) {
      final msgKey = chatMessageIdentity(messages[anchors[i].msgIdx]);
      final ctx = _messageItemKeys[msgKey]?.currentContext;
      final box = ctx?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      final dy = box.localToGlobal(Offset.zero).dy;
      if (dy <= vpTopY) {
        bestIdx = i;
        foundVisible = true;
      } else if (!foundVisible) {
        bestIdx = i;
        foundVisible = true;
        break;
      } else {
        break;
      }
    }
    if (foundVisible && bestIdx != _activePromptAnchorIdx) {
      _updateState(() => _activePromptAnchorIdx = bestIdx);
    }
  }

  bool _isNearChatBottom({double threshold = 120.0}) {
    if (!_scrollController.hasClients) return true;
    final pos = _scrollController.position;
    return (pos.maxScrollExtent - pos.pixels) <= threshold;
  }

  void _syncScrollIndicators([ScrollMetrics? metrics]) {
    if (!mounted) return;
    final m = metrics ?? (_scrollController.hasClients ? _scrollController.position : null);
    if (m == null) return;
    final extentAfter = (m.maxScrollExtent - m.pixels).clamp(0.0, double.infinity);
    // Use an 80px hysteresis band so toggling a docked scroll bar never oscillates.
    final nextShow = _showScrollToBottom ? extentAfter > 60.0 : extentAfter > 140.0;
    final nextScrolled = m.pixels > 4.0;
    final shouldClearUnread = extentAfter <= 48.0 && _hasUnreadNewMessages;
    if (nextShow == _showScrollToBottom &&
        nextScrolled == _isChatScrolledFromTop &&
        !shouldClearUnread) {
      return;
    }

    void apply() {
      if (!mounted) return;
      _updateState(() {
        _showScrollToBottom = nextShow;
        _isChatScrolledFromTop = nextScrolled;
        if (shouldClearUnread) {
          _hasUnreadNewMessages = false;
          _firstUnreadMessageId = null;
        }
      });
    }

    if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  void _scrollToBottom({bool animated = true, bool nextFrame = false, int? seq}) {
    final opSeq = seq ?? ++_scrollOpSeq;
    if (_hasUnreadNewMessages || _firstUnreadMessageId != null) {
      if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _updateState(() {
            _hasUnreadNewMessages = false;
            _firstUnreadMessageId = null;
          });
        });
      } else if (mounted) {
        _updateState(() {
          _hasUnreadNewMessages = false;
          _firstUnreadMessageId = null;
        });
      }
    }

    void runScroll() {
      if (!mounted || opSeq != _scrollOpSeq || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (animated) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollController.jumpTo(target);
      }
      _syncScrollIndicators();
    }

    if (nextFrame || !_scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) => runScroll());
    } else {
      runScroll();
    }
  }

  void _revealMessageById(
    String messageId, {
    required bool alignTopDirectly,
    bool animated = true,
    int attempt = 0,
    int? seq,
  }) {
    final opSeq = seq ?? ++_scrollOpSeq;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || opSeq != _scrollOpSeq || !_scrollController.hasClients) return;
      final targetKey = _messageKeyFor(messageId);
      final ctx = targetKey.currentContext;
      final viewportRender = _chatListViewportKey.currentContext?.findRenderObject();
      if (ctx != null && viewportRender is RenderBox && viewportRender.hasSize) {
        final itemRender = ctx.findRenderObject();
        if (itemRender is RenderBox && itemRender.hasSize) {
          final pos = _scrollController.position;
          final itemTopInViewport =
              itemRender.localToGlobal(Offset.zero, ancestor: viewportRender).dy;
          final target = computeRevealMessageScrollOffset(
            currentOffset: pos.pixels,
            maxScrollExtent: pos.maxScrollExtent,
            viewportHeight: viewportRender.size.height,
            itemTopInViewport: itemTopInViewport,
            itemHeight: itemRender.size.height,
            alignTopDirectly: alignTopDirectly,
          );
          if (target != null) {
            if (animated) {
              _scrollController.animateTo(
                target,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
              );
            } else {
              _scrollController.jumpTo(target);
            }
          }
          _syncScrollIndicators();
          return;
        }
      }

      if (attempt >= 5) return;
      final hubState = ref.read(hubControllerProvider);
      final messages = hubState.messages;
      final msgIdx = messages.indexWhere((m) => chatMessageIdentity(m) == messageId);
      if (msgIdx < 0) return;
      final hasLoadMore = hubState.hasMoreMessages;
      final hasThinking = hubState.isActiveSessionRunning;
      final totalItems = messages.length + (hasLoadMore ? 1 : 0) + (hasThinking ? 1 : 0);
      if (totalItems <= 1) return;
      final listIdx = (hasLoadMore ? 1 : 0) + msgIdx;
      final maxExtent = _scrollController.position.maxScrollExtent;
      final ratio = (listIdx / (totalItems - 1)).clamp(0.0, 1.0);
      _scrollController.jumpTo((maxExtent * ratio).clamp(0.0, maxExtent));
      _revealMessageById(
        messageId,
        alignTopDirectly: alignTopDirectly,
        animated: animated,
        attempt: attempt + 1,
        seq: opSeq,
      );
    });
  }

  void _positionInitialSession(HubState state, {int attempt = 0, int? seq}) {
    if (state.messages.isEmpty) return;
    final opSeq = seq ?? ++_scrollOpSeq;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || opSeq != _scrollOpSeq) return;
      if (!_scrollController.hasClients) {
        if (attempt < 4) {
          _positionInitialSession(state, attempt: attempt + 1, seq: opSeq);
        }
        return;
      }
      final curState = ref.read(hubControllerProvider);
      if (curState.activeSessionId != state.activeSessionId || curState.messages.isEmpty) {
        return;
      }
      _ensureMessagesDerivedMemo(curState.messages);
      final anchors = _memoPromptAnchors;
      if (anchors.isNotEmpty) {
        _jumpToPromptAnchor(
          messages: curState.messages,
          promptAnchors: anchors,
          anchor: anchors.last,
          hasThinking: curState.isActiveSessionRunning,
          hasLoadMore: curState.hasMoreMessages,
          highlightJump: false,
          animated: false,
        );
        return;
      }

      // 兜底：极少数不含任何用户提示词的会话直接落到底部
      final pos = _scrollController.position;
      if ((pos.maxScrollExtent - pos.pixels).abs() > 4.0 || pos.maxScrollExtent == 0) {
        _scrollController.jumpTo(pos.maxScrollExtent);
        if (attempt < 4) {
          _positionInitialSession(curState, attempt: attempt + 1, seq: opSeq);
          return;
        }
      }
      _syncScrollIndicators();
    });
  }

  Future<void> _handleLoadEarlierMessages(HubController hubNotifier) async {
    if (_scrollController.hasClients) {
      _pendingPrependBaseMaxExtent = _scrollController.position.maxScrollExtent;
      _pendingPrependBaseOffset = _scrollController.offset;
    } else {
      _pendingPrependBaseMaxExtent = null;
      _pendingPrependBaseOffset = null;
    }
    await hubNotifier.loadEarlierMessages();
  }

  void _restorePrependScrollPosition(String? anchorMessageId) {
    final opSeq = ++_scrollOpSeq;
    final baseMax = _pendingPrependBaseMaxExtent;
    final baseOffset = _pendingPrependBaseOffset;
    _pendingPrependBaseMaxExtent = null;
    _pendingPrependBaseOffset = null;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || opSeq != _scrollOpSeq || !_scrollController.hasClients) return;
      final pos = _scrollController.position;
      if (baseMax != null && baseOffset != null) {
        final delta = pos.maxScrollExtent - baseMax;
        if (delta > 0) {
          _scrollController.jumpTo((baseOffset + delta).clamp(0.0, pos.maxScrollExtent));
        }
      } else if (anchorMessageId != null) {
        final ctx = _messageKeyFor(anchorMessageId).currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(ctx, alignment: 0.0, duration: Duration.zero);
        }
      }
      _syncScrollIndicators();
    });
  }

  void _handleFloatingScrollButtonTap() {
    if (_hasUnreadNewMessages && _firstUnreadMessageId != null) {
      final targetId = _firstUnreadMessageId!;
      _updateState(() {
        _hasUnreadNewMessages = false;
        _firstUnreadMessageId = null;
      });
      _revealMessageById(targetId, alignTopDirectly: true, animated: true);
      return;
    }
    _scrollToBottom(animated: true);
  }

  void _handleHubMessagesChanged(HubState? prev, HubState next) {
    final prevSid = prev?.activeSessionId ?? '';
    final nextSid = next.activeSessionId;
    final prevMsgs = prev?.messages ?? const <AgentMessage>[];
    final nextMsgs = next.messages;

    if (prevSid != nextSid) {
      _scrollOpSeq++;
      _searchJumpSeq++;
      _pendingPrependBaseMaxExtent = null;
      _pendingPrependBaseOffset = null;
      _hasInitializedSessionScroll = nextMsgs.isNotEmpty;
      if (mounted && (_showScrollToBottom || _hasUnreadNewMessages || _firstUnreadMessageId != null)) {
        _updateState(() {
          _showScrollToBottom = false;
          _hasUnreadNewMessages = false;
          _firstUnreadMessageId = null;
        });
      }
    }

    if (identical(prevMsgs, nextMsgs) && prevSid == nextSid) {
      return;
    }

    final wasNearBottom = _isNearChatBottom();
    final decision = decideChatScrollAction(
      prevSessionId: prevSid,
      nextSessionId: nextSid,
      prevMessages: prevMsgs,
      nextMessages: nextMsgs,
      wasNearBottom: wasNearBottom,
    );

    switch (decision.type) {
      case ChatScrollActionType.none:
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollIndicators());
        break;
      case ChatScrollActionType.initialSessionPosition:
        _hasInitializedSessionScroll = true;
        _positionInitialSession(next);
        break;
      case ChatScrollActionType.scrollToBottom:
        _scrollToBottom(animated: true, nextFrame: true);
        break;
      case ChatScrollActionType.revealMessageTop:
        if (decision.targetMessageId != null) {
          _revealMessageById(
            decision.targetMessageId!,
            alignTopDirectly: false,
            animated: true,
          );
        }
        break;
      case ChatScrollActionType.markUnread:
        if (mounted) {
          _updateState(() {
            _firstUnreadMessageId ??= decision.targetMessageId;
            _hasUnreadNewMessages = true;
          });
        }
        break;
      case ChatScrollActionType.preservePrependAnchor:
        _restorePrependScrollPosition(decision.targetMessageId);
        break;
    }
  }

  void _showSnack(
    String message, {
    bool isError = false,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    AppTopToast.show(
      context,
      message,
      isError: isError,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  Future<void> _jumpToCompletedSession(BackgroundTaskCompletionEvent event) async {
    if (!mounted) return;
    if (_showAutomationsView || _showAssistantView) {
      _updateState(() {
        _showAutomationsView = false;
        _showAssistantView = false;
      });
    }
    final hubNotifier = ref.read(hubControllerProvider.notifier);
    final currentNodeId = ref.read(hubControllerProvider).selectedNodeId;
    if (event.nodeId.isNotEmpty && event.nodeId != currentNodeId) {
      await hubNotifier.switchNode(event.nodeId);
    }
    if (!mounted) return;
    await hubNotifier.selectSession(
      SessionItem(
        id: event.sessionId,
        title: event.sessionTitle,
        rootId: event.rootId.isNotEmpty ? event.rootId : 'scratch',
      ),
    );
  }
}
