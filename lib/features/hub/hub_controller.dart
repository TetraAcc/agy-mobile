import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/notification_prefs.dart';
import '../../core/config/offline_outbox_store.dart';
import '../../core/config/server_config.dart';
import '../../core/config/session_cache_store.dart';
import '../../core/network/api_client.dart';
import '../../core/network/token_store.dart';
import '../../core/platform/android_native_bridge.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/realtime/node_event_socket.dart';
import '../../core/utils/file_utils.dart';
import '../../core/utils/text_utils.dart';
import '../../models/models.dart';
import '../auth/auth_controller.dart';

String _normalizeDraftAttachmentPath(String raw) {
  var cleaned = raw.trim();
  if (cleaned.isEmpty) return '';
  if (cleaned.toLowerCase().startsWith('file://')) {
    var stripped = cleaned.substring('file://'.length);
    if (stripped.startsWith('///')) {
      stripped = stripped.substring(2);
    } else if (stripped.startsWith('/') &&
        stripped.length >= 3 &&
        stripped[2] == ':' &&
        RegExp(r'^[A-Za-z]').hasMatch(stripped[1])) {
      stripped = stripped.substring(1);
    }
    try {
      stripped = Uri.decodeFull(stripped);
    } catch (_) {}
    cleaned = stripped;
  }
  return cleaned.trim();
}

String _attachmentDedupKey(String rawPath) {
  final slash = rawPath.replaceAll('\\', '/');
  final isWinDrive = slash.length >= 2 &&
      slash[1] == ':' &&
      RegExp(r'^[A-Za-z]').hasMatch(slash[0]);
  return isWinDrive ? slash.toLowerCase() : slash;
}

/// Extracts clean composer text and deduplicated, non-destructive attachments
/// (both inline `[用户上传图片/文件: ...]` markers and native `msg.media` items)
/// from a user message so rewinding restores the full draft without deleting
/// existing files on disk if the user removes a chip before re-sending.
({String text, List<UploadedAttachment> attachments}) extractComposerDraftFromMessage(
  AgentMessage msg,
) {
  final attachments = <UploadedAttachment>[];
  final seenKeys = <String>{};

  final markerRe = RegExp(r'\[用户上传(图片|文件):\s*([^\]]+)\]');
  for (final match in markerRe.allMatches(msg.content)) {
    final kind = match.group(1) ?? '';
    final rawPath = (match.group(2) ?? '').trim();
    final cleanPath = _normalizeDraftAttachmentPath(rawPath);
    if (cleanPath.isEmpty) continue;
    final key = _attachmentDedupKey(cleanPath);
    if (!seenKeys.add(key)) continue;
    attachments.add(
      UploadedAttachment(
        filename: FileUtils.extractFilename(cleanPath),
        isImage: kind == '图片' || FileUtils.isImageFile(cleanPath),
        absPath: cleanPath,
        serverPath: null,
        isUploading: false,
      ),
    );
  }

  for (final media in msg.media) {
    final cleanPath = _normalizeDraftAttachmentPath(media.uri);
    if (cleanPath.isEmpty) continue;
    final key = _attachmentDedupKey(cleanPath);
    if (!seenKeys.add(key)) continue;
    final name = media.displayName.trim().isNotEmpty
        ? media.displayName.trim()
        : FileUtils.extractFilename(cleanPath);
    attachments.add(
      UploadedAttachment(
        filename: name,
        isImage: media.isImage || FileUtils.isImageFile(cleanPath),
        absPath: cleanPath,
        serverPath: null,
        isUploading: false,
      ),
    );
  }

  var text = msg.content.replaceAll(RegExp(r'\[用户上传图片:\s*.*?\]\n?'), '');
  text = text.replaceAll(RegExp(r'\[用户上传文件:\s*.*?\]\n?'), '').trim();
  return (text: text, attachments: attachments);
}

typedef EventSocketFactory = EventSocketClient Function({
  required ServerConfig serverConfig,
  required String nodeId,
  required TokenStore tokenStore,
  Future<bool> Function()? onRefreshAuth,
});

final eventSocketFactoryProvider = Provider<EventSocketFactory>((ref) {
  return ({
    required ServerConfig serverConfig,
    required String nodeId,
    required TokenStore tokenStore,
    Future<bool> Function()? onRefreshAuth,
  }) {
    return NodeEventSocket(
      serverConfig: serverConfig,
      nodeId: nodeId,
      tokenStore: tokenStore,
      onRefreshAuth: onRefreshAuth,
    );
  };
});

class BackgroundTaskCompletionEvent {
  final int seq;
  final String nodeId;
  final String nodeName;
  final String sessionId;
  final String sessionTitle;
  final String rootId;
  final String projectName;

  const BackgroundTaskCompletionEvent({
    required this.seq,
    required this.nodeId,
    required this.nodeName,
    required this.sessionId,
    required this.sessionTitle,
    this.rootId = 'scratch',
    this.projectName = '',
  });
}

class HubState {
  final List<HostNode> nodes;
  final String selectedNodeId;
  final WsConnState wsState;
  final Map<String, List<SessionItem>> projects;
  final List<SessionItem> generalSessions;
  final String activeSessionId;
  final String activeSessionTitle;
  final String activeRootId;
  final List<AgentMessage> messages;
  final bool hasMoreMessages;
  final int? nextBeforeStep;
  final bool isLoadingMessages;
  final bool isLoadingMore;
  final Set<String> runningSessionIds;
  final QuotaData? quota;
  final bool isLoadingQuota;
  final List<UploadedAttachment> pendingAttachments;
  final String selectedMode;
  final String selectedEffort;
  final String selectedModel;
  final String selectedExecutionModel;
  final List<OfficialModelOption> availableModels;
  final String activeSessionModel;
  final String pendingSwitchModel;
  final List<FileRootItem> cachedRoots;
  final SessionChangesData sessionChanges;
  final SessionQueueData sessionQueue;
  final List<ToolApprovalItem> pendingApprovals;
  final Set<String> resolvingApprovalIds;
  final bool supportsToolApproval;
  final bool supportsRewind;
  final ContextWindowUsage? contextWindow;
  final List<OfflineOutboxItem> offlineOutbox;
  final bool isFlushingOutbox;
  final bool isInitializing;
  final bool isShowingCachedData;
  final DateTime? activeCacheUpdatedAt;
  final NodePowerStatus? nodePowerStatus;
  final bool isUpdatingNodePower;
  final int archivedSessionsCount;
  final String draftProjectName;
  final String draftWorkspacePath;
  final String draftRootId;
  final List<BackgroundTaskCompletionEvent> pendingBackgroundCompletions;

  const HubState({
    this.nodes = const [],
    this.selectedNodeId = '',
    this.wsState = WsConnState.disconnected,
    this.projects = const {},
    this.generalSessions = const [],
    this.activeSessionId = '',
    this.activeSessionTitle = '当前会话',
    this.activeRootId = 'scratch',
    this.messages = const [],
    this.hasMoreMessages = false,
    this.nextBeforeStep,
    this.isLoadingMessages = false,
    this.isLoadingMore = false,
    this.runningSessionIds = const {},
    this.quota,
    this.isLoadingQuota = false,
    this.pendingAttachments = const [],
    this.selectedMode = 'auto',
    this.selectedEffort = 'default',
    this.selectedModel = 'gemini-4-neon-high',
    this.selectedExecutionModel = '',
    this.availableModels = kAllOfficialModels,
    this.activeSessionModel = '',
    this.pendingSwitchModel = '',
    this.cachedRoots = const [],
    this.sessionChanges = const SessionChangesData(),
    this.sessionQueue = const SessionQueueData(),
    this.pendingApprovals = const [],
    this.resolvingApprovalIds = const {},
    this.supportsToolApproval = true,
    this.supportsRewind = false,
    this.contextWindow,
    this.offlineOutbox = const [],
    this.isFlushingOutbox = false,
    this.isInitializing = false,
    this.isShowingCachedData = false,
    this.activeCacheUpdatedAt,
    this.nodePowerStatus,
    this.isUpdatingNodePower = false,
    this.archivedSessionsCount = 0,
    this.draftProjectName = '',
    this.draftWorkspacePath = '',
    this.draftRootId = 'scratch',
    this.pendingBackgroundCompletions = const [],
  });

  String get effectiveSessionModel => pendingSwitchModel.isNotEmpty
      ? pendingSwitchModel
      : (activeSessionModel.isNotEmpty
          ? activeSessionModel
          : (activeSessionId.isEmpty ? selectedModel : ''));

  bool get hasPendingModelSwitch =>
      pendingSwitchModel.isNotEmpty && pendingSwitchModel != activeSessionModel;

  HostNode? get currentNode {
    if (selectedNodeId.isEmpty || nodes.isEmpty) return null;
    for (final n in nodes) {
      if (n.id == selectedNodeId) return n;
    }
    return null;
  }

  List<OfflineOutboxItem> get activeSessionOutbox {
    if (selectedNodeId.isEmpty || activeSessionId.isEmpty || offlineOutbox.isEmpty) {
      return const [];
    }
    return offlineOutbox
        .where((e) => e.nodeId == selectedNodeId && e.sessionId == activeSessionId)
        .toList();
  }

  bool get isConnected => wsState == WsConnState.connected;
  bool get isConnecting => wsState == WsConnState.connecting;
  bool get canWrite => currentNode?.canWrite ?? false;
  bool get canDelete => currentNode?.canDelete ?? false;
  bool get isCreatingSession =>
      activeSessionId.startsWith(HubController.creatingSessionPrefix);
  bool get isActiveSessionRunning =>
      activeSessionId.isNotEmpty && runningSessionIds.contains(activeSessionId);
  bool get hasPendingApprovals => pendingApprovals.isNotEmpty;
  List<PlanStepItem> get activePlanSteps => PlanStepItem.extractLatestSteps(messages);
  String get activeFocusText => PlanStepItem.extractLatestFocus(messages);

  HubState copyWith({
    List<HostNode>? nodes,
    String? selectedNodeId,
    WsConnState? wsState,
    Map<String, List<SessionItem>>? projects,
    List<SessionItem>? generalSessions,
    String? activeSessionId,
    String? activeSessionTitle,
    String? activeRootId,
    List<AgentMessage>? messages,
    bool? hasMoreMessages,
    int? nextBeforeStep,
    bool clearNextBeforeStep = false,
    bool? isLoadingMessages,
    bool? isLoadingMore,
    Set<String>? runningSessionIds,
    QuotaData? quota,
    bool clearQuota = false,
    bool? isLoadingQuota,
    List<UploadedAttachment>? pendingAttachments,
    String? selectedMode,
    String? selectedEffort,
    String? selectedModel,
    String? selectedExecutionModel,
    List<OfficialModelOption>? availableModels,
    String? activeSessionModel,
    String? pendingSwitchModel,
    bool clearPendingSwitchModel = false,
    List<FileRootItem>? cachedRoots,
    SessionChangesData? sessionChanges,
    bool clearSessionChanges = false,
    SessionQueueData? sessionQueue,
    bool clearSessionQueue = false,
    List<ToolApprovalItem>? pendingApprovals,
    bool clearPendingApprovals = false,
    Set<String>? resolvingApprovalIds,
    bool? supportsToolApproval,
    bool? supportsRewind,
    ContextWindowUsage? contextWindow,
    bool clearContextWindow = false,
    List<OfflineOutboxItem>? offlineOutbox,
    bool? isFlushingOutbox,
    bool? isInitializing,
    bool? isShowingCachedData,
    DateTime? activeCacheUpdatedAt,
    bool clearActiveCacheUpdatedAt = false,
    NodePowerStatus? nodePowerStatus,
    bool clearNodePowerStatus = false,
    bool? isUpdatingNodePower,
    int? archivedSessionsCount,
    String? draftProjectName,
    String? draftWorkspacePath,
    String? draftRootId,
    List<BackgroundTaskCompletionEvent>? pendingBackgroundCompletions,
  }) {
    return HubState(
      nodes: nodes ?? this.nodes,
      selectedNodeId: selectedNodeId ?? this.selectedNodeId,
      wsState: wsState ?? this.wsState,
      projects: projects ?? this.projects,
      generalSessions: generalSessions ?? this.generalSessions,
      activeSessionId: activeSessionId ?? this.activeSessionId,
      activeSessionTitle: activeSessionTitle ?? this.activeSessionTitle,
      activeRootId: activeRootId ?? this.activeRootId,
      messages: messages ?? this.messages,
      hasMoreMessages: hasMoreMessages ?? this.hasMoreMessages,
      nextBeforeStep: clearNextBeforeStep ? null : (nextBeforeStep ?? this.nextBeforeStep),
      isLoadingMessages: isLoadingMessages ?? this.isLoadingMessages,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      runningSessionIds: runningSessionIds ?? this.runningSessionIds,
      quota: clearQuota ? null : (quota ?? this.quota),
      isLoadingQuota: isLoadingQuota ?? this.isLoadingQuota,
      pendingAttachments: pendingAttachments ?? this.pendingAttachments,
      selectedMode: selectedMode ?? this.selectedMode,
      selectedEffort: selectedEffort ?? this.selectedEffort,
      selectedModel: selectedModel ?? this.selectedModel,
      selectedExecutionModel: selectedExecutionModel ?? this.selectedExecutionModel,
      availableModels: availableModels ?? this.availableModels,
      activeSessionModel: activeSessionModel ?? this.activeSessionModel,
      pendingSwitchModel: clearPendingSwitchModel ? '' : (pendingSwitchModel ?? this.pendingSwitchModel),
      cachedRoots: cachedRoots ?? this.cachedRoots,
      sessionChanges: clearSessionChanges ? const SessionChangesData() : (sessionChanges ?? this.sessionChanges),
      sessionQueue: clearSessionQueue ? const SessionQueueData() : (sessionQueue ?? this.sessionQueue),
      pendingApprovals:
          clearPendingApprovals ? const [] : (pendingApprovals ?? this.pendingApprovals),
      resolvingApprovalIds: clearPendingApprovals
          ? const {}
          : (resolvingApprovalIds ?? this.resolvingApprovalIds),
      supportsToolApproval: supportsToolApproval ?? this.supportsToolApproval,
      supportsRewind: supportsRewind ?? this.supportsRewind,
      contextWindow: clearContextWindow ? null : (contextWindow ?? this.contextWindow),
      offlineOutbox: offlineOutbox ?? this.offlineOutbox,
      isFlushingOutbox: isFlushingOutbox ?? this.isFlushingOutbox,
      isInitializing: isInitializing ?? this.isInitializing,
      isShowingCachedData: isShowingCachedData ?? this.isShowingCachedData,
      activeCacheUpdatedAt: clearActiveCacheUpdatedAt
          ? null
          : (activeCacheUpdatedAt ?? this.activeCacheUpdatedAt),
      nodePowerStatus: clearNodePowerStatus
          ? null
          : (nodePowerStatus ?? this.nodePowerStatus),
      isUpdatingNodePower: isUpdatingNodePower ?? this.isUpdatingNodePower,
      archivedSessionsCount: archivedSessionsCount ?? this.archivedSessionsCount,
      draftProjectName: draftProjectName ?? this.draftProjectName,
      draftWorkspacePath: draftWorkspacePath ?? this.draftWorkspacePath,
      draftRootId: draftRootId ?? this.draftRootId,
      pendingBackgroundCompletions:
          pendingBackgroundCompletions ?? this.pendingBackgroundCompletions,
    );
  }
}

class HubController extends Notifier<HubState> {
  final bool isSecondaryPane;

  HubController({this.isSecondaryPane = false});

  static const _selectedNodePrefKey = 'v2_selected_node';
  static const _editToolNames = {'edit_file', 'write_file', 'replace_file_content', 'multi_replace_file_content'};

  EventSocketClient? _socket;
  StreamSubscription<WsServerEvent>? _wsEventSub;
  StreamSubscription<WsConnState>? _wsStateSub;
  Timer? _quotaTimer;
  Timer? _powerPollTimer;
  Timer? _bgTaskPollTimer;
  int _bgTaskPollTick = 0;
  int _bgCompletionSeq = 0;
  final Map<String, Set<String>> _knownRunningByNode = {};
  final Set<String> _primedRunningNodes = {};
  final Map<String, ({String title, String rootId, String projectName})>
      _sessionMetaByKey = {};
  final Map<String, DateTime> _suppressedCompletionUntil = {};
  int _powerPollIntervalSec = 0;
  bool _disposed = false;
  DateTime? _pausedAt;
  DateTime? _lastResumedAt;
  bool _isAppInBackground = false;
  String _lastNotifiedRunningTitle = '';
  String _lastNotifiedRunningBody = '';
  int _lastAskQuestionStep = -1;
  Future<List<HostNode>>? _inFlightRefreshNodes;
  bool _isFlushingOutbox = false;
  bool _bgPollInFlight = false;
  int _nodeOpEpoch = 0;
  int _clientMsgSeq = 0;

  String _nextClientMsgId() => 'msg_${DateTime.now().microsecondsSinceEpoch}_${++_clientMsgSeq}';
  CachedHubSnapshot _cacheSnapshot = const CachedHubSnapshot();
  Timer? _cachePersistTimer;
  String _subscribedSessionId = '';
  ({String nodeId, SessionItem item, String? projectName, DateTime createdAt})? _pendingCreatedSession;
  final Map<String, ({List<OfficialModelOption> models, String defaultModel})> _modelsByNode = {};
  String _socketNodeId = '';

  static const String creatingSessionPrefix = '__creating_';

