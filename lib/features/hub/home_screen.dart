import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_runtime_config.dart';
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
import '../../core/theme/motion_tokens.dart';
import '../../core/theme/surface_tokens.dart';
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
import '../chat/model_brand_icon.dart';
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
import 'desktop_shell_topbar.dart';
import '../settings/settings_view.dart';
import '../workspace/assistant_sheet.dart';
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

part 'home_screen_search_scroll.dart';
part 'home_screen_actions.dart';
part 'home_screen_chat_helpers.dart';
part 'home_screen_files.dart';
part 'home_screen_headers.dart';
part 'home_screen_workspace.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final UserProfile user;
  final bool isSecondaryPane;
  final bool? autoShowOnboarding;

  const HomeScreen({
    super.key,
    required this.user,
    this.isSecondaryPane = false,
    this.autoShowOnboarding,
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
  final GlobalKey _assistantSheetKey = GlobalKey();
  double _rightPanelWidth = 420.0;
  bool _draggingRightPanel = false;
  bool _terminalMounted = false;
  bool _terminalLive = false;
  String _terminalNodeId = '';
  String _terminalNodeName = '';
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
  bool _showAssistantView = false;
  int _sidebarSearchToggleNonce = 0;
  bool _isSidebarSearchExpanded = false;
  bool _pastingDesktopClipboard = false;
  GatewayExtensionsStatus _extensions = GatewayExtensionsStatus.disabled;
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

  List<AgentMessage>? _memoAiHeaderMessagesRef;
  TurnProcessInfo? _memoAiHeaderProcessRef;
  Map<int, SessionTurnChange>? _memoAiHeaderChangesRef;
  Set<int> _memoAiTurnHeadIndices = const <int>{};
  Map<int, String> _memoAiTurnModelByHeadIdx = const <int, String>{};


  void _updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  void initState() {
    super.initState();
    _greetingIndex = _greetingRng.nextInt(_kGreetingCount);
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScrollChanged);
    _sessionKeepAliveTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (!mounted) return;
      unawaited(
        ref.read(apiClientProvider).ensureFreshSessionIfNeeded(
              maxAge: const Duration(minutes: 20),
            ),
      );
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
        if (!mounted) return;
        ref.read(hubControllerProvider.notifier).initializeForUser(widget.user);
        if (widget.user.role == 'admin') {
          unawaited(_probeGatewayExtensions());
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final allowOnboarding =
            widget.autoShowOnboarding ?? AppRuntimeConfig.of(context).enableBackgroundProbes;
        if (!allowOnboarding) return;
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
    } else {
      Future.microtask(() {
        if (!mounted) return;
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
      unawaited(
        ref.read(apiClientProvider).ensureFreshSessionIfNeeded(
              maxAge: const Duration(minutes: 20),
            ),
      );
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
              _showAssistantView = false;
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
      final nodeOrSessionChanged = prev == null ||
          prev.selectedNodeId != next.selectedNodeId ||
          prev.activeSessionId != next.activeSessionId;
      if (nodeOrSessionChanged) {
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
          final fallbackSessionTitle = context.l10n.hubSessionFallbackTitle;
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
                      : fallbackSessionTitle,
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
    final tokens = context.surfaces;
    final hubNotifier = ref.read(hubControllerProvider.notifier);

    final usePermanentSidebar = ResponsiveLayout.usePermanentSidebar(context);
    final showPermanentSidebar = usePermanentSidebar && !_isSidebarCollapsed;
    final showDesktopShellTopbar = usePermanentSidebar && !widget.isSecondaryPane;
    final isInsetDesktop = usePermanentSidebar && tokens.useInsetCanvas;
    final splitState = ref.watch(splitWorkspaceProvider);
    final useSplitPane = splitState.canSplitByViewport;
    final useSideWorkspacePanel = ResponsiveLayout.useSideWorkspacePanel(context);
    final canUseTerminal = hubState.canWrite && hubState.selectedNodeId.isNotEmpty;
    final hasWorkspaceContent = useSideWorkspacePanel &&
        (canUseTerminal ||
            _sidePreviewFile != null ||
            hubState.sessionChanges.totalFiles > 0 ||
            _sideReviewMounted ||
            hubState.selectedNodeId.isNotEmpty);
    final terminalBgActive = _terminalMounted && !(_rightPanelOpen && _rightPanelTab == 2);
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
    final responsiveMaxWidth = ResponsiveLayout.contentMaxWidth(context);
    final contentMaxWidth = tokens.readingMaxWidth < responsiveMaxWidth
        ? tokens.readingMaxWidth
        : responsiveMaxWidth;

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
    final aiTurnHeaders = _getMemoizedAiTurnHeaders(
      messages,
      turnProcessInfo,
      turnChangesByMsgIdx,
    );
    final fallbackTurnModelId = hubState.activeSessionModel.trim().isNotEmpty
        ? hubState.activeSessionModel.trim()
        : hubState.selectedModel.trim();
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
        backgroundColor: isInsetDesktop ? tokens.shellBg : tokens.canvasBg,
        drawer: usePermanentSidebar
            ? null
            : _buildSidebar(hubState, hubNotifier, themeState, isDark, isPermanent: false),
      onDrawerChanged: (isOpen) {
        Tooltip.dismissAllToolTips();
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
              backgroundColor: tokens.canvasBg,
              surfaceTintColor: Colors.transparent,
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
                preferredSize: const Size.fromHeight(0.8),
                child: Container(
                  height: 0.8,
                  color: tokens.hairline,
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
                          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.72)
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
                              color: context.surfaces.textSecondary,
                            ),
                          ),
                        ),
                        if (canSwitchNodes && isConnected) ...[
                          const SizedBox(width: 2),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 13,
                            color: context.surfaces.textTertiary,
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
                            color: tokens.elevatedBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: tokens.hairline,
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
                                            : (context.surfaces.textSecondary),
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
                                            color: context.surfaces.textPrimary,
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
                            : (_showAssistantView
                                ? context.l10n.wsAssistantTitle
                                : _displaySessionTitle(context, hubState.activeSessionTitle)),
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: context.surfaces.textPrimary,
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
                if (!_showAutomationsView && !_showAssistantView && hubState.activeSessionId.isNotEmpty) ...[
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
                      final targetNode = (_terminalMounted && _terminalNodeName.isNotEmpty)
                          ? _terminalNodeName
                          : (hubState.currentNode?.name.trim().isNotEmpty == true
                              ? hubState.currentNode!.name.trim()
                              : hubState.selectedNodeId);
                      final nodeSuffix = targetNode.isNotEmpty ? ' · $targetNode' : '';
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
                                      color: tokens.canvasBg,
                                      width: 1.2,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        tooltip: terminalExpanded
                            ? '${context.l10n.hubCollapseTermTip}$nodeSuffix'
                            : (terminalBgActive
                                ? '${_terminalLive ? context.l10n.hubExpandRunningTermTip : context.l10n.hubExpandClosedTermTip}$nodeSuffix'
                                : '${context.l10n.hubTerminalTabTip}$nodeSuffix'),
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
                        ? context.l10n.hubSplitToHorizontalTip
                        : context.l10n.hubSplitToVerticalTip,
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
                    tooltip: splitState.splitAxis == Axis.vertical
                        ? context.l10n.hubSwapVerticalSplitTip
                        : context.l10n.hubSwapSplitTip,
                    onPressed: () =>
                        ref.read(splitWorkspaceProvider.notifier).toggleSwapSides(),
                  ),
                ],
                if (DesktopWindowService.isWindowsDesktop && !widget.isSecondaryPane) ...[
                  ..._buildDesktopWindowControlWidgets(
                    hubState: hubState,
                    isDark: isDark,
                    primary: Theme.of(context).colorScheme.primary,
                    textSecondary: context.surfaces.textSecondary,
                    includeLeadingDivider: true,
                    includeUtilityButtons: MediaQuery.sizeOf(context).width >= 520.0,
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
      body: Stack(
        children: [
          Column(
            children: [
              if (showDesktopShellTopbar)
                DesktopShellTopbar(
                  isDark: isDark,
                  isSidebarCollapsed: _isSidebarCollapsed,
                  onToggleSidebar: () {
                    final screenW = MediaQuery.sizeOf(context).width;
                    setState(() {
                      _isSidebarCollapsed = !_isSidebarCollapsed;
                      if (!_isSidebarCollapsed && screenW < 1180.0 && _rightPanelOpen) {
                        _rightPanelOpen = false;
                      }
                    });
                  },
                  isGlobalSearchActive: _isSidebarSearchExpanded && !_isSidebarCollapsed,
                  onToggleGlobalSearch: () {
                    setState(() {
                      if (_isSidebarCollapsed) {
                        _isSidebarCollapsed = false;
                        if (!_isSidebarSearchExpanded) {
                          _sidebarSearchToggleNonce++;
                        }
                      } else {
                        _sidebarSearchToggleNonce++;
                      }
                    });
                  },
                  nodes: hubState.nodes,
                  selectedNodeId: hubState.selectedNodeId,
                  onSwitchNode: _handleSwitchNode,
                  onRefreshNodesAndQuota: () async {
                    unawaited(hubNotifier.refreshNodes(force: true));
                    unawaited(hubNotifier.fetchModels());
                    final err = await hubNotifier.fetchQuota(force: true);
                    if (err != null && err.isNotEmpty && mounted) {
                      _showSnack(this.context.l10n.hubRefreshQuotaFailed(err), isError: true);
                    }
                  },
                  quotaData: hubState.quota,
                  isLoadingQuota: hubState.isLoadingQuota,
                  selectedModel: hubState.activeSessionModel.isNotEmpty
                      ? hubState.activeSessionModel
                      : hubState.selectedModel,
                  onSwitchAccount: (hubState.canWrite && hubState.selectedNodeId.isNotEmpty)
                      ? () => _openAccountSwitchSheet(hubState, hubNotifier)
                      : null,
                  onRestartEngine: (hubState.canWrite &&
                          hubState.selectedNodeId.isNotEmpty &&
                          hubState.currentNode?.engine == 'ide')
                      ? () => _confirmAndRestartNodeEngine(hubState, hubNotifier)
                      : null,
                  projectName: _showAutomationsView ? '' : _resolveActiveProjectName(hubState),
                  isConnected: hubState.isConnected,
                  isConnecting: hubState.isConnecting,
                  showSplitControls: useSplitPane && !_showAutomationsView && hubState.nodes.isNotEmpty,
                  isSplitOpen: splitState.isOpen,
                  splitAxis: splitState.splitAxis,
                  onOpenSplit: () {
                    setState(() {
                      _showAutomationsView = false;
                      _rightPanelOpen = false;
                    });
                    final splitNotifier = ref.read(splitWorkspaceProvider.notifier);
                    splitNotifier.syncPrimaryContext(
                      nodeId: hubState.selectedNodeId,
                      sessionId: hubState.activeSessionId,
                    );
                    splitNotifier.openSplit();
                  },
                  onToggleSplitAxis: () =>
                      ref.read(splitWorkspaceProvider.notifier).toggleSplitAxis(),
                  onSwapSplit: () =>
                      ref.read(splitWorkspaceProvider.notifier).toggleSwapSides(),
                  showWorkspaceToggle: hasWorkspaceContent,
                  isWorkspaceOpen: _rightPanelOpen,
                  workspaceNodeName: (_terminalMounted && _terminalNodeName.isNotEmpty)
                      ? _terminalNodeName
                      : (hubState.currentNode?.name.trim().isNotEmpty == true
                          ? hubState.currentNode!.name.trim()
                          : hubState.selectedNodeId),
                  terminalBgActive: terminalBgActive,
                  terminalLive: _terminalLive,
                  onToggleWorkspace: () => _toggleDesktopWorkspacePanel(
                    hubState,
                    canUseTerminal: canUseTerminal,
                  ),
                  onWindowDragStart: DesktopWindowService.isWindowsDesktop
                      ? () => DesktopWindowService.instance.startWindowDrag()
                      : null,
                  onWindowDoubleTap: DesktopWindowService.isWindowsDesktop
                      ? () => DesktopWindowService.instance.toggleMaximizeWindow()
                      : null,
                  windowControls: _buildDesktopWindowControlWidgets(
                    hubState: hubState,
                    isDark: isDark,
                    primary: Theme.of(context).colorScheme.primary,
                    textSecondary: tokens.textSecondary,
                    includeLeadingDivider: true,
                  ),
                ),
              Expanded(
                key: const ValueKey('home_main_workspace_row'),
                child: Row(
            children: [
              if (usePermanentSidebar)
                ClipRect(
                  child: AnimatedAlign(
                    alignment: Alignment.centerLeft,
                    widthFactor: showPermanentSidebar ? 1.0 : 0.0,
                    duration: MotionTokens.slow,
                    curve: MotionTokens.curveStandard,
                    child: IgnorePointer(
                      ignoring: !showPermanentSidebar,
                      child: TickerMode(
                        enabled: showPermanentSidebar,
                        child: RepaintBoundary(
                          child: _buildSidebar(
                            hubState,
                            hubNotifier,
                            themeState,
                            isDark,
                            isPermanent: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
          Expanded(
            key: const ValueKey('home_main_canvas_slot'),
            child: AnimatedContainer(
              duration: MotionTokens.medium,
              curve: MotionTokens.curveStandard,
              margin: isInsetDesktop
                  ? EdgeInsets.fromLTRB(
                      showPermanentSidebar ? 0.0 : tokens.shellPadding,
                      showDesktopShellTopbar ? 2.0 : tokens.shellPadding,
                      (_rightPanelOpen && useSideWorkspacePanel) ? 0.0 : tokens.shellPadding,
                      tokens.shellPadding,
                    )
                  : EdgeInsets.zero,
              decoration: BoxDecoration(
                color: tokens.canvasBg,
                borderRadius: BorderRadius.circular(isInsetDesktop ? tokens.canvasRadius : 0.0),
                border: isInsetDesktop
                    ? Border.all(color: tokens.hairline, width: 1.0)
                    : null,
                boxShadow: isInsetDesktop ? tokens.canvasShadows : const [],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(isInsetDesktop ? tokens.canvasRadius : 0.0),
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
                  key: const ValueKey('home_main_body_switcher_slot'),
                  child: AnimatedSwitcher(
                    duration: MotionTokens.medium,
                    switchInCurve: MotionTokens.curveStandard,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: child,
                    ),
                    child: _showAutomationsView
                      ? KeyedSubtree(
                          key: const ValueKey('body_automations'),
                          child: _buildAutomationsBody(hubState, isDark),
                        )
                      : _showAssistantView
                          ? KeyedSubtree(
                              key: const ValueKey('body_assistant'),
                              child: _buildAssistantBody(hubState, isDark),
                            )
                          : Column(
                              key: const ValueKey('body_chat'),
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
                color: tokens.cardBg,
                border: Border(
                  bottom: BorderSide(color: tokens.hairline),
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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: SessionStepsBar(steps: planSteps, isDark: isDark),
                ),
              ),
            ),
          if (hubState.isShowingCachedData && messages.isNotEmpty)
            _buildCachedSessionBanner(hubState, hubNotifier, isDark, contentMaxWidth),
          Expanded(
            child: LayoutBuilder(
              builder: (ctx, chatSlotConstraints) {
                final hasRightGutter =
                    chatSlotConstraints.maxWidth >= contentMaxWidth + 116;
                final showScrollCue = _showScrollToBottom || _hasUnreadNewMessages;
                return Column(
                  children: [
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
                                      color: context.surfaces.textPrimary,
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
                                      color: tokens.cardBg,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: tokens.hairline,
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
                                            color: context.surfaces.textPrimary,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          context.l10n.hubNoNodesDesc,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: context.surfaces.textSecondary,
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
                                        color: context.surfaces.textPrimary,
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
                                    final topFadePx = planSteps.isNotEmpty ? 0.0 : 4.0;
                                    final topStop = (h > 40 && topFadePx > 0 ? topFadePx / h : 0.0).clamp(0.0, 0.08);
                                    final bottomStop = (h > 40 ? (h - 14.0) / h : 0.96).clamp(0.85, 1.0);
                                    return ShaderMask(
                                      blendMode: BlendMode.dstIn,
                                      shaderCallback: (bounds) => LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          topStop > 0 ? Colors.transparent : Colors.black,
                                          Colors.black,
                                          Colors.black,
                                          Colors.transparent,
                                        ],
                                        stops: [0.0, topStop, bottomStop, 1.0],
                                      ).createShader(bounds),
                                      child: ListView.builder(
                                  key: _chatListViewportKey,
                                  controller: _scrollController,
                                  scrollCacheExtent: isChatSearchActive
                                      ? const ScrollCacheExtent.pixels(1800)
                                      : null,
                                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 60),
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
                                          final isCliNode = hubState.currentNode?.engine == 'cli' ||
                                              hubState.selectedNodeId == 'deck';
                                          final nodeSupportsApproval =
                                              hubState.supportsToolApproval && !isCliNode;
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
                                              supportsToolApproval: nodeSupportsApproval,
                                              onRetryInTurbo: (!nodeSupportsApproval &&
                                                      !targetMsg.isUser &&
                                                      !hasLaterUserMsg &&
                                                      hubState.canWrite &&
                                                      !hubState.isActiveSessionRunning)
                                                  ? () async {
                                                      hubNotifier.setSelectedMode('turbo');
                                                      final err = await hubNotifier.sendMessage(
                                                        '已切换至 Turbo 模式授权执行，请继续运行刚才被拒绝的命令并完成剩余步骤。',
                                                      );
                                                      if (!mounted) return;
                                                      if (err != null) {
                                                        _showSnack(err, isError: true);
                                                      } else {
                                                        _scrollToBottom(nextFrame: true);
                                                      }
                                                    }
                                                  : null,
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
                                                        _showSnack(this.context.l10n.wsExtPluginAuthDoneToast(pluginInfo.displayName));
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
                                                                  ? this.context.l10n.hubRewoundChatOnly
                                                                  : this.context.l10n.hubRewoundWithCode,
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
                                                      final forkedTitle = context.l10n.chatMsgForkedSessionTitle;
                                                      final forkedToast = context.l10n.chatMsgForkedToast;
                                                      final err = await hubNotifier.forkActiveSession(
                                                        fallbackTitle: forkedTitle,
                                                      );
                                                      if (!mounted) return;
                                                      if (err != null) {
                                                        _showSnack(err, isError: true);
                                                      } else {
                                                        _showSnack(forkedToast);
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
                                          final foldCard = RepaintBoundary(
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
                                          rowChild = (tokens.useEditorialUserTurns &&
                                                  aiTurnHeaders.headIndices.contains(msgIdx))
                                              ? Column(
                                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    EditorialAiTurnHeader(
                                                      modelId: aiTurnHeaders.modelByHeadIdx[msgIdx] ??
                                                          fallbackTurnModelId,
                                                      catalog: hubState.availableModels,
                                                    ),
                                                    foldCard,
                                                  ],
                                                )
                                              : foldCard;
                                        } else if (turnProcessInfo.isProcessStep(msgIdx)) {
                                          rowChild = const SizedBox.shrink();
                                        } else {
                                          final isIntermediate =
                                              turnProcessInfo.isIntermediateStep(msgIdx);
                                          final msgCard = buildCardForIndex(
                                            msgIdx,
                                            showFooterMeta: !isIntermediate,
                                            isProcessStep: isIntermediate,
                                          );
                                          rowChild = (tokens.useEditorialUserTurns &&
                                                  aiTurnHeaders.headIndices.contains(msgIdx))
                                              ? Column(
                                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    EditorialAiTurnHeader(
                                                      modelId: aiTurnHeaders.modelByHeadIdx[msgIdx] ??
                                                          fallbackTurnModelId,
                                                      catalog: hubState.availableModels,
                                                    ),
                                                    msgCard,
                                                  ],
                                                )
                                              : msgCard;
                                        }
                                      } else {
                                        final indicator = Align(
                                          alignment: Alignment.centerLeft,
                                          child: LiveThinkingIndicator(
                                            isDark: isDark,
                                            focusText: hubState.isCreatingSession
                                                ? context.l10n.hubCreatingAndSending
                                                : activeFocus,
                                            startedAt: activeTurnStartedAt,
                                          ),
                                        );
                                        final needsPendingAiHeader = tokens.useEditorialUserTurns &&
                                            (messages.isEmpty || messages.last.isUser);
                                        rowChild = needsPendingAiHeader
                                            ? Column(
                                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  EditorialAiTurnHeader(
                                                    modelId: fallbackTurnModelId,
                                                    catalog: hubState.availableModels,
                                                  ),
                                                  indicator,
                                                ],
                                              )
                                            : indicator;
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
                            if (hasRightGutter)
                              Positioned(
                                bottom: 14,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(maxWidth: contentMaxWidth + 116),
                                    child: Align(
                                      alignment: Alignment.bottomRight,
                                      child: Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: AnimatedSwitcher(
                                          duration: const Duration(milliseconds: 190),
                                          switchInCurve: Curves.easeOutCubic,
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
                                          child: showScrollCue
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
                                                              color: tokens.elevatedBg,
                                                              shape: BoxShape.circle,
                                                              border: Border.all(
                                                                color: _hasUnreadNewMessages
                                                                    ? Theme.of(context)
                                                                        .colorScheme
                                                                        .primary
                                                                        .withValues(alpha: 0.55)
                                                                    : tokens.hairlineStrong,
                                                                width: 1.0,
                                                              ),
                                                              boxShadow: [
                                                                BoxShadow(
                                                                  color: Colors.black.withValues(
                                                                    alpha: isDark ? 0.34 : 0.10,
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
                                                              color: tokens.textPrimary,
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
                                                                    color: tokens.elevatedBg,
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
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (!hasRightGutter && messages.isNotEmpty)
                      AnimatedSize(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        child: showScrollCue
                            ? Padding(
                                padding: const EdgeInsets.only(top: 4, bottom: 2),
                                child: Center(
                                  child: TactileScale(
                                    key: const ValueKey('chat_scroll_floating_visible'),
                                    child: Tooltip(
                                      message: _hasUnreadNewMessages
                                          ? context.l10n.hubScrollNewMsgTip
                                          : context.l10n.hubScrollBottomTip,
                                      child: InkWell(
                                        key: const ValueKey('chat_scroll_floating_btn'),
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          _handleFloatingScrollButtonTap();
                                        },
                                        borderRadius: BorderRadius.circular(999),
                                        child: Container(
                                          height: 28,
                                          padding: const EdgeInsets.symmetric(horizontal: 12),
                                          decoration: BoxDecoration(
                                            color: tokens.elevatedBg,
                                            borderRadius: BorderRadius.circular(999),
                                            border: Border.all(
                                              color: _hasUnreadNewMessages
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                      .withValues(alpha: 0.55)
                                                  : tokens.hairlineStrong,
                                              width: 0.9,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (_hasUnreadNewMessages) ...[
                                                Container(
                                                  key: const ValueKey('chat_scroll_unread_dot'),
                                                  width: 7,
                                                  height: 7,
                                                  decoration: BoxDecoration(
                                                    color: Theme.of(context).colorScheme.primary,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                              ],
                                              Icon(
                                                Icons.arrow_downward_rounded,
                                                size: 14,
                                                color: _hasUnreadNewMessages
                                                    ? Theme.of(context).colorScheme.primary
                                                    : tokens.textPrimary,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _hasUnreadNewMessages
                                                    ? context.l10n.hubScrollNewMsgTip
                                                    : context.l10n.hubScrollBottomTip,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: tokens.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey('chat_scroll_floating_hidden'),
                              ),
                      ),
                  ],
                );
              },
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
            isOrchestratorModel: hubState.selectedExecutionModel.isNotEmpty ||
                (hubState.effectiveSessionModel.isNotEmpty &&
                    isOrchestratorModel(
                      hubState.effectiveSessionModel,
                      hubState.availableModels,
                    )),
            activeModeBadge: '',
            selectedMode: hubState.selectedMode,
            onSelectMode: hubState.canWrite ? hubNotifier.setSelectedMode : null,
            showAcceptEditsMode: hubState.currentNode?.engine == 'cli' ||
                hubState.selectedNodeId == 'deck',
            supportsToolApproval: hubState.supportsToolApproval &&
                hubState.currentNode?.engine != 'cli' &&
                hubState.selectedNodeId != 'deck',
            activeEffortBadge: hubState.selectedEffort != 'default'
                ? formatEffortShortLabel(
                    hubState.selectedEffort,
                    localeCode: Localizations.localeOf(context).languageCode,
                  )
                : '',
            isModelSwitchPending: hubState.hasPendingModelSwitch,
            onPickModel: (hubState.selectedNodeId.isNotEmpty && hubState.canWrite)
                ? () => _showModelPicker(hubState, hubNotifier, isDark)
                : null,
            contextWindow: hubState.activeSessionId.isNotEmpty ? hubState.contextWindow : null,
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
                      _showSnack(this.context.l10n.hubCompactSentToast);
                      _scrollToBottom(nextFrame: true);
                    }
                  }
                : null,
          ),
                              ],
                            ),
                  ),
                ),
              ],
            ),
              ),
            ),
          ),
          if (useSideWorkspacePanel && _rightPanelOpen)
            ResizablePillHandle(
              key: const ValueKey('right_workspace_resize_handle'),
              axis: Axis.vertical,
              isDark: isDark,
              hitThickness: isInsetDesktop ? tokens.paneGap : 8.0,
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
                    : MotionTokens.slow,
                curve: MotionTokens.curveStandard,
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
            if (_showAutomationsView || _showAssistantView) {
              setState(() {
                _showAutomationsView = false;
                _showAssistantView = false;
              });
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
}
