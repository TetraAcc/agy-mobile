import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_update_service.dart';
import '../../core/config/composer_prefs.dart';
import '../../core/config/notification_prefs.dart';
import '../../core/config/onboarding_prefs.dart';
import '../../core/config/responsive_layout.dart';
import '../../core/config/sidebar_prefs.dart';
import '../../core/config/widget_prefs.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/platform/android_native_bridge.dart';
import '../../core/platform/desktop_window_service.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/duration_utils.dart';
import '../../core/utils/file_utils.dart';
import '../../core/utils/search_highlight_utils.dart';
import '../onboarding/onboarding_wizard_dialog.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/resizable_pill_handle.dart';
import '../../core/widgets/selection_quote_area.dart';
import '../../core/widgets/task_completion_banner.dart';
import '../../core/widgets/tactile_scale.dart';
import '../../models/models.dart';
import '../auth/auth_controller.dart';
import '../automations/automations_panel.dart';
import '../chat/at_mention_bar.dart';
import '../chat/bottom_input_bar.dart';
import '../chat/chat_loading_skeleton.dart';
import '../chat/chat_scroll_policy.dart';
import '../chat/context_menu_sheet.dart';
import '../chat/live_thinking_indicator.dart';
import '../chat/message_card.dart';
import '../chat/model_picker_sheet.dart';
import '../chat/offline_outbox_bar.dart';
import '../chat/prompt_jump_rail.dart';
import '../chat/quick_commands_sheet.dart';
import '../chat/quote_draft_bar.dart';
import '../chat/rewind_sheet.dart';
import '../chat/session_queue_bar.dart';
import '../chat/session_steps_bar.dart';
import '../chat/slash_command_bar.dart';
import '../chat/tool_approval_card.dart';
import '../sessions/archived_sessions_dialog.dart';
import '../sessions/quota_drawer.dart';
import '../settings/settings_view.dart';
import '../workspace/btw_panel.dart';
import '../workspace/change_review_sheet.dart';
import '../workspace/file_viewer_sheet.dart';
import '../workspace/node_extensions_sheet.dart';
import '../workspace/node_transfer_dialog.dart';
import '../workspace/open_workspace_dialog.dart';
import '../workspace/remote_oauth_dialog.dart';
import '../workspace/session_artifacts_sheet.dart';
import '../workspace/session_changes_bar.dart';
import '../workspace/terminal_panel.dart';
import '../workspace/tool_detail_sheet.dart';
import '../workspace/workspace_browser_sheet.dart';
import '../workspace/workspace_explorer_pane.dart';
import 'download_progress_dialog.dart';
import 'hub_controller.dart';
import 'node_power_banner.dart';
import 'split_workspace_host.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final UserProfile user;
  final bool isSecondaryPane;

  const HomeScreen({
    super.key,
    required this.user,
    this.isSecondaryPane = false,
  });

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _inputController = TextEditingController();
  final TextEditingController _chatSearchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _chatListViewportKey = GlobalKey(debugLabel: 'chat_list_viewport');

  bool _showScrollToBottom = false;
  bool _isChatScrolledFromTop = false;
  bool _hasUnreadNewMessages = false;
  String? _firstUnreadMessageId;
  int _scrollOpSeq = 0;
  bool _hasInitializedSessionScroll = false;
  double? _pendingPrependBaseMaxExtent;
  double? _pendingPrependBaseOffset;
  bool _isChatSearching = false;
  bool _isSearchingEarlierInChat = false;
  String _chatSearchQuery = '';
  int _activeSearchMatchPos = -1;
  final Map<String, GlobalKey> _messageItemKeys = {};
  int _searchJumpSeq = 0;
  String _lastSearchSessionId = '';
  int _activePromptAnchorIdx = 0;
  String _jumpHighlightedMsgKey = '';
  Timer? _jumpHighlightTimer;
  bool _isRailScrolling = false;
  Timer? _railScrollTimer;
  VoidCallback? _disposeWebPaste;
  VoidCallback? _disposeWebOnline;
  String _commentSessionId = '';
  List<ReviewCommentItem> _draftComments = const [];
  String _quoteSessionId = '';
  List<QuoteDraftItem> _draftQuotes = const [];
  DateTime? _lastBackPressAt;
  StreamSubscription<SharedIncomingPayload>? _shareSub;
  StreamSubscription<WidgetActionEvent>? _widgetActionSub;
  Timer? _widgetSyncTimer;
  DateTime? _lastWidgetSummaryAt;
  bool _syncingWidgetSnapshot = false;
  final List<SharedIncomingPayload> _queuedShares = [];
  bool _drainingShares = false;
  bool _isSidebarCollapsed = false;
  bool _rightPanelOpen = false;
  int _rightPanelTab = 0; // 0: 文件与预览, 1: 评审, 2: 远程终端
  double _rightPanelWidth = 480.0;
  bool _draggingRightPanel = false;
  bool _terminalMounted = false;
  bool _terminalLive = false;
  bool _mobileTerminalOpen = false;
  double _mobileTerminalHeightFactor = 0.72;
  bool _draggingMobileTerminal = false;
  bool _sideReviewMounted = false;
  int _sideReviewReqId = 0;
  ({
    String? initialFilePath,
    int? initialStepIndex,
    int? initialTurnId,
    SessionChangesData? initialSessionChangesOverride,
    int initialTabIndex,
    String initialScope,
  }) _sideReviewParams = (
    initialFilePath: null,
    initialStepIndex: null,
    initialTurnId: null,
    initialSessionChangesOverride: null,
    initialTabIndex: 0,
    initialScope: 'latest_turn',
  );
  final GlobalKey _terminalPanelKey = GlobalKey(debugLabel: 'persistent_terminal_key');
  ({
    FileContentData data,
    bool canWrite,
    bool isOfficePreview,
    String? pdfEmbedUrl,
    VoidCallback? onOpenExternal,
    int? startLine,
    int? endLine,
  })? _sidePreviewFile;
  bool _loadingSidePreview = false;
  String? _sidePreviewError;
  int _sidePreviewReqId = 0;
  String _currentAppVersion = kFallbackAppVersion;
  AppReleaseInfo? _availableAppUpdate;
  bool _showAutomationsView = false;
  StreamSubscription<DesktopFileDropEvent>? _desktopDropSub;
  int _enabledAutomationsCount = 0;
  int _automationsCountReqId = 0;
  final Map<String, bool> _processGroupExpandOverrides = <String, bool>{};
  Timer? _sessionKeepAliveTimer;
  final Map<String, List<BtwMessageItem>> _btwHistoryByKey = <String, List<BtwMessageItem>>{};
  final Set<String> _btwBusyKeys = <String>{};
  final Map<String, bool> _btwSupportsNativeByKey = <String, bool>{};
  final Map<String, List<BtwBranchItem>> _btwBranchesByKey = <String, List<BtwBranchItem>>{};
  final Map<String, String?> _btwActiveBranchByKey = <String, String?>{};
  final Map<String, Timer> _btwPollTimersByKey = <String, Timer>{};
  final Set<String> _btwPollInFlightKeys = <String>{};
  final Map<String, int> _btwReqSeqByKey = <String, int>{};
  String _mentionCategory = 'all';
  int _dismissedMentionAnchor = -1;
  bool _dismissedSlashMenu = false;
  String _mentionFilesCacheKey = '';
  List<String> _mentionFilesCache = const [];
  bool _loadingMentionFiles = false;
  final Map<String, List<SlashCommandOption>> _nodeSlashSkillsCache = {};
  final Set<String> _loadingSlashSkillsNodes = {};

  static const int _kGreetingCount = 8;
  final math.Random _greetingRng = math.Random();
  late int _greetingIndex;

  String _resolvedGreeting(AppLocalizations l10n) => switch (_greetingIndex % _kGreetingCount) {
        0 => l10n.hubNewProject,
        1 => l10n.hubNewLearning,
        2 => l10n.hubNewExplore,
        3 => l10n.hubNewIdeation,
        4 => l10n.hubNewExperiment,
        5 => l10n.hubNewBuild,
        6 => l10n.hubNewTuning,
        _ => l10n.hubNewChat,
      };

  void _rotateNewChatGreeting() {
    final next = (_greetingIndex + 1 + _greetingRng.nextInt(_kGreetingCount - 1)) % _kGreetingCount;
    if (mounted) {
      setState(() => _greetingIndex = next);
    } else {
      _greetingIndex = next;
    }
  }

  List<AgentMessage>? _memoMessagesRef;
  List<PlanStepItem> _memoPlanSteps = const [];
  String _memoActiveFocus = '';
  Map<int, Duration> _memoTurnDurations = const {};
  DateTime? _memoActiveTurnStartedAt;
  List<PromptRailAnchor> _memoPromptAnchors = const [];

  List<AgentMessage>? _memoProcessMessagesRef;
  bool _memoProcessRunning = false;
  TurnProcessInfo? _memoTurnProcessInfo;

  List<AgentMessage>? _memoChangesMessagesRef;
  List<SessionTurnChange>? _memoTurnsRef;
  Map<int, SessionTurnChange> _memoTurnChangesByMsgIdx = const {};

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
      setState(() {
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
    setState(() {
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
    setState(() {
      _draftQuotes = _draftQuotes
          .map((q) => q.id == item.id ? q.copyWith(note: updated) : q)
          .toList();
    });
  }

  void _removeDraftQuote(String id) {
    if (!mounted) return;
    setState(() {
      _draftQuotes = _draftQuotes.where((q) => q.id != id).toList();
    });
  }

  void _clearDraftQuotes() {
    if (!mounted) return;
    setState(() {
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
    setState(() {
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
    setState(() {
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
    setState(() {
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
    setState(() => _jumpHighlightedMsgKey = msgKey);
    _jumpHighlightTimer = Timer(const Duration(milliseconds: 750), () {
      if (!mounted) return;
      if (_jumpHighlightedMsgKey == msgKey) {
        setState(() => _jumpHighlightedMsgKey = '');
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
      setState(() => _activePromptAnchorIdx = anchorIdx);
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
        setState(() {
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
    setState(() => _isSearchingEarlierInChat = true);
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
        setState(() {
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
      if (mounted) setState(() => _isSearchingEarlierInChat = false);
    }
  }

  Future<void> _handleSelectGlobalSearchHit(SessionSearchHit hit) async {
    if (_showAutomationsView) {
      setState(() => _showAutomationsView = false);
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

  @override
  void initState() {
    super.initState();
    _greetingIndex = _greetingRng.nextInt(_kGreetingCount);
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScrollChanged);
    _sessionKeepAliveTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (!mounted) return;
      unawaited(ref.read(apiClientProvider).ensureFreshSessionIfNeeded());
    });
    if (!widget.isSecondaryPane) {
      _disposeWebPaste = PlatformBridge.registerWebDropAndPaste(_onPickedLocalFile);
      _disposeWebOnline = PlatformBridge.registerWebOnlineListener(
        () => ref.read(hubControllerProvider.notifier).handleNetworkOnline(),
      );
      if (AndroidNativeBridge.isAndroidNative) {
        AndroidNativeBridge.ensureInitialized();
        _shareSub = AndroidNativeBridge.incomingShares.listen(_enqueueIncomingShare);
        _widgetActionSub = AndroidNativeBridge.incomingWidgetActions.listen(_handleWidgetAction);
        unawaited(_loadInitialShares());
        unawaited(_loadInitialWidgetActions());
        unawaited(AndroidNativeBridge.requestNotificationPermission());
        Future<void>.delayed(const Duration(milliseconds: 1500), _checkAppUpdateSilently);
        Future<void>.delayed(const Duration(milliseconds: 1200), () {
          if (mounted) _scheduleSyncWidgetSnapshot(immediate: true);
        });
      }
      if (DesktopWindowService.isWindowsDesktop) {
        _desktopDropSub = DesktopWindowService.instance.fileDrops.listen(_handleDesktopFileDrop);
        Future<void>.delayed(const Duration(milliseconds: 1500), _checkAppUpdateSilently);
      }
      Future.microtask(() {
        ref.read(hubControllerProvider.notifier).initializeForUser(widget.user);
      });
      if (!WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding')) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          if (!await OnboardingPrefs.hasSeen() && mounted) {
            final hubState = ref.read(hubControllerProvider);
            final hasNode = _pickWinCliTargetNode(hubState) != null;
            await showOnboardingWizardDialog(
              context,
              allowAdminBootstrap: false,
              onLaunchCliInstallSession: hasNode ? _launchWinCliInstallSession : null,
            );
          }
        });
      }
    } else {
      Future.microtask(() {
        final split = ref.read(splitWorkspaceProvider);
        ref.read(hubControllerProvider.notifier).initializeForUser(
              widget.user,
              preferredNodeId: split.pendingTargetNodeId,
              preferredSessionId: split.pendingTargetSessionId,
              preferredSessionTitle: split.pendingTargetSessionTitle,
              preferredRootId: split.pendingTargetRootId,
              avoidNodeId: split.primaryNodeId,
              avoidSessionId: split.primarySessionId,
            );
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasInitializedSessionScroll) return;
      final current = ref.read(hubControllerProvider);
      if (current.activeSessionId.isNotEmpty && current.messages.isNotEmpty) {
        _hasInitializedSessionScroll = true;
        _positionInitialSession(current);
      }
    });
  }

  Future<void> _checkAppUpdateSilently() async {
    if (!mounted || !AppUpdateService.isSelfUpdateSupported) return;
    try {
      final current = await AppUpdateService.resolveCurrentVersion();
      final ignored = await AppUpdateService.getIgnoredVersion();
      final latest = await ref.read(apiClientProvider).getAppLatestRelease();
      if (!mounted) return;
      final hasNew = isPlatformAppUpdateAvailable(current, latest) &&
          normalizeSemver(latest.latestVersion) != ignored;
      setState(() {
        _currentAppVersion = current;
        _availableAppUpdate = hasNew ? latest : null;
      });
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final notifier = ref.read(hubControllerProvider.notifier);
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      notifier.handleAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(apiClientProvider).ensureFreshSessionIfNeeded());
      notifier.handleAppResumed();
    }
  }

  @override
  void dispose() {
    _sessionKeepAliveTimer?.cancel();
    for (final t in _btwPollTimersByKey.values) {
      t.cancel();
    }
    _btwPollTimersByKey.clear();
    _desktopDropSub?.cancel();
    _shareSub?.cancel();
    _widgetActionSub?.cancel();
    _widgetSyncTimer?.cancel();
    _jumpHighlightTimer?.cancel();
    _railScrollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _disposeWebPaste?.call();
    _disposeWebOnline?.call();
    _scrollController.removeListener(_onScrollChanged);
    _scrollController.dispose();
    _chatSearchController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    _syncScrollIndicators(_scrollController.position);
    if (!_isRailScrolling) {
      setState(() => _isRailScrolling = true);
    }
    _railScrollTimer?.cancel();
    _railScrollTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && _isRailScrolling) {
        setState(() => _isRailScrolling = false);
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
      setState(() => _activePromptAnchorIdx = bestIdx);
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
    final nextShow = extentAfter > 120.0;
    final nextScrolled = m.pixels > 4.0;
    final shouldClearUnread = extentAfter <= 48.0 && _hasUnreadNewMessages;
    if (nextShow == _showScrollToBottom &&
        nextScrolled == _isChatScrolledFromTop &&
        !shouldClearUnread) {
      return;
    }

    void apply() {
      if (!mounted) return;
      setState(() {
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
          setState(() {
            _hasUnreadNewMessages = false;
            _firstUnreadMessageId = null;
          });
        });
      } else if (mounted) {
        setState(() {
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
      setState(() {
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
        setState(() {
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
          setState(() {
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
    if (_showAutomationsView) {
      setState(() {
        _showAutomationsView = false;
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
      if (meta == null) {
        _showSnack(context.l10n.hubDropFolderUnsupported, isError: true);
        continue;
      }
      if (meta.size <= 25 * 1024 * 1024) {
        final bytes = await PlatformBridge.readLocalFileBytes(path);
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

  bool _pastingDesktopClipboard = false;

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
          if (payload.files.isEmpty) {
            _showSnack(context.l10n.hubSharedTextFilled);
          }
        }
        if (payload.files.isNotEmpty) {
          if (!ref.read(hubControllerProvider).canWrite) {
            _showSnack(context.l10n.hubSharedFileReadOnly, isError: true);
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
      setState(() => _draftQuotes = const []);
    }
    if (_scrollController.hasClients) {
      _scrollToBottom(nextFrame: true);
    }
    final err = await ref.read(hubControllerProvider.notifier).sendMessage(
          payloadText,
          deliveryMode: prefs.queueMode,
        );
    if (err != null) {
      if (mounted && _inputController.text.isEmpty && rawInputText.isNotEmpty) {
        _inputController.text = rawInputText;
        _inputController.selection = TextSelection.collapsed(offset: rawInputText.length);
      }
      if (activeQuotes.isNotEmpty && mounted) {
        setState(() {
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
        setState(() => _enabledAutomationsCount = 0);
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
        setState(() => _enabledAutomationsCount = count);
      }
    } catch (_) {
      if (!mounted || reqId != _automationsCountReqId) return;
      if (_enabledAutomationsCount != 0) {
        setState(() => _enabledAutomationsCount = 0);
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
      setState(() => _showAutomationsView = false);
    }
    await hubNotifier.selectSession(target);
    unawaited(hubNotifier.refreshSessionTree());
  }

  Future<void> _handleSwitchNode(String nodeId) async {
    if (mounted && _showAutomationsView) {
      setState(() => _showAutomationsView = false);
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
            setState(() => _showAutomationsView = false);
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
        setState(() => _showAutomationsView = false);
      }
      await ref.read(hubControllerProvider.notifier).switchNode(evt.nodeId);
      return;
    }
    if (evt.action == 'open_session' && evt.sessionId.isNotEmpty) {
      if (_showAutomationsView) {
        setState(() => _showAutomationsView = false);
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
      await AndroidNativeBridge.syncWidgetState(
        clockFont: latestPrefs.clockFont.id,
        pinnedSessions: latestPrefs.pinnedSessions.map((e) => e.toJson()).toList(),
        summaryJson: summaryJson,
      );
    } catch (_) {
    } finally {
      _syncingWidgetSnapshot = false;
    }
  }

  Widget _buildDraftOptionsRow(
    BuildContext context,
    HubState hubState,
    HubController hubNotifier,
    bool isDark,
  ) {
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final primary = Theme.of(context).colorScheme.primary;

    final projectMap = <String, ({String workspacePath, String rootId})>{};
    for (final entry in hubState.projects.entries) {
      final lowName = entry.key.trim().toLowerCase();
      if (lowName == 'cli project' || lowName == 'default-cli-project') {
        continue;
      }
      if (entry.value.isEmpty) continue;
      final firstWithWs = entry.value.firstWhere(
        (s) => s.workspacePath.isNotEmpty,
        orElse: () => entry.value.first,
      );
      if (firstWithWs.workspacePath.isNotEmpty) {
        projectMap[entry.key] = (
          workspacePath: firstWithWs.workspacePath,
          rootId: firstWithWs.rootId.isNotEmpty ? firstWithWs.rootId : 'scratch',
        );
      }
    }

    final activeProjectLabel = hubState.draftProjectName.isNotEmpty
        ? hubState.draftProjectName
        : context.l10n.hubDefaultScratchDir;

    final isCliNode = hubState.currentNode?.engine == 'cli' ||
        hubState.selectedNodeId == 'deck';
    final effectiveDraftMode =
        (!isCliNode && hubState.selectedMode == 'accept-edits')
            ? 'auto'
            : hubState.selectedMode;
    final modeLabel = switch (effectiveDraftMode) {
      'turbo' => 'Turbo',
      'plan' => context.l10n.chatModelModePlan,
      'accept-edits' => context.l10n.chatModelModeAcceptEdits,
      _ => context.l10n.chatModelModeAuto,
    };

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        PopupMenuButton<String>(
          key: const ValueKey('draft_project_picker'),
          tooltip: context.l10n.hubSelectWorkspaceTip,
          onSelected: (value) {
            if (value == '__open_new_workspace__') {
              unawaited(_openNewProjectDialog());
              return;
            }
            if (value == '__scratch__') {
              hubNotifier.setDraftProject();
              return;
            }
            final target = projectMap[value];
            if (target != null) {
              hubNotifier.setDraftProject(
                projectName: value,
                workspacePath: target.workspacePath,
                rootId: target.rootId,
              );
            }
          },
          itemBuilder: (_) => [
            if (hubState.canWrite && hubState.selectedNodeId.isNotEmpty) ...[
              PopupMenuItem<String>(
                value: '__open_new_workspace__',
                child: Row(
                  children: [
                    Icon(Icons.create_new_folder_outlined, size: 16, color: primary),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.hubOpenNewWorkspaceMenu,
                      style: TextStyle(color: primary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
            ],
            PopupMenuItem<String>(
              value: '__scratch__',
              child: Text(context.l10n.hubDefaultScratchDir),
            ),
            for (final name in projectMap.keys)
              PopupMenuItem<String>(
                value: name,
                child: Text(name, overflow: TextOverflow.ellipsis),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: hubState.draftProjectName.isNotEmpty ? primary.withValues(alpha: 0.45) : borderColor,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: 14,
                  color: hubState.draftProjectName.isNotEmpty ? primary : textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  activeProjectLabel,
                  style: TextStyle(fontSize: 12, color: textPrimary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded, size: 15, color: textSecondary),
              ],
            ),
          ),
        ),
        PopupMenuButton<String>(
          key: const ValueKey('draft_mode_picker'),
          tooltip: context.l10n.hubSelectExecModeTip,
          onSelected: hubNotifier.setSelectedMode,
          itemBuilder: (_) {
            final lang = Localizations.localeOf(context).languageCode;
            final turboLabel = switch (lang) {
              'zh' => '极速 (Turbo · 自动执行命令)',
              'ja' => 'ターボ (Turbo · コマンド自動実行)',
              _ => 'Turbo (Auto-run commands)',
            };
            return [
              PopupMenuItem<String>(value: 'auto', child: Text(context.l10n.chatModelModeAuto)),
              PopupMenuItem<String>(value: 'turbo', child: Text(turboLabel)),
              if (isCliNode)
                PopupMenuItem<String>(value: 'accept-edits', child: Text(context.l10n.chatModelModeAcceptEdits)),
              PopupMenuItem<String>(value: 'plan', child: Text(context.l10n.chatModelModePlan)),
            ];
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune_rounded, size: 14, color: textSecondary),
                const SizedBox(width: 6),
                Text(
                  modeLabel,
                  style: TextStyle(fontSize: 12, color: textPrimary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded, size: 15, color: textSecondary),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _ensureMentionWorkspaceFiles(HubState hubState) async {
    final nodeId = hubState.selectedNodeId;
    final rootId = hubState.activeRootId.isNotEmpty ? hubState.activeRootId : 'scratch';
    final cacheKey = '$nodeId::$rootId';
    if (nodeId.isEmpty || _loadingMentionFiles || _mentionFilesCacheKey == cacheKey) {
      return;
    }
    _loadingMentionFiles = true;
    try {
      final api = ref.read(apiClientProvider);
      final tree = await api.getFileTree(nodeId, rootId);
      final collected = <String>[];
      for (final entry in tree.items) {
        if (entry.path.isNotEmpty) {
          collected.add(entry.path);
        }
      }
      if (!mounted) return;
      setState(() {
        _mentionFilesCacheKey = cacheKey;
        _mentionFilesCache = collected;
      });
    } catch (_) {
      // Non-fatal: still show session changes & recent sessions
    } finally {
      _loadingMentionFiles = false;
    }
  }

  Widget _buildAtMentionPopup({
    required TextEditingValue val,
    required HubState hubState,
    required bool isDark,
  }) {
    if (hubState.selectedNodeId.isEmpty || !hubState.canWrite) {
      return const SizedBox.shrink();
    }
    final sel = val.selection;
    final cursor = (sel.isValid && sel.baseOffset >= 0 && sel.baseOffset <= val.text.length)
        ? sel.baseOffset
        : val.text.length;
    final prefix = val.text.substring(0, cursor);

    // Leading "/" slash command workflow & node Skills menu
    final slashMatch = RegExp(r'^/([^\s]{0,24})$').firstMatch(prefix.trimLeft());
    if (slashMatch != null && !prefix.contains('\n')) {
      if (!_dismissedSlashMenu) {
        final nodeId = ref.read(hubControllerProvider).selectedNodeId;
        _ensureNodeSlashSkillsLoaded(nodeId);
        final sq = (slashMatch.group(1) ?? '').toLowerCase();
        final allCommands = <SlashCommandOption>[
          ...kBuiltinSlashCommands,
          ...(_nodeSlashSkillsCache[nodeId] ?? const <SlashCommandOption>[]),
        ];
        final matched = allCommands
            .where((c) =>
                sq.isEmpty ||
                c.command.substring(1).toLowerCase().contains(sq) ||
                c.title.toLowerCase().contains(sq) ||
                c.description.toLowerCase().contains(sq))
            .take(10)
            .toList();
        if (matched.isNotEmpty) {
          return SlashCommandPopup(
            isDark: isDark,
            query: sq,
            items: matched,
            onDismiss: () => setState(() => _dismissedSlashMenu = true),
            onSelect: (cmd) {
              final nextText = cmd.expandedPrompt;
              _inputController.value = TextEditingValue(
                text: nextText,
                selection: TextSelection.collapsed(offset: nextText.length),
              );
            },
          );
        }
      }
    } else if (_dismissedSlashMenu) {
      _dismissedSlashMenu = false;
    }

    final match = RegExp(r'(?:^|\s)@([^\s@]{0,60})$').firstMatch(prefix);
    if (match == null) {
      _dismissedMentionAnchor = -1;
      return const SizedBox.shrink();
    }
    final atOffset = prefix.lastIndexOf('@');
    if (atOffset < 0 || atOffset == _dismissedMentionAnchor) {
      return const SizedBox.shrink();
    }
    final query = (match.group(1) ?? '').trim();
    final qLow = query.toLowerCase();

    unawaited(_ensureMentionWorkspaceFiles(hubState));

    final candidates = <AtMentionCandidate>[];
    final seenPaths = <String>{};

    if (_mentionCategory == 'all' || _mentionCategory == 'file') {
      for (final f in hubState.sessionChanges.files) {
        final p = f.filePath.trim();
        if (p.isEmpty || !seenPaths.add(p)) continue;
        if (qLow.isEmpty || p.toLowerCase().contains(qLow)) {
          final norm = p.replaceAll('\\', '/');
          final base = norm.split('/').last;
          candidates.add(AtMentionCandidate(
            category: 'file',
            title: base,
            subtitle: context.l10n.hubTurnChangesSubtitle,
            insertText: '@$p',
          ));
        }
      }
      for (final p in _mentionFilesCache) {
        if (!seenPaths.add(p)) continue;
        if (qLow.isEmpty || p.toLowerCase().contains(qLow)) {
          final norm = p.replaceAll('\\', '/');
          final parts = norm.split('/');
          final base = parts.last;
          final dir = parts.length > 1 ? parts.sublist(0, parts.length - 1).join('/') : '';
          candidates.add(AtMentionCandidate(
            category: 'file',
            title: base,
            subtitle: dir,
            insertText: '@$p',
          ));
        }
      }
    }

    if (_mentionCategory == 'all' || _mentionCategory == 'session') {
      final allSessions = <(SessionItem, String)>[
        for (final s in hubState.generalSessions) (s, context.l10n.hubHistorySessionTag),
        for (final entry in hubState.projects.entries)
          for (final s in entry.value) (s, entry.key),
      ];
      final seenSids = <String>{};
      for (final (s, projLabel) in allSessions) {
        if (s.id == hubState.activeSessionId || !seenSids.add(s.id)) continue;
        final title = s.title.trim().isNotEmpty ? s.title.trim() : s.id;
        if (qLow.isEmpty ||
            title.toLowerCase().contains(qLow) ||
            s.id.toLowerCase().contains(qLow)) {
          candidates.add(AtMentionCandidate(
            category: 'session',
            title: title,
            subtitle: projLabel,
            insertText: '@session:${s.id}',
          ));
        }
      }
    }

    final limited = candidates.take(12).toList();
    return AtMentionPopup(
      isDark: isDark,
      query: query,
      selectedCategory: _mentionCategory,
      onCategoryChanged: (cat) => setState(() => _mentionCategory = cat),
      items: limited,
      onDismiss: () => setState(() => _dismissedMentionAnchor = atOffset),
      onSelect: (item) {
        final before = val.text.substring(0, atOffset);
        final after = val.text.substring(cursor);
        final inserted = '${item.insertText} ';
        final nextText = '$before$inserted$after';
        final nextCursor = before.length + inserted.length;
        _inputController.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextCursor),
        );
      },
    );
  }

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
      setState(() {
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
          setState(() {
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
        setState(() {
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
          setState(() {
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
          setState(() {
            _loadingSidePreview = false;
            _sidePreviewError = msg;
          });
        }
        return msg;
      } catch (e) {
        final msg = context.l10n.hubReadException('$e');
        if (mounted && reqId == _sidePreviewReqId) {
          setState(() {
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
      setState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 0;
        _loadingSidePreview = true;
        _sidePreviewError = null;
        _collapseSidebarIfTightForRightPanel();
      });
      try {
        final data = await hub.previewOfficeFile(rootId, relPath);
        if (!mounted || reqId != _sidePreviewReqId) return null;
        setState(() {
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
          setState(() {
            _loadingSidePreview = false;
            _sidePreviewError = msg;
          });
        }
        return msg;
      } catch (e) {
        final msg = context.l10n.hubDocPreviewException('$e');
        if (mounted && reqId == _sidePreviewReqId) {
          setState(() {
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
      setState(() {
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
      setState(() {
        if (_rightPanelOpen && _rightPanelTab == 2) {
          // 收起但保持后台 PTY 会话运行，不销毁终端
          _rightPanelOpen = false;
        } else {
          _rightPanelOpen = true;
          _rightPanelTab = 2;
          _terminalMounted = true;
          _mobileTerminalOpen = false;
          _collapseSidebarIfTightForRightPanel();
        }
      });
      return;
    }
    setState(() {
      if (_mobileTerminalOpen) {
        // 手机端收起但保持后台 PTY 会话运行
        _mobileTerminalOpen = false;
      } else {
        _mobileTerminalOpen = true;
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
    final state = ref.read(hubControllerProvider);
    if (roots.isEmpty) {
      _showSnack(context.l10n.hubNoBrowseRoots, isError: true);
      return;
    }

    final initialRoot = roots.any((r) => r.id == state.activeRootId) ? state.activeRootId : roots.first.id;
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: ResponsiveLayout.workspaceSheetConstraints(context),
      backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightBg,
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
      setState(() {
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
        setState(() {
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
    final syncing = hubState.isInitializing || hubState.isConnecting;
    final updatedAt = hubState.activeCacheUpdatedAt;
    final timeStr = updatedAt != null
        ? ' · ${updatedAt.hour.toString().padLeft(2, '0')}:${updatedAt.minute.toString().padLeft(2, '0')}'
        : '';
    final bgColor = syncing
        ? (isDark ? const Color(0xFF1A1A1F) : const Color(0xFFF4F4F6))
        : (isDark ? const Color(0xFF282114) : const Color(0xFFFFFBEB));
    final borderColor = syncing
        ? (isDark ? AppColors.darkBorder : AppColors.lightBorder)
        : (isDark ? const Color(0xFF5C461B) : const Color(0xFFFDE68A));
    final textColor = syncing
        ? (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary)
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
      backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightBg,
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
      return res.error ?? context.l10n.hubDownloadFailed;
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
          setState(() => _availableAppUpdate = nextUpdate);
        }
      },
      onSaveUrl: (newUrl) async {
        await ref.read(authControllerProvider.notifier).updateServerUrl(newUrl);
        if (mounted) {
          _showSnack(context.l10n.hubGatewaySavedToast(newUrl));
        }
      },
      onLogout: _confirmLogout,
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

  Widget _buildNodeSwitchButton(BuildContext context, HubState hubState, bool isDark) {
    if (hubState.nodes.isEmpty) return const SizedBox.shrink();
    final currentNode = hubState.currentNode ?? hubState.nodes.first;

    return PopupMenuButton<String>(
      tooltip: context.l10n.hubSwitchComputerTip,
      offset: const Offset(0, 45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: isDark ? AppColors.darkCard : AppColors.lightBg,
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
      onClose: () => setState(() => _showAutomationsView = false),
      onCountChanged: (count) {
        if (mounted && _enabledAutomationsCount != count) {
          setState(() => _enabledAutomationsCount = count);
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
          _showSnack(context.l10n.hubRefreshQuotaFailed('$err'), isError: true);
        }
      },
      canWrite: hubState.canWrite,
      canDelete: hubState.canDelete,
      allowNewSession: allowNewSession,
      onNewSession: () {
        if (_showAutomationsView) {
          setState(() => _showAutomationsView = false);
        }
        _rotateNewChatGreeting();
        ref.read(hubControllerProvider.notifier).startNewSessionDraft();
      },
      onNewSessionInProject: (projName, wsPath, rootId) {
        if (_showAutomationsView) {
          setState(() => _showAutomationsView = false);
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
        if (_showAutomationsView) {
          setState(() => _showAutomationsView = false);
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
      onOpenAutomations: () {
        setState(() {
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
          ? () => setState(() => _isSidebarCollapsed = true)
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
              setState(() {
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

  void _collapseSidebarIfTightForRightPanel() {
    if (!mounted) return;
    final screenW = MediaQuery.sizeOf(context).width;
    if (screenW < 1180.0 && !_isSidebarCollapsed) {
      _isSidebarCollapsed = true;
    }
  }

  double _computeMaxRightPanelWidth(double screenW, {required bool sidebarVisible}) {
    final sidebarW = sidebarVisible ? ResponsiveLayout.permanentSidebarWidth : 0.0;
    final byRatio = screenW * 0.72;
    final byCenterMin = screenW - sidebarW - 360.0;
    return math.max(280.0, math.min(byRatio, byCenterMin));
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
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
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
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final projectName = _showAutomationsView ? '' : _resolveActiveProjectName(hubState);
    final hasWorkspaceContent = useSideWorkspacePanel &&
        (canUseTerminal ||
            _sidePreviewFile != null ||
            hubState.sessionChanges.totalFiles > 0 ||
            _sideReviewMounted ||
            hubState.selectedNodeId.isNotEmpty);
    final terminalBgActive = _terminalMounted && !(_rightPanelOpen && _rightPanelTab == 2);
    final topInset = MediaQuery.paddingOf(context).top;

    return AnimatedContainer(
      key: const ValueKey('desktop_session_header'),
      duration: const Duration(milliseconds: 160),
      height: ResponsiveLayout.desktopHeaderHeight + topInset,
      padding: EdgeInsets.fromLTRB(18, topInset, 18, 0),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBg : AppColors.lightBg,
        border: Border(
          bottom: BorderSide(
            color: (_isChatScrolledFromTop || _showAutomationsView)
                ? borderColor
                : Colors.transparent,
            width: 1.0,
          ),
        ),
      ),
      child: Row(
        children: [
          if (_isSidebarCollapsed) ...[
            IconButton(
              key: const ValueKey('desktop_expand_sidebar_btn'),
              tooltip: context.l10n.sidebarExpand,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              icon: Icon(Icons.menu_rounded, size: 20, color: textSecondary),
              onPressed: () {
                final screenW = MediaQuery.sizeOf(context).width;
                setState(() {
                  _isSidebarCollapsed = false;
                  if (screenW < 1180.0 && _rightPanelOpen) {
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
              onPanStart: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane
                  ? (_) => DesktopWindowService.instance.startWindowDrag()
                  : null,
              onDoubleTap: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane
                  ? () => DesktopWindowService.instance.toggleMaximizeWindow()
                  : null,
              child: LayoutBuilder(
                builder: (context, headerConstraints) {
                  final tightHeader = headerConstraints.maxWidth < 150;
                  return Row(
                    children: [
                      Flexible(
                        child: Text(
                          _showAutomationsView
                              ? context.l10n.hubAutomationTask
                              : hubState.activeSessionTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            color: textPrimary,
                          ),
                        ),
                      ),
                      if (projectName.isNotEmpty && !tightHeader) ...[
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(
                            projectName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              color: textSecondary,
                            ),
                          ),
                        ),
                      ],
                      if (!hubState.isConnected && (!tightHeader || headerConstraints.maxWidth >= 16)) ...[
                        SizedBox(width: tightHeader ? 6 : 10),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hubState.isConnecting
                                ? AppColors.statusAmber(isDark)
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
          if (_isSidebarCollapsed) ...[
            _buildNodeSwitchButton(context, hubState, isDark),
            const SizedBox(width: 4),
          ],
          if (!_showAutomationsView && hubState.activeSessionId.isNotEmpty) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              icon: Icon(
                _isChatSearching ? Icons.search_off_rounded : Icons.search_rounded,
                size: 19,
                color: _isChatSearching ? primary : textSecondary,
              ),
              tooltip: context.l10n.hubSearchInChatTip,
              onPressed: () {
                if (_isChatSearching) {
                  _closeChatSearch();
                } else {
                  setState(() => _isChatSearching = true);
                }
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              icon: Icon(Icons.auto_awesome_mosaic_outlined, size: 19, color: textSecondary),
              tooltip: context.l10n.chatMenuArtifacts,
              onPressed: _openSessionArtifacts,
            ),
          ],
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
                    ? 'Switch to left/right split'
                    : 'Switch to top/bottom split',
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
                message: context.l10n.hubSwapSplitTip,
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
                    setState(() {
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
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor, width: 1.0),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.view_column_outlined,
                          size: 16,
                          color: textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          context.l10n.workspaceSplitView,
                          style: TextStyle(
                            fontSize: 13,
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
            Tooltip(
              message: _rightPanelOpen ? context.l10n.workspaceToggleCollapse : context.l10n.hubExpandWorkspaceTip,
              child: InkWell(
                key: const ValueKey('desktop_workspace_toggle_btn'),
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  if (_rightPanelOpen) {
                    setState(() => _rightPanelOpen = false);
                  } else if (_rightPanelTab == 3) {
                    setState(() {
                      _rightPanelOpen = true;
                      _collapseSidebarIfTightForRightPanel();
                    });
                  } else if (_rightPanelTab == 1) {
                    setState(() {
                      _rightPanelOpen = true;
                      _sideReviewMounted = true;
                      _collapseSidebarIfTightForRightPanel();
                    });
                  } else if (_sidePreviewFile != null && _rightPanelTab == 0) {
                    setState(() {
                      _rightPanelOpen = true;
                      _collapseSidebarIfTightForRightPanel();
                    });
                  } else if (hubState.sessionChanges.totalFiles > 0) {
                    _openChangeReview(initialScope: 'latest_turn');
                  } else if (canUseTerminal) {
                    _openTerminalPanel(hubState);
                  } else {
                    setState(() {
                      _rightPanelOpen = true;
                      _rightPanelTab = 0;
                      _collapseSidebarIfTightForRightPanel();
                    });
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: _rightPanelOpen
                        ? primary.withValues(alpha: isDark ? 0.16 : 0.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _rightPanelOpen
                          ? primary.withValues(alpha: isDark ? 0.42 : 0.36)
                          : borderColor,
                      width: 1.0,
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
            ),
          ] else if (canUseTerminal) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: context.l10n.hubTerminalTabTip,
              icon: Icon(
                Icons.terminal_rounded,
                size: 19,
                color: _mobileTerminalOpen ? primary : textSecondary,
              ),
              onPressed: () => _openTerminalPanel(hubState),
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
                setState(() {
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<HubState>(hubControllerProvider, (prev, next) {
      if (prev != null && prev.selectedNodeId != next.selectedNodeId) {
        if (mounted) {
          final switchedToOtherNode = next.selectedNodeId.isNotEmpty;
          setState(() {
            _sidePreviewReqId++;
            if (switchedToOtherNode) {
              _sidePreviewFile = null;
              _sidePreviewError = null;
              _terminalMounted = false;
              _terminalLive = false;
              _mobileTerminalOpen = false;
              _sideReviewMounted = false;
              _showAutomationsView = false;
            }
            _loadingSidePreview = false;
            if (next.selectedNodeId.isEmpty) {
              _enabledAutomationsCount = 0;
            }
          });
          if (next.selectedNodeId.isNotEmpty) {
            unawaited(_refreshAutomationsCount(next.selectedNodeId));
          }
        }
      }
      if (prev != null && prev.activeSessionId.isNotEmpty && next.activeSessionId.isEmpty) {
        _rotateNewChatGreeting();
      }
      if (next.selectedNodeId.isNotEmpty && _queuedShares.isNotEmpty) {
        unawaited(_drainQueuedShares());
      }
      _handleHubMessagesChanged(prev, next);
      if (!widget.isSecondaryPane &&
          next.pendingBackgroundCompletions.isNotEmpty) {
        final events = List<BackgroundTaskCompletionEvent>.from(
          next.pendingBackgroundCompletions,
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref
              .read(hubControllerProvider.notifier)
              .consumeBackgroundCompletions(events.last.seq);
          if (!ref
              .read(notificationPrefsProvider)
              .inAppTaskDoneBannerEnabled) {
            return;
          }
          final split = ref.read(splitWorkspaceProvider);
          final curHub = ref.read(hubControllerProvider);
          for (final event in events) {
            if (event.nodeId == curHub.selectedNodeId &&
                event.sessionId == curHub.activeSessionId) {
              continue;
            }
            if (split.isOpen) {
              final inPrimary = split.primaryNodeId == event.nodeId &&
                  split.primarySessionId == event.sessionId;
              final inSecondary = split.secondaryNodeId == event.nodeId &&
                  split.secondarySessionId == event.sessionId;
              if (inPrimary || inSecondary) continue;
            }
            TaskCompletionBanner.show(
              context,
              notice: TaskCompletionNotice(
                nodeId: event.nodeId,
                nodeName: event.nodeName,
                sessionId: event.sessionId,
                sessionTitle: event.sessionTitle,
                rootId: event.rootId,
                projectName: event.projectName,
              ),
              statusLabel: context.l10n.bannerTaskCompleted,
              actionLabel: context.l10n.bannerViewBtn,
              onJump: () => unawaited(_jumpToCompletedSession(event)),
            );
          }
        });
      }
      if (widget.isSecondaryPane) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(splitWorkspaceProvider.notifier).syncSecondaryContext(
                nodeId: next.selectedNodeId,
                sessionId: next.activeSessionId,
              );
        });
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(splitWorkspaceProvider.notifier).syncPrimaryContext(
                nodeId: next.selectedNodeId,
                sessionId: next.activeSessionId,
              );
        });
      }
      if (!widget.isSecondaryPane &&
          AndroidNativeBridge.isAndroidNative &&
          (prev == null ||
              prev.nodes.length != next.nodes.length ||
              prev.selectedNodeId != next.selectedNodeId ||
              prev.runningSessionIds.length != next.runningSessionIds.length ||
              prev.quota != next.quota)) {
        _scheduleSyncWidgetSnapshot();
      }
    });
    if (widget.isSecondaryPane) {
      ref.listen<int>(
        splitWorkspaceProvider.select((s) => s.targetRequestSeq),
        (prev, next) {
          if (prev == null || prev == next) return;
          final split = ref.read(splitWorkspaceProvider);
          final targetNode = (split.pendingTargetNodeId ?? '').trim();
          final targetSid = (split.pendingTargetSessionId ?? '').trim();
          if (targetNode.isEmpty && targetSid.isEmpty) return;
          unawaited(() async {
            final hubNotifier = ref.read(hubControllerProvider.notifier);
            if (targetNode.isNotEmpty &&
                targetNode != ref.read(hubControllerProvider).selectedNodeId) {
              await hubNotifier.switchNode(targetNode);
            }
            if (!mounted) return;
            if (targetSid.isNotEmpty) {
              await hubNotifier.selectSession(
                SessionItem(
                  id: targetSid,
                  title: (split.pendingTargetSessionTitle ?? '').trim().isNotEmpty
                      ? split.pendingTargetSessionTitle!.trim()
                      : context.l10n.hubSessionFallbackTitle,
                  rootId: (split.pendingTargetRootId ?? '').trim().isNotEmpty
                      ? split.pendingTargetRootId!.trim()
                      : 'scratch',
                ),
              );
            }
          }());
        },
      );
    }
    if (!widget.isSecondaryPane) {
      ref.listen<WidgetPrefsState>(widgetPrefsProvider, (prev, next) {
        if (AndroidNativeBridge.isAndroidNative && prev != null && prev.pinnedSessions.length != next.pinnedSessions.length) {
          _scheduleSyncWidgetSnapshot(immediate: true);
        }
      });
    }
    final hubState = ref.watch(hubControllerProvider);
    final themeState = ref.watch(themeProvider);
    final composerPrefs = ref.watch(composerPrefsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hubNotifier = ref.read(hubControllerProvider.notifier);

    final usePermanentSidebar = ResponsiveLayout.usePermanentSidebar(context);
    final showPermanentSidebar = usePermanentSidebar && !_isSidebarCollapsed;
    final splitState = ref.watch(splitWorkspaceProvider);
    final useSplitPane = splitState.canSplitByViewport;
    final useSideWorkspacePanel = ResponsiveLayout.useSideWorkspacePanel(context);
    final canUseTerminal = hubState.canWrite && hubState.selectedNodeId.isNotEmpty;
    final needsTerminalReset = !canUseTerminal &&
        (_terminalMounted || _terminalLive || _mobileTerminalOpen);
    final needsSideToMobileMigration = !useSideWorkspacePanel && _rightPanelOpen;
    final needsMobileToSideMigration = useSideWorkspacePanel && _mobileTerminalOpen;
    if (needsTerminalReset || needsSideToMobileMigration || needsMobileToSideMigration) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final curSide = ResponsiveLayout.useSideWorkspacePanel(context);
        final curHub = ref.read(hubControllerProvider);
        final curCanTerm = curHub.canWrite && curHub.selectedNodeId.isNotEmpty;
        setState(() {
          if (!curCanTerm) {
            _terminalMounted = false;
            _terminalLive = false;
            _mobileTerminalOpen = false;
            if (_rightPanelTab == 2) {
              _rightPanelTab = 0;
              _rightPanelOpen = false;
            }
          } else if (!curSide && _rightPanelOpen) {
            if (_rightPanelTab == 2 && _terminalMounted) {
              _mobileTerminalOpen = true;
            }
            _rightPanelOpen = false;
          } else if (curSide && _mobileTerminalOpen) {
            if (_terminalMounted) {
              _rightPanelOpen = true;
              _rightPanelTab = 2;
            }
            _mobileTerminalOpen = false;
          }
        });
      });
    }
    final contentMaxWidth = ResponsiveLayout.contentMaxWidth(context);

    final allMessages = hubState.messages;
    if (_lastSearchSessionId != hubState.activeSessionId) {
      _lastSearchSessionId = hubState.activeSessionId;
      _messageItemKeys.clear();
      _activeSearchMatchPos = -1;
    }
    final query = _chatSearchQuery.trim();
    final isChatSearchActive = _isChatSearching && query.isNotEmpty;
    final matchedIndices = isChatSearchActive
        ? _collectMatchedMessageIndices(allMessages, query)
        : const <int>[];
    final effectiveMatchPos = matchedIndices.isEmpty
        ? -1
        : (_activeSearchMatchPos >= 0 && _activeSearchMatchPos < matchedIndices.length)
            ? _activeSearchMatchPos
            : matchedIndices.length - 1;
    final focusedSearchMsgIdx = effectiveMatchPos >= 0 ? matchedIndices[effectiveMatchPos] : -1;
    final messages = allMessages;
    _ensureMessagesDerivedMemo(messages);
    final planSteps = _memoPlanSteps;
    final activeFocus = _memoActiveFocus;
    final turnChangesByMsgIdx = _getMemoizedTurnChanges(
      messages,
      hubState.sessionChanges.turns,
    );
    final turnDurationsByMsgIdx = _memoTurnDurations;
    final turnProcessInfo = _getMemoizedTurnProcessInfo(
      messages,
      isActiveSessionRunning: hubState.isActiveSessionRunning,
    );
    final matchedSet = matchedIndices.toSet();
    final activeTurnStartedAt = _memoActiveTurnStartedAt;
    final hasThinking = hubState.isActiveSessionRunning;
    final hasLoadMore = hubState.hasMoreMessages;
    final totalItems = messages.length + (hasThinking ? 1 : 0) + (hasLoadMore ? 1 : 0);
    final promptAnchors = _memoPromptAnchors;

    final Widget rootBody = PopScope(
      canPop: kIsWeb || widget.isSecondaryPane,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_scaffoldKey.currentState?.isDrawerOpen == true) {
          Navigator.of(context).pop();
          return;
        }
        if (_showAutomationsView) {
          setState(() => _showAutomationsView = false);
          return;
        }
        if (!useSideWorkspacePanel && _mobileTerminalOpen) {
          setState(() => _mobileTerminalOpen = false);
          return;
        }
        if (_isChatSearching) {
          _closeChatSearch();
          return;
        }
        final primaryFocus = FocusManager.instance.primaryFocus;
        if (primaryFocus != null && primaryFocus.hasPrimaryFocus) {
          primaryFocus.unfocus();
          return;
        }
        final now = DateTime.now();
        if (_lastBackPressAt == null ||
            now.difference(_lastBackPressAt!) > const Duration(seconds: 2)) {
          _lastBackPressAt = now;
          _showSnack(context.l10n.hubBackTwiceExit);
          return;
        }
        SystemNavigator.pop();
      },
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
        drawer: usePermanentSidebar
            ? null
            : _buildSidebar(hubState, hubNotifier, themeState, isDark, isPermanent: false),
      onDrawerChanged: (isOpen) {
        if (isOpen) {
          hubNotifier.refreshNodes();
          hubNotifier.fetchQuota();
          unawaited(hubNotifier.fetchModels());
          unawaited(_refreshAutomationsCount());
        }
      },
      appBar: usePermanentSidebar
          ? null
          : AppBar(
              backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
              elevation: 0,
              scrolledUnderElevation: 0,
              flexibleSpace: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane
                  ? GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onPanStart: (_) => DesktopWindowService.instance.startWindowDrag(),
                      onDoubleTap: () => DesktopWindowService.instance.toggleMaximizeWindow(),
                      child: const SizedBox.expand(),
                    )
                  : null,
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(0.5),
                child: Container(
                  height: 0.5,
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              title: Builder(
                builder: (context) {
                  final currentNode = hubState.currentNode;
                  final canSwitchNodes = hubState.nodes.length > 1;
                  final isConnected = hubState.isConnected;
                  final isConnecting = hubState.isConnecting;
                  final dotColor = !isConnected
                      ? (isConnecting
                          ? AppColors.statusAmber(isDark)
                          : AppColors.statusRed(isDark))
                      : ((currentNode?.engineAlive ?? true)
                          ? AppColors.statusGreen(isDark)
                          : AppColors.statusAmber(isDark));
                  final nodeTitle = currentNode?.name ?? hubState.selectedNodeId;
                  final engineLabel = currentNode == null
                      ? ''
                      : (currentNode.engine == 'cli' ? 'CLI' : 'IDE');
                  final subLabel = !isConnected
                      ? (nodeTitle.isNotEmpty
                          ? '$nodeTitle · ${isConnecting ? context.l10n.hubStreamConnecting : context.l10n.hubDisconnected}'
                          : (isConnecting ? context.l10n.hubStreamConnecting : context.l10n.hubDisconnected))
                      : (nodeTitle.isNotEmpty
                          ? (engineLabel.isNotEmpty ? '$nodeTitle · $engineLabel' : nodeTitle)
                          : '');

                  Widget? subtitleRow;
                  if (subLabel.isNotEmpty) {
                    final innerRow = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: dotColor,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            subLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                        ),
                        if (canSwitchNodes && isConnected) ...[
                          const SizedBox(width: 2),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 13,
                            color: isDark
                                ? AppColors.darkTextTertiary
                                : AppColors.lightTextTertiary,
                          ),
                        ],
                      ],
                    );

                    subtitleRow = canSwitchNodes
                        ? PopupMenuButton<String>(
                            key: const ValueKey('mobile_appbar_node_switch'),
                            tooltip: context.l10n.hubQuickSwitchNodeTip,
                            padding: EdgeInsets.zero,
                            offset: const Offset(0, 24),
                            color: isDark ? AppColors.darkCard : AppColors.lightBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                              ),
                            ),
                            onOpened: () => hubNotifier.refreshNodes(),
                            onSelected: _handleSwitchNode,
                            itemBuilder: (_) {
                              return hubState.nodes.map((node) {
                                final isSelected = node.id == hubState.selectedNodeId;
                                final isDeck = node.id == 'deck';
                                final nodeDot = !node.isOnline
                                    ? AppColors.statusRed(isDark)
                                    : (node.engineAlive
                                        ? AppColors.statusGreen(isDark)
                                        : AppColors.statusAmber(isDark));
                                return PopupMenuItem<String>(
                                  value: node.id,
                                  height: 40,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: nodeDot,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        isDeck
                                            ? Icons.videogame_asset_rounded
                                            : Icons.desktop_windows_rounded,
                                        size: 16,
                                        color: isSelected
                                            ? Theme.of(context).colorScheme.primary
                                            : (isDark
                                                ? AppColors.darkTextSecondary
                                                : AppColors.lightTextSecondary),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          node.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isSelected
                                                ? FontWeight.w600
                                                : FontWeight.normal,
                                            color: isDark
                                                ? AppColors.darkTextPrimary
                                                : AppColors.lightTextPrimary,
                                          ),
                                        ),
                                      ),
                                      if (isSelected)
                                        Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                    ],
                                  ),
                                );
                              }).toList();
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(top: 1, bottom: 1, right: 4),
                              child: innerRow,
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: innerRow,
                          );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _showAutomationsView
                            ? context.l10n.hubAutomationTask
                            : hubState.activeSessionTitle,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitleRow != null) subtitleRow,
                    ],
                  );
                },
              ),
              actions: [
                if (!_showAutomationsView && hubState.activeSessionId.isNotEmpty) ...[
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(_isChatSearching ? Icons.search_off_rounded : Icons.search_rounded, size: 20),
                    tooltip: context.l10n.hubSearchInChatTip,
                    onPressed: () {
                      if (_isChatSearching) {
                        _closeChatSearch();
                      } else {
                        setState(() => _isChatSearching = true);
                      }
                    },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 20),
                    tooltip: context.l10n.chatMenuArtifacts,
                    onPressed: _openSessionArtifacts,
                  ),
                ],
                if (canUseTerminal)
                  Builder(
                    builder: (context) {
                      final terminalExpanded = _mobileTerminalOpen;
                      final terminalBgActive = _terminalMounted && !terminalExpanded;
                      return IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              Icons.terminal_rounded,
                              size: 20,
                              color: terminalExpanded
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                            if (terminalBgActive)
                              Positioned(
                                right: -2,
                                top: -2,
                                child: Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _terminalLive
                                        ? AppColors.statusGreen(isDark)
                                        : AppColors.statusAmber(isDark),
                                    border: Border.all(
                                      color: isDark ? AppColors.darkBg : AppColors.lightBg,
                                      width: 1.2,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        tooltip: terminalExpanded
                            ? context.l10n.hubCollapseTermTip
                            : (terminalBgActive
                                ? (_terminalLive ? context.l10n.hubExpandRunningTermTip : context.l10n.hubExpandClosedTermTip)
                                : context.l10n.hubTerminalTabTip),
                        onPressed: () => _openTerminalPanel(hubState),
                      );
                    },
                  ),
                if (splitState.isOpen && widget.isSecondaryPane)
                  IconButton(
                    key: const ValueKey('split_pane_close_btn'),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: context.l10n.hubCloseSplitTip,
                    onPressed: () =>
                        ref.read(splitWorkspaceProvider.notifier).closeSplit(),
                  )
                else if (splitState.isOpen && !widget.isSecondaryPane) ...[
                  IconButton(
                    key: const ValueKey('split_pane_axis_btn'),
                    icon: Icon(
                      splitState.splitAxis == Axis.vertical
                          ? Icons.vertical_split_rounded
                          : Icons.horizontal_split_rounded,
                      size: 20,
                    ),
                    tooltip: splitState.splitAxis == Axis.vertical
                        ? 'Switch to left/right split'
                        : 'Switch to top/bottom split',
                    onPressed: () =>
                        ref.read(splitWorkspaceProvider.notifier).toggleSplitAxis(),
                  ),
                  IconButton(
                    key: const ValueKey('split_pane_swap_btn'),
                    icon: Icon(
                      splitState.splitAxis == Axis.vertical
                          ? Icons.swap_vert_rounded
                          : Icons.swap_horiz_rounded,
                      size: 20,
                    ),
                    tooltip: context.l10n.hubSwapSplitTip,
                    onPressed: () =>
                        ref.read(splitWorkspaceProvider.notifier).toggleSwapSides(),
                  ),
                ],
                if (DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane) ...[
                  ..._buildDesktopWindowControlWidgets(
                    hubState: hubState,
                    isDark: isDark,
                    primary: Theme.of(context).colorScheme.primary,
                    textSecondary: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                    includeLeadingDivider: true,
                    includeUtilityButtons: MediaQuery.sizeOf(context).width >= 520.0,
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
      body: Stack(
        children: [
          Row(
            children: [
              if (showPermanentSidebar)
                RepaintBoundary(
                  child: _buildSidebar(
                    hubState,
                    hubNotifier,
                    themeState,
                    isDark,
                    isPermanent: true,
                  ),
                ),
          Expanded(
            child: Column(
              children: [
                if (usePermanentSidebar)
                  _buildDesktopSessionHeader(
                    context: context,
                    hubState: hubState,
                    isDark: isDark,
                    canUseTerminal: canUseTerminal,
                    useSideWorkspacePanel: useSideWorkspacePanel,
                    useSplitPane: useSplitPane,
                    isSplitPaneOpen: splitState.isOpen,
                  ),
                Expanded(
                  child: _showAutomationsView
                      ? _buildAutomationsBody(hubState, isDark)
                      : Column(
                          children: [
          if (hubState.nodePowerStatus != null && hubState.nodePowerStatus!.enabled)
            NodePowerBanner(
              nodeName: hubState.currentNode?.name ?? hubState.selectedNodeId,
              status: hubState.nodePowerStatus!,
              isDark: isDark,
              isUpdating: hubState.isUpdatingNodePower,
              maxContentWidth: contentMaxWidth,
              onCancel: () async {
                final err = await hubNotifier.cancelNodePower();
                if (err != null && context.mounted) {
                  AppTopToast.show(context, err, isError: true);
                }
              },
            ),
          if (_isChatSearching)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                border: Border(
                  bottom: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.lightBorder),
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: Row(
                    children: [
                      const Icon(Icons.search_rounded, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _chatSearchController,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          onChanged: (val) => _onChatSearchQueryChanged(
                            val,
                            allMessages,
                            hasThinking,
                            hasLoadMore,
                          ),
                          onSubmitted: (_) => _stepSearchMatch(
                            delta: -1,
                            allMessages: allMessages,
                            matchedIndices: matchedIndices,
                            hasThinking: hasThinking,
                            hasLoadMore: hasLoadMore,
                          ),
                          style: TextStyle(fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: context.l10n.hubSearchInChatHint,
                            hintStyle: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black38),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      if (query.isNotEmpty) ...[
                        if (hasLoadMore)
                          TextButton(
                            onPressed: _isSearchingEarlierInChat
                                ? null
                                : () => _handleSearchEarlierInChat(
                                      query: query,
                                      hubNotifier: hubNotifier,
                                      hubState: hubState,
                                    ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              _isSearchingEarlierInChat ? context.l10n.hubSearchingOlder : context.l10n.hubSearchOlder,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Text(
                            matchedIndices.isEmpty
                                ? '0/0'
                                : '${effectiveMatchPos + 1}/${matchedIndices.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: matchedIndices.isEmpty
                                  ? (isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626))
                                  : (isDark ? Colors.white70 : Colors.black54),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: context.l10n.hubSearchPrevTip,
                          icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          onPressed: matchedIndices.isEmpty
                              ? null
                              : () => _stepSearchMatch(
                                    delta: -1,
                                    allMessages: allMessages,
                                    matchedIndices: matchedIndices,
                                    hasThinking: hasThinking,
                                    hasLoadMore: hasLoadMore,
                                  ),
                        ),
                        IconButton(
                          tooltip: context.l10n.hubSearchNextTip,
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          onPressed: matchedIndices.isEmpty
                              ? null
                              : () => _stepSearchMatch(
                                    delta: 1,
                                    allMessages: allMessages,
                                    matchedIndices: matchedIndices,
                                    hasThinking: hasThinking,
                                    hasLoadMore: hasLoadMore,
                                  ),
                        ),
                      ],
                      IconButton(
                        tooltip: context.l10n.hubSearchCloseTip,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: _closeChatSearch,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (planSteps.isNotEmpty)
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: contentMaxWidth),
                child: SessionStepsBar(steps: planSteps, isDark: isDark),
              ),
            ),
          if (hubState.isShowingCachedData && messages.isNotEmpty)
            _buildCachedSessionBanner(hubState, hubNotifier, isDark, contentMaxWidth),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusScope.of(context).unfocus(),
              child: (hubState.isLoadingMessages || (hubState.isInitializing && messages.isEmpty))
                  ? ChatLoadingSkeleton(
                      isDark: isDark,
                      maxContentWidth: contentMaxWidth,
                      statusText: hubState.isInitializing ? context.l10n.hubRestoringSession : null,
                    )
                  : messages.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if ((_isChatSearching && query.isNotEmpty) ||
                                    hubState.selectedNodeId.isEmpty ||
                                    hubState.activeSessionId.isNotEmpty) ...[
                                  Text(
                                    (_isChatSearching && query.isNotEmpty)
                                        ? context.l10n.hubChatSearchEmpty(_chatSearchQuery)
                                        : hubState.selectedNodeId.isEmpty
                                            ? context.l10n.hubNoConfiguredNodes
                                            : context.l10n.hubEmptyPromptHint,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: isDark
                                          ? AppColors.darkTextPrimary
                                          : AppColors.lightTextPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      height: 1.4,
                                    ),
                                  ),
                                ] else if (hubState.nodes.isEmpty && !hubState.isInitializing) ...[
                                  Container(
                                    key: const ValueKey('hub_no_nodes_card'),
                                    padding: const EdgeInsets.all(18),
                                    decoration: BoxDecoration(
                                      color: isDark ? AppColors.darkCard : AppColors.lightCard,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.devices_rounded,
                                          size: 32,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          context.l10n.hubNoNodesTitle,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          context.l10n.hubNoNodesDesc,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                            fontSize: 13,
                                            height: 1.45,
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 8,
                                          alignment: WrapAlignment.center,
                                          children: [
                                            FilledButton.icon(
                                              onPressed: () => _showSettingsDialog(
                                                initialCategory: SettingsCategory.node,
                                              ),
                                              icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                                              label: Text(context.l10n.hubNoNodesPairBtn),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () => showOnboardingWizardDialog(
                                                context,
                                                allowAdminBootstrap: false,
                                              ),
                                              icon: const Icon(Icons.explore_outlined, size: 16),
                                              label: Text(context.l10n.onboardingSettingsAction),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ] else ...[
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    child: Text(
                                      _resolvedGreeting(context.l10n),
                                      key: ValueKey(_greetingIndex),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: isDark
                                            ? AppColors.darkTextPrimary
                                            : AppColors.lightTextPrimary,
                                        fontSize: 21,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -0.3,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  _buildDraftOptionsRow(context, hubState, hubNotifier, isDark),
                                ],
                              ],
                            ),
                          ),
                        )
                      : Stack(
                          children: [
                            NotificationListener<UserScrollNotification>(
                              onNotification: (notification) {
                                if (notification.direction != ScrollDirection.idle) {
                                  _scrollOpSeq++;
                                }
                                return false;
                              },
                              child: NotificationListener<ScrollMetricsNotification>(
                                onNotification: (notification) {
                                  _syncScrollIndicators(notification.metrics);
                                  return false;
                                },
                                child: LayoutBuilder(
                                  builder: (ctx, constraints) {
                                    final h = constraints.maxHeight;
                                    final topStop = (h > 40 ? 14.0 / h : 0.04).clamp(0.0, 0.2);
                                    final bottomStop = (h > 40 ? (h - 16.0) / h : 0.96).clamp(0.8, 1.0);
                                    return ShaderMask(
                                      blendMode: BlendMode.dstIn,
                                      shaderCallback: (bounds) => LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: const [
                                          Colors.transparent,
                                          Colors.black,
                                          Colors.black,
                                          Colors.transparent,
                                        ],
                                        stops: [0.0, topStop, bottomStop, 1.0],
                                      ).createShader(bounds),
                                      child: ListView.builder(
                                  key: _chatListViewportKey,
                                  controller: _scrollController,
                                  cacheExtent: isChatSearchActive ? 1800 : null,
                                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                                  itemCount: totalItems,
                                  itemBuilder: (ctx, idx) {
                                    Widget rowChild;
                                    if (hasLoadMore && idx == 0) {
                                      rowChild = Padding(
                                        padding: const EdgeInsets.only(bottom: 14),
                                        child: Center(
                                          child: TextButton.icon(
                                            onPressed: hubState.isLoadingMore
                                                ? null
                                                : () => _handleLoadEarlierMessages(hubNotifier),
                                            icon: hubState.isLoadingMore
                                                ? const SizedBox(
                                                    width: 14,
                                                    height: 14,
                                                    child: CircularProgressIndicator(strokeWidth: 2),
                                                  )
                                                : const Icon(Icons.history_rounded, size: 16),
                                            label: Text(
                                              hubState.isLoadingMore ? context.l10n.hubLoadingText : context.l10n.hubLoadMoreMessages,
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                          ),
                                        ),
                                      );
                                    } else {
                                      final msgIdx = hasLoadMore ? idx - 1 : idx;
                                      if (msgIdx < messages.length) {
                                        Widget buildCardForIndex(
                                          int targetIdx, {
                                          required bool showFooterMeta,
                                          required bool isProcessStep,
                                        }) {
                                          final targetMsg = messages[targetIdx];
                                          final targetMsgId = chatMessageIdentity(targetMsg);
                                          final targetTurnChanges = turnChangesByMsgIdx[targetIdx];
                                          final turnFeedbackArtifacts = (!isProcessStep && !targetMsg.isUser)
                                              ? () {
                                                  final turnTools = <ToolCallItem>[];
                                                  var startK = targetIdx;
                                                  while (startK > 0 && !messages[startK - 1].isUser) {
                                                    startK -= 1;
                                                  }
                                                  for (var k = startK; k <= targetIdx; k++) {
                                                    turnTools.addAll(messages[k].toolCalls);
                                                  }
                                                  return extractFeedbackArtifacts(turnTools);
                                                }()
                                              : const <FeedbackArtifactRequest>[];
                                          final hasLaterUserMsg = messages.skip(targetIdx + 1).any((m) => m.isUser);
                                          final canProceedFeedback = !isProcessStep &&
                                              !targetMsg.isUser &&
                                              !hasLaterUserMsg &&
                                              hubState.canWrite &&
                                              !hubState.isActiveSessionRunning;
                                          final card = MessageCard(
                                            key: ValueKey(targetMsgId),
                                              msg: targetMsg,
                                              isDark: isDark,
                                              nodeName: hubState.currentNode?.name ?? '',
                                              searchQuery: isChatSearchActive ? query : '',
                                              isFocusedSearchMatch:
                                                  isChatSearchActive && targetIdx == focusedSearchMsgIdx,
                                              isJumpHighlighted:
                                                  targetMsgId == _jumpHighlightedMsgKey,
                                              showFooterMeta: showFooterMeta,
                                              isProcessStep: isProcessStep,
                                              resolveMediaUrl: (p) => hubNotifier.resolveMediaUrl(p),
                                              mediaHeaders: hubNotifier.mediaHeaders,
                                              onOpenFile: (p, {filename}) =>
                                                  _openChatFile(p, filename: filename),
                                              onDownloadFile: (p, {filename}) =>
                                                  _downloadFile(p, filename: filename),
                                              onOpenUrl: PlatformBridge.openExternalUrl,
                                              onOpenMediaExternal: (p) => _openMediaExternal(p),
                                              onOpenEditDiff: (filePath, stepIdx) => _openChangeReview(
                                                initialFilePath: filePath,
                                                initialStepIndex: stepIdx,
                                                initialScope: 'step',
                                              ),
                                              onOpenToolDetail: _openToolDetail,
                                              onAddQuote: _addDraftQuote,
                                              onSubmitQuickReply:
                                                  hubState.canWrite ? _submitAskQuestionReply : null,
                                              onRemotePluginSignIn: (hubState.canWrite &&
                                                      hubState.selectedNodeId.isNotEmpty)
                                                  ? (pluginInfo) async {
                                                      final nodeId = hubState.selectedNodeId;
                                                      final api = ref.read(apiClientProvider);
                                                      final ok = await showRemoteOAuthDialog(
                                                        context,
                                                        isDark: isDark,
                                                        title: pluginInfo.displayName,
                                                        onStartOAuth: () => api.startNodeRemoteOAuth(
                                                          nodeId,
                                                          name: pluginInfo.catalogId,
                                                          targetType: 'auto',
                                                        ),
                                                        onCompleteOAuth: ({
                                                          required String targetType,
                                                          required String resolvedName,
                                                          required String codeOrUrl,
                                                        }) =>
                                                            api.completeNodeRemoteOAuth(
                                                          nodeId,
                                                          name: resolvedName,
                                                          targetType: targetType,
                                                          codeOrUrl: codeOrUrl,
                                                        ),
                                                      );
                                                      if (ok && mounted) {
                                                        _showSnack(context.l10n.wsExtPluginAuthDoneToast(pluginInfo.displayName));
                                                      }
                                                      return ok;
                                                    }
                                                  : null,
                                              turnChanges: targetTurnChanges,
                                              turnFeedbackArtifacts: turnFeedbackArtifacts,
                                              canProceedFeedback: canProceedFeedback,
                                              turnDuration: turnDurationsByMsgIdx[targetIdx],
                                              modelLabel: targetMsg.model.isNotEmpty
                                                  ? formatModelDisplayName(
                                                      targetMsg.model,
                                                      hubState.availableModels,
                                                    )
                                                  : '',
                                              onSwitchModel: hubState.canWrite
                                                  ? () => _showModelPicker(hubState, hubNotifier, isDark)
                                                  : null,
                                              onOpenTurnReview: targetTurnChanges == null
                                                  ? null
                                                  : () => _openChangeReview(
                                                        initialTurnId: targetTurnChanges.turnId,
                                                        initialSessionChangesOverride:
                                                            targetTurnChanges.toChangesData(
                                                          sessionId: hubState.activeSessionId,
                                                        ),
                                                        initialScope: 'turn',
                                                      ),
                                              onOpenTurnFile: targetTurnChanges == null
                                                  ? null
                                                  : (f) => _openChangeReview(
                                                        initialFilePath: f.filePath,
                                                        initialTurnId: targetTurnChanges.turnId,
                                                        initialSessionChangesOverride:
                                                            targetTurnChanges.toChangesData(
                                                          sessionId: hubState.activeSessionId,
                                                        ),
                                                        initialScope: 'turn',
                                                      ),
                                              onRewindHere: (targetMsg.isUser &&
                                                      hubState.supportsRewind &&
                                                      hubState.canWrite &&
                                                      !isProcessStep &&
                                                      targetMsg.stepIndex >= 0)
                                                  ? () => showRewindSheet(
                                                        context,
                                                        isDark: isDark,
                                                        stepIndex: targetMsg.stepIndex,
                                                        messagePreview: targetMsg.content,
                                                        trailingCount:
                                                            (hubState.messages.length - 1 - targetIdx)
                                                                .clamp(0, 9999),
                                                        loadPreview: () =>
                                                            hubNotifier.getRevertPreview(targetMsg.stepIndex),
                                                        onConfirm: (conversationOnly) async {
                                                          final err = await hubNotifier.revertSessionToStep(
                                                            targetMsg.stepIndex,
                                                            conversationOnly: conversationOnly,
                                                          );
                                                          if (err == null && mounted) {
                                                            final draft = extractComposerDraftFromMessage(targetMsg);
                                                            _inputController.text = draft.text;
                                                            _inputController.selection = TextSelection.collapsed(
                                                              offset: draft.text.length,
                                                            );
                                                            hubNotifier.restorePendingAttachments(draft.attachments);
                                                            _showSnack(
                                                              conversationOnly
                                                                  ? context.l10n.hubRewoundChatOnly
                                                                  : context.l10n.hubRewoundWithCode,
                                                            );
                                                          }
                                                          return err;
                                                        },
                                                      )
                                                  : null,
                                              onForkHere: (!targetMsg.isUser &&
                                                      targetIdx == messages.length - 1 &&
                                                      hubState.supportsRewind &&
                                                      hubState.canWrite &&
                                                      !isProcessStep &&
                                                      !hubState.isActiveSessionRunning)
                                                  ? () async {
                                                      final err = await hubNotifier.forkActiveSession();
                                                      if (!mounted) return;
                                                      if (err != null) {
                                                        _showSnack(err, isError: true);
                                                      } else {
                                                        _showSnack('Forked');
                                                      }
                                                    }
                                                  : null,
                                              onRetryHere: (!targetMsg.isUser &&
                                                      hubState.supportsRewind &&
                                                      hubState.canWrite &&
                                                      !isProcessStep &&
                                                      !hubState.isActiveSessionRunning)
                                                  ? () {
                                                      AgentMessage? prevUserMsg;
                                                      for (var i = targetIdx - 1; i >= 0; i--) {
                                                        if (messages[i].isUser) {
                                                          prevUserMsg = messages[i];
                                                          break;
                                                        }
                                                      }
                                                      if (prevUserMsg == null ||
                                                          prevUserMsg.stepIndex < 0 ||
                                                          prevUserMsg.content.trim().isEmpty) {
                                                        _showSnack(context.l10n.hubRetryNoUserMsg);
                                                        return;
                                                      }
                                                      _confirmAndRetryTurn(
                                                        context,
                                                        hubNotifier: hubNotifier,
                                                        isDark: isDark,
                                                        userMsg: prevUserMsg,
                                                      );
                                                    }
                                                  : null,
                                            );
                                          return KeyedSubtree(
                                            key: _messageKeyFor(targetMsgId),
                                            child: RepaintBoundary(child: card),
                                          );
                                        }

                                        final leadGroup = turnProcessInfo.groupsByLeadIdx[msgIdx];
                                        if (leadGroup != null) {
                                          final groupId =
                                              '${hubState.activeSessionId}:${chatMessageIdentity(messages[leadGroup.leadIdx])}';
                                          final hasSearchHit = isChatSearchActive &&
                                              leadGroup.stepIndices.any(matchedSet.contains);
                                          final isExpanded = _processGroupExpandOverrides[groupId] ??
                                              (leadGroup.forceExpanded || hasSearchHit);
                                          final isGroupRunning = hasThinking &&
                                              leadGroup.stepIndices.isNotEmpty &&
                                              !messages
                                                  .skip(leadGroup.stepIndices.last + 1)
                                                  .any((m) => !m.isUser && m.status == 'DONE');
                                          rowChild = RepaintBoundary(
                                            child: TurnProcessFoldCard(
                                              key: ValueKey('proc_$groupId'),
                                              stepCount: leadGroup.stepCount,
                                              toolCount: leadGroup.totalToolCalls,
                                              previewText: leadGroup.previewText,
                                              isExpanded: isExpanded,
                                              isDark: isDark,
                                              isRunning: isGroupRunning,
                                              highlightMatch: hasSearchHit && !isExpanded,
                                              onToggle: () {
                                                setState(() {
                                                  _processGroupExpandOverrides[groupId] = !isExpanded;
                                                });
                                              },
                                              children: isExpanded
                                                  ? [
                                                      for (final stepIdx in leadGroup.stepIndices)
                                                        buildCardForIndex(
                                                          stepIdx,
                                                          showFooterMeta: false,
                                                          isProcessStep: true,
                                                        ),
                                                    ]
                                                  : const <Widget>[],
                                            ),
                                          );
                                        } else if (turnProcessInfo.isProcessStep(msgIdx)) {
                                          rowChild = const SizedBox.shrink();
                                        } else {
                                          final isIntermediate =
                                              turnProcessInfo.isIntermediateStep(msgIdx);
                                          rowChild = buildCardForIndex(
                                            msgIdx,
                                            showFooterMeta: !isIntermediate,
                                            isProcessStep: isIntermediate,
                                          );
                                        }
                                      } else {
                                        rowChild = Align(
                                          alignment: Alignment.centerLeft,
                                          child: LiveThinkingIndicator(
                                            isDark: isDark,
                                            focusText: hubState.isCreatingSession
                                                ? context.l10n.hubCreatingAndSending
                                                : activeFocus,
                                            startedAt: activeTurnStartedAt,
                                          ),
                                        );
                                      }
                                    }
                                      return Center(
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(maxWidth: contentMaxWidth),
                                          child: rowChild,
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                            if (promptAnchors.length >= 3)
                              PromptJumpRail(
                                anchors: promptAnchors,
                                activeAnchorIndex: _activePromptAnchorIdx.clamp(0, promptAnchors.length - 1),
                                hasMoreHistory: hasLoadMore,
                                isLoadingMore: hubState.isLoadingMore,
                                isDark: isDark,
                                isMobile: !ResponsiveLayout.isTabletOrLarger(context),
                                isScrolling: _isRailScrolling,
                                onLoadMoreHistory: () => _handleLoadEarlierMessages(hubNotifier),
                                onJumpToAnchor: (anchor) => _jumpToPromptAnchor(
                                  messages: messages,
                                  promptAnchors: promptAnchors,
                                  anchor: anchor,
                                  hasThinking: hasThinking,
                                  hasLoadMore: hasLoadMore,
                                  highlightJump: true,
                                  animated: true,
                                ),
                              ),
                            Positioned(
                              bottom: 14,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 190),
                                  switchInCurve: Curves.easeOutBack,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, anim) => FadeTransition(
                                    opacity: anim,
                                    child: SlideTransition(
                                      position: Tween<Offset>(
                                        begin: const Offset(0, 0.35),
                                        end: Offset.zero,
                                      ).animate(anim),
                                      child: ScaleTransition(
                                        scale: Tween<double>(begin: 0.88, end: 1.0).animate(anim),
                                        child: child,
                                      ),
                                    ),
                                  ),
                                  child: (_showScrollToBottom || _hasUnreadNewMessages)
                                      ? TactileScale(
                                          key: const ValueKey('chat_scroll_floating_visible'),
                                          child: Tooltip(
                                            message: _hasUnreadNewMessages ? context.l10n.hubScrollNewMsgTip : context.l10n.hubScrollBottomTip,
                                            child: InkWell(
                                              key: const ValueKey('chat_scroll_floating_btn'),
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                _handleFloatingScrollButtonTap();
                                              },
                                              borderRadius: BorderRadius.circular(999),
                                              child: Stack(
                                                clipBehavior: Clip.none,
                                                children: [
                                                  Container(
                                                    width: 36,
                                                    height: 36,
                                                    decoration: BoxDecoration(
                                                      color: (isDark
                                                              ? AppColors.darkCard
                                                              : Colors.white)
                                                          .withValues(alpha: 0.90),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: _hasUnreadNewMessages
                                                            ? Theme.of(context)
                                                                .colorScheme
                                                                .primary
                                                                .withValues(alpha: 0.50)
                                                            : (isDark
                                                                ? AppColors.darkBorder
                                                                : AppColors.lightBorder),
                                                        width: 1.0,
                                                      ),
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: Colors.black.withValues(
                                                            alpha: isDark ? 0.30 : 0.08,
                                                          ),
                                                          blurRadius: 10,
                                                          offset: const Offset(0, 3),
                                                        ),
                                                      ],
                                                    ),
                                                    alignment: Alignment.center,
                                                    child: Icon(
                                                      Icons.arrow_downward_rounded,
                                                      size: 17,
                                                      color: isDark
                                                          ? AppColors.darkTextPrimary
                                                          : AppColors.lightTextPrimary,
                                                    ),
                                                  ),
                                                  if (_hasUnreadNewMessages)
                                                    Positioned(
                                                      key: const ValueKey('chat_scroll_unread_dot'),
                                                      right: 0,
                                                      top: 0,
                                                      child: Container(
                                                        width: 8,
                                                        height: 8,
                                                        decoration: BoxDecoration(
                                                          color: Theme.of(context).colorScheme.primary,
                                                          shape: BoxShape.circle,
                                                          border: Border.all(
                                                            color: isDark
                                                                ? AppColors.darkCard
                                                                : Colors.white,
                                                            width: 1.5,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(
                                          key: ValueKey('chat_scroll_floating_hidden'),
                                        ),
                                ),
                              ),
                            ),
                          ],
                        ),
            ),
          ),
          BottomInputBar(
            inputController: _inputController,
            isConnected: hubState.selectedNodeId.isNotEmpty,
            isThinking: hubState.isActiveSessionRunning,
            canWrite: hubState.canWrite,
            isDark: isDark,
            maxContentWidth: contentMaxWidth,
            queueMode: composerPrefs.queueMode,
            sendKey: composerPrefs.sendKey,
            approvalBar: hubState.pendingApprovals.isNotEmpty
                ? ToolApprovalDock(
                    approvals: hubState.pendingApprovals,
                    resolvingIds: hubState.resolvingApprovalIds,
                    canWrite: hubState.canWrite,
                    isDark: isDark,
                    onResolve: (
                      item, {
                      required bool allow,
                      String scope = 'once',
                      String denyReason = '',
                      String? editedTarget,
                    }) =>
                        hubNotifier.resolveToolApproval(
                      item,
                      allow: allow,
                      scope: scope,
                      denyReason: denyReason,
                      editedTarget: editedTarget,
                    ),
                  )
                : null,
            changesBar: hubState.sessionChanges.totalFiles > 0
                ? SessionChangesBar(
                    changes: hubState.sessionChanges,
                    pendingCommentCount: _commentsForSession(hubState.activeSessionId).length,
                    isDark: isDark,
                    embeddedInComposer: true,
                    onOpenReview: () => _openChangeReview(initialScope: 'latest_turn'),
                    onOpenFile: (f) => _openChangeReview(
                      initialFilePath: f.filePath,
                      initialScope: 'latest_turn',
                    ),
                  )
                : null,
            queueBar: hubState.sessionQueue.items.isNotEmpty
                ? SessionQueueBar(
                    queue: hubState.sessionQueue,
                    isDark: isDark,
                    canWrite: hubState.canWrite,
                    onTogglePause: (paused) async {
                      final err = await hubNotifier.setSessionQueuePaused(paused);
                      if (err != null) _showSnack(err, isError: true);
                    },
                    onEditItem: (itemId, newContent) async {
                      final err = await hubNotifier.updateQueuedMessage(itemId, newContent);
                      if (err != null) _showSnack(err, isError: true);
                    },
                    onDeleteItem: (itemId) async {
                      final err = await hubNotifier.deleteQueuedMessage(itemId);
                      if (err != null) _showSnack(err, isError: true);
                    },
                    onSendNow: (itemId) async {
                      final err = await hubNotifier.sendQueuedMessageNow(itemId);
                      if (err != null) _showSnack(err, isError: true);
                    },
                    onClearAll: () async {
                      final err = await hubNotifier.clearSessionQueue();
                      if (err != null) _showSnack(err, isError: true);
                    },
                  )
                : null,
            outboxBar: hubState.activeSessionOutbox.isNotEmpty
                ? OfflineOutboxBar(
                    items: hubState.activeSessionOutbox,
                    isDark: isDark,
                    isFlushing: hubState.isFlushingOutbox,
                    onRetryAll: () async {
                      final err = await hubNotifier.flushOfflineOutbox(manual: true);
                      if (err != null) _showSnack(err, isError: true);
                    },
                    onRetryItem: (itemId) async {
                      final err = await hubNotifier.flushOfflineOutbox(
                        manual: true,
                        onlyItemId: itemId,
                      );
                      if (err != null) _showSnack(err, isError: true);
                    },
                    onEditItem: (itemId, newContent) =>
                        hubNotifier.editOfflineOutboxItem(itemId, newContent),
                    onDeleteItem: (itemId) => hubNotifier.removeOfflineOutboxItem(itemId),
                    onClearAll: () => hubNotifier.clearActiveOfflineOutbox(),
                  )
                : null,
            mentionBar: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _inputController,
              builder: (_, val, __) => _buildAtMentionPopup(
                val: val,
                hubState: hubState,
                isDark: isDark,
              ),
            ),
            quoteBar: _quotesForSession(hubState.activeSessionId).isNotEmpty
                ? QuoteDraftBar(
                    items: _quotesForSession(hubState.activeSessionId),
                    isDark: isDark,
                    onEditItem: _editDraftQuote,
                    onRemoveItem: _removeDraftQuote,
                    onClearAll: _clearDraftQuotes,
                  )
                : null,
            hasPendingQuotes: _quotesForSession(hubState.activeSessionId).isNotEmpty,
            pendingAttachments: hubState.pendingAttachments,
            onRemoveAttachment: (idx) => hubNotifier.removePendingAttachment(idx),
            onShowAddContext: () {
              ContextMenuSheet.show(
                context,
                isDark: isDark,
                canWrite: hubState.canWrite,
                onPickFile: () => _pickAndUpload(imagesOnly: false),
                onPickImage: () => _pickAndUpload(imagesOnly: true),
                onTakePhoto: (AndroidNativeBridge.isAndroidNative && hubState.canWrite)
                    ? _captureAndUploadPhoto
                    : null,
                onRequestGitDiff: () => _openChangeReview(),
                onOpenWorkspaceFiles: ResponsiveLayout.useSideWorkspacePanel(context)
                    ? null
                    : _openWorkspaceFilePicker,
                onOpenSessionArtifacts: hubState.activeSessionId.isEmpty ? null : _openSessionArtifacts,
                onOpenQuickCommands: _openQuickCommandsSheet,
              );
            },
            onSendMessage: _handleSendMessage,
            onStopTask: _handleStopTask,
            onInsertRichContent: _onPickedLocalFile,
            onPasteRichFromDesktop: DesktopWindowService.isWindowsDesktop ? _handleDesktopPaste : null,
            activeModelLabel: hubState.effectiveSessionModel.isNotEmpty
                ? formatCompactModelName(
                    hubState.effectiveSessionModel,
                    hubState.availableModels,
                  )
                : '',
            activeModelBrand: hubState.effectiveSessionModel.isNotEmpty
                ? inferModelBrand(
                    hubState.effectiveSessionModel,
                    hubState.availableModels,
                  )
                : '',
            isOrchestratorModel: hubState.effectiveSessionModel.isNotEmpty &&
                isOrchestratorModel(
                  hubState.effectiveSessionModel,
                  hubState.availableModels,
                ),
            activeModeBadge: '',
            selectedMode: hubState.selectedMode,
            onSelectMode: hubState.canWrite ? hubNotifier.setSelectedMode : null,
            showAcceptEditsMode: hubState.currentNode?.engine == 'cli' ||
                hubState.selectedNodeId == 'deck',
            activeEffortBadge:
                hubState.selectedEffort != 'default' ? formatEffortShortLabel(hubState.selectedEffort) : '',
            isModelSwitchPending: hubState.hasPendingModelSwitch,
            onPickModel: (hubState.selectedNodeId.isNotEmpty && hubState.canWrite)
                ? () => _showModelPicker(hubState, hubNotifier, isDark)
                : null,
            contextWindow: hubState.contextWindow,
            onRunCompact: (hubState.selectedNodeId.isNotEmpty &&
                    hubState.activeSessionId.isNotEmpty &&
                    hubState.canWrite &&
                    hubState.currentNode?.engine == 'cli')
                ? () async {
                    final err = await hubNotifier.sendMessage('/compact');
                    if (!mounted) return;
                    if (err != null) {
                      _showSnack(err, isError: true);
                    } else {
                      _showSnack(context.l10n.hubCompactSentToast);
                      _scrollToBottom(nextFrame: true);
                    }
                  }
                : null,
          ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          if (useSideWorkspacePanel && _rightPanelOpen)
            ResizablePillHandle(
              key: const ValueKey('right_workspace_resize_handle'),
              axis: Axis.vertical,
              isDark: isDark,
              hitThickness: 8.0,
              tooltip: context.l10n.hubResizeRightTip,
              onDragStateChanged: (v) {
                if (mounted && _draggingRightPanel != v) {
                  setState(() => _draggingRightPanel = v);
                }
              },
              onDoubleTap: () {
                setState(() => _rightPanelWidth = 480.0);
                _showSnack(context.l10n.hubRightResetToast);
              },
              onDragUpdate: (details) {
                final screenW = MediaQuery.sizeOf(context).width;
                final maxW = _computeMaxRightPanelWidth(
                  screenW,
                  sidebarVisible: showPermanentSidebar,
                );
                setState(() {
                  _rightPanelWidth = (_rightPanelWidth - details.delta.dx).clamp(280.0, maxW);
                });
              },
            ),
          if (useSideWorkspacePanel && (_rightPanelOpen || _terminalMounted))
            ClipRect(
              child: AnimatedAlign(
                alignment: Alignment.centerLeft,
                widthFactor: _rightPanelOpen ? 1.0 : 0.0,
                duration: _draggingRightPanel
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: IgnorePointer(
                  ignoring: !_rightPanelOpen,
                  child: TickerMode(
                    enabled: _rightPanelOpen,
                    child: SizedBox(
                      width: _rightPanelWidth.clamp(
                        280.0,
                        _computeMaxRightPanelWidth(
                          MediaQuery.sizeOf(context).width,
                          sidebarVisible: showPermanentSidebar,
                        ),
                      ),
                      child: _buildRightWorkspacePanel(
                        hubState: hubState,
                        hubNotifier: hubNotifier,
                        isDark: isDark,
                        canUseTerminal: canUseTerminal,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ],
          ),
          if (!useSideWorkspacePanel && _terminalMounted && canUseTerminal)
            _buildMobileTerminalOverlay(hubState, hubNotifier, isDark),
        ],
      ),
      ),
    );
    if (kIsWeb || widget.isSecondaryPane) {
      return rootBody;
    }
    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onKeyEvent: (_, KeyEvent event) {
        if (!DesktopWindowService.isWindowsDesktop) {
          return KeyEventResult.ignored;
        }
        if (event is! KeyDownEvent) {
          return KeyEventResult.ignored;
        }
        final kb = HardwareKeyboard.instance;
        final ctrl = kb.isControlPressed || kb.isMetaPressed;
        if (event.logicalKey != LogicalKeyboardKey.keyV ||
            !ctrl ||
            kb.isShiftPressed ||
            kb.isAltPressed) {
          return KeyEventResult.ignored;
        }
        final primary = FocusManager.instance.primaryFocus;
        if ((primary?.debugLabel ?? '') == 'agy_terminal_focus') {
          return KeyEventResult.ignored;
        }
        final focusCtx = primary?.context;
        final inEditable = focusCtx != null &&
            (focusCtx.widget is EditableText ||
                focusCtx.findAncestorStateOfType<EditableTextState>() != null ||
                focusCtx.findAncestorWidgetOfExactType<EditableText>() != null);
        if (inEditable) {
          // Never hijack Ctrl+V inside any EditableText so DefaultTextEditingShortcuts
          // can still execute PasteTextIntent for plain text. BottomInputBar handles
          // clipboard image/file attachments via its own FocusNode.onKeyEvent.
          return KeyEventResult.ignored;
        }
        unawaited(_handleDesktopPaste());
        return KeyEventResult.handled;
      },
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
            if (_isChatSearching) {
              _closeChatSearch();
            } else if (hubState.activeSessionId.isNotEmpty) {
              setState(() => _isChatSearching = true);
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
            if (_showAutomationsView) {
              setState(() => _showAutomationsView = false);
            }
            _rotateNewChatGreeting();
            hubNotifier.startNewSessionDraft();
          },
          const SingleActivator(LogicalKeyboardKey.keyB, control: true): () {
            if (usePermanentSidebar) {
              setState(() => _isSidebarCollapsed = !_isSidebarCollapsed);
            }
          },
          if (DesktopWindowService.isWindowsDesktop)
            const SingleActivator(LogicalKeyboardKey.keyM, control: true, shift: true): () {
              unawaited(
                DesktopWindowService.instance.enterCapsuleMode(
                  defaultNodeId: hubState.selectedNodeId,
                ),
              );
            },
        },
        child: rootBody,
      ),
    );
  }

  String _btwKey(HubState hubState) => '${hubState.selectedNodeId}:${hubState.activeSessionId}';

  void _openBtwPanel(HubState hubState, bool isDark) {
    unawaited(_loadBtwBranchesForSession(hubState));
    if (mounted && ResponsiveLayout.useSideWorkspacePanel(context)) {
      setState(() {
        _rightPanelOpen = true;
        _rightPanelTab = 3;
        _collapseSidebarIfTightForRightPanel();
      });
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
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
      setState(() {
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
    setState(() {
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
      setState(() {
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

          setState(() {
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
              setState(() => _btwBusyKeys.remove(key));
            }
          } else {
            consecutiveFailures += 1;
            if (consecutiveFailures >= 8 ||
                DateTime.now().difference(pollStartedAt) > const Duration(minutes: 5)) {
              shouldContinue = false;
              _stopBtwPoll(key);
              if (mounted) {
                setState(() => _btwBusyKeys.remove(key));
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
              setState(() => _btwBusyKeys.remove(key));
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

    setState(() {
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
      setState(() {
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
      setState(() {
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

    setState(() {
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
        setState(() {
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

      setState(() {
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
      setState(() {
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
        setState(() {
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
        setState(() {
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
    final bgColor = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final headerBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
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
    }) {
      final active = effectiveTab == tabIndex;
      return Tooltip(
        message: label,
        child: InkWell(
          key: ValueKey('workspace_tab_$tabIndex'),
          onTap: () {
            setState(() {
              _rightPanelTab = tabIndex;
              if (tabIndex == 1) {
                _sideReviewMounted = true;
              } else if (tabIndex == 2 && canUseTerminal) {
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
                  ? (isDark ? Colors.white.withValues(alpha: 0.09) : AppColors.lightCard)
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
                      ? (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary)
                      : (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary),
                ),
                if (showLabel) ...[
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active
                          ? (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary)
                          : (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary),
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

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(left: BorderSide(color: borderColor, width: 0.8)),
      ),
      child: Column(
        children: [
          Container(
            key: const ValueKey('right_workspace_header'),
            height: ResponsiveLayout.desktopHeaderHeight + topInset,
            padding: EdgeInsets.fromLTRB(12, topInset, 12, 0),
            decoration: BoxDecoration(
              color: headerBg,
              border: Border(bottom: BorderSide(color: borderColor, width: 0.8)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onPanStart: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane
                        ? (_) => DesktopWindowService.instance.startWindowDrag()
                        : null,
                    onDoubleTap: DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane
                        ? () => DesktopWindowService.instance.toggleMaximizeWindow()
                        : null,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: LayoutBuilder(
                        builder: (_, tabConstraints) {
                          final w = tabConstraints.maxWidth;
                          final showAllLabels = w >= 290;
                          final showActiveLabelOnly = w >= 195 && !showAllLabels;
                          bool labelVisible(int idx) =>
                              showAllLabels || (showActiveLabelOnly && effectiveTab == idx);
                          return Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: isDark ? AppColors.darkBg : AppColors.lightBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: borderColor, width: 0.8),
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
                                    label: context.l10n.workspaceTabTerminal,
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
                      setState(() {
                        _terminalMounted = false;
                        _terminalLive = false;
                        if (_rightPanelTab == 2 || (_sidePreviewFile == null && !_sideReviewMounted)) {
                          _rightPanelOpen = false;
                        }
                      });
                    },
                  ),
                if (DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane) ...[
                  ..._buildDesktopWindowControlWidgets(
                    hubState: hubState,
                    isDark: isDark,
                    primary: primary,
                    textSecondary:
                        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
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
        setState(() {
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
      setState(() => _showAutomationsView = false);
    }
    _rotateNewChatGreeting();
    hubNotifier.startNewSessionDraft(
      projectName: result.name,
      workspacePath: result.path,
      rootId: result.rootId,
    );
    if (ResponsiveLayout.useSideWorkspacePanel(context)) {
      setState(() {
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
                  setState(() {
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
                      onTap: () => setState(() => _sidePreviewError = null),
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
        setState(() {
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
    return TerminalPanel(
      key: _terminalPanelKey,
      serverConfig: api.serverConfig,
      tokenStore: api.tokenStore,
      onRefreshAuth: api.refreshSessionLocked,
      nodeId: hubState.selectedNodeId,
      nodeName: hubState.currentNode?.name ?? hubState.selectedNodeId,
      initialCwd: hubNotifier.activeWorkspacePath,
      activeSessionId: hubState.activeSessionId,
      isEmbedded: true,
      isActive: isActive,
      canElevate: widget.user.isAdmin && (hubState.currentNode?.terminalElevatedAvailable ?? false),
      onMinimize: withMobileControls
          ? () {
              setState(() => _mobileTerminalOpen = false);
            }
          : null,
      onClose: withMobileControls
          ? () {
              setState(() {
                _terminalMounted = false;
                _terminalLive = false;
                _mobileTerminalOpen = false;
              });
            }
          : null,
      onConnectionChanged: (alive) {
        if (!mounted || _terminalLive == alive) return;
        setState(() => _terminalLive = alive);
      },
    );
  }

  Widget _buildMobileTerminalOverlay(
    HubState hubState,
    HubController hubNotifier,
    bool isDark,
  ) {
    final bgColor = isDark ? AppColors.darkBg : AppColors.lightSurface;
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
                      onTap: () => setState(() => _mobileTerminalOpen = false),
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
                        color: isDark
                            ? AppColors.darkBorderStrong
                            : AppColors.lightBorderStrong,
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
                            setState(() => _draggingMobileTerminal = v);
                          }
                        },
                        onDoubleTap: () {
                          setState(() {
                            _mobileTerminalHeightFactor =
                                _mobileTerminalHeightFactor > 0.72 ? 0.52 : 0.88;
                          });
                        },
                        onDragUpdate: (details) {
                          if (maxH <= 0) return;
                          setState(() {
                            final next = _mobileTerminalHeightFactor -
                                (details.delta.dy / maxH);
                            _mobileTerminalHeightFactor = next.clamp(0.24, 0.94);
                          });
                        },
                        onDragEnd: (details) {
                          final vy = details.primaryVelocity ?? 0.0;
                          if (vy > 380 || _mobileTerminalHeightFactor < 0.30) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _mobileTerminalOpen = false;
                              if (_mobileTerminalHeightFactor < 0.38) {
                                _mobileTerminalHeightFactor = 0.72;
                              }
                            });
                          } else {
                            setState(() {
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
          backgroundColor: isDark ? AppColors.darkCard : Colors.white,
          title: Text(context.l10n.hubRegenerateTitle, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.hubRegenerateBody(userMsg.stepIndex),
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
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