  @override
  HubState build() {
    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      final prevAuthed = prev?.status == AuthStatus.authenticated;
      final prevUser = prev?.user?.username ?? '';
      final nextUser = next.user?.username ?? '';
      final loggedOut = prevAuthed && next.status != AuthStatus.authenticated;
      final switchedUser =
          prevUser.isNotEmpty && nextUser.isNotEmpty && prevUser != nextUser;
      if (loggedOut || switchedUser) {
        ref.invalidateSelf();
      }
    });
    ref.onDispose(() {
      _disposed = true;
      _quotaTimer?.cancel();
      _powerPollTimer?.cancel();
      _bgTaskPollTimer?.cancel();
      _cachePersistTimer?.cancel();
      _disposeSocketSync();
      if (!isSecondaryPane && AndroidNativeBridge.isAndroidNative) {
        unawaited(AndroidNativeBridge.stopRunningNotification());
      }
    });
    return const HubState();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  void _disposeSocketSync() {
    _subscribedSessionId = '';
    _socketNodeId = '';
    _wsEventSub?.cancel();
    _wsEventSub = null;
    _wsStateSub?.cancel();
    _wsStateSub = null;
    final old = _socket;
    _socket = null;
    old?.dispose();
  }

  int? _latestStepIndex(List<AgentMessage> messages) {
    int? latest;
    for (final m in messages) {
      if (m.stepIndex >= 0 && (latest == null || m.stepIndex > latest)) {
        latest = m.stepIndex;
      }
    }
    return latest;
  }

  void _startSocketForNode(
    String nodeId, {
    String? initialSessionId,
    int? initialSinceStep,
  }) {
    _disposeSocketSync();
    _socketNodeId = nodeId;
    final factory = ref.read(eventSocketFactoryProvider);
    final socket = factory(
      serverConfig: _api.serverConfig,
      nodeId: nodeId,
      tokenStore: _api.tokenStore,
      onRefreshAuth: _api.refreshSessionLocked,
    );
    _socket = socket;

    var hadConnectedOnce = false;
    _wsStateSub = socket.connectionStates.listen((connState) {
      if (_disposed || _socket != socket) return;
      final prevState = state.wsState;
      state = state.copyWith(wsState: connState);
      if (connState == WsConnState.connected) {
        final isReconnect = hadConnectedOnce && prevState != WsConnState.connected;
        hadConnectedOnce = true;
        if (isReconnect) {
          unawaited(refreshNodes());
          unawaited(refreshSessionTree());
          unawaited(() async {
            if (state.activeSessionId.isNotEmpty) {
              await _syncActiveSessionSilent();
            }
            if (!_disposed && !isSecondaryPane && state.offlineOutbox.isNotEmpty) {
              await flushOfflineOutbox();
            }
          }());
        } else if (!isSecondaryPane && state.offlineOutbox.isNotEmpty) {
          unawaited(flushOfflineOutbox());
        }
      } else if (connState == WsConnState.disconnected &&
          prevState == WsConnState.connected) {
        unawaited(refreshNodes());
      }
    });
    _wsEventSub = socket.events.listen(_onWsEvent);

    final initSid = (initialSessionId ?? '').trim();
    if (initSid.isNotEmpty) {
      _subscribeSession(initSid, sinceStep: initialSinceStep);
    }
    unawaited(socket.connect());
  }

  void _subscribeSession(String sessionId, {int? sinceStep}) {
    final socket = _socket;
    if (socket == null || sessionId.isEmpty) return;
    _subscribedSessionId = sessionId;
    socket.subscribe(sessionId, sinceStep: sinceStep);
  }

  void _updateMemoryCacheForActiveSession({
    required String nodeId,
    required String sessionId,
    required String title,
    required String rootId,
    required String activeModel,
    required List<AgentMessage> messages,
  }) {
    if (nodeId.isEmpty || sessionId.isEmpty) return;
    final confirmed = messages.where((m) => m.stepIndex >= 0).toList();
    if (confirmed.isEmpty) return;
    final sliced = confirmed.length > SessionCacheStore.maxMessagesPerSession
        ? confirmed.sublist(confirmed.length - SessionCacheStore.maxMessagesPerSession)
        : confirmed;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final nextSessions = Map<String, CachedSessionMessages>.from(_cacheSnapshot.sessionsByKey);
    nextSessions[CachedHubSnapshot.sessionKey(nodeId, sessionId)] = CachedSessionMessages(
      nodeId: nodeId,
      sessionId: sessionId,
      title: title,
      rootId: rootId.isNotEmpty ? rootId : 'scratch',
      activeModel: activeModel,
      messages: sliced,
      updatedAtMs: nowMs,
    );
    final nextLast = Map<String, String>.from(_cacheSnapshot.lastSessionIdByNode);
    nextLast[nodeId] = sessionId;
    _cacheSnapshot = CachedHubSnapshot(
      nodes: _cacheSnapshot.nodes,
      lastNodeId: nodeId,
      lastSessionIdByNode: nextLast,
      treesByNode: _cacheSnapshot.treesByNode,
      sessionsByKey: nextSessions,
    );
  }

  void _schedulePersistActiveSessionCache({bool immediate = false}) {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return;
    final msgs = state.messages;
    if (msgs.where((m) => m.stepIndex >= 0).isEmpty) return;

    final title = state.activeSessionTitle;
    final rootId = state.activeRootId;
    final activeModel = state.activeSessionModel;

    _updateMemoryCacheForActiveSession(
      nodeId: nodeId,
      sessionId: sid,
      title: title,
      rootId: rootId,
      activeModel: activeModel,
      messages: msgs,
    );

    _cachePersistTimer?.cancel();
    if (immediate) {
      unawaited(
        SessionCacheStore.saveSessionMessages(
          nodeId: nodeId,
          sessionId: sid,
          title: title,
          rootId: rootId,
          activeModel: activeModel,
          messages: msgs,
        ),
      );
      return;
    }

    _cachePersistTimer = Timer(const Duration(milliseconds: 1200), () {
      if (_disposed) return;
      unawaited(
        SessionCacheStore.saveSessionMessages(
          nodeId: nodeId,
          sessionId: sid,
          title: title,
          rootId: rootId,
          activeModel: activeModel,
          messages: msgs,
        ),
      );
    });
  }

  ({List<OfficialModelOption> models, String selectedModel}) _catalogStateForNode(String nodeId) {
    final cached = _modelsByNode[nodeId];
    if (cached == null || cached.models.isEmpty) {
      return (models: const [], selectedModel: '');
    }
    var nextSelected = '';
    if (state.selectedNodeId == nodeId &&
        state.selectedModel.isNotEmpty &&
        cached.models.any((m) => m.id == state.selectedModel)) {
      nextSelected = state.selectedModel;
    } else if (cached.defaultModel.isNotEmpty &&
        cached.models.any((m) => m.id == cached.defaultModel)) {
      nextSelected = cached.defaultModel;
    } else {
      nextSelected = cached.models.first.id;
    }
    return (models: cached.models, selectedModel: nextSelected);
  }

  void _applyNodeCacheToState(String nodeId, {List<HostNode>? nodesOverride}) {
    final cachedTree = _cacheSnapshot.treesByNode[nodeId];
    final cachedSession = _cacheSnapshot.latestSessionForNode(nodeId);
    final catalogState = _catalogStateForNode(nodeId);
    final nextNodes = nodesOverride ??
        (_cacheSnapshot.nodes.isNotEmpty
            ? _cacheSnapshot.nodes
                .map(
                  (n) => n.copyWith(
                    isOnline: false,
                    engineAlive: false,
                  ),
                )
                .toList()
            : state.nodes);

    state = state.copyWith(
      nodes: nextNodes,
      selectedNodeId: nodeId,
      projects: cachedTree?.projects ?? const {},
      generalSessions: cachedTree?.generalSessions ?? const [],
      activeSessionId: cachedSession?.sessionId ?? '',
      activeSessionTitle: cachedSession?.title ?? '暂无缓存会话',
      activeRootId: cachedSession?.rootId ?? 'scratch',
      messages: cachedSession?.messages ?? const [],
      hasMoreMessages: false,
      clearNextBeforeStep: true,
      isLoadingMessages: false,
      runningSessionIds: const {},
      selectedModel: catalogState.selectedModel,
      availableModels: catalogState.models,
      activeSessionModel: cachedSession?.activeModel ?? '',
      clearPendingSwitchModel: true,
      clearSessionChanges: true,
      clearSessionQueue: true,
      clearPendingApprovals: true,
      supportsToolApproval: true,
      supportsRewind: false,
      clearContextWindow: true,
      isShowingCachedData: cachedSession != null && cachedSession.messages.isNotEmpty,
      activeCacheUpdatedAt: cachedSession?.updatedAt,
      clearActiveCacheUpdatedAt: cachedSession == null,
    );
  }

  Future<void> initializeForUser(
    UserProfile user, {
    String? preferredNodeId,
    String? preferredSessionId,
    String? preferredSessionTitle,
    String? preferredRootId,
    String? avoidNodeId,
    String? avoidSessionId,
  }) async {
    _disposed = false;
    final authState = ref.read(authControllerProvider);
    final userId = '${user.id}';
    final baseUrl = authState.serverConfig.baseUrl;
    final scope = SessionCacheStore.scopeKeyFor(baseUrl: baseUrl, userId: userId);
    OfflineOutboxStore.setActiveScope(baseUrl: baseUrl, userId: userId);
    SessionCacheStore.setActiveScope(baseUrl: baseUrl, userId: userId);
    state = state.copyWith(isInitializing: true);
    try {
      final results = await Future.wait<dynamic>([
        OfflineOutboxStore.load(scopeKey: scope),
        SessionCacheStore.loadSnapshot(scopeKey: scope),
      ]);
      if (_disposed || ref.read(authControllerProvider).status == AuthStatus.unauthenticated) return;
      final curAuth = ref.read(authControllerProvider);
      final curUser = curAuth.user;
      if (curUser != null) {
        final curScope = SessionCacheStore.scopeKeyFor(
          baseUrl: curAuth.serverConfig.baseUrl,
          userId: '${curUser.id}',
        );
        if (curScope != scope) return;
      }

      final loadedOutbox = results[0] as List<OfflineOutboxItem>;
      _cacheSnapshot = results[1] as CachedHubSnapshot;

      if (loadedOutbox.isNotEmpty) {
        state = state.copyWith(offlineOutbox: loadedOutbox);
      }

      String? savedNode;
      if (!isSecondaryPane) {
        try {
          final prefs = await SharedPreferences.getInstance();
          savedNode = prefs.getString(_selectedNodePrefKey);
        } catch (_) {}
      }

      var warmedNodeId = '';
      if (!isSecondaryPane) {
        if (savedNode != null && _cacheSnapshot.hasCacheForNode(savedNode)) {
          warmedNodeId = savedNode;
        } else if (_cacheSnapshot.lastNodeId.isNotEmpty &&
            _cacheSnapshot.hasCacheForNode(_cacheSnapshot.lastNodeId)) {
          warmedNodeId = _cacheSnapshot.lastNodeId;
        } else if (_cacheSnapshot.nodes.isNotEmpty) {
          warmedNodeId = _cacheSnapshot.nodes.first.id;
        }
      }

      if (warmedNodeId.isNotEmpty) {
        _applyNodeCacheToState(warmedNodeId);
        // Pre-connect event WebSocket in parallel with getNodes() using cached session context.
        _startSocketForNode(
          warmedNodeId,
          initialSessionId: state.activeSessionId,
          initialSinceStep: _latestStepIndex(state.messages),
        );
      }

      List<HostNode> nodes = const [];
      var defaultNode = '';
      try {
        final res = await _api.getNodes();
        nodes = res.$1;
        defaultNode = res.$2;
      } catch (_) {
        if (!_disposed) {
          state = state.copyWith(isInitializing: false);
        }
        return;
      }
      if (_disposed) return;

      var targetNodeId = '';
      final cleanPrefNode = (preferredNodeId ?? '').trim();
      if (cleanPrefNode.isNotEmpty && nodes.any((n) => n.id == cleanPrefNode)) {
        targetNodeId = cleanPrefNode;
      } else if (isSecondaryPane) {
        final cleanAvoid = (avoidNodeId ?? '').trim();
        final otherOnline = nodes.where((n) => n.id != cleanAvoid && n.isOnline);
        if (otherOnline.isNotEmpty) {
          targetNodeId = otherOnline.first.id;
        } else {
          final otherAny = nodes.where((n) => n.id != cleanAvoid);
          if (otherAny.isNotEmpty) {
            targetNodeId = otherAny.first.id;
          } else if (nodes.isNotEmpty) {
            targetNodeId = nodes.first.id;
          }
        }
      } else if (savedNode != null && nodes.any((n) => n.id == savedNode)) {
        targetNodeId = savedNode;
      } else if (defaultNode.isNotEmpty && nodes.any((n) => n.id == defaultNode)) {
        targetNodeId = defaultNode;
      } else if (nodes.isNotEmpty) {
        targetNodeId = nodes.first.id;
      }

      if (targetNodeId.isNotEmpty && !isSecondaryPane) {
        _cacheSnapshot = CachedHubSnapshot(
          nodes: nodes,
          lastNodeId: targetNodeId,
          lastSessionIdByNode: _cacheSnapshot.lastSessionIdByNode,
          treesByNode: _cacheSnapshot.treesByNode,
          sessionsByKey: _cacheSnapshot.sessionsByKey,
        );
        unawaited(SessionCacheStore.saveNodes(nodes, selectedNodeId: targetNodeId));
      }

      if (targetNodeId.isNotEmpty &&
          !isSecondaryPane &&
          targetNodeId != warmedNodeId &&
          _cacheSnapshot.hasCacheForNode(targetNodeId)) {
        _applyNodeCacheToState(targetNodeId, nodesOverride: nodes);
      } else {
        state = state.copyWith(nodes: nodes, selectedNodeId: targetNodeId);
      }
      state = state.copyWith(isInitializing: false);

      if (targetNodeId.isNotEmpty) {
        final canReuse = targetNodeId == warmedNodeId &&
            _socket != null &&
            _socketNodeId == targetNodeId;
        await _connectAndLoadNode(targetNodeId, reuseExistingSocket: canReuse);
        if (_disposed) return;

        final cleanPrefSid = (preferredSessionId ?? '').trim();
        if (cleanPrefSid.isNotEmpty && state.activeSessionId != cleanPrefSid) {
          await selectSession(
            SessionItem(
              id: cleanPrefSid,
              title: (preferredSessionTitle != null &&
                      preferredSessionTitle.trim().isNotEmpty)
                  ? preferredSessionTitle.trim()
                  : '会话',
              rootId: (preferredRootId != null &&
                      preferredRootId.trim().isNotEmpty)
                  ? preferredRootId.trim()
                  : 'scratch',
            ),
          );
        } else if (isSecondaryPane &&
            avoidNodeId == targetNodeId &&
            avoidSessionId != null &&
            avoidSessionId.isNotEmpty &&
            state.activeSessionId == avoidSessionId) {
          // Avoid opening the exact same session on the same node by default.
          final all = <SessionItem>[
            for (final list in state.projects.values) ...list,
            ...state.generalSessions,
          ];
          for (final s in all) {
            if (s.id != avoidSessionId) {
              await selectSession(s);
              break;
            }
          }
        }
      } else if (warmedNodeId.isNotEmpty) {
        _disposeSocketSync();
      }
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(isInitializing: false);
      }
    }
  }

  /// 向网关拉取最新节点列表与在线状态；并发调用自动合并为同一请求。
  Future<List<HostNode>> refreshNodes({bool force = false}) async {
    if (_disposed) return state.nodes;
    if (!force) {
      final inFlight = _inFlightRefreshNodes;
      if (inFlight != null) return inFlight;
    }

    final future = () async {
      try {
        final (nodes, _) = await _api.getNodes(forceRefresh: force);
        if (!_disposed && nodes.isNotEmpty) {
          state = state.copyWith(nodes: nodes);
          return nodes;
        }
      } catch (_) {}
      return state.nodes;
    }();

    _inFlightRefreshNodes = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightRefreshNodes, future)) {
        _inFlightRefreshNodes = null;
      }
    }
  }

  Future<void> reset() async {
    final authState = ref.read(authControllerProvider);
    final user = authState.user;
    final scope = user != null
        ? SessionCacheStore.scopeKeyFor(
            baseUrl: authState.serverConfig.baseUrl,
            userId: '${user.id}',
          )
        : null;
    _nodeOpEpoch += 1;
    _quotaTimer?.cancel();
    _quotaTimer = null;
    _powerPollTimer?.cancel();
    _powerPollTimer = null;
    _bgTaskPollTimer?.cancel();
    _bgTaskPollTimer = null;
    _cachePersistTimer?.cancel();
    _cachePersistTimer = null;
    _cacheSnapshot = const CachedHubSnapshot();
    _modelsByNode.clear();
    _sessionMetaByKey.clear();
    _knownRunningByNode.clear();
    _primedRunningNodes.clear();
    _suppressedCompletionUntil.clear();
    _disposeSocketSync();
    _lastNotifiedRunningTitle = '';
    _lastNotifiedRunningBody = '';
    _lastAskQuestionStep = -1;
    if (AndroidNativeBridge.isAndroidNative) {
      unawaited(AndroidNativeBridge.stopRunningNotification());
    }
    state = const HubState();
    await Future.wait([
      OfflineOutboxStore.clear(scopeKey: scope),
      SessionCacheStore.clear(scopeKey: scope),
    ]);
  }

  Future<String?> switchNode(String nodeId) async {
    HostNode? findTarget(List<HostNode> list) {
      for (final n in list) {
        if (n.id == nodeId) return n;
      }
      return null;
    }

    if (nodeId == state.selectedNodeId) {
      final current = findTarget(state.nodes);
      final needsReconnect = current == null ||
          (!current.isOnline && !current.isLocal) ||
          state.wsState != WsConnState.connected;
      if (needsReconnect) {
        unawaited(_socket?.reconnectNow());
        unawaited(refreshNodes(force: true));
        await Future.wait([
          refreshSessionTree(autoSelectFirst: state.activeSessionId.isEmpty)
              .then((_) => refreshFileRoots()),
          fetchQuota(),
          fetchModels(),
        ]);
      }
      return null;
    }

    final switchEpoch = ++_nodeOpEpoch;
    var target = findTarget(state.nodes);
    if (target == null || (!target.isOnline && !target.isLocal)) {
      // 缓存显示离线或缺失时向网关实时重探，防止远端重启后前端长期被旧状态锁定
      final latestNodes = await refreshNodes(force: true);
      if (_disposed || switchEpoch != _nodeOpEpoch) return null;
      target = findTarget(latestNodes);
    }
    if (target == null) return '未找到目标节点';

    if (!target.isOnline && !target.isLocal) {
      if (_cacheSnapshot.hasCacheForNode(nodeId)) {
        _disposeSocketSync();
        _quotaTimer?.cancel();
        _applyNodeCacheToState(nodeId, nodesOverride: state.nodes);
        if (!isSecondaryPane) {
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_selectedNodePrefKey, nodeId);
          } catch (_) {}
        }
        return null;
      }
      return '【${target.name}】当前处于离线状态';
    }

    if (!isSecondaryPane) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_selectedNodePrefKey, nodeId);
      } catch (_) {}
    }

    if (_cacheSnapshot.hasCacheForNode(nodeId)) {
      _applyNodeCacheToState(nodeId, nodesOverride: state.nodes);
    } else {
      final catalogState = _catalogStateForNode(nodeId);
      state = state.copyWith(
        selectedNodeId: nodeId,
        projects: const {},
        generalSessions: const [],
        activeSessionId: '',
        activeSessionTitle: '正在接入 ${target.name}...',
        activeRootId: 'scratch',
        messages: const [],
        hasMoreMessages: false,
        clearNextBeforeStep: true,
        clearQuota: true,
        selectedModel: catalogState.selectedModel,
        availableModels: catalogState.models,
        activeSessionModel: '',
        clearPendingSwitchModel: true,
        clearSessionChanges: true,
        clearSessionQueue: true,
        clearPendingApprovals: true,
        clearContextWindow: true,
        supportsToolApproval: true,
        cachedRoots: const [],
        pendingAttachments: const [],
        isShowingCachedData: false,
        clearActiveCacheUpdatedAt: true,
        clearNodePowerStatus: true,
        archivedSessionsCount: 0,
      );
    }

    await _connectAndLoadNode(nodeId);
    return null;
  }

  Future<void> _connectAndLoadNode(
    String nodeId, {
    bool reuseExistingSocket = false,
  }) async {
    _quotaTimer?.cancel();
    _powerPollTimer?.cancel();
    _bgTaskPollTimer?.cancel();
    _powerPollIntervalSec = 0;

    if (!reuseExistingSocket || _socket == null || _socketNodeId != nodeId) {
      _startSocketForNode(
        nodeId,
        initialSessionId: state.activeSessionId,
        initialSinceStep: _latestStepIndex(state.messages),
      );
    }

    _quotaTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!_disposed && state.selectedNodeId == nodeId) {
        unawaited(refreshNodes());
        fetchQuota();
        unawaited(fetchModels());
      }
    });
    _ensureBgTaskPollTimer();

    await Future.wait([
      refreshSessionTree(autoSelectFirst: true).then((_) => refreshFileRoots()),
      fetchQuota(),
      fetchModels(),
      refreshNodePowerStatus(),
    ]);
  }

  void handleAppPaused() {
    _isAppInBackground = true;
    _pausedAt = DateTime.now();
  }

  Future<void> handleAppResumed() async {
    _isAppInBackground = false;
    if (_disposed || state.selectedNodeId.isEmpty) return;
    final now = DateTime.now();
    if (_lastResumedAt != null && now.difference(_lastResumedAt!) < const Duration(seconds: 2)) {
      return;
    }
    final pausedSeconds = _pausedAt == null ? 0 : now.difference(_pausedAt!).inSeconds;
    _pausedAt = null;
    _lastResumedAt = now;

    final socket = _socket;
    if (socket != null && (socket.currentState != WsConnState.connected || pausedSeconds >= 5)) {
      unawaited(socket.reconnectNow(refreshToken: pausedSeconds >= 60));
    }
    unawaited(refreshNodes().then((_) {
      if (!_disposed && state.offlineOutbox.isNotEmpty) {
        unawaited(flushOfflineOutbox());
      }
    }));
    unawaited(refreshSessionTree());
    unawaited(fetchModels());
    unawaited(refreshNodePowerStatus());
    if (state.activeSessionId.isNotEmpty) {
      await _syncActiveSessionSilent();
    }
    _syncRunningNotification();
  }

  void handleNetworkOnline() {
    if (_disposed || state.selectedNodeId.isEmpty) return;
    final socket = _socket;
    if (socket != null && socket.currentState != WsConnState.connected) {
      unawaited(socket.reconnectNow());
    }
    unawaited(refreshNodes());
  }

  void consumeBackgroundCompletions(int upToSeq) {
    if (state.pendingBackgroundCompletions.isEmpty) return;
    final remaining = state.pendingBackgroundCompletions
        .where((e) => e.seq > upToSeq)
        .toList();
    if (remaining.length != state.pendingBackgroundCompletions.length) {
      state = state.copyWith(pendingBackgroundCompletions: remaining);
    }
  }

  void _suppressCompletionFor(String nodeId, String sessionId) {
    if (nodeId.isEmpty || sessionId.isEmpty) return;
    final key = '$nodeId::$sessionId';
    _suppressedCompletionUntil[key] =
        DateTime.now().add(const Duration(seconds: 30));
    _knownRunningByNode[nodeId]?.remove(sessionId);
  }

  void _markSessionRunningLocally(
    String nodeId,
    String sessionId, {
    String? title,
    String? rootId,
    String? projectName,
  }) {
    if (isSecondaryPane || nodeId.isEmpty || sessionId.isEmpty) return;
    if (sessionId.startsWith(creatingSessionPrefix)) return;
    if (_primedRunningNodes.contains(nodeId)) {
      _knownRunningByNode.putIfAbsent(nodeId, () => <String>{}).add(sessionId);
    }
    if (title != null && title.trim().isNotEmpty) {
      final key = '$nodeId::$sessionId';
      final prev = _sessionMetaByKey[key];
      _sessionMetaByKey[key] = (
        title: title.trim(),
        rootId: (rootId != null && rootId.trim().isNotEmpty)
            ? rootId.trim()
            : (prev?.rootId ?? 'scratch'),
        projectName: projectName ?? (prev?.projectName ?? ''),
      );
    }
  }

  String _resolveNodeDisplayName(String nodeId) {
    for (final n in state.nodes) {
      if (n.id == nodeId) {
        final name = n.name.trim();
        if (name.isNotEmpty) return name;
      }
    }
    return nodeId;
  }

  void _processSessionTreeForCompletions(String nodeId, SessionTreeData tree) {
    if (isSecondaryPane || _disposed || nodeId.isEmpty) return;
    final currentSessionsById = <String, SessionItem>{};
    final nextRunning = Set<String>.from(tree.runningSessionIds);

    for (final entry in tree.projects.entries) {
      for (final s in entry.value) {
        currentSessionsById[s.id] = s;
        _sessionMetaByKey['$nodeId::${s.id}'] = (
          title: s.title,
          rootId: s.rootId.isNotEmpty ? s.rootId : 'scratch',
          projectName: entry.key,
        );
        if (s.isRunning) {
          nextRunning.add(s.id);
        }
      }
    }
    for (final s in tree.generalSessions) {
      currentSessionsById[s.id] = s;
      _sessionMetaByKey['$nodeId::${s.id}'] = (
        title: s.title,
        rootId: s.rootId.isNotEmpty ? s.rootId : 'scratch',
        projectName: '',
      );
      if (s.isRunning) {
        nextRunning.add(s.id);
      }
    }

    if (!_primedRunningNodes.contains(nodeId)) {
      _primedRunningNodes.add(nodeId);
      _knownRunningByNode[nodeId] = nextRunning;
      return;
    }

    final prevRunning = _knownRunningByNode[nodeId] ?? const <String>{};
    final finished = prevRunning.difference(nextRunning);
    _knownRunningByNode[nodeId] = nextRunning;

    if (finished.isEmpty || _isAppInBackground) return;
    if (!ref.read(notificationPrefsProvider).inAppTaskDoneBannerEnabled) return;

    final now = DateTime.now();
    _suppressedCompletionUntil.removeWhere((_, until) => until.isBefore(now));
    final nodeName = _resolveNodeDisplayName(nodeId);
    final newEvents = <BackgroundTaskCompletionEvent>[];

    for (final sid in finished) {
      if (sid.startsWith(creatingSessionPrefix)) continue;
      final key = '$nodeId::$sid';
      final suppressedUntil = _suppressedCompletionUntil[key];
      if (suppressedUntil != null && suppressedUntil.isAfter(now)) continue;
      if (nodeId == state.selectedNodeId && sid == state.activeSessionId) {
        continue;
      }
      final current = currentSessionsById[sid];
      if (current == null) continue;
      final meta = _sessionMetaByKey[key];
      final title = current.title.trim().isNotEmpty
          ? current.title.trim()
          : (meta?.title.trim().isNotEmpty == true ? meta!.title.trim() : sid);
      newEvents.add(
        BackgroundTaskCompletionEvent(
          seq: ++_bgCompletionSeq,
          nodeId: nodeId,
          nodeName: nodeName,
          sessionId: sid,
          sessionTitle: title,
          rootId: current.rootId.isNotEmpty
              ? current.rootId
              : (meta?.rootId ?? 'scratch'),
          projectName: meta?.projectName ?? '',
        ),
      );
    }

    // Evict stale session metadata for this node that no longer exists in the latest tree.
    final nodePrefix = '$nodeId::';
    _sessionMetaByKey.removeWhere(
      (k, _) => k.startsWith(nodePrefix) && !currentSessionsById.containsKey(k.substring(nodePrefix.length)),
    );

    if (newEvents.isNotEmpty) {
      final combined = [
        ...state.pendingBackgroundCompletions,
        ...newEvents,
      ];
      const maxPendingCompletions = 20;
      final trimmed = combined.length > maxPendingCompletions
          ? combined.sublist(combined.length - maxPendingCompletions)
          : combined;
      state = state.copyWith(
        pendingBackgroundCompletions: trimmed,
      );
    }
  }

  void _ensureBgTaskPollTimer() {
    if (isSecondaryPane) return;
    _bgTaskPollTimer?.cancel();
    _bgTaskPollTick = 0;
    _bgTaskPollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_disposed || _isAppInBackground || state.selectedNodeId.isEmpty) {
        return;
      }
      if (!ref.read(notificationPrefsProvider).inAppTaskDoneBannerEnabled) {
        return;
      }
      if (_bgPollInFlight) return;
      _bgPollInFlight = true;
      unawaited(() async {
        try {
          await refreshSessionTree(autoSelectFirst: false);
          if (_disposed) return;
          if (++_bgTaskPollTick % 2 == 0) {
            final activeNodeId = state.selectedNodeId;
            final otherNodes = state.nodes
                .where((node) => node.id != activeNodeId && node.isOnline && node.engineAlive)
                .toList();
            for (final node in otherNodes) {
              if (_disposed) break;
              try {
                final otherTree = await _api.getSessionTree(node.id);
                if (_disposed) return;
                _processSessionTreeForCompletions(node.id, otherTree);
              } catch (_) {}
            }
          }
        } finally {
          _bgPollInFlight = false;
        }
      }());
    });
  }

  void _syncRunningNotification() {
    if (isSecondaryPane || !AndroidNativeBridge.isAndroidNative || _disposed) return;
    if (state.isActiveSessionRunning) {
      if (_isAppInBackground && _lastNotifiedRunningTitle.isEmpty) {
        return;
      }
      final title = state.activeSessionTitle.trim().isNotEmpty
          ? state.activeSessionTitle.trim()
          : 'AGY Remote 任务运行中';
      final focus = state.activeFocusText.trim();
      final body = focus.isNotEmpty ? focus : 'Agent 正在执行指令...';
      if (title == _lastNotifiedRunningTitle && body == _lastNotifiedRunningBody) {
        return;
      }
      _lastNotifiedRunningTitle = title;
      _lastNotifiedRunningBody = body;
      unawaited(AndroidNativeBridge.updateRunningNotification(title: title, body: body));
    } else if (_lastNotifiedRunningTitle.isNotEmpty || _lastNotifiedRunningBody.isNotEmpty) {
      _lastNotifiedRunningTitle = '';
      _lastNotifiedRunningBody = '';
      unawaited(AndroidNativeBridge.stopRunningNotification());
    }
  }

  void _maybeNotifyAskQuestion(AgentMessage step) {
    if (isSecondaryPane || !AndroidNativeBridge.isAndroidNative || !_isAppInBackground) return;
    if (step.stepIndex <= _lastAskQuestionStep) return;
    for (final tool in step.toolCalls) {
      if (tool.name == 'ask_question') {
        final qs = AskQuestionItem.parseFromTool(tool);
        if (qs.isNotEmpty) {
          _lastAskQuestionStep = step.stepIndex;
          unawaited(
            AndroidNativeBridge.showAlertNotification(
              title: 'Agent 等待你的确认',
              body: qs.first.question,
              id: 2002,
            ),
          );
          return;
        }
      }
    }
  }

  String _extractLatestModel(List<AgentMessage> messages, [String fallback = '']) {
    for (var i = messages.length - 1; i >= 0; i--) {
      final m = messages[i].model.trim();
      if (m.isNotEmpty) return m;
    }
    return fallback;
  }

  Future<void> _syncActiveSessionSilent({
    bool ensureSubscribed = false,
    bool replaceMessages = false,
  }) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (_disposed || nodeId.isEmpty || sid.isEmpty) return;
    try {
      final page = await _api.getSessionMessages(nodeId, sid);
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) {
        return;
      }
      final List<AgentMessage> merged;
      if (replaceMessages) {
        merged = List<AgentMessage>.from(page.messages)
          ..sort((a, b) => a.stepIndex.compareTo(b.stepIndex));
      } else {
        final byKey = <String, AgentMessage>{};
        final int? serverMinStep = page.messages.isEmpty
            ? null
            : page.messages.map((m) => m.stepIndex).reduce((a, b) => a < b ? a : b);
        if (serverMinStep != null) {
          for (final m in state.messages) {
            // Keep older paginated messages below the latest server window; drop rewound tail steps.
            if (m.stepIndex >= 0 && m.stepIndex < serverMinStep) {
              byKey['${m.stepIndex}_${m.msgType}'] = m;
            }
          }
        }
        final serverUserTexts = page.messages.where((m) => m.isUser).map((m) => m.content).toSet();
        for (final m in page.messages) {
          byKey['${m.stepIndex}_${m.msgType}'] = m;
        }
        merged = byKey.values.toList()..sort((a, b) => a.stepIndex.compareTo(b.stepIndex));
        for (final m in state.messages) {
          if (m.stepIndex < 0 && !(m.isUser && serverUserTexts.contains(m.content))) {
            merged.add(m);
          }
        }
      }
      final nextRunning = Set<String>.from(state.runningSessionIds);
      if (page.isRunning) {
        nextRunning.add(sid);
      } else {
        nextRunning.remove(sid);
      }
      final detectedModel = page.activeModel.isNotEmpty
          ? page.activeModel
          : _extractLatestModel(merged, state.activeSessionModel);
      state = state.copyWith(
        messages: merged,
        hasMoreMessages: replaceMessages ? page.hasMore : (page.hasMore || state.hasMoreMessages),
        nextBeforeStep: replaceMessages ? page.nextBeforeStep : (page.nextBeforeStep ?? state.nextBeforeStep),
        runningSessionIds: nextRunning,
        activeSessionModel: detectedModel,
        clearPendingSwitchModel:
            detectedModel.isNotEmpty && state.pendingSwitchModel == detectedModel,
        pendingApprovals: page.pendingApprovals,
        resolvingApprovalIds: _pruneResolvingIds(page.pendingApprovals),
        supportsToolApproval: page.supportsToolApproval,
        supportsRewind: page.supportsRewind,
        contextWindow: page.contextWindow ?? state.contextWindow,
        isShowingCachedData: false,
        clearActiveCacheUpdatedAt: true,
      );
      _schedulePersistActiveSessionCache(immediate: true);
      if (ensureSubscribed || _subscribedSessionId != sid) {
        final lastStep = merged.isNotEmpty ? merged.last.stepIndex : null;
        _subscribeSession(sid, sinceStep: lastStep);
      }
    } catch (_) {}
    unawaited(refreshSessionQueue());
    unawaited(refreshSessionChanges());
  }

  Future<void> refreshSessionTree({bool autoSelectFirst = false}) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return;
    try {
      final tree = await _api.getSessionTree(nodeId);
      if (_disposed || state.selectedNodeId != nodeId) return;

      var projectsForUi = tree.projects;
      var generalForUi = tree.generalSessions;
      final mergedRunning = Set<String>.from(tree.runningSessionIds);

      final pending = _pendingCreatedSession;
      if (pending != null && pending.nodeId == nodeId) {
        final expired = DateTime.now().difference(pending.createdAt) > const Duration(seconds: 25);
        final existsInTree =
            _findSessionById(pending.item.id, projectsForUi, generalForUi) != null;
        if (existsInTree || expired) {
          _pendingCreatedSession = null;
        } else {
          final inserted = _insertPlaceholderSession(
            projects: projectsForUi,
            general: generalForUi,
            item: pending.item,
            preferredProject: pending.projectName,
          );
          projectsForUi = inserted.$1;
          generalForUi = inserted.$2;
          if (pending.item.isRunning) {
            mergedRunning.add(pending.item.id);
          }
        }
      }

      final updatedNodes = state.nodes
          .map((n) => n.id == nodeId
              ? n.copyWith(
                  isOnline: true,
                  engineAlive: tree.engineAlive,
                )
              : n)
          .toList();

      state = state.copyWith(
        nodes: updatedNodes,
        projects: projectsForUi,
        generalSessions: generalForUi,
        runningSessionIds: mergedRunning,
        archivedSessionsCount: tree.archivedCount,
      );
      _processSessionTreeForCompletions(nodeId, tree);
      final nextTrees = Map<String, CachedNodeTree>.from(_cacheSnapshot.treesByNode);
      nextTrees[nodeId] = CachedNodeTree(
        nodeId: nodeId,
        projects: projectsForUi,
        generalSessions: generalForUi,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      _cacheSnapshot = CachedHubSnapshot(
        nodes: updatedNodes,
        lastNodeId: _cacheSnapshot.lastNodeId,
        lastSessionIdByNode: _cacheSnapshot.lastSessionIdByNode,
        treesByNode: nextTrees,
        sessionsByKey: _cacheSnapshot.sessionsByKey,
      );
      unawaited(
        SessionCacheStore.saveNodesAndSessionTree(
          nodes: updatedNodes,
          nodeId: nodeId,
          projects: projectsForUi,
          generalSessions: generalForUi,
          selectedNodeId: nodeId,
        ),
      );

      if (autoSelectFirst) {
        final preferred = _findFirstSession(
          projectsForUi,
          generalForUi,
          runningIds: mergedRunning,
        );
        final matched = state.activeSessionId.isNotEmpty
            ? _findSessionById(state.activeSessionId, projectsForUi, generalForUi)
            : null;
        final shouldSwitchToRunning = state.isShowingCachedData &&
            preferred != null &&
            preferred.id != state.activeSessionId &&
            (preferred.isRunning || mergedRunning.contains(preferred.id));

        if (state.activeSessionId.isEmpty || matched == null || shouldSwitchToRunning) {
          if (preferred != null) {
            await selectSession(preferred);
          } else if (state.activeSessionId.isEmpty) {
            state = state.copyWith(activeSessionTitle: '暂无会话');
          }
        } else {
          final nextTitle = matched.title != state.activeSessionTitle ? matched.title : null;
          final nextRoot = matched.rootId.isNotEmpty && matched.rootId != state.activeRootId
              ? matched.rootId
              : null;
          if (nextTitle != null || nextRoot != null) {
            state = state.copyWith(
              activeSessionTitle: nextTitle,
              activeRootId: nextRoot,
            );
          }
          if (state.isShowingCachedData || _subscribedSessionId != state.activeSessionId) {
            await _syncActiveSessionSilent(ensureSubscribed: true, replaceMessages: true);
          }
        }
      } else if (state.activeSessionId.isNotEmpty) {
        final matched = _findSessionById(state.activeSessionId, tree.projects, tree.generalSessions);
        if (matched != null) {
          final nextTitle = matched.title != state.activeSessionTitle ? matched.title : null;
          final nextRoot = matched.rootId.isNotEmpty && matched.rootId != state.activeRootId
              ? matched.rootId
              : null;
          if (nextTitle != null || nextRoot != null) {
            state = state.copyWith(
              activeSessionTitle: nextTitle,
              activeRootId: nextRoot,
            );
          }
        }
      }
    } catch (_) {}
  }

  SessionItem? _findFirstSession(
    Map<String, List<SessionItem>> projects,
    List<SessionItem> general, {
    Set<String> runningIds = const {},
  }) {
    final allSessions = <SessionItem>[
      for (final list in projects.values) ...list,
      ...general,
    ];
    if (allSessions.isEmpty) return null;

    String sortKeyOf(SessionItem s) =>
        s.lastModified.isNotEmpty ? s.lastModified : s.updatedAt;

    SessionItem pickMostRecent(List<SessionItem> candidates) {
      var best = candidates.first;
      var bestKey = sortKeyOf(best);
      for (var i = 1; i < candidates.length; i++) {
        final cur = candidates[i];
        final curKey = sortKeyOf(cur);
        if (curKey.compareTo(bestKey) > 0) {
          best = cur;
          bestKey = curKey;
        }
      }
      return best;
    }

    // Priority 1: Any currently running session (most recently modified first)
    final running = allSessions
        .where((s) => s.isRunning || runningIds.contains(s.id))
        .toList();
    if (running.isNotEmpty) {
      return pickMostRecent(running);
    }

    // Priority 2: Most recently modified active session across all projects & general
    return pickMostRecent(allSessions);
  }

  SessionItem? _findSessionById(
    String sid,
    Map<String, List<SessionItem>> projects,
    List<SessionItem> general,
  ) {
    for (final list in projects.values) {
      for (final s in list) {
        if (s.id == sid) return s;
      }
    }
    for (final s in general) {
      if (s.id == sid) return s;
    }
    return null;
  }

  Future<void> selectSession(SessionItem session, {int? includeStep}) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty || session.id.isEmpty) return;

    _lastAskQuestionStep = -1;
    final prevSid = state.activeSessionId;
    if (prevSid.isNotEmpty && prevSid != session.id) {
      _socket?.unsubscribe(prevSid);
    }

    final cached = _cacheSnapshot.getSession(nodeId, session.id);
    final hasCached = includeStep == null && cached != null && cached.messages.isNotEmpty;

    state = state.copyWith(
      activeSessionId: session.id,
      activeSessionTitle: session.title,
      activeRootId: session.rootId.isNotEmpty ? session.rootId : 'scratch',
      messages: hasCached ? cached.messages : const [],
      hasMoreMessages: false,
      clearNextBeforeStep: true,
      activeSessionModel: hasCached ? cached.activeModel : '',
      clearPendingSwitchModel: true,
      clearSessionChanges: true,
      clearSessionQueue: true,
      clearPendingApprovals: true,
      supportsToolApproval: true,
      supportsRewind: false,
      clearContextWindow: true,
      isLoadingMessages: !hasCached,
      isShowingCachedData: hasCached,
      activeCacheUpdatedAt: hasCached ? cached.updatedAt : null,
      clearActiveCacheUpdatedAt: !hasCached,
    );

    try {
      final page = await _api.getSessionMessages(nodeId, session.id, includeStep: includeStep);
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != session.id) {
        return;
      }

      final nextRunning = Set<String>.from(state.runningSessionIds);
      if (page.isRunning) {
        nextRunning.add(session.id);
      } else {
        nextRunning.remove(session.id);
      }
      final detectedModel = page.activeModel.isNotEmpty
          ? page.activeModel
          : _extractLatestModel(page.messages);

      state = state.copyWith(
        messages: page.messages,
        hasMoreMessages: page.hasMore,
        nextBeforeStep: page.nextBeforeStep,
        clearNextBeforeStep: page.nextBeforeStep == null,
        isLoadingMessages: false,
        runningSessionIds: nextRunning,
        activeSessionModel: detectedModel,
        pendingApprovals: page.pendingApprovals,
        resolvingApprovalIds: _pruneResolvingIds(page.pendingApprovals),
        supportsToolApproval: page.supportsToolApproval,
        supportsRewind: page.supportsRewind,
        contextWindow: page.contextWindow ?? state.contextWindow,
        isShowingCachedData: false,
        clearActiveCacheUpdatedAt: true,
      );

      _schedulePersistActiveSessionCache(immediate: true);
      final lastStep = page.messages.isNotEmpty ? page.messages.last.stepIndex : null;
      _subscribeSession(session.id, sinceStep: lastStep);
      _syncRunningNotification();
      unawaited(refreshSessionChanges());
      unawaited(refreshSessionQueue());
    } catch (_) {
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != session.id) return;
      state = state.copyWith(isLoadingMessages: false);
    }
  }

  Future<void> loadEarlierMessages() async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    final before = state.nextBeforeStep;
    if (nodeId.isEmpty || sid.isEmpty || before == null || !state.hasMoreMessages || state.isLoadingMore) {
      return;
    }
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _api.getSessionMessages(nodeId, sid, beforeStep: before);
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) return;

      final existingKeys = state.messages.map((m) => '${m.stepIndex}_${m.msgType}').toSet();
      final older = page.messages
          .where((m) => !existingKeys.contains('${m.stepIndex}_${m.msgType}'))
          .toList()
        ..sort((a, b) => a.stepIndex.compareTo(b.stepIndex));
      final merged = [...older, ...state.messages];

      state = state.copyWith(
        messages: merged,
        hasMoreMessages: page.hasMore,
        nextBeforeStep: page.nextBeforeStep,
        clearNextBeforeStep: page.nextBeforeStep == null,
        isLoadingMore: false,
      );
    } catch (_) {
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) return;
      state = state.copyWith(isLoadingMore: false);
    }
  }

  Future<bool> ensureStepLoaded(int targetStep) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return false;
    if (state.messages.any((m) => m.stepIndex <= targetStep)) {
      return true;
    }
    try {
      final page = await _api.getSessionMessages(nodeId, sid, includeStep: targetStep);
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) {
        return false;
      }
      state = state.copyWith(
        messages: page.messages,
        hasMoreMessages: page.hasMore,
        nextBeforeStep: page.nextBeforeStep,
        clearNextBeforeStep: page.nextBeforeStep == null,
      );
      return page.messages.any((m) => m.stepIndex == targetStep || m.stepIndex <= targetStep);
    } catch (_) {
      return false;
    }
  }

  Future<SessionSearchResult> searchNodeHistory(
    String query, {
    bool includeArchived = false,
    String? sessionId,
    int limit = 30,
  }) async {
    final nodeId = state.selectedNodeId;
    final trimmed = query.trim();
    if (nodeId.isEmpty || trimmed.isEmpty) {
      return SessionSearchResult(query: trimmed);
    }
    return _api.searchNodeSessions(
      nodeId,
      query: trimmed,
      limit: limit,
      includeArchived: includeArchived,
      sessionId: sessionId,
    );
  }

  void _onWsEvent(WsServerEvent event) {
    if (_disposed) return;
    switch (event) {
      case WsStepUpsertEvent():
        final nextRunning = Set<String>.from(state.runningSessionIds);
        if (event.isRunning) {
          nextRunning.add(event.sessionId);
          _markSessionRunningLocally(state.selectedNodeId, event.sessionId);
        } else {
          nextRunning.remove(event.sessionId);
        }

        if (event.sessionId != state.activeSessionId) {
          state = state.copyWith(runningSessionIds: nextRunning);
          return;
        }

        final updated = List<AgentMessage>.from(state.messages);
        if (event.step.isUser) {
          updated.removeWhere(
            (m) => m.stepIndex < 0 && m.isUser && m.content == event.step.content,
          );
        }
        final existingIdx = updated.indexWhere(
          (m) => m.stepIndex >= 0 && m.stepIndex == event.step.stepIndex && m.msgType == event.step.msgType,
        );
        if (existingIdx >= 0) {
          updated[existingIdx] = event.step;
        } else {
          // Insert in step order before trailing newer messages, while keeping
          // newly arrived Agent steps AFTER any unconfirmed optimistic user bubble.
          final lastConfirmedIdx = updated.lastIndexWhere((m) => m.stepIndex >= 0);
          if (lastConfirmedIdx == -1 || event.step.stepIndex > updated[lastConfirmedIdx].stepIndex) {
            updated.add(event.step);
          } else {
            final insertAt = updated.indexWhere(
              (m) => m.stepIndex >= 0 && m.stepIndex > event.step.stepIndex,
            );
            if (insertAt >= 0) {
              updated.insert(insertAt, event.step);
            } else {
              updated.add(event.step);
            }
          }
        }
        final stepModel = event.step.model.trim();
        final preserveOrchestrator = state.activeSessionModel.toLowerCase().contains('orchestrator') &&
            state.pendingSwitchModel.isEmpty &&
            stepModel.isNotEmpty &&
            !stepModel.toLowerCase().contains('orchestrator');
        final nextActiveModel = (stepModel.isNotEmpty && !preserveOrchestrator)
            ? stepModel
            : state.activeSessionModel;
        final clearPending = stepModel.isNotEmpty &&
            (state.pendingSwitchModel == stepModel ||
                state.pendingSwitchModel.toLowerCase().contains('orchestrator'));
        state = state.copyWith(
          messages: updated,
          runningSessionIds: nextRunning,
          activeSessionModel: nextActiveModel,
          clearPendingSwitchModel: clearPending,
          isShowingCachedData: false,
          clearActiveCacheUpdatedAt: true,
        );
        _schedulePersistActiveSessionCache();
        _syncRunningNotification();
        _maybeNotifyAskQuestion(event.step);
        if (event.step.toolCalls.any((t) => _editToolNames.contains(t.name))) {
          unawaited(refreshSessionChanges());
        }
        if (event.sessionId == state.activeSessionId && state.sessionQueue.items.isNotEmpty) {
          unawaited(refreshSessionQueue());
        }
        break;

      case WsSessionStatusEvent():
        final wasRunning = state.runningSessionIds.contains(event.sessionId);
        final nextRunning = Set<String>.from(state.runningSessionIds);
        if (event.isRunning) {
          nextRunning.add(event.sessionId);
          _markSessionRunningLocally(state.selectedNodeId, event.sessionId);
        } else {
          nextRunning.remove(event.sessionId);
        }
        state = state.copyWith(runningSessionIds: nextRunning);
        _syncRunningNotification();
        if (wasRunning && !event.isRunning) {
          if (!isSecondaryPane &&
              AndroidNativeBridge.isAndroidNative &&
              _isAppInBackground &&
              event.sessionId == state.activeSessionId) {
            unawaited(
              AndroidNativeBridge.showAlertNotification(
                title: '任务已完成',
                body: state.activeSessionTitle,
                id: 2001,
              ),
            );
          }
          unawaited(refreshSessionTree());
          if (event.sessionId == state.activeSessionId) {
            unawaited(refreshSessionChanges());
            unawaited(refreshSessionQueue());
            if (state.pendingApprovals.isNotEmpty) {
              unawaited(refreshPendingApprovals());
            }
          }
        }
        break;

      case WsSessionRewoundEvent():
        if (event.sessionId == state.activeSessionId) {
          final truncated = state.messages
              .where((m) => m.stepIndex < 0 || m.stepIndex <= event.maxStepIndex)
              .toList();
          state = state.copyWith(messages: truncated);
          _schedulePersistActiveSessionCache(immediate: true);
          unawaited(_syncActiveSessionSilent(ensureSubscribed: true, replaceMessages: true));
          unawaited(refreshSessionChanges());
          unawaited(refreshSessionTree(autoSelectFirst: false));
        }
        break;

      case WsApprovalsChangedEvent():
        if (event.sessionId == state.activeSessionId) {
          final hadNone = state.pendingApprovals.isEmpty;
          state = state.copyWith(
            pendingApprovals: event.approvals,
            resolvingApprovalIds: _pruneResolvingIds(event.approvals),
            supportsToolApproval: true,
          );
          if (!isSecondaryPane &&
              hadNone &&
              event.approvals.isNotEmpty &&
              AndroidNativeBridge.isAndroidNative &&
              _isAppInBackground) {
            unawaited(
              AndroidNativeBridge.showAlertNotification(
                title: '等待工具审批',
                body: event.approvals.first.title,
                id: 2002,
              ),
            );
          }
        }
        break;

      case WsSessionTreeChangedEvent():
        unawaited(refreshSessionTree());
        break;

      case WsNodeStatusEvent():
        state = state.copyWith(nodes: event.nodes);
        break;

      case WsPongEvent():
      case WsErrorEvent():
        break;
    }
  }

  bool _isTransientNetworkError(Object err) {
    if (err is ApiException) {
      if (err.statusCode == 0 || err.statusCode == 502 || err.statusCode == 503 || err.statusCode == 504) {
        return true;
      }
      final lower = err.message.toLowerCase();
      return lower.contains('node unavailable') ||
          lower.contains('timeout') ||
          lower.contains('timed out') ||
          lower.contains('connection') ||
          lower.contains('socket') ||
          err.message.contains('网络') ||
          err.message.contains('超时') ||
          err.message.contains('连接');
    }
    final text = err.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('timeout') ||
        text.contains('connection') ||
        text.contains('network');
  }

  Future<bool> _enqueueOfflineOutbox({
    required String nodeId,
    required String sessionId,
    required String content,
    required String deliveryMode,
    String? clientMsgId,
    int? sentAfterMaxStep,
    String? model,
    String? executionModel,
    String? mode,
    String? effort,
    String lastError = '',
  }) async {
    final resolvedCid = (clientMsgId != null && clientMsgId.trim().isNotEmpty)
        ? clientMsgId.trim()
        : _nextClientMsgId();
    final item = OfflineOutboxItem(
      id: 'out_${DateTime.now().microsecondsSinceEpoch}_$_clientMsgSeq',
      clientMsgId: resolvedCid,
      nodeId: nodeId,
      sessionId: sessionId,
      content: content,
      deliveryMode: deliveryMode,
      model: model,
      executionModel: executionModel,
      mode: mode,
      effort: effort,
      createdAt: DateTime.now().toIso8601String(),
      lastError: lastError,
      sentAfterMaxStep: sentAfterMaxStep,
    );
    final next = [...state.offlineOutbox, item];
    final saved = await OfflineOutboxStore.save(next);
    if (!saved) {
      return false;
    }
    if (!_disposed) {
      state = state.copyWith(offlineOutbox: next);
    }
    return true;
  }

  Future<String?> sendMessage(
    String rawText, {
    String deliveryMode = 'queue',
    bool interrupt = false,
  }) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty) return '请先选择一个节点';
    if (!state.canWrite) return '当前节点为只读权限';

    final text = rawText.trim();
    if (text.isEmpty && state.pendingAttachments.isEmpty) return null;

    final toSend = List<UploadedAttachment>.from(state.pendingAttachments);
    var finalText = text;
    if (toSend.isNotEmpty) {
      final refs = toSend.map((a) {
        final p = a.absPath ?? a.serverPath ?? a.filename;
        return a.isImage ? '[用户上传图片: $p]' : '[用户上传文件: $p]';
      }).join('\n');
      finalText = finalText.isEmpty ? refs : '$refs\n\n$finalText';
    }

    if (sid.isEmpty) {
      final model = state.pendingSwitchModel.isNotEmpty
          ? state.pendingSwitchModel
          : state.selectedModel;
      state = state.copyWith(pendingAttachments: const []);
      final err = await createNewSession(
        content: finalText,
        mode: state.selectedMode,
        model: model,
        workspacePath: state.draftWorkspacePath.isNotEmpty ? state.draftWorkspacePath : null,
        rootId: state.draftRootId.isNotEmpty ? state.draftRootId : 'scratch',
      );
      if (err != null && toSend.isNotEmpty) {
        state = state.copyWith(pendingAttachments: toSend);
      }
      return err;
    }

    final current = state.currentNode;
    final canStageOffline = toSend.isEmpty && !interrupt;
    final clientMsgId = _nextClientMsgId();
    final maxStepBeforeSend = state.messages.fold<int>(
      -1,
      (acc, m) => m.stepIndex > acc ? m.stepIndex : acc,
    );
    final String? modelToSend =
        state.pendingSwitchModel.isNotEmpty ? state.pendingSwitchModel : null;
    final String? execModelToSend = state.selectedExecutionModel.isNotEmpty
        ? state.selectedExecutionModel
        : null;
    final String modeToSend = state.selectedMode;
    final String effortToSend = state.selectedEffort;

    if (canStageOffline &&
        state.wsState != WsConnState.connected &&
        current != null &&
        !current.isOnline &&
        !current.isLocal) {
      final staged = await _enqueueOfflineOutbox(
        nodeId: nodeId,
        sessionId: sid,
        content: finalText,
        deliveryMode: deliveryMode,
        clientMsgId: clientMsgId,
        model: modelToSend,
        executionModel: execModelToSend,
        mode: modeToSend,
        effort: effortToSend,
        lastError: '当前节点离线，已暂存等待恢复发送',
      );
      if (!staged) return '离线暂存写入失败，请保留草稿后重试';
      return null;
    }

    final shouldQueue =
        !interrupt &&
        deliveryMode == 'queue' &&
        (state.isActiveSessionRunning || state.sessionQueue.items.isNotEmpty);

    if (shouldQueue) {
      state = state.copyWith(pendingAttachments: const []);
      try {
        final res = await _api.sendMessageWithMode(
          nodeId,
          sid,
          content: finalText,
          model: modelToSend,
          executionModel: state.selectedExecutionModel.isNotEmpty ? state.selectedExecutionModel : null,
          mode: state.selectedMode,
          effort: state.selectedEffort,
          deliveryMode: 'queue',
          clientMsgId: clientMsgId,
        );
        if (!res.ok) {
          if (toSend.isNotEmpty) {
            state = state.copyWith(pendingAttachments: toSend);
          }
          return res.message.isNotEmpty ? res.message : '加入队列失败';
        }
        if (res.queued) {
          unawaited(refreshSessionQueue());
          return null;
        }
        final optimisticMsg = AgentMessage(
          stepIndex: -1,
          source: 'USER_EXPLICIT',
          msgType: 'USER_INPUT',
          status: 'SENT',
          content: finalText,
          thinking: '',
          toolCalls: const [],
          timestamp: DateTime.now().toIso8601String(),
        );
        final nextRunning = Set<String>.from(state.runningSessionIds)..add(sid);
        state = state.copyWith(
          messages: [...state.messages, optimisticMsg],
          runningSessionIds: nextRunning,
        );
        _markSessionRunningLocally(
          nodeId,
          sid,
          title: state.activeSessionTitle,
          rootId: state.activeRootId,
        );
        return null;
      } catch (e) {
        if (canStageOffline && _isTransientNetworkError(e)) {
          final staged = await _enqueueOfflineOutbox(
            nodeId: nodeId,
            sessionId: sid,
            content: finalText,
            deliveryMode: deliveryMode,
            clientMsgId: clientMsgId,
            sentAfterMaxStep: maxStepBeforeSend,
            model: modelToSend,
            executionModel: execModelToSend,
            mode: modeToSend,
            effort: effortToSend,
            lastError: e is ApiException ? e.message : '网络异常，等待重连发送',
          );
          if (!staged) {
            if (toSend.isNotEmpty) {
              state = state.copyWith(pendingAttachments: toSend);
            }
            return '网络异常且离线暂存失败，请保留草稿后重试';
          }
          return null;
        }
        if (toSend.isNotEmpty) {
          state = state.copyWith(pendingAttachments: toSend);
        }
        return e is ApiException ? e.message : '加入队列失败: $e';
      }
    }

    final optimisticMsg = AgentMessage(
      stepIndex: -1,
      source: 'USER_EXPLICIT',
      msgType: 'USER_INPUT',
      status: 'SENT',
      content: finalText,
      thinking: '',
      toolCalls: const [],
      timestamp: DateTime.now().toIso8601String(),
    );

    final hadRunning = state.runningSessionIds.contains(sid);
    final nextRunning = Set<String>.from(state.runningSessionIds)..add(sid);
    state = state.copyWith(
      pendingAttachments: const [],
      messages: [...state.messages, optimisticMsg],
      runningSessionIds: nextRunning,
    );
    _markSessionRunningLocally(
      nodeId,
      sid,
      title: state.activeSessionTitle,
      rootId: state.activeRootId,
    );
    _syncRunningNotification();

    void rollbackOptimistic() {
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) {
        return;
      }
      final rolledRunning = Set<String>.from(state.runningSessionIds);
      if (!hadRunning) {
        rolledRunning.remove(sid);
      }
      final cleanedMessages =
          state.messages.where((m) => !identical(m, optimisticMsg)).toList();
      state = state.copyWith(
        messages: cleanedMessages,
        runningSessionIds: rolledRunning,
        pendingAttachments: toSend.isNotEmpty ? toSend : state.pendingAttachments,
      );
      _syncRunningNotification();
    }

    try {
      final res = await _api.sendMessageWithMode(
        nodeId,
        sid,
        content: finalText,
        model: modelToSend,
        executionModel: execModelToSend,
        mode: modeToSend,
        effort: effortToSend,
        deliveryMode: deliveryMode == 'immediate' ? 'immediate' : 'queue',
        interrupt: interrupt,
        clientMsgId: clientMsgId,
      );
      if (_disposed) return null;
      if (!res.ok) {
        rollbackOptimistic();
        return res.message.isNotEmpty ? res.message : '发送失败';
      }
      if (res.queued && state.selectedNodeId == nodeId && state.activeSessionId == sid) {
        final cleanedMessages =
            state.messages.where((m) => !identical(m, optimisticMsg)).toList();
        state = state.copyWith(messages: cleanedMessages);
        unawaited(refreshSessionQueue());
      }
      return null;
    } catch (e) {
      if (_disposed) return null;
      rollbackOptimistic();
      if (canStageOffline && _isTransientNetworkError(e)) {
        final staged = await _enqueueOfflineOutbox(
          nodeId: nodeId,
          sessionId: sid,
          content: finalText,
          deliveryMode: deliveryMode,
          clientMsgId: clientMsgId,
          sentAfterMaxStep: maxStepBeforeSend,
          model: modelToSend,
          executionModel: execModelToSend,
          mode: modeToSend,
          effort: effortToSend,
          lastError: e is ApiException ? e.message : '网络异常，等待重连发送',
        );
        if (!staged) {
          return '网络异常且离线暂存失败，请保留草稿后重试';
        }
        return null;
      }
      return e is ApiException ? e.message : '发送失败: $e';
    }
  }

  Future<String?> stopActiveSession() async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return null;
    try {
      final (ok, msg) = await _api.stopSession(nodeId, sid);
      if (ok) {
        _suppressCompletionFor(nodeId, sid);
        final next = Set<String>.from(state.runningSessionIds)..remove(sid);
        state = state.copyWith(runningSessionIds: next);
        _syncRunningNotification();
        if (state.sessionQueue.items.isNotEmpty) {
          unawaited(refreshSessionQueue());
        }
        return null;
      }
      return msg.isNotEmpty ? msg : '停止指令执行失败';
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '停止失败: $e';
    }
  }

  Future<void> refreshSessionQueue() async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return;
    try {
      final queue = await _api.getSessionQueue(nodeId, sid);
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) return;
      state = state.copyWith(sessionQueue: queue);
    } catch (_) {}
  }

  Future<String?> updateQueuedMessage(String itemId, String content) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return '未选中会话';
    try {
      final queue = await _api.updateQueuedMessage(nodeId, sid, itemId, content);
      if (!_disposed && state.selectedNodeId == nodeId && state.activeSessionId == sid) {
        state = state.copyWith(sessionQueue: queue);
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '更新队列失败: $e';
    }
  }

  Future<String?> deleteQueuedMessage(String itemId) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return '未选中会话';
    try {
      final queue = await _api.deleteQueuedMessage(nodeId, sid, itemId);
      if (!_disposed && state.selectedNodeId == nodeId && state.activeSessionId == sid) {
        state = state.copyWith(sessionQueue: queue);
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '删除队列项失败: $e';
    }
  }

  Future<String?> clearSessionQueue() async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return '未选中会话';
    try {
      final queue = await _api.clearSessionQueue(nodeId, sid);
      if (!_disposed && state.selectedNodeId == nodeId && state.activeSessionId == sid) {
        state = state.copyWith(sessionQueue: queue);
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '清空队列失败: $e';
    }
  }

  Future<String?> setSessionQueuePaused(bool paused) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return '未选中会话';
    try {
      final queue = await _api.setSessionQueuePaused(nodeId, sid, paused: paused);
      if (!_disposed && state.selectedNodeId == nodeId && state.activeSessionId == sid) {
        state = state.copyWith(sessionQueue: queue);
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '切换队列状态失败: $e';
    }
  }

  Future<String?> sendQueuedMessageNow(String itemId) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return '未选中会话';
    try {
      final (ok, msg) = await _api.sendQueuedMessageNow(nodeId, sid, itemId);
      await refreshSessionQueue();
      if (!ok) {
        return msg.isNotEmpty ? msg : '立即发送失败';
      }
      final nextRunning = Set<String>.from(state.runningSessionIds)..add(sid);
      state = state.copyWith(runningSessionIds: nextRunning);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '立即发送失败: $e';
    }
  }

  Set<String> _pruneResolvingIds(List<ToolApprovalItem> approvals) {
    if (state.resolvingApprovalIds.isEmpty) return const {};
    final activeIds = approvals.map((e) => e.approvalId).toSet();
    return state.resolvingApprovalIds.where(activeIds.contains).toSet();
  }

  Future<void> refreshPendingApprovals() async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return;
    try {
      final data = await _api.getPendingApprovals(nodeId, sid);
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) return;
      state = state.copyWith(
        pendingApprovals: data.approvals,
        resolvingApprovalIds: _pruneResolvingIds(data.approvals),
        supportsToolApproval: data.supported,
      );
    } catch (_) {}
  }

  Future<String?> resolveToolApproval(
    ToolApprovalItem item, {
    required bool allow,
    String scope = 'once',
    String denyReason = '',
    String? editedTarget,
  }) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return '未选中会话';
    if (!state.canWrite) return '当前账号为只读权限，无权审批';
    if (state.resolvingApprovalIds.contains(item.approvalId)) return null;

    final nextBusy = Set<String>.from(state.resolvingApprovalIds)..add(item.approvalId);
    state = state.copyWith(resolvingApprovalIds: nextBusy);

    try {
      final res = await _api.resolveToolApproval(
        nodeId,
        sid,
        trajectoryId: item.trajectoryId,
        stepIndex: item.stepIndex,
        interactionField: item.rawInteractionField,
        decision: allow ? 'allow' : 'deny',
        scope: allow ? scope : 'once',
        denyReason: denyReason,
        editedTarget: editedTarget,
      );
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) {
        return null;
      }
      if (!res.ok) {
        final clearedBusy = Set<String>.from(state.resolvingApprovalIds)..remove(item.approvalId);
        state = state.copyWith(
          resolvingApprovalIds: clearedBusy,
          pendingApprovals: res.remainingApprovals.isNotEmpty
              ? res.remainingApprovals
              : state.pendingApprovals,
        );
        return res.message.isNotEmpty ? res.message : '提交审批失败';
      }
      state = state.copyWith(
        pendingApprovals: res.remainingApprovals,
        resolvingApprovalIds: _pruneResolvingIds(res.remainingApprovals),
      );
      return null;
    } on ApiException catch (e) {
      if (!_disposed) {
        final clearedBusy = Set<String>.from(state.resolvingApprovalIds)..remove(item.approvalId);
        state = state.copyWith(resolvingApprovalIds: clearedBusy);
      }
      return e.message;
    } catch (e) {
      if (!_disposed) {
        final clearedBusy = Set<String>.from(state.resolvingApprovalIds)..remove(item.approvalId);
        state = state.copyWith(resolvingApprovalIds: clearedBusy);
      }
      return '审批请求失败: $e';
    }
  }

  Future<String?> flushOfflineOutbox({bool manual = false, String? onlyItemId}) async {
    if (_disposed || _isFlushingOutbox || state.offlineOutbox.isEmpty) return null;
    final activeNodeId = state.selectedNodeId;
    if (activeNodeId.isEmpty) return null;

    _isFlushingOutbox = true;
    state = state.copyWith(isFlushingOutbox: true);
    String? firstError;

    try {
      final targets = state.offlineOutbox.where((e) {
        if (onlyItemId != null) return e.id == onlyItemId;
        return e.nodeId == activeNodeId;
      }).toList();

      for (final item in targets) {
        if (_disposed) break;
        final isActiveTarget =
            item.nodeId == state.selectedNodeId && item.sessionId == state.activeSessionId;
        // Legacy-agent fallback: if this item was staged after a timed-out HTTP attempt
        // and the active session already contains a newer confirmed USER message with the
        // exact same text, drop the outbox entry instead of re-sending a duplicate.
        if (!manual && isActiveTarget && item.sentAfterMaxStep != null) {
          final alreadyDelivered = state.messages.any(
            (m) =>
                m.isUser &&
                m.stepIndex > item.sentAfterMaxStep! &&
                m.content.trim() == item.content.trim(),
          );
          if (alreadyDelivered) {
            final remaining = state.offlineOutbox.where((e) => e.id != item.id).toList();
            await OfflineOutboxStore.save(remaining);
            if (!_disposed) {
              state = state.copyWith(offlineOutbox: remaining);
            }
            continue;
          }
        }
        try {
          final res = await _api.sendMessageWithMode(
            item.nodeId,
            item.sessionId,
            content: item.content,
            model: item.model ??
                ((isActiveTarget && state.pendingSwitchModel.isNotEmpty)
                    ? state.pendingSwitchModel
                    : null),
            executionModel: item.executionModel,
            mode: item.mode ?? state.selectedMode,
            effort: item.effort ?? state.selectedEffort,
            deliveryMode: item.deliveryMode,
            clientMsgId: item.effectiveClientMsgId,
          );
          if (_disposed) break;
          if (!res.ok) {
            final errMsg = res.message.isNotEmpty ? res.message : '补发失败';
            firstError ??= errMsg;
            final updated = state.offlineOutbox
                .map((e) => e.id == item.id ? e.copyWith(lastError: errMsg) : e)
                .toList();
            final saved = await OfflineOutboxStore.save(updated);
            if (saved) {
              state = state.copyWith(offlineOutbox: updated);
            } else {
              firstError = '$errMsg（离线队列保存失败）';
            }
            continue;
          }

          final remaining = state.offlineOutbox.where((e) => e.id != item.id).toList();
          final removedSaved = await OfflineOutboxStore.save(remaining);
          state = state.copyWith(offlineOutbox: remaining);
          if (!removedSaved) {
            firstError ??= '消息已补发，但本地离线记录清理失败，请手动核对';
          }

          if (isActiveTarget) {
            if (res.queued) {
              unawaited(refreshSessionQueue());
            } else {
              final alreadyShown = item.sentAfterMaxStep != null &&
                  state.messages.any(
                    (m) =>
                        m.isUser &&
                        m.stepIndex > item.sentAfterMaxStep! &&
                        m.content.trim() == item.content.trim(),
                  );
              if (!alreadyShown) {
                final optimistic = AgentMessage(
                  stepIndex: -1,
                  source: 'USER_EXPLICIT',
                  msgType: 'USER_INPUT',
                  status: 'SENT',
                  content: item.content,
                  thinking: '',
                  toolCalls: const [],
                  timestamp: DateTime.now().toIso8601String(),
                );
                final nextRunning = Set<String>.from(state.runningSessionIds)..add(item.sessionId);
                state = state.copyWith(
                  messages: [...state.messages, optimistic],
                  runningSessionIds: nextRunning,
                );
              }
              unawaited(_syncActiveSessionSilent());
            }
          }
        } catch (e) {
          final errMsg = e is ApiException ? e.message : '补发失败: $e';
          firstError ??= errMsg;
          final updated = state.offlineOutbox
              .map((it) => it.id == item.id ? it.copyWith(lastError: errMsg) : it)
              .toList();
          final saved = await OfflineOutboxStore.save(updated);
          if (saved) {
            state = state.copyWith(offlineOutbox: updated);
          }
          if (_isTransientNetworkError(e)) {
            if (!manual) break;
          }
        }
      }
    } finally {
      _isFlushingOutbox = false;
      if (!_disposed) {
        state = state.copyWith(isFlushingOutbox: false);
      }
    }
    return firstError;
  }

  Future<void> editOfflineOutboxItem(String itemId, String newContent) async {
    final cleaned = newContent.trim();
    if (cleaned.isEmpty) return;
    final next = state.offlineOutbox.map((e) {
      if (e.id != itemId) return e;
      final contentChanged = cleaned != e.content.trim();
      return e.copyWith(
        content: cleaned,
        clientMsgId: contentChanged ? _nextClientMsgId() : e.clientMsgId,
        clearSentAfterMaxStep: contentChanged,
        lastError: '',
      );
    }).toList();
    final saved = await OfflineOutboxStore.save(next);
    if (saved) {
      state = state.copyWith(offlineOutbox: next);
    }
  }

  Future<void> removeOfflineOutboxItem(String itemId) async {
    final next = state.offlineOutbox.where((e) => e.id != itemId).toList();
    final saved = await OfflineOutboxStore.save(next);
    if (saved) {
      state = state.copyWith(offlineOutbox: next);
    }
  }

  Future<void> clearActiveOfflineOutbox() async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    final next = state.offlineOutbox
        .where((e) => !(e.nodeId == nodeId && e.sessionId == sid))
        .toList();
    final saved = await OfflineOutboxStore.save(next);
    if (saved) {
      state = state.copyWith(offlineOutbox: next);
    }
  }

  (Map<String, List<SessionItem>>, List<SessionItem>) _insertPlaceholderSession({
    required Map<String, List<SessionItem>> projects,
    required List<SessionItem> general,
    required SessionItem item,
    String? preferredProject,
  }) {
    if (_findSessionById(item.id, projects, general) != null) {
      return (projects, general);
    }
    if (preferredProject != null && preferredProject.isNotEmpty && projects.containsKey(preferredProject)) {
      final list = List<SessionItem>.from(projects[preferredProject]!);
      final firstNonPinned = list.indexWhere((s) => !s.isPinned);
      list.insert(firstNonPinned >= 0 ? firstNonPinned : list.length, item);
      final nextProjects = Map<String, List<SessionItem>>.from(projects);
      nextProjects[preferredProject] = list;
      return (nextProjects, general);
    }
    final nextGeneral = List<SessionItem>.from(general);
    final firstNonPinned = nextGeneral.indexWhere((s) => !s.isPinned);
    nextGeneral.insert(firstNonPinned >= 0 ? firstNonPinned : nextGeneral.length, item);
    return (projects, nextGeneral);
  }

  String? _resolveProjectNameByWorkspace(
    Map<String, List<SessionItem>> projects,
    String? workspacePath,
  ) {
    final normTarget = (workspacePath ?? '').trim().replaceAll('\\', '/').toLowerCase();
    if (normTarget.isEmpty) return null;
    for (final entry in projects.entries) {
      for (final s in entry.value) {
        final normItem = s.workspacePath.trim().replaceAll('\\', '/').toLowerCase();
        if (normItem.isNotEmpty && normItem == normTarget) {
          return entry.key;
        }
      }
    }
    return null;
  }

  Future<String?> createNewSession({
    required String content,
    required String mode,
    required String model,
    String? workspacePath,
    String? rootId,
  }) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return '未选中节点';
    if (!state.canWrite) return '当前节点为只读权限';

    final trimmed = content.trim();
    final firstLine = trimmed.split('\n').first.trim();
    final previewTitle = firstLine.isEmpty
        ? '新任务'
        : TextUtils.truncateSafe(firstLine, 28, ellipsis: '...');
    final pendingSid = '$creatingSessionPrefix${DateTime.now().microsecondsSinceEpoch}';

    final prevSessionId = state.activeSessionId;
    final prevTitle = state.activeSessionTitle;
    final prevRootId = state.activeRootId;
    final prevMessages = state.messages;
    final prevHasMore = state.hasMoreMessages;
    final prevNextBefore = state.nextBeforeStep;
    final prevActiveModel = state.activeSessionModel;
    final prevRunning = state.runningSessionIds;

    _lastAskQuestionStep = -1;
    if (prevSessionId.isNotEmpty && !prevSessionId.startsWith(creatingSessionPrefix)) {
      _socket?.unsubscribe(prevSessionId);
    }

    final optimisticUserMsg = AgentMessage(
      stepIndex: -1,
      source: 'USER_EXPLICIT',
      msgType: 'USER_INPUT',
      status: 'DONE',
      content: content,
      thinking: '',
      toolCalls: const [],
      timestamp: DateTime.now().toIso8601String(),
    );

    // 0ms immediate optimistic transition into the new conversation view
    state = state.copyWith(
      selectedMode: mode,
      selectedModel: model,
      activeSessionId: pendingSid,
      activeSessionTitle: previewTitle,
      activeRootId: (rootId != null && rootId.isNotEmpty) ? rootId : 'scratch',
      messages: [optimisticUserMsg],
      hasMoreMessages: false,
      clearNextBeforeStep: true,
      activeSessionModel: model,
      clearPendingSwitchModel: true,
      clearSessionChanges: true,
      clearSessionQueue: true,
      isLoadingMessages: false,
      isShowingCachedData: false,
      clearActiveCacheUpdatedAt: true,
      runningSessionIds: {...prevRunning, pendingSid},
    );

    void rollbackIfStillPending() {
      if (_disposed) return;
      final cleanedRunning = Set<String>.from(state.runningSessionIds)..remove(pendingSid);
      if (state.activeSessionId != pendingSid) {
        state = state.copyWith(runningSessionIds: cleanedRunning);
        return;
      }
      state = state.copyWith(
        activeSessionId: prevSessionId,
        activeSessionTitle: prevTitle,
        activeRootId: prevRootId,
        messages: prevMessages,
        hasMoreMessages: prevHasMore,
        nextBeforeStep: prevNextBefore,
        clearNextBeforeStep: prevNextBefore == null,
        activeSessionModel: prevActiveModel,
        runningSessionIds: cleanedRunning,
      );
      if (prevSessionId.isNotEmpty && !prevSessionId.startsWith(creatingSessionPrefix)) {
        final lastStep = prevMessages.isNotEmpty ? prevMessages.last.stepIndex : null;
        _subscribeSession(prevSessionId, sinceStep: lastStep);
      }
    }

    try {
      final knownIdsBefore = <String>{
        for (final list in state.projects.values)
          for (final s in list) s.id,
        for (final s in state.generalSessions) s.id,
      };
      final (ok, newSid, msg) = await _api.createSession(
        nodeId,
        content: content,
        model: model,
        executionModel: state.selectedExecutionModel.isNotEmpty ? state.selectedExecutionModel : null,
        mode: mode,
        effort: state.selectedEffort,
        workspacePath: workspacePath,
        rootId: rootId,
      );
      if (!ok) {
        rollbackIfStillPending();
        return msg.isNotEmpty ? msg : '创建新会话失败';
      }

      if (_disposed || state.selectedNodeId != nodeId) return null;

      if (newSid.isNotEmpty) {
        final matchedProject = _resolveProjectNameByWorkspace(state.projects, workspacePath);
        final placeholder = SessionItem(
          id: newSid,
          title: previewTitle,
          preview: trimmed,
          updatedAt: '刚刚',
          lastModified: DateTime.now().toUtc().toIso8601String(),
          isRunning: true,
          workspacePath: workspacePath ?? '',
          rootId: (rootId != null && rootId.isNotEmpty) ? rootId : 'scratch',
        );
        _pendingCreatedSession = (
          nodeId: nodeId,
          item: placeholder,
          projectName: matchedProject,
          createdAt: DateTime.now(),
        );

        final inserted = _insertPlaceholderSession(
          projects: state.projects,
          general: state.generalSessions,
          item: placeholder,
          preferredProject: matchedProject,
        );
        final nextRunning = Set<String>.from(state.runningSessionIds)
          ..remove(pendingSid)
          ..add(newSid);
        final stillInPending = state.activeSessionId == pendingSid;
        _markSessionRunningLocally(
          nodeId,
          newSid,
          title: placeholder.title,
          rootId: placeholder.rootId,
          projectName: matchedProject,
        );

        state = state.copyWith(
          projects: inserted.$1,
          generalSessions: inserted.$2,
          runningSessionIds: nextRunning,
          activeSessionId: stillInPending ? newSid : state.activeSessionId,
          activeSessionModel: stillInPending && state.activeSessionModel.isEmpty ? model : state.activeSessionModel,
        );

        if (stillInPending) {
          _subscribeSession(newSid);
          _syncRunningNotification();
          unawaited(_hydrateCreatedSessionSilently(nodeId, newSid, optimisticUserMsg));
        }
        unawaited(refreshSessionTree(autoSelectFirst: false));
        Future<void>.delayed(const Duration(milliseconds: 1800), () {
          if (!_disposed && state.selectedNodeId == nodeId) {
            unawaited(refreshSessionTree(autoSelectFirst: false));
          }
        });
      } else {
        // Fallback when node agent did not immediately return session_id
        await _pollAndAttachAnonymousNewSession(
          nodeId: nodeId,
          pendingSid: pendingSid,
          knownIdsBefore: knownIdsBefore,
          model: model,
          optimisticUserMsg: optimisticUserMsg,
        );
      }
      return null;
    } on ApiException catch (e) {
      rollbackIfStillPending();
      return e.message;
    } catch (e) {
      rollbackIfStillPending();
      return '创建会话异常: $e';
    }
  }

  Future<void> _hydrateCreatedSessionSilently(
    String nodeId,
    String sid,
    AgentMessage optimisticUserMsg,
  ) async {
    try {
      final page = await _api.getSessionMessages(nodeId, sid);
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) return;
      if (page.messages.isEmpty) {
        // Keep optimistic user bubble until first transcript line arrives
        if (state.messages.isEmpty) {
          state = state.copyWith(messages: [optimisticUserMsg]);
        }
        return;
      }
      final existingConfirmSteps = page.messages.map((m) => '${m.stepIndex}_${m.msgType}').toSet();
      final merged = List<AgentMessage>.from(page.messages);
      for (final m in state.messages) {
        if (m.stepIndex > 0 && !existingConfirmSteps.contains('${m.stepIndex}_${m.msgType}')) {
          merged.add(m);
        }
      }
      merged.sort((a, b) => a.stepIndex.compareTo(b.stepIndex));
      final detectedModel = page.activeModel.isNotEmpty
          ? page.activeModel
          : _extractLatestModel(merged);
      state = state.copyWith(
        messages: merged,
        hasMoreMessages: page.hasMore,
        nextBeforeStep: page.nextBeforeStep,
        clearNextBeforeStep: page.nextBeforeStep == null,
        activeSessionModel: detectedModel.isNotEmpty ? detectedModel : state.activeSessionModel,
        pendingApprovals: page.pendingApprovals,
        resolvingApprovalIds: _pruneResolvingIds(page.pendingApprovals),
        supportsToolApproval: page.supportsToolApproval,
        supportsRewind: page.supportsRewind,
        contextWindow: page.contextWindow ?? state.contextWindow,
      );
      _schedulePersistActiveSessionCache(immediate: true);
    } catch (_) {}
  }

  Future<void> _pollAndAttachAnonymousNewSession({
    required String nodeId,
    required String pendingSid,
    required Set<String> knownIdsBefore,
    required String model,
    required AgentMessage optimisticUserMsg,
  }) async {
    for (var attempt = 0; attempt < 15; attempt++) {
      await refreshSessionTree(autoSelectFirst: false);
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != pendingSid) {
        final cleaned = Set<String>.from(state.runningSessionIds)..remove(pendingSid);
        state = state.copyWith(runningSessionIds: cleaned);
        return;
      }
      final candidates = <SessionItem>[
        for (final list in state.projects.values) ...list,
        ...state.generalSessions,
      ].where((s) => !knownIdsBefore.contains(s.id)).toList();
      if (candidates.isNotEmpty) {
        candidates.sort((a, b) {
          final rDiff = (b.isRunning || state.runningSessionIds.contains(b.id) ? 1 : 0) -
              (a.isRunning || state.runningSessionIds.contains(a.id) ? 1 : 0);
          if (rDiff != 0) return rDiff;
          return b.lastModified.compareTo(a.lastModified);
        });
        final found = candidates.first;
        final nextRunning = Set<String>.from(state.runningSessionIds)
          ..remove(pendingSid)
          ..add(found.id);
        _markSessionRunningLocally(
          nodeId,
          found.id,
          title: found.title,
          rootId: found.rootId,
        );
        state = state.copyWith(
          activeSessionId: found.id,
          activeSessionTitle: found.title.isNotEmpty ? found.title : state.activeSessionTitle,
          activeRootId: found.rootId.isNotEmpty ? found.rootId : state.activeRootId,
          runningSessionIds: nextRunning,
          activeSessionModel: state.activeSessionModel.isEmpty ? model : state.activeSessionModel,
        );
        _subscribeSession(found.id);
        _syncRunningNotification();
        unawaited(_hydrateCreatedSessionSilently(nodeId, found.id, optimisticUserMsg));
        unawaited(refreshSessionChanges());
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
    if (!_disposed && state.activeSessionId == pendingSid) {
      final cleaned = Set<String>.from(state.runningSessionIds)..remove(pendingSid);
      state = state.copyWith(runningSessionIds: cleaned);
    }
  }

  Future<String?> deleteSession(String sessionId, {bool purgeDisk = false}) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return null;
    if (!state.canDelete) return '当前账户无删除权限';
    final authState = ref.read(authControllerProvider);
    final user = authState.user;
    final scope = user != null
        ? SessionCacheStore.scopeKeyFor(
            baseUrl: authState.serverConfig.baseUrl,
            userId: '${user.id}',
          )
        : null;

    try {
      final (ok, msg) = await _api.deleteSession(nodeId, sessionId, purgeDisk: purgeDisk);
      if (!ok) return msg;
      _suppressCompletionFor(nodeId, sessionId);

      final nextSessions = Map<String, CachedSessionMessages>.from(_cacheSnapshot.sessionsByKey);
      nextSessions.remove(CachedHubSnapshot.sessionKey(nodeId, sessionId));
      _cacheSnapshot = CachedHubSnapshot(
        nodes: _cacheSnapshot.nodes,
        lastNodeId: _cacheSnapshot.lastNodeId,
        lastSessionIdByNode: _cacheSnapshot.lastSessionIdByNode,
        treesByNode: _cacheSnapshot.treesByNode,
        sessionsByKey: nextSessions,
      );
      unawaited(SessionCacheStore.removeSession(nodeId, sessionId, scopeKey: scope));

      if (state.activeSessionId == sessionId) {
        _socket?.unsubscribe(sessionId);
        state = state.copyWith(
          activeSessionId: '',
          activeSessionTitle: '请选择会话或新建',
          messages: const [],
          hasMoreMessages: false,
          clearNextBeforeStep: true,
          activeSessionModel: '',
          clearPendingSwitchModel: true,
          clearContextWindow: true,
          isShowingCachedData: false,
          clearActiveCacheUpdatedAt: true,
        );
      }
      await refreshSessionTree(autoSelectFirst: state.activeSessionId.isEmpty);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return purgeDisk ? '删除失败: $e' : '归档失败: $e';
    }
  }

  Future<({List<String> succeededIds, int failedCount, String? firstError})> batchDeleteSessions(
    List<String> sessionIds, {
    bool purgeDisk = false,
  }) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) {
      return (succeededIds: <String>[], failedCount: 0, firstError: null);
    }
    if (!state.canDelete) {
      return (
        succeededIds: <String>[],
        failedCount: sessionIds.length,
        firstError: '当前账户无删除权限',
      );
    }
    final uniqueIds = <String>[];
    final seen = <String>{};
    for (final raw in sessionIds) {
      final sid = raw.trim();
      if (sid.isNotEmpty && seen.add(sid)) {
        uniqueIds.add(sid);
      }
    }
    if (uniqueIds.isEmpty) {
      return (succeededIds: <String>[], failedCount: 0, firstError: null);
    }

    final authState = ref.read(authControllerProvider);
    final user = authState.user;
    final scope = user != null
        ? SessionCacheStore.scopeKeyFor(
            baseUrl: authState.serverConfig.baseUrl,
            userId: '${user.id}',
          )
        : null;

    final succeeded = <String>[];
    var failedCount = 0;
    String? firstError;

    for (final sid in uniqueIds) {
      try {
        final (ok, msg) = await _api.deleteSession(nodeId, sid, purgeDisk: purgeDisk);
        if (ok) {
          succeeded.add(sid);
        } else {
          failedCount++;
          firstError ??= msg;
        }
      } on ApiException catch (e) {
        failedCount++;
        firstError ??= e.message;
      } catch (e) {
        failedCount++;
        firstError ??= purgeDisk ? '删除失败: $e' : '归档失败: $e';
      }
    }

    if (succeeded.isNotEmpty) {
      final nextSessions = Map<String, CachedSessionMessages>.from(_cacheSnapshot.sessionsByKey);
      for (final sid in succeeded) {
        _suppressCompletionFor(nodeId, sid);
        nextSessions.remove(CachedHubSnapshot.sessionKey(nodeId, sid));
        unawaited(SessionCacheStore.removeSession(nodeId, sid, scopeKey: scope));
      }
      _cacheSnapshot = CachedHubSnapshot(
        nodes: _cacheSnapshot.nodes,
        lastNodeId: _cacheSnapshot.lastNodeId,
        lastSessionIdByNode: _cacheSnapshot.lastSessionIdByNode,
        treesByNode: _cacheSnapshot.treesByNode,
        sessionsByKey: nextSessions,
      );
      if (succeeded.contains(state.activeSessionId)) {
        _socket?.unsubscribe(state.activeSessionId);
        state = state.copyWith(
          activeSessionId: '',
          activeSessionTitle: '请选择会话或新建',
          messages: const [],
          hasMoreMessages: false,
          clearNextBeforeStep: true,
          activeSessionModel: '',
          clearPendingSwitchModel: true,
          clearContextWindow: true,
          isShowingCachedData: false,
          clearActiveCacheUpdatedAt: true,
        );
      }
      await refreshSessionTree(autoSelectFirst: state.activeSessionId.isEmpty);
    }

    return (
      succeededIds: succeeded,
      failedCount: failedCount,
      firstError: firstError,
    );
  }

  Future<({int restoredCount, int failedCount, String? firstError})> batchRestoreSessions(
    List<String> sessionIds,
  ) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) {
      return (restoredCount: 0, failedCount: 0, firstError: null);
    }
    final uniqueIds = <String>[];
    final seen = <String>{};
    for (final raw in sessionIds) {
      final sid = raw.trim();
      if (sid.isNotEmpty && seen.add(sid)) {
        uniqueIds.add(sid);
      }
    }
    var restored = 0;
    var failed = 0;
    String? firstError;
    for (final sid in uniqueIds) {
      try {
        await _api.restoreSession(nodeId, sid);
        restored++;
      } on ApiException catch (e) {
        failed++;
        firstError ??= e.message;
      } catch (e) {
        failed++;
        firstError ??= '恢复失败: $e';
      }
    }
    if (restored > 0) {
      await refreshSessionTree(autoSelectFirst: false);
    }
    return (restoredCount: restored, failedCount: failed, firstError: firstError);
  }

  List<SessionItem> _applyRename(List<SessionItem> items, String sid, String title) {
    var changed = false;
    final mapped = items.map((s) {
      if (s.id == sid) {
        changed = true;
        return s.copyWith(title: title);
      }
      return s;
    }).toList();
    return changed ? mapped : items;
  }

  Future<({String? error, String message, String title})> renameSession(
    SessionItem session,
    String newTitle,
  ) async {
    final nodeId = state.selectedNodeId;
    final cleanTitle = newTitle.trim();
    if (nodeId.isEmpty || session.id.isEmpty) {
      return (error: '请先选择有效节点和会话', message: '', title: session.title);
    }
    if (!state.canWrite) {
      return (error: '当前节点为只读权限，无法重命名会话', message: '', title: session.title);
    }
    if (cleanTitle.isEmpty) {
      return (error: '会话标题不能为空', message: '', title: session.title);
    }
    if (cleanTitle == session.title) {
      return (error: null, message: '', title: session.title);
    }

    final prevProjects = state.projects;
    final prevGeneral = state.generalSessions;
    final prevActiveTitle = state.activeSessionTitle;

    final nextProjects = <String, List<SessionItem>>{
      for (final entry in prevProjects.entries)
        entry.key: _applyRename(entry.value, session.id, cleanTitle),
    };
    final nextGeneral = _applyRename(prevGeneral, session.id, cleanTitle);

    state = state.copyWith(
      projects: nextProjects,
      generalSessions: nextGeneral,
      activeSessionTitle: state.activeSessionId == session.id ? cleanTitle : null,
    );

    try {
      final res = await _api.renameSession(nodeId, session.id, title: cleanTitle);
      if (_disposed) {
        return (error: null, message: res.message, title: res.title);
      }
      if (!res.ok) {
        if (state.selectedNodeId == nodeId) {
          state = state.copyWith(
            projects: prevProjects,
            generalSessions: prevGeneral,
            activeSessionTitle: state.activeSessionId == session.id ? prevActiveTitle : null,
          );
        }
        return (
          error: res.message.isNotEmpty ? res.message : '重命名未成功',
          message: '',
          title: session.title,
        );
      }
      unawaited(SessionCacheStore.saveSessionTree(nodeId, nextProjects, nextGeneral));
      unawaited(refreshSessionTree(autoSelectFirst: false));
      return (
        error: null,
        message: res.message.isNotEmpty ? res.message : '已重命名会话',
        title: res.title,
      );
    } on ApiException catch (e) {
      if (!_disposed && state.selectedNodeId == nodeId) {
        state = state.copyWith(
          projects: prevProjects,
          generalSessions: prevGeneral,
          activeSessionTitle: state.activeSessionId == session.id ? prevActiveTitle : null,
        );
      }
      return (error: e.message, message: '', title: session.title);
    } catch (e) {
      if (!_disposed && state.selectedNodeId == nodeId) {
        state = state.copyWith(
          projects: prevProjects,
          generalSessions: prevGeneral,
          activeSessionTitle: state.activeSessionId == session.id ? prevActiveTitle : null,
        );
      }
      return (error: '重命名失败: $e', message: '', title: session.title);
    }
  }

  Future<String?> restoreSession(String sessionId) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return null;
    if (!state.canWrite) return '当前账户无写入权限';

    try {
      await _api.restoreSession(nodeId, sessionId);
      await refreshSessionTree(autoSelectFirst: false);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '召回失败: $e';
    }
  }

  List<SessionItem> _applyPinAndSort(List<SessionItem> items, String sid, bool pinned) {
    var changed = false;
    final mapped = items.map((s) {
      if (s.id == sid) {
        changed = true;
        return s.copyWith(isPinned: pinned);
      }
      return s;
    }).toList();
    if (!changed) return items;
    final pinnedItems = mapped.where((s) => s.isPinned).toList();
    final normalItems = mapped.where((s) => !s.isPinned).toList();
    if (pinned) {
      final idx = pinnedItems.indexWhere((s) => s.id == sid);
      if (idx > 0) {
        final picked = pinnedItems.removeAt(idx);
        pinnedItems.insert(0, picked);
      }
    }
    return [...pinnedItems, ...normalItems];
  }

  Future<({String? error, String message, bool isPinned})> toggleSessionPin(SessionItem session) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty || session.id.isEmpty) {
      return (error: '请先选择有效节点和会话', message: '', isPinned: session.isPinned);
    }
    if (!state.canWrite) {
      return (error: '当前节点为只读权限，无法修改置顶状态', message: '', isPinned: session.isPinned);
    }

    final nextPinned = !session.isPinned;
    final prevProjects = state.projects;
    final prevGeneral = state.generalSessions;

    final nextProjects = <String, List<SessionItem>>{
      for (final entry in prevProjects.entries)
        entry.key: _applyPinAndSort(entry.value, session.id, nextPinned),
    };
    final nextGeneral = _applyPinAndSort(prevGeneral, session.id, nextPinned);

    state = state.copyWith(
      projects: nextProjects,
      generalSessions: nextGeneral,
    );

    try {
      final res = await _api.setSessionPinned(nodeId, session.id, pinned: nextPinned);
      if (_disposed) {
        return (error: null, message: res.message, isPinned: res.isPinned);
      }
      if (!res.ok) {
        if (state.selectedNodeId == nodeId) {
          state = state.copyWith(projects: prevProjects, generalSessions: prevGeneral);
        }
        return (
          error: res.message.isNotEmpty ? res.message : '操作未成功',
          message: '',
          isPinned: session.isPinned,
        );
      }

      unawaited(SessionCacheStore.saveSessionTree(nodeId, nextProjects, nextGeneral));
      unawaited(refreshSessionTree(autoSelectFirst: false));
      return (
        error: null,
        message: res.message.isNotEmpty ? res.message : (res.isPinned ? '已置顶会话' : '已取消置顶'),
        isPinned: res.isPinned,
      );
    } on ApiException catch (e) {
      if (!_disposed && state.selectedNodeId == nodeId) {
        state = state.copyWith(projects: prevProjects, generalSessions: prevGeneral);
      }
      return (error: e.message, message: '', isPinned: session.isPinned);
    } catch (e) {
      if (!_disposed && state.selectedNodeId == nodeId) {
        state = state.copyWith(projects: prevProjects, generalSessions: prevGeneral);
      }
      return (error: '置顶操作失败: $e', message: '', isPinned: session.isPinned);
    }
  }

  Future<String?> uploadAttachment({
    required String filename,
    required Uint8List bytes,
    required bool isImage,
  }) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return '请先选择节点后再上传附件';
    final sid = state.activeSessionId.isNotEmpty ? state.activeSessionId : 'draft_uploads';
    if (!state.canWrite) return '当前节点为只读权限';

    final att = UploadedAttachment(
      filename: filename,
      isImage: isImage,
      uploadedNodeId: nodeId,
      uploadedSessionId: sid,
      isUploading: true,
      imageBytes: isImage ? bytes : null,
    );
    state = state.copyWith(pendingAttachments: [...state.pendingAttachments, att]);

    try {
      final res = await _api.uploadFile(nodeId, sid, filename: filename, bytes: bytes);
      att.serverPath = res.path;
      att.absPath = res.absPath;
      att.rootId = res.rootId;
      att.size = res.size;
      att.isUploading = false;
      if (att.isCancelled || _disposed || state.selectedNodeId != nodeId) {
        unawaited(_cleanupUploadedAttachment(att));
        return null;
      }
      state = state.copyWith(pendingAttachments: [...state.pendingAttachments]);
      return null;
    } catch (e) {
      att.isUploading = false;
      att.hasError = true;
      if (!att.isCancelled && !_disposed && state.selectedNodeId == nodeId) {
        state = state.copyWith(pendingAttachments: [...state.pendingAttachments]);
      }
      return '上传失败: $e';
    }
  }

  void restorePendingAttachments(List<UploadedAttachment> attachments) {
    state = state.copyWith(
      pendingAttachments: List<UploadedAttachment>.from(attachments),
    );
  }

  void removePendingAttachment(int index) {
    final next = List<UploadedAttachment>.from(state.pendingAttachments);
    if (index >= 0 && index < next.length) {
      final removed = next.removeAt(index);
      removed.isCancelled = true;
      state = state.copyWith(pendingAttachments: next);
      if (!removed.isUploading && removed.serverPath != null) {
        unawaited(_cleanupUploadedAttachment(removed));
      }
    }
  }

  Future<void> _cleanupUploadedAttachment(UploadedAttachment att) async {
    final nodeId = att.uploadedNodeId ?? state.selectedNodeId;
    final sid = att.uploadedSessionId ?? (state.activeSessionId.isNotEmpty ? state.activeSessionId : 'draft_uploads');
    final path = att.serverPath;
    if (nodeId.isEmpty || sid.isEmpty || path == null || path.isEmpty) return;
    try {
      await _api.removeUploadedFile(nodeId, sid, path: path);
    } catch (_) {
      // Best-effort cleanup of cancelled temp upload; never disturb user UI.
    }
  }

  List<OfficialModelOption> _syncModelsWithQuota(
    List<OfficialModelOption> models,
    QuotaData? quota,
  ) {
    if (quota == null || quota.groups.isEmpty || models.isEmpty) return models;

    double? geminiRem;
    String geminiReset = '';
    double? thirdPartyRem;
    String thirdPartyReset = '';

    for (final g in quota.groups) {
      final nameLow = g.displayName.toLowerCase();
      final isClaudeGroup = nameLow.contains('claude') || nameLow.contains('gpt') || nameLow.contains('3p');
      final isGeminiGroup = nameLow.contains('gemini');
      if (!isClaudeGroup && !isGeminiGroup) continue;

      double? effectiveRem;
      String effectiveReset = '';
      for (final b in g.buckets) {
        final rem = b.remainingFraction;
        if (effectiveRem == null || rem < effectiveRem) {
          effectiveRem = rem;
          effectiveReset = b.resetTime;
        }
      }
      if (effectiveRem == null) continue;
      if (isClaudeGroup) {
        thirdPartyRem = effectiveRem;
        thirdPartyReset = effectiveReset;
      } else if (isGeminiGroup) {
        geminiRem = effectiveRem;
        geminiReset = effectiveReset;
      }
    }

    if (geminiRem == null && thirdPartyRem == null) return models;

    return models.map((m) {
      final grp = m.group.toLowerCase();
      final isThirdParty = grp == 'claude' || grp == 'gpt';
      final isGemini = grp == 'gemini' || grp == 'orchestrator';
      final targetRem = isThirdParty ? thirdPartyRem : (isGemini ? geminiRem : null);
      final targetReset = isThirdParty ? thirdPartyReset : (isGemini ? geminiReset : '');
      if (targetRem == null) return m;
      return OfficialModelOption(
        id: m.id,
        displayName: m.displayName,
        group: m.group,
        thinkingBadge: m.thinkingBadge,
        icon: m.icon,
        iconUrl: m.iconUrl,
        remainingFraction: targetRem,
        resetTime: targetReset.isNotEmpty ? targetReset : m.resetTime,
        isDefault: m.isDefault,
      );
    }).toList();
  }

  Future<String?> fetchQuota({bool force = false}) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return '未选择节点';
    state = state.copyWith(isLoadingQuota: true);
    try {
      final quota = await _api.getQuota(nodeId, force: force);
      if (_disposed || state.selectedNodeId != nodeId) return null;
      final syncedModels = _syncModelsWithQuota(state.availableModels, quota);
      state = state.copyWith(
        quota: quota,
        availableModels: syncedModels,
        isLoadingQuota: false,
      );
      return null;
    } catch (e) {
      if (_disposed || state.selectedNodeId != nodeId) return null;
      state = state.copyWith(isLoadingQuota: false);
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<void> fetchModels() async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return;
    try {
      final res = await _api.getModels(nodeId);
      if (_disposed || state.selectedNodeId != nodeId) return;
      if (res.models.isEmpty) return;
      _modelsByNode[nodeId] = res;
      var nextSelected = state.selectedModel;
      if (nextSelected.isEmpty || !res.models.any((m) => m.id == nextSelected)) {
        nextSelected = res.defaultModel.isNotEmpty ? res.defaultModel : res.models.first.id;
      }
      state = state.copyWith(
        availableModels: _syncModelsWithQuota(res.models, state.quota),
        selectedModel: nextSelected,
      );
    } catch (_) {
      // Fallback gracefully to cached / built-in models on older nodes
    }
  }

  void startNewSessionDraft({
    String? projectName,
    String? workspacePath,
    String? rootId,
  }) {
    final prevSid = state.activeSessionId;
    if (prevSid.isNotEmpty && !prevSid.startsWith(creatingSessionPrefix)) {
      _socket?.unsubscribe(prevSid);
    }
    _lastAskQuestionStep = -1;
    final cleanProject = (projectName ?? '').trim();
    final cleanWs = (workspacePath ?? '').trim();
    final cleanRoot = (rootId != null && rootId.trim().isNotEmpty) ? rootId.trim() : 'scratch';
    state = state.copyWith(
      activeSessionId: '',
      activeSessionTitle: cleanProject.isNotEmpty ? '新对话 · $cleanProject' : '新对话',
      activeRootId: cleanRoot,
      messages: const [],
      hasMoreMessages: false,
      clearNextBeforeStep: true,
      isLoadingMessages: false,
      isShowingCachedData: false,
      clearActiveCacheUpdatedAt: true,
      pendingAttachments: const [],
      activeSessionModel: '',
      clearPendingSwitchModel: true,
      clearSessionChanges: true,
      clearSessionQueue: true,
      clearPendingApprovals: true,
      clearContextWindow: true,
      draftProjectName: cleanProject,
      draftWorkspacePath: cleanWs,
      draftRootId: cleanRoot,
    );
  }

  void setDraftProject({
    String projectName = '',
    String workspacePath = '',
    String rootId = 'scratch',
  }) {
    final cleanProject = projectName.trim();
    final cleanRoot = rootId.trim().isNotEmpty ? rootId.trim() : 'scratch';
    state = state.copyWith(
      activeSessionTitle: cleanProject.isNotEmpty ? '新对话 · $cleanProject' : '新对话',
      activeRootId: cleanRoot,
      draftProjectName: cleanProject,
      draftWorkspacePath: workspacePath.trim(),
      draftRootId: cleanRoot,
    );
  }

  void setSelectedMode(String mode) {
    var clean = mode.trim();
    if (clean == 'fast') clean = 'auto';
    if (clean.isNotEmpty) {
      state = state.copyWith(selectedMode: clean);
    }
  }

  void setSelectedEffort(String effort) {
    final clean = effort.trim().toLowerCase();
    if (clean.isNotEmpty) {
      state = state.copyWith(selectedEffort: clean);
    }
  }

  void setSelectedExecutionModel(String? modelId) {
    state = state.copyWith(selectedExecutionModel: (modelId ?? '').trim());
  }

  Future<RevertPreviewData> getRevertPreview(int stepIndex) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) {
      return const RevertPreviewData(ok: false, supported: false, message: '未选择有效会话');
    }
    try {
      return await _api.getRevertPreview(nodeId, sid, stepIndex: stepIndex);
    } catch (e) {
      return RevertPreviewData(ok: false, supported: true, message: '获取回退预览失败: $e');
    }
  }

  Future<String?> revertSessionToStep(int stepIndex, {bool conversationOnly = true}) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return '未选择有效会话';
    try {
      final (ok, msg) = await _api.revertSessionToStep(
        nodeId,
        sid,
        stepIndex: stepIndex,
        conversationOnly: conversationOnly,
      );
      if (!ok) {
        return msg.isNotEmpty ? msg : '回退失败';
      }
      // Optimistically drop reverted target step and all trailing steps immediately
      final trimmed = state.messages
          .where((m) => m.stepIndex >= 0 && m.stepIndex < stepIndex)
          .toList();
      final nextRunning = Set<String>.from(state.runningSessionIds)..remove(sid);
      state = state.copyWith(
        messages: trimmed,
        pendingApprovals: const [],
        runningSessionIds: nextRunning,
        isShowingCachedData: false,
        clearActiveCacheUpdatedAt: true,
      );
      _schedulePersistActiveSessionCache(immediate: true);
      await _syncActiveSessionSilent(ensureSubscribed: true, replaceMessages: true);
      // Defensive guard against stale server snapshot racing the DB truncation
      if (!_disposed &&
          state.activeSessionId == sid &&
          state.messages.any((m) => m.stepIndex >= stepIndex)) {
        final filtered = state.messages
            .where((m) => m.stepIndex >= 0 && m.stepIndex < stepIndex)
            .toList();
        state = state.copyWith(messages: filtered, pendingApprovals: const []);
        _schedulePersistActiveSessionCache(immediate: true);
      }
      unawaited(refreshSessionChanges());
      unawaited(refreshSessionTree(autoSelectFirst: false));
      return null;
    } catch (e) {
      return '回退失败: $e';
    }
  }

  Future<String?> forkActiveSession({String fallbackTitle = 'Forked Session'}) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return '未选择有效会话';
    try {
      final (ok, newSid, msg) = await _api.forkSession(nodeId, sid);
      if (!ok || newSid.isEmpty) {
        return msg.isNotEmpty ? msg : '分叉失败';
      }
      await refreshSessionTree(autoSelectFirst: false);
      SessionItem? forkedItem;
      for (final s in state.generalSessions) {
        if (s.id == newSid) {
          forkedItem = s;
          break;
        }
      }
      if (forkedItem == null) {
        for (final list in state.projects.values) {
          for (final s in list) {
            if (s.id == newSid) {
              forkedItem = s;
              break;
            }
          }
          if (forkedItem != null) break;
        }
      }
      await selectSession(forkedItem ?? SessionItem(id: newSid, title: fallbackTitle));
      return null;
    } catch (e) {
      return '分叉失败: $e';
    }
  }

  void setSessionPendingModel(String? modelId) {
    final clean = (modelId ?? '').trim();
    if (state.activeSessionId.isEmpty) {
      if (clean.isNotEmpty) {
        state = state.copyWith(
          selectedModel: clean,
          clearPendingSwitchModel: true,
        );
      } else {
        state = state.copyWith(clearPendingSwitchModel: true);
      }
      return;
    }
    if (clean.isEmpty || clean == state.activeSessionModel) {
      state = state.copyWith(clearPendingSwitchModel: true);
    } else {
      state = state.copyWith(pendingSwitchModel: clean);
    }
  }

  Future<List<FileRootItem>> refreshFileRoots() async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return const [];
    try {
      final roots = await _api.getFileRoots(nodeId);
      if (!_disposed && state.selectedNodeId == nodeId) {
        state = state.copyWith(cachedRoots: roots);
      }
      return roots;
    } catch (_) {
      return state.cachedRoots;
    }
  }

  Future<FileTreeData> browseFiles(String rootId, {String subPath = ''}) async {
    return _api.getFileTree(state.selectedNodeId, rootId, path: subPath);
  }

  Future<WorkspaceBrowseData> browseWorkspaces({
    String path = '',
    bool showHidden = false,
  }) async {
    return _api.browseWorkspaces(
      state.selectedNodeId,
      path: path,
      showHidden: showHidden,
    );
  }

  Future<OpenWorkspaceResult> openOrCreateWorkspace({
    required String path,
    String createName = '',
  }) async {
    final res = await _api.openOrCreateWorkspace(
      state.selectedNodeId,
      path: path,
      createName: createName,
    );
    await refreshFileRoots();
    return res;
  }

  Future<List<FileRootItem>> fetchFileRootsForNode(String nodeId) async {
    return _api.getFileRoots(nodeId);
  }

  Future<NodeFileTransferResult> transferFileToNode({
    required String sourceRootId,
    required String sourcePath,
    required String targetNodeId,
    required String targetRootId,
    String targetDir = '',
    bool overwrite = false,
  }) async {
    return _api.transferFileBetweenNodes(
      sourceNodeId: state.selectedNodeId,
      sourceRootId: sourceRootId,
      sourcePath: sourcePath,
      targetNodeId: targetNodeId,
      targetRootId: targetRootId,
      targetDir: targetDir,
      overwrite: overwrite,
    );
  }

  Future<FileContentData> readFileContent(String rootId, String relPath) async {
    return _api.getFileContent(state.selectedNodeId, rootId, relPath);
  }

  Future<FileContentData> readSessionFileContent(String pathOrUri) async {
    return _api.getSessionFileContent(
      state.selectedNodeId,
      state.activeSessionId,
      pathOrUri,
    );
  }

  Future<FileContentData> previewOfficeFile(String rootId, String relPath) async {
    return _api.getFilePreview(state.selectedNodeId, rootId, relPath);
  }

  Future<FileSaveResult> saveFileContent(
    String rootId,
    String relPath,
    String content, {
    double? expectedMtime,
    String? expectedSha256,
    String? newline,
    bool? bom,
  }) async {
    return _api.saveFileContent(
      nodeId: state.selectedNodeId,
      rootId: rootId,
      path: relPath,
      content: content,
      expectedMtime: expectedMtime,
      expectedSha256: expectedSha256,
      newline: newline,
      bom: bom,
    );
  }

  Future<ToolCallOutputData> fetchStepToolOutput(int stepIndex) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) {
      return ToolCallOutputData(sessionId: sid, stepIndex: stepIndex);
    }
    return _api.getStepToolOutput(nodeId: nodeId, sessionId: sid, stepIndex: stepIndex);
  }

  Future<List<SessionArtifactItem>> fetchSessionArtifacts() async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) {
      return const [];
    }
    return _api.getSessionArtifacts(nodeId: nodeId, sessionId: sid);
  }

  Future<void> refreshSessionChanges() async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) return;
    try {
      final summary = await _api.getSessionChanges(
        nodeId,
        sid,
        includeHunks: false,
        scope: 'latest_turn',
      );
      if (_disposed || state.selectedNodeId != nodeId || state.activeSessionId != sid) return;
      state = state.copyWith(sessionChanges: summary);
    } catch (_) {}
  }

  Future<SessionChangesData> fetchSessionChangesDetail({
    String? filePath,
    String scope = 'all',
    int? stepIndex,
    int? turnId,
  }) async {
    final nodeId = state.selectedNodeId;
    final sid = state.activeSessionId;
    if (nodeId.isEmpty || sid.isEmpty) {
      return const SessionChangesData();
    }
    return _api.getSessionChanges(
      nodeId,
      sid,
      includeHunks: true,
      filePath: filePath,
      scope: scope,
      stepIndex: stepIndex,
      turnId: turnId,
    );
  }

  Future<List<GitRepoItem>> fetchGitRepos() async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return const [];
    return _api.getGitRepos(nodeId);
  }

  Future<GitDiffData> fetchGitDiff({
    String? rootId,
    String subPath = '',
    String scope = 'uncommitted',
  }) async {
    final roots = state.cachedRoots.isNotEmpty ? state.cachedRoots : await refreshFileRoots();
    final targetRootId = (rootId != null && rootId.isNotEmpty)
        ? rootId
        : (state.activeRootId.isNotEmpty
            ? state.activeRootId
            : (roots.isNotEmpty ? roots.first.id : 'scratch'));
    return _api.getGitDiff(
      state.selectedNodeId,
      targetRootId,
      subPath: subPath,
      scope: scope,
    );
  }

  static final RegExp _lineAnchorRe = RegExp(r'#L\d+(?:-L?\d+)?$', caseSensitive: false);

  ({String rootId, String relPath})? resolveRootAndRelPath(String rawPath, {String? rootId}) {
    var cleaned = rawPath.trim();
    if (cleaned.isEmpty) return null;

    final isFileUri = cleaned.toLowerCase().startsWith('file://');
    if (isFileUri) {
      final hashIdx = cleaned.indexOf('#');
      if (hashIdx >= 0) cleaned = cleaned.substring(0, hashIdx);
      final queryIdx = cleaned.indexOf('?');
      if (queryIdx >= 0) cleaned = cleaned.substring(0, queryIdx);

      final hasTripleSlash = cleaned.toLowerCase().startsWith('file:///');
      var rest = hasTripleSlash ? cleaned.substring(8) : cleaned.substring(7);
      try {
        rest = Uri.decodeFull(rest);
      } catch (_) {}
      if (hasTripleSlash) {
        cleaned = (rest.length >= 2 && rest[1] == ':') ? rest : '/$rest';
      } else {
        cleaned = rest;
      }
    } else {
      cleaned = cleaned.replaceFirst(_lineAnchorRe, '');
    }

    // Normalize stray leading slash before a Windows drive letter (e.g. /C:/foo -> C:/foo)
    if (cleaned.length >= 3 && cleaned[0] == '/' && cleaned[2] == ':') {
      cleaned = cleaned.substring(1);
    }

    final isAbsolute = cleaned.startsWith('/') ||
        cleaned.startsWith('\\') ||
        (cleaned.length >= 2 && cleaned[1] == ':');

    if (!isAbsolute) {
      final effectiveRootId = (rootId != null && rootId.isNotEmpty)
          ? rootId
          : (state.activeRootId.isNotEmpty ? state.activeRootId : '');
      if (effectiveRootId.isNotEmpty) {
        var rel = cleaned.replaceAll('\\', '/');
        while (rel.startsWith('./')) {
          rel = rel.substring(2);
        }
        if (rel.isNotEmpty) {
          return (rootId: effectiveRootId, relPath: rel);
        }
      }
      return null;
    }

    final normTarget = cleaned.replaceAll('\\', '/');
    final normTargetLower = normTarget.toLowerCase();
    final sortedRoots = List<FileRootItem>.from(state.cachedRoots)
      ..sort((a, b) => b.path.length.compareTo(a.path.length));

    for (final root in sortedRoots) {
      var normRoot = root.path.replaceAll('\\', '/');
      while (normRoot.length > 1 && normRoot.endsWith('/') && !(normRoot.length == 3 && normRoot[1] == ':')) {
        normRoot = normRoot.substring(0, normRoot.length - 1);
      }
      final normRootLower = normRoot.toLowerCase();
      if (normTargetLower == normRootLower) {
        return (rootId: root.id, relPath: '');
      }
      final prefix = normRootLower.endsWith('/') ? normRootLower : '$normRootLower/';
      if (normTargetLower.startsWith(prefix)) {
        return (rootId: root.id, relPath: normTarget.substring(prefix.length));
      }
    }
    return null;
  }

  Future<({String rootId, String relPath})?> resolveFileTargetWithRefresh(
    String pathOrUri, {
    String? rootId,
  }) =>
      _resolveFileTargetWithRefresh(pathOrUri, rootId: rootId);

  String get activeWorkspacePath {
    final sid = state.activeSessionId;
    if (sid.isNotEmpty) {
      for (final list in state.projects.values) {
        for (final s in list) {
          if (s.id == sid && s.workspacePath.trim().isNotEmpty) {
            return s.workspacePath.trim();
          }
        }
      }
      for (final s in state.generalSessions) {
        if (s.id == sid && s.workspacePath.trim().isNotEmpty) {
          return s.workspacePath.trim();
        }
      }
    }
    for (final r in state.cachedRoots) {
      if (r.id == state.activeRootId && r.path.trim().isNotEmpty) {
        return r.path.trim();
      }
    }
    return '';
  }

  Future<({String rootId, String relPath})?> _resolveFileTargetWithRefresh(
    String pathOrUri, {
    String? rootId,
  }) async {
    if (state.cachedRoots.isEmpty) {
      await refreshFileRoots();
    }
    var resolved = resolveRootAndRelPath(pathOrUri, rootId: rootId);
    if (resolved == null || resolved.relPath.isEmpty) {
      await refreshFileRoots();
      resolved = resolveRootAndRelPath(pathOrUri, rootId: rootId);
    }
    return resolved;
  }

  String resolveMediaUrl(String rawPath, {String? rootId}) {
    if (state.selectedNodeId.isEmpty) return rawPath;
    return _api.buildMediaUrl(state.selectedNodeId, rawPath, rootId: rootId);
  }

  String? buildDirectMediaUrlForRoot(String rootId, String relPath) {
    if (state.selectedNodeId.isEmpty || rootId.isEmpty || relPath.isEmpty) return null;
    return _api.buildMediaUrl(state.selectedNodeId, relPath, rootId: rootId);
  }

  Map<String, String>? get mediaHeaders => _api.authHeadersForMedia();

  Future<String?> downloadFile(String pathOrUri, {String? rootId, String? filename}) async {
    try {
      final nodeId = state.selectedNodeId;
      if (nodeId.isEmpty) return '未选中节点';
      final resolved = await _resolveFileTargetWithRefresh(pathOrUri, rootId: rootId);
      if (resolved == null || resolved.relPath.isEmpty) {
        return '该文件不在当前受控工作区根目录内，无法下载';
      }
      final ticket = await _api.createDownloadTicket(nodeId, resolved.rootId, resolved.relPath);
      final dlUrl = _api.buildDownloadUrl(nodeId, ticket.ticket);
      await PlatformBridge.triggerDownload(dlUrl, filename ?? ticket.filename);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '下载失败: $e';
    }
  }

  Future<({String? url, String? filename, String? error})> createSignedMediaUrl(
    String rawPath, {
    String? rootId,
  }) async {
    try {
      final nodeId = state.selectedNodeId;
      if (nodeId.isEmpty) return (url: null, filename: null, error: '未选中节点');
      final resolved = await _resolveFileTargetWithRefresh(rawPath, rootId: rootId);
      if (resolved == null || resolved.relPath.isEmpty) {
        return (url: null, filename: null, error: '无法为该路径签发外链票据');
      }
      final ticket = await _api.createDownloadTicket(nodeId, resolved.rootId, resolved.relPath);
      final mediaUrl = _api.buildMediaTicketUrl(nodeId, ticket.ticket);
      return (url: mediaUrl, filename: ticket.filename, error: null);
    } on ApiException catch (e) {
      return (url: null, filename: null, error: e.message);
    } catch (e) {
      return (url: null, filename: null, error: '打开媒体失败: $e');
    }
  }

  Future<String?> openMediaExternal(String rawPath, {String? rootId}) async {
    try {
      final nodeId = state.selectedNodeId;
      if (nodeId.isEmpty) return '未选中节点';
      if (_api.isWebPlatform) {
        final syncResolved = resolveRootAndRelPath(rawPath, rootId: rootId);
        if (syncResolved != null && syncResolved.relPath.isNotEmpty) {
          final directUrl = _api.buildMediaUrl(
            nodeId,
            syncResolved.relPath,
            rootId: syncResolved.rootId,
          );
          await PlatformBridge.openExternalUrl(directUrl);
          return null;
        }
      }
      final resolved = await _resolveFileTargetWithRefresh(rawPath, rootId: rootId);
      if (resolved == null || resolved.relPath.isEmpty) {
        return '无法为该路径签发外链票据';
      }
      final ticket = await _api.createDownloadTicket(nodeId, resolved.rootId, resolved.relPath);
      final mediaUrl = _api.buildMediaTicketUrl(nodeId, ticket.ticket);
      await PlatformBridge.openExternalUrl(mediaUrl);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return '打开媒体失败: $e';
    }
  }

  Future<({String? filename, String? error})> enqueueAndroidSystemDownload(
    String pathOrUri, {
    String? rootId,
    String? filename,
  }) async {
    try {
      final nodeId = state.selectedNodeId;
      if (nodeId.isEmpty) return (filename: null, error: '未选中节点');
      final resolved = await _resolveFileTargetWithRefresh(pathOrUri, rootId: rootId);
      if (resolved == null || resolved.relPath.isEmpty) {
        return (filename: null, error: '该文件不在当前受控工作区根目录内，无法下载');
      }
      final ticket = await _api.createDownloadTicket(nodeId, resolved.rootId, resolved.relPath);
      final dlUrl = _api.buildDownloadUrl(nodeId, ticket.ticket);
      final rawName = (filename != null && filename.trim().isNotEmpty)
          ? filename.trim()
          : (ticket.filename.isNotEmpty ? ticket.filename : 'download.bin');
      final mimeType = AndroidNativeBridge.inferMimeType(rawName);
      final res = await AndroidNativeBridge.enqueueSystemDownload(
        url: dlUrl,
        filename: rawName,
        mimeType: mimeType,
      );
      if (res.ok) {
        return (filename: rawName, error: null);
      }
      return (filename: null, error: res.error ?? '无法拉起系统下载器');
    } on ApiException catch (e) {
      return (filename: null, error: e.message);
    } catch (e) {
      return (filename: null, error: '下载失败: $e');
    }
  }

  Future<({DownloadedLocalFile? file, String? error, bool cancelled})> downloadFileToLocal(
    String pathOrUri, {
    String? rootId,
    String? filename,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    String? createdSavePath;
    try {
      final nodeId = state.selectedNodeId;
      if (nodeId.isEmpty) return (file: null, error: '未选中节点', cancelled: false);
      final resolved = await _resolveFileTargetWithRefresh(pathOrUri, rootId: rootId);
      if (cancelToken?.isCancelled == true) {
        return (file: null, error: null, cancelled: true);
      }
      if (resolved == null || resolved.relPath.isEmpty) {
        return (file: null, error: '该文件不在当前受控工作区根目录内，无法下载', cancelled: false);
      }
      final dir = await AndroidNativeBridge.getDownloadsDir();
      if (cancelToken?.isCancelled == true) {
        return (file: null, error: null, cancelled: true);
      }
      if (dir == null || dir.isEmpty) {
        return (file: null, error: '无法访问本地缓存下载目录', cancelled: false);
      }
      final ticket = await _api.createDownloadTicket(nodeId, resolved.rootId, resolved.relPath);
      if (cancelToken?.isCancelled == true) {
        return (file: null, error: null, cancelled: true);
      }
      final dlUrl = _api.buildDownloadUrl(nodeId, ticket.ticket);
      final rawName = (filename != null && filename.trim().isNotEmpty)
          ? filename.trim()
          : (ticket.filename.isNotEmpty ? ticket.filename : 'download.bin');
      final safeName = rawName.replaceAll(RegExp(r'[^a-zA-Z0-9._\-\u4e00-\u9fff]+'), '_');
      final sep = dir.endsWith('/') || dir.endsWith('\\') ? '' : '/';
      final savePath = '$dir$sep${DateTime.now().millisecondsSinceEpoch}_$safeName';
      createdSavePath = savePath;
      final bytesCount = await _api.downloadUrlToPath(
        dlUrl,
        savePath,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      return (
        file: DownloadedLocalFile(
          path: savePath,
          filename: rawName,
          sizeBytes: bytesCount,
          mimeType: AndroidNativeBridge.inferMimeType(rawName),
        ),
        error: null,
        cancelled: false,
      );
    } on DownloadCancelledException {
      if (createdSavePath != null) {
        unawaited(PlatformBridge.deleteLocalFile(createdSavePath));
      }
      return (file: null, error: null, cancelled: true);
    } on ApiException catch (e) {
      if (createdSavePath != null) {
        unawaited(PlatformBridge.deleteLocalFile(createdSavePath));
      }
      return (file: null, error: e.message, cancelled: false);
    } catch (e) {
      if (createdSavePath != null) {
        unawaited(PlatformBridge.deleteLocalFile(createdSavePath));
      }
      if (cancelToken?.isCancelled == true) {
        return (file: null, error: null, cancelled: true);
      }
      return (file: null, error: '下载失败: $e', cancelled: false);
    }
  }

  void _syncPowerPollTimer() {
    final power = state.nodePowerStatus;
    if (_disposed || power == null || !power.enabled || state.selectedNodeId.isEmpty) {
      _powerPollTimer?.cancel();
      _powerPollTimer = null;
      _powerPollIntervalSec = 0;
      return;
    }
    final desiredSec = (power.isCountdown || power.isSettling) ? 1 : 2;
    if (_powerPollTimer != null && _powerPollIntervalSec == desiredSec) {
      return;
    }
    _powerPollTimer?.cancel();
    _powerPollIntervalSec = desiredSec;
    _powerPollTimer = Timer.periodic(Duration(seconds: desiredSec), (_) {
      if (!_disposed && state.selectedNodeId.isNotEmpty) {
        unawaited(refreshNodePowerStatus());
      }
    });
  }

  Future<void> refreshNodePowerStatus() async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty || _disposed) return;
    final node = state.currentNode;
    if (node != null && node.isLocal) {
      if (!_disposed && state.selectedNodeId == nodeId) {
        state = state.copyWith(
          nodePowerStatus: const NodePowerStatus(
            supported: false,
            enabled: false,
            state: 'off',
            message: '网关宿主机不支持远程电源控制',
          ),
        );
        _syncPowerPollTimer();
      }
      return;
    }
    try {
      final status = await _api.getNodePowerStatus(nodeId);
      if (_disposed || state.selectedNodeId != nodeId) return;
      state = state.copyWith(nodePowerStatus: status);
      _syncPowerPollTimer();
    } catch (_) {
      // 旧版节点 Agent 尚未实现电源接口或节点离线时保持静默
    }
  }

  Future<String?> scheduleNodePower({required String action}) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return '请先选择节点';
    final node = state.currentNode;
    if (node != null && node.isLocal) {
      return '网关宿主机不支持远程电源控制';
    }
    if (node != null && !node.canWrite) {
      return '当前账号对该节点为只读权限';
    }
    state = state.copyWith(isUpdatingNodePower: true);
    try {
      final status = await _api.scheduleNodePower(nodeId, action: action);
      if (_disposed) return null;
      state = state.copyWith(
        nodePowerStatus: status,
        isUpdatingNodePower: false,
      );
      _syncPowerPollTimer();
      return null;
    } on ApiException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isUpdatingNodePower: false);
      }
      return e.message;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(isUpdatingNodePower: false);
      }
      return '预约失败: $e';
    }
  }

  Future<String?> cancelNodePower() async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return '请先选择节点';
    state = state.copyWith(isUpdatingNodePower: true);
    try {
      final status = await _api.cancelNodePower(nodeId);
      if (_disposed) return null;
      state = state.copyWith(
        nodePowerStatus: status,
        isUpdatingNodePower: false,
      );
      _syncPowerPollTimer();
      return null;
    } on ApiException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isUpdatingNodePower: false);
      }
      return e.message;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(isUpdatingNodePower: false);
      }
      return '取消失败: $e';
    }
  }

  Future<String?> executeNodePowerNow({required String action}) async {
    final nodeId = state.selectedNodeId;
    if (nodeId.isEmpty) return '请先选择节点';
    final node = state.currentNode;
    if (node != null && node.isLocal) {
      return '网关宿主机不支持远程电源控制';
    }
    if (node != null && !node.canWrite) {
      return '当前账号对该节点为只读权限';
    }
    state = state.copyWith(isUpdatingNodePower: true);
    try {
      final status = await _api.executeNodePower(nodeId, action: action);
      if (_disposed) return null;
      state = state.copyWith(
        nodePowerStatus: status,
        isUpdatingNodePower: false,
      );
      _syncPowerPollTimer();
      return null;
    } on ApiException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isUpdatingNodePower: false);
      }
      if (e.statusCode == 404 || e.statusCode == 422) {
        return '该节点 Agent 版本较旧，请先更新节点后重试';
      }
      return e.message;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(isUpdatingNodePower: false);
      }
      return '执行失败: $e';
    }
  }
}

final hubControllerProvider = NotifierProvider<HubController, HubState>(HubController.new);
