import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_runtime_config.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/platform/desktop_window_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/widgets/tetra_brand_mark.dart';
import '../../models/models.dart';
import '../auth/auth_controller.dart';

enum _CapsuleStage { idle, transferring, done, error }

class PortalCapsuleView extends ConsumerStatefulWidget {
  final UserProfile user;
  final List<HostNode>? initialNodes;
  final VoidCallback? onExpandFull;
  final VoidCallback? onCloseFrontend;
  final bool? initialAwake;
  final bool? enableAmbientAnimations;

  const PortalCapsuleView({
    super.key,
    required this.user,
    this.initialNodes,
    this.onExpandFull,
    this.onCloseFrontend,
    this.initialAwake,
    this.enableAmbientAnimations,
  });

  @override
  ConsumerState<PortalCapsuleView> createState() => _PortalCapsuleViewState();
}

class _PortalCapsuleViewState extends ConsumerState<PortalCapsuleView>
    with TickerProviderStateMixin {
  static const String _prefAutoCopyText = 'tetrasync_portal_auto_copy_text';
  static const Duration _transferSpinCycle = Duration(milliseconds: 1500);

  late final AnimationController _ringCtrl;
  late final AnimationController _breathCtrl;
  final TextEditingController _textInputCtrl = TextEditingController();
  StreamSubscription<DesktopFileDropEvent>? _dropSub;
  StreamSubscription<DesktopCapsuleProximityEvent>? _proximitySub;
  Timer? _pollTimer;
  Timer? _inboxPollTimer;
  Timer? _sleepTimer;
  Timer? _collapseEndTimer;
  Timer? _resetIdleTimer;
  bool _pollingInbox = false;
  bool _didInitProbes = false;
  bool _allowAnimations = false;

  List<HostNode> _nodes = const [];
  String _selectedNodeId = '';
  bool _isAwake = false;
  bool _isCollapsing = false;
  bool _isMagnetic = false;
  bool _expanded = false;
  bool _showTextComposer = false;
  bool _showInboxPanel = false;
  bool _autoCopyIncomingText = false;
  bool _sendingText = false;
  bool _expressDrop = true;
  _CapsuleStage _stage = _CapsuleStage.idle;
  double _progress = 0.0;
  String _statusLine = '';
  List<String> _pendingPaths = const [];
  final List<({String nodeId, String nodeName, List<String> paths})> _transferQueue = [];
  List<Map<String, dynamic>> _inboxItems = const [];
  String _inboxUnreadKind = 'none';
  String _transferInboxDir = '';
  final Set<String> _autoCopiedIds = <String>{};

  @override
  void initState() {
    super.initState();
    _ringCtrl = AnimationController(
      vsync: this,
      duration: _transferSpinCycle,
    );
    _breathCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
      value: 0.5,
    );

    _isAwake = widget.initialAwake ?? true;
    _nodes = widget.initialNodes ?? const [];
    _selectedNodeId = _pickDefaultNode(_nodes);
    _dropSub = DesktopWindowService.instance.fileDrops.listen(_handleDrop);
    _proximitySub =
        DesktopWindowService.instance.capsuleProximity.listen(_handleProximity);
    DesktopWindowService.instance.capsuleDockNotifier.addListener(_onDockEdgeChanged);
    if (widget.initialNodes == null) {
      unawaited(_refreshNodes());
    }
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) unawaited(_refreshNodes());
    });
    if (DesktopWindowService.isWindowsDesktop && widget.initialAwake == null) {
      _scheduleAutoSleep(delayMs: 1200);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final runtimeCfg = AppRuntimeConfig.of(context);
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final nextAllow = (widget.enableAmbientAnimations ?? runtimeCfg.enableAmbientAnimations) &&
        !reduceMotion;
    if (nextAllow != _allowAnimations || !_didInitProbes) {
      _allowAnimations = nextAllow;
      if (_allowAnimations) {
        if (!_breathCtrl.isAnimating) {
          _breathCtrl.repeat(reverse: true);
        }
      } else {
        if (_breathCtrl.isAnimating) {
          _breathCtrl.stop();
        }
        _breathCtrl.value = 0.5;
      }
      _syncRingAnimation();
    }
    if (!_didInitProbes) {
      _didInitProbes = true;
      if (runtimeCfg.enableBackgroundProbes) {
        unawaited(_loadAutoCopyPref());
        _inboxPollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
          if (mounted) unawaited(_pollLocalInbox());
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant PortalCapsuleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialNodes != null &&
        widget.initialNodes!.isNotEmpty &&
        _nodes.isEmpty) {
      _nodes = widget.initialNodes!;
      _selectedNodeId = _pickDefaultNode(_nodes);
      _syncRingAnimation();
    }
  }

  @override
  void dispose() {
    DesktopWindowService.instance.capsuleDockNotifier.removeListener(_onDockEdgeChanged);
    _sleepTimer?.cancel();
    _collapseEndTimer?.cancel();
    _resetIdleTimer?.cancel();
    _pollTimer?.cancel();
    _inboxPollTimer?.cancel();
    _dropSub?.cancel();
    _proximitySub?.cancel();
    _textInputCtrl.dispose();
    _ringCtrl.dispose();
    _breathCtrl.dispose();
    super.dispose();
  }

  void _handleProximity(DesktopCapsuleProximityEvent evt) {
    if (!mounted) return;
    if (evt.hovered) {
      _wakeUp();
      return;
    }
    if (_isMagnetic != evt.magnetic) {
      setState(() => _isMagnetic = evt.magnetic);
    }
    if (_isAwake &&
        !_isCollapsing &&
        !_expanded &&
        _stage != _CapsuleStage.transferring) {
      _scheduleAutoSleep();
    }
  }

  void _wakeUp() {
    _sleepTimer?.cancel();
    _collapseEndTimer?.cancel();
    final needNotify = !_isAwake || _isCollapsing;
    if (needNotify || _isMagnetic) {
      setState(() {
        _isAwake = true;
        _isCollapsing = false;
        _isMagnetic = false;
      });
      _syncRingAnimation();
      if (needNotify) {
        unawaited(_pushNativeAwakeState(true));
      }
    }
  }

  void _scheduleAutoSleep({int delayMs = 1000}) {
    if (!DesktopWindowService.isWindowsDesktop) return;
    _sleepTimer?.cancel();
    _sleepTimer = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted || _expanded || _stage == _CapsuleStage.transferring) return;
      _startCollapse();
    });
  }

  void _startCollapse() {
    if (!mounted || !_isAwake || _isCollapsing) return;
    _collapseEndTimer?.cancel();
    setState(() => _isCollapsing = true);
    unawaited(_pushNativeAwakeState(false));
    _collapseEndTimer = Timer(const Duration(milliseconds: 340), () {
      if (!mounted || !_isCollapsing) return;
      setState(() {
        _isAwake = false;
        _isCollapsing = false;
      });
      _syncRingAnimation();
    });
  }

  void _onDockEdgeChanged() {
    if (!mounted) return;
    setState(() {});
    unawaited(_syncNativeCapsuleGeometry());
  }

  (int width, int height, String shape) _restingCapsuleGeometry() {
    final edge = DesktopWindowService.instance.capsuleDockNotifier.value;
    final isVertical = edge == CapsuleDockEdge.left || edge == CapsuleDockEdge.right;
    return isVertical
        ? (46, 144, 'vertical_pill')
        : (224, 44, 'horizontal_pill');
  }

  Future<void> _pushNativeAwakeState(bool awake) async {
    if (!DesktopWindowService.isWindowsDesktop) return;
    final (w, h, shape) = _restingCapsuleGeometry();
    await DesktopWindowService.instance.setCapsuleAwake(
      awake: awake,
      width: w,
      height: h,
      shape: shape,
    );
  }

  Future<void> _loadAutoCopyPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getBool(_prefAutoCopyText) ?? false;
      if (mounted) {
        setState(() => _autoCopyIncomingText = v);
      }
    } catch (_) {}
  }

  Future<void> _setAutoCopyPref(bool val) async {
    setState(() => _autoCopyIncomingText = val);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefAutoCopyText, val);
    } catch (_) {}
  }

  String _resolveSelfNodeId() {
    final hostLower = Platform.localHostname.trim().toLowerCase();
    for (final n in _nodes) {
      if (n.isLocal) return n.id;
    }
    for (final n in _nodes) {
      if (n.id == 'windows' || (hostLower.isNotEmpty && n.name.toLowerCase().contains(hostLower))) {
        return n.id;
      }
    }
    final def = widget.user.defaultNode;
    if (def.isNotEmpty) return def;
    return _nodes.isNotEmpty ? _nodes.first.id : '';
  }

  Future<void> _pollLocalInbox() async {
    if (_pollingInbox) return;
    final selfId = _resolveSelfNodeId();
    if (selfId.isEmpty) return;
    _pollingInbox = true;
    try {
      final data = await ref.read(apiClientProvider).getPortalInbox(selfId);
      if (!mounted) return;
      final rawItems = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final kind = data['latest_unread_kind']?.toString() ?? 'none';
      final unreadCount = (data['unread_count'] as num?)?.toInt() ?? 0;
      final inboxDir = data['transfer_inbox_dir']?.toString().trim() ?? '';

      if (_autoCopyIncomingText && unreadCount > 0) {
        for (final it in rawItems) {
          if (it['direction'] == 'sent' || it['read'] == true || it['kind'] != 'text') continue;
          final iid = it['id']?.toString() ?? '';
          final txt = it['content']?.toString() ?? '';
          if (iid.isNotEmpty && txt.isNotEmpty && _autoCopiedIds.add(iid)) {
            if (_autoCopiedIds.length > 200) {
              _autoCopiedIds.remove(_autoCopiedIds.first);
            }
            unawaited(Clipboard.setData(ClipboardData(text: txt)));
          }
        }
      }

      if (unreadCount > 0 && kind != _inboxUnreadKind) {
        unawaited(DesktopWindowService.instance.setCapsuleAuraAlert(kind));
      } else if (unreadCount == 0 && _inboxUnreadKind != 'none') {
        unawaited(DesktopWindowService.instance.setCapsuleAuraAlert('none'));
      }
      setState(() {
        _inboxItems = rawItems;
        _inboxUnreadKind = unreadCount > 0 ? kind : 'none';
        if (inboxDir.isNotEmpty) {
          _transferInboxDir = inboxDir;
        }
      });
    } catch (_) {
    } finally {
      _pollingInbox = false;
    }
  }

  Future<void> _markInboxRead([String itemId = '']) async {
    final selfId = _resolveSelfNodeId();
    if (selfId.isEmpty) return;
    try {
      final data = await ref.read(apiClientProvider).markPortalInboxRead(selfId, itemId: itemId);
      if (!mounted) return;
      final rawItems = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final unreadCount = (data['unread_count'] as num?)?.toInt() ?? 0;
      final kind = unreadCount > 0 ? (data['latest_unread_kind']?.toString() ?? 'none') : 'none';
      final inboxDir = data['transfer_inbox_dir']?.toString().trim() ?? '';
      unawaited(DesktopWindowService.instance.setCapsuleAuraAlert(kind));
      setState(() {
        _inboxItems = rawItems;
        _inboxUnreadKind = kind;
        if (inboxDir.isNotEmpty) {
          _transferInboxDir = inboxDir;
        }
      });
    } catch (_) {}
  }

  Future<void> _sendTextToTarget(String text) async {
    final clean = text.trim();
    final target = _targetNode;
    if (clean.isEmpty || target == null || _sendingText) return;
    setState(() {
      _sendingText = true;
      _stage = _CapsuleStage.transferring;
      _statusLine = context.l10n.portalStatusSendingText;
    });
    _syncRingAnimation();
    try {
      await ref.read(apiClientProvider).sendPortalText(
            nodeId: target.id,
            text: clean,
            fromNode: Platform.localHostname,
          );
      final selfId = _resolveSelfNodeId();
      if (selfId.isNotEmpty) {
        unawaited(
          ref.read(apiClientProvider).appendPortalLog(selfId, {
            'direction': 'sent',
            'kind': 'text',
            'from_node': Platform.localHostname,
            'to_node': target.name,
            'title': clean.split('\n').first,
            'content': clean,
            'size': utf8.encode(clean).length,
            'status': 'ok',
          }).catchError((_) => <String, dynamic>{}),
        );
      }
      if (!mounted) return;
      _textInputCtrl.clear();
      setState(() {
        _sendingText = false;
        _showTextComposer = false;
        _expanded = false;
        _stage = _CapsuleStage.done;
        _progress = 1.0;
        _statusLine = context.l10n.portalStatusTextDelivered(target.name);
      });
      _syncRingAnimation();
      await _syncNativeCapsuleGeometry();
      _scheduleResetIdle();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sendingText = false;
        _stage = _CapsuleStage.error;
        _statusLine = context.l10n.portalStatusTextFailed;
      });
      _syncRingAnimation();
      _scheduleResetIdle();
    }
  }

  Future<void> _syncNativeCapsuleGeometry() async {
    if (!DesktopWindowService.isWindowsDesktop) return;
    if (_expanded) {
      final int targetH;
      if (_showTextComposer) {
        targetH = 224;
      } else if (_showInboxPanel) {
        targetH = 216;
      } else {
        final count = _nodes.length.clamp(1, 4);
        targetH = 112 + count * 34;
      }
      await DesktopWindowService.instance.resizeCapsule(
        width: _showTextComposer || _showInboxPanel ? 310 : 288,
        height: targetH,
        expanded: true,
        shape: 'panel',
      );
      return;
    }
    if (!_isAwake && !_isCollapsing) return;
    final (w, h, shape) = _restingCapsuleGeometry();
    await DesktopWindowService.instance.resizeCapsule(
      width: w,
      height: h,
      expanded: false,
      shape: shape,
    );
  }

  String _pickDefaultNode(List<HostNode> list) {
    if (list.isEmpty) return '';
    final preferred = widget.user.defaultNode;
    if (preferred.isNotEmpty && list.any((n) => n.id == preferred && n.isOnline)) {
      return preferred;
    }
    final firstOnline = list.where((n) => n.isOnline).firstOrNull;
    return firstOnline?.id ?? list.first.id;
  }

  HostNode? get _targetNode {
    if (_nodes.isEmpty) return null;
    return _nodes.where((n) => n.id == _selectedNodeId).firstOrNull ?? _nodes.first;
  }

  void _syncRingAnimation() {
    final shouldSpin = (_isAwake || _expanded) &&
        !_isCollapsing &&
        _stage == _CapsuleStage.transferring &&
        _allowAnimations;
    if (!shouldSpin) {
      if (_ringCtrl.isAnimating) {
        _ringCtrl.stop();
      }
      _ringCtrl.value = 0.0;
      return;
    }
    if (_ringCtrl.duration != _transferSpinCycle) {
      _ringCtrl.duration = _transferSpinCycle;
    }
    if (!_ringCtrl.isAnimating) {
      _ringCtrl.repeat();
    }
  }

  Future<void> _refreshNodes() async {
    try {
      final (nodes, _) = await ref.read(apiClientProvider).getNodes();
      if (!mounted) return;
      setState(() {
        _nodes = nodes;
        if (_selectedNodeId.isEmpty || !_nodes.any((n) => n.id == _selectedNodeId)) {
          _selectedNodeId = _pickDefaultNode(_nodes);
        }
      });
      _syncRingAnimation();
    } catch (_) {}
  }

  Future<void> _toggleExpand([bool? force]) async {
    final next = force ?? !_expanded;
    if (_expanded == next) return;
    _sleepTimer?.cancel();
    _collapseEndTimer?.cancel();
    setState(() {
      _expanded = next;
      if (next) {
        _isAwake = true;
        _isCollapsing = false;
      } else {
        _pendingPaths = const [];
      }
    });
    _syncRingAnimation();
    await _syncNativeCapsuleGeometry();
  }

  void _handleDrop(DesktopFileDropEvent evt) {
    if (!mounted || evt.paths.isEmpty) return;
    _wakeUp();
    final target = _targetNode;
    if (_expressDrop && target != null && target.isOnline && target.canWrite) {
      unawaited(_transferFilesToNode(target.id, target.name, evt.paths));
    } else {
      setState(() {
        _pendingPaths = evt.paths;
        _statusLine = context.l10n.portalStatusDropChooseTarget(evt.paths.length);
      });
      unawaited(_toggleExpand(true));
    }
  }

  String _formatTransferError(Object err) {
    if (err is ApiException) {
      if (err.statusCode == 413) {
        return context.l10n.portalErrFileTooLarge;
      }
      if (err.statusCode == 502 || err.statusCode == 504) {
        return context.l10n.portalErrNodeOffline(err.statusCode);
      }
      if (err.message.trim().isNotEmpty) {
        return '${err.statusCode}: ${err.message.trim()}';
      }
      return 'HTTP ${err.statusCode}';
    }
    final s = err.toString();
    if (s.toLowerCase().contains('timeout')) {
      return context.l10n.portalErrTimeout;
    }
    return s.length > 60 ? s.substring(0, 60) : s;
  }

  Future<void> _transferFilesToNode(
    String nodeId,
    String nodeName,
    List<String> paths,
  ) async {
    if (paths.isEmpty) return;
    if (_stage == _CapsuleStage.transferring) {
      _transferQueue.add((nodeId: nodeId, nodeName: nodeName, paths: List<String>.from(paths)));
      if (mounted) {
        final queuedFiles = _transferQueue.fold<int>(0, (sum, q) => sum + q.paths.length);
        setState(() => _statusLine = context.l10n.portalStatusQueued(queuedFiles));
      }
      return;
    }

    final api = ref.read(apiClientProvider);
    setState(() {
      _stage = _CapsuleStage.transferring;
      _progress = 0.02;
      _pendingPaths = const [];
      _statusLine = context.l10n.portalStatusSendingPct(2);
    });
    _syncRingAnimation();

    int totalBytesAll = 0;
    final files = <File>[];
    for (final p in paths) {
      final f = File(p);
      try {
        if (await f.exists()) {
          final stat = await f.stat();
          if (stat.type == FileSystemEntityType.file) {
            files.add(f);
            totalBytesAll += stat.size;
          }
        }
      } catch (_) {}
    }
    if (files.isEmpty) {
      if (!mounted) return;
      setState(() {
        _stage = _CapsuleStage.error;
        _statusLine = context.l10n.portalStatusLocalFilesOnly;
      });
      _syncRingAnimation();
      _drainOrResetTransfer();
      return;
    }

    try {
      await api.ensureFreshSessionIfNeeded(maxAge: const Duration(minutes: 20));
    } catch (_) {}

    final selfId = _resolveSelfNodeId();
    int sentBefore = 0;
    int okCount = 0;
    int failCount = 0;
    String lastErrorMsg = '';

    for (final file in files) {
      final segments = file.path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).toList();
      final name = segments.isNotEmpty ? segments.last : file.path;
      int len = 0;
      try {
        len = await file.length();
        if (mounted) {
          setState(() => _statusLine = context.l10n.portalStatusSendingFile(name));
        }
        Future<Map<String, dynamic>> sendToRoot(String rid) => api.uploadLocalFileToNodeRoot(
              nodeId: nodeId,
              rootId: rid,
              filename: name,
              dataStream: file.openRead(),
              contentLength: len,
              fromNode: Platform.localHostname,
              onSendProgress: (sent, _) {
                if (!mounted) return;
                final ratio = totalBytesAll > 0
                    ? ((sentBefore + sent) / totalBytesAll).clamp(0.02, 0.99)
                    : 0.5;
                final pct = (ratio * 100).round().clamp(1, 99);
                setState(() {
                  _progress = ratio;
                  _statusLine = context.l10n.portalStatusSendingPct(pct);
                });
              },
            );
        try {
          await sendToRoot('transfer_inbox');
        } on ApiException catch (e) {
          if (e.statusCode == 403 || e.statusCode == 404) {
            await sendToRoot('scratch');
          } else {
            rethrow;
          }
        }
        okCount += 1;
        if (selfId.isNotEmpty) {
          unawaited(
            api.appendPortalLog(selfId, {
              'direction': 'sent',
              'kind': 'file',
              'from_node': Platform.localHostname,
              'to_node': nodeName,
              'title': name,
              'file_path': name,
              'abs_path': file.path,
              'size': len,
              'status': 'ok',
            }).catchError((_) => <String, dynamic>{}),
          );
        }
      } catch (e) {
        failCount += 1;
        lastErrorMsg = _formatTransferError(e);
        if (selfId.isNotEmpty) {
          unawaited(
            api.appendPortalLog(selfId, {
              'direction': 'sent',
              'kind': 'file',
              'from_node': Platform.localHostname,
              'to_node': nodeName,
              'title': name,
              'file_path': name,
              'abs_path': file.path,
              'size': len,
              'status': 'error',
              'error': lastErrorMsg,
            }).catchError((_) => <String, dynamic>{}),
          );
        }
      } finally {
        sentBefore += len;
      }
    }

    if (!mounted) return;
    if (failCount == 0) {
      setState(() {
        _stage = _CapsuleStage.done;
        _progress = 1.0;
        _statusLine = okCount > 1 ? context.l10n.portalStatusDeliveredCount(okCount) : context.l10n.portalStatusDeliveredDir;
      });
    } else if (okCount > 0) {
      setState(() {
        _stage = _CapsuleStage.error;
        _progress = 1.0;
        _statusLine = context.l10n.portalStatusPartialFail(okCount, failCount);
      });
    } else {
      setState(() {
        _stage = _CapsuleStage.error;
        _statusLine = lastErrorMsg.isNotEmpty ? lastErrorMsg : context.l10n.portalStatusTransferFailed;
      });
    }
    _syncRingAnimation();
    if (_expanded && failCount == 0 && _transferQueue.isEmpty) {
      unawaited(_toggleExpand(false));
    }
    _drainOrResetTransfer();
  }

  void _drainOrResetTransfer() {
    _resetIdleTimer?.cancel();
    if (_transferQueue.isNotEmpty) {
      final next = _transferQueue.removeAt(0);
      setState(() => _stage = _CapsuleStage.idle);
      unawaited(_transferFilesToNode(next.nodeId, next.nodeName, next.paths));
      return;
    }
    _scheduleResetIdle();
  }

  void _scheduleResetIdle() {
    _resetIdleTimer?.cancel();
    _resetIdleTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted || _stage == _CapsuleStage.transferring) return;
      setState(() {
        _stage = _CapsuleStage.idle;
        _progress = 0.0;
        _statusLine = _expressDrop ? '' : context.l10n.portalStatusDropHint;
      });
      _syncRingAnimation();
      _scheduleAutoSleep();
    });
  }

  Future<void> _showContextMenu(Offset globalPos) async {
    final tokens = context.surfaces;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final errRed = AppColors.statusRed(isDark);
    final choice = await showMenu<String>(
      context: context,
      color: tokens.elevatedBg,
      position: RelativeRect.fromLTRB(
        globalPos.dx,
        globalPos.dy,
        globalPos.dx + 1,
        globalPos.dy + 1,
      ),
      items: [
        PopupMenuItem(
          value: 'full',
          child: Text(
            context.l10n.portalMenuExpandConsole,
            style: TextStyle(fontSize: 13, color: tokens.textPrimary),
          ),
        ),
        PopupMenuItem(
          value: 'open_dir',
          child: Text(
            context.l10n.portalMenuOpenInbox,
            style: TextStyle(fontSize: 13, color: tokens.textPrimary),
          ),
        ),
        PopupMenuItem(
          value: 'view_log',
          child: Text(
            context.l10n.portalMenuViewLogs,
            style: TextStyle(fontSize: 13, color: tokens.textPrimary),
          ),
        ),
        PopupMenuItem(
          value: 'express',
          child: Text(
            _expressDrop ? context.l10n.portalMenuExpressOn : context.l10n.portalMenuExpressOff,
            style: TextStyle(fontSize: 13, color: tokens.textPrimary),
          ),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem<String>(
          value: 'auto_copy_text',
          checked: _autoCopyIncomingText,
          child: Text(
            context.l10n.portalMenuAutoCopyText,
            style: TextStyle(fontSize: 13, color: tokens.textPrimary),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'exit',
          child: Text(
            context.l10n.portalMenuTrayOnly,
            style: TextStyle(fontSize: 13, color: errRed),
          ),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    if (choice == 'full') {
      (widget.onExpandFull ?? DesktopWindowService.instance.enterFullMode)();
    } else if (choice == 'open_dir') {
      unawaited(_openLocalTransferDir());
    } else if (choice == 'view_log') {
      setState(() {
        _showTextComposer = false;
        _showInboxPanel = true;
      });
      unawaited(_toggleExpand(true));
      unawaited(_pollLocalInbox());
    } else if (choice == 'express') {
      setState(() {
        _expressDrop = !_expressDrop;
        _statusLine = _expressDrop ? '' : context.l10n.portalStatusDropHint;
      });
    } else if (choice == 'auto_copy_text') {
      unawaited(_setAutoCopyPref(!_autoCopyIncomingText));
    } else if (choice == 'exit') {
      (widget.onCloseFrontend ?? DesktopWindowService.instance.closeAndExit)();
    }
  }

  void _openTextComposerPanel() {
    if (_expanded && _showTextComposer) {
      setState(() => _showTextComposer = false);
      unawaited(_toggleExpand(false));
      return;
    }
    setState(() {
      _showTextComposer = true;
      _showInboxPanel = false;
    });
    unawaited(_toggleExpand(true));
  }

  void _openDefaultOrInboxPanel() {
    if (_expanded && !_showTextComposer) {
      setState(() => _showInboxPanel = false);
      unawaited(_toggleExpand(false));
      return;
    }
    final hasUnread = _inboxUnreadKind != 'none' && _inboxItems.isNotEmpty;
    setState(() {
      _showTextComposer = false;
      _showInboxPanel = hasUnread;
    });
    unawaited(_toggleExpand(true));
  }

  Widget _buildTextComposerBody() {
    final tokens = context.surfaces;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final ctaBg = tokens.useMonochromePrimaryCta ? tokens.editorialCtaBg : primary;
    final ctaFg = tokens.useMonochromePrimaryCta
        ? tokens.editorialCtaFg
        : AppColors.accentForeground(isDark, primary);
    final target = _targetNode;
    final onlineNodes = _nodes.where((n) => n.isOnline).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 26,
            child: Row(
              children: [
                Expanded(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: onlineNodes.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final n = onlineNodes[idx];
                      final selected = n.id == _selectedNodeId;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedNodeId = n.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: selected
                                ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                                : tokens.hoverBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selected
                                  ? primary.withValues(alpha: 0.65)
                                  : tokens.hairline,
                              width: 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            n.name,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                              color: selected ? tokens.textPrimary : tokens.textSecondary,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: () {
                    setState(() => _showTextComposer = false);
                    unawaited(_syncNativeCapsuleGeometry());
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.list_rounded, size: 15, color: tokens.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: TextField(
              key: const ValueKey('capsule_text_input'),
              controller: _textInputCtrl,
              maxLines: 3,
              minLines: 2,
              style: TextStyle(fontSize: 12, color: tokens.textPrimary, height: 1.35),
              decoration: InputDecoration(
                hintText: context.l10n.portalTextInputHint(target?.name ?? context.l10n.portalTargetFallback),
                hintStyle: TextStyle(fontSize: 11.5, color: tokens.textTertiary),
                isDense: true,
                filled: true,
                fillColor: tokens.canvasBg,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: tokens.hairline, width: 1),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: tokens.hairline, width: 1),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: primary.withValues(alpha: 0.7), width: 1),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton.icon(
                key: const ValueKey('capsule_send_clipboard_btn'),
                onPressed: _sendingText
                    ? null
                    : () async {
                        final clip = await Clipboard.getData(Clipboard.kTextPlain);
                        final text = clip?.text?.trim() ?? '';
                        if (text.isEmpty) {
                          if (mounted) {
                            setState(() => _statusLine = context.l10n.portalClipboardEmpty);
                          }
                          return;
                        }
                        await _sendTextToTarget(text);
                      },
                style: OutlinedButton.styleFrom(
                  foregroundColor: tokens.textPrimary,
                  side: BorderSide(color: tokens.hairline, width: 1),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.content_paste_go_rounded, size: 13),
                label: Text(context.l10n.portalSendClipboardBtn, style: const TextStyle(fontSize: 11.5)),
              ),
              const Spacer(),
              FilledButton(
                key: const ValueKey('capsule_confirm_send_text_btn'),
                onPressed: _sendingText ? null : () => _sendTextToTarget(_textInputCtrl.text),
                style: FilledButton.styleFrom(
                  backgroundColor: ctaBg,
                  foregroundColor: ctaFg,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _sendingText ? context.l10n.chatOutboxSending : context.l10n.wsArtifactsSend,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openLocalTransferDir() async {
    final dir = _transferInboxDir.trim().isNotEmpty
        ? _transferInboxDir.trim()
        : DesktopWindowService.instance.defaultTransferInboxDir();
    if (dir.isNotEmpty) {
      await DesktopWindowService.instance.openFolderInExplorer(dir);
    }
  }

  String _formatShortTime(dynamic rawTs) {
    final sec = (rawTs as num?)?.toDouble() ?? 0.0;
    if (sec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch((sec * 1000).round());
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Widget _buildInboxPanelBody() {
    final tokens = context.surfaces;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final okGreen = AppColors.statusGreen(isDark);
    final amber = AppColors.statusAmber(isDark);
    final errRed = AppColors.statusRed(isDark);
    final hasUnread = _inboxItems.any((it) => it['direction'] != 'sent' && it['read'] != true);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                context.l10n.portalLogsTitle,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tokens.textPrimary),
              ),
              const Spacer(),
              InkWell(
                key: const ValueKey('capsule_inbox_open_dir_btn'),
                onTap: () => unawaited(_openLocalTransferDir()),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.folder_open_rounded, size: 13, color: primary),
                      const SizedBox(width: 4),
                      Text(context.l10n.portalOpenDirShort, style: TextStyle(fontSize: 11, color: primary)),
                    ],
                  ),
                ),
              ),
              if (hasUnread) ...[
                const SizedBox(width: 4),
                TextButton(
                  onPressed: () => unawaited(_markInboxRead()),
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.textSecondary,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(context.l10n.portalMarkAllRead, style: const TextStyle(fontSize: 11)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: _inboxItems.isEmpty
                ? Center(
                    child: Text(
                      context.l10n.portalNoLogs,
                      style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                    ),
                  )
                : ListView.separated(
                    itemCount: _inboxItems.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (_, idx) {
                      final item = _inboxItems[idx];
                      final itemId = item['id']?.toString() ?? '';
                      final isSent = item['direction'] == 'sent';
                      final isFile = item['kind'] == 'file';
                      final isErr = item['status'] == 'error';
                      final errMsg = item['error']?.toString().trim() ?? '';
                      final unread = !isSent && item['read'] != true;
                      final peer = isSent
                          ? (item['to_node']?.toString().trim() ?? '')
                          : (item['from_node']?.toString().trim() ?? '');
                      final title = item['title']?.toString().trim() ?? '';
                      final content = item['content']?.toString() ?? '';
                      final filePath = item['file_path']?.toString() ?? '';
                      final absPath = item['abs_path']?.toString() ?? '';
                      final preview = isFile ? (title.isNotEmpty ? title : filePath) : content;
                      final badgeColor = isErr ? errRed : (isFile ? okGreen : amber);
                      final timeStr = _formatShortTime(item['created_at']);

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: isErr
                              ? errRed.withValues(alpha: 0.08)
                              : (unread ? badgeColor.withValues(alpha: 0.08) : tokens.canvasBg),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isErr
                                ? errRed.withValues(alpha: 0.45)
                                : (unread ? badgeColor.withValues(alpha: 0.45) : tokens.hairline),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isErr
                                  ? Icons.error_outline_rounded
                                  : (isSent ? Icons.north_east_rounded : Icons.south_west_rounded),
                              size: 13,
                              color: isErr ? errRed : (isSent ? primary : badgeColor),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        isErr ? context.l10n.portalLogFailBadge : (isFile ? 'FILE' : 'TEXT'),
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: badgeColor,
                                        ),
                                      ),
                                      if (peer.isNotEmpty) ...[
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            isSent ? '→ $peer' : '← $peer',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 10.5, color: tokens.textSecondary),
                                          ),
                                        ),
                                      ],
                                      if (timeStr.isNotEmpty) ...[
                                        const SizedBox(width: 5),
                                        Text(
                                          timeStr,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: tokens.textTertiary,
                                            fontFeatures: const [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isErr && errMsg.isNotEmpty ? '$preview · $errMsg' : preview,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontFamily: 'monospace',
                                      color: isErr ? errRed : tokens.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () {
                                if (isFile) {
                                  if (absPath.isNotEmpty) {
                                    unawaited(DesktopWindowService.instance.revealInExplorer(absPath));
                                  } else {
                                    unawaited(_openLocalTransferDir());
                                  }
                                } else {
                                  unawaited(Clipboard.setData(ClipboardData(text: content)));
                                  setState(() => _statusLine = context.l10n.portalCopiedText);
                                }
                                if (unread) {
                                  unawaited(_markInboxRead(itemId));
                                }
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: tokens.hoverBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isFile ? context.l10n.portalLocateBtn : context.l10n.commonCopy,
                                  style: TextStyle(fontSize: 10.5, color: tokens.textPrimary),
                                ),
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
    );
  }

  Widget _buildGlowStrip({
    required bool isVerticalEdge,
    required bool reduceMotion,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final okGreen = AppColors.statusGreen(isDark);
    final amber = AppColors.statusAmber(isDark);
    return GestureDetector(
      key: const ValueKey('capsule_glow_strip'),
      behavior: HitTestBehavior.opaque,
      onTap: _wakeUp,
      onPanStart: (_) => DesktopWindowService.instance.startWindowDrag(),
      child: Center(
        child: AnimatedBuilder(
          animation: _breathCtrl,
          builder: (_, __) {
            final breath = reduceMotion
                ? 0.42
                : (0.26 + 0.30 * Curves.easeInOut.transform(_breathCtrl.value));
            final opacity = _isMagnetic ? 0.92 : breath;
            final stripColor = switch (_inboxUnreadKind) {
              'file' => okGreen,
              'text' => amber,
              _ => primary,
            };
            return Container(
              width: isVerticalEdge ? 3.0 : double.infinity,
              height: isVerticalEdge ? double.infinity : 3.0,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  begin: isVerticalEdge ? Alignment.topCenter : Alignment.centerLeft,
                  end: isVerticalEdge ? Alignment.bottomCenter : Alignment.centerRight,
                  colors: [
                    stripColor.withValues(alpha: 0.0),
                    stripColor.withValues(alpha: opacity * 0.65),
                    Color.lerp(stripColor, Colors.white, 0.25)!.withValues(alpha: opacity),
                    stripColor.withValues(alpha: opacity * 0.65),
                    stripColor.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.28, 0.5, 0.72, 1.0],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRingWithStatus({
    required Widget ringWidget,
    required bool isOnline,
    required bool showOnlineDot,
  }) {
    final tokens = context.surfaces;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final okGreen = AppColors.statusGreen(isDark);
    return SizedBox(
      width: 28,
      height: 28,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: ringWidget),
          if (showOnlineDot)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isOnline ? okGreen : tokens.textTertiary,
                  border: Border.all(color: tokens.canvasBg, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRoundActionButton({
    required Key key,
    required IconData icon,
    required VoidCallback onPressed,
    double iconSize = 14,
  }) {
    final tokens = context.surfaces;
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        key: key,
        customBorder: const CircleBorder(),
        hoverColor: tokens.hoverBg,
        splashColor: tokens.activeBg,
        highlightColor: tokens.activeBg,
        onTap: onPressed,
        child: SizedBox(
          width: 26,
          height: 26,
          child: Icon(icon, size: iconSize, color: tokens.textSecondary),
        ),
      ),
    );
  }

  Widget _buildAnimatedContent({required Widget child}) {
    return AnimatedOpacity(
      opacity: _isCollapsing ? 0.0 : 1.0,
      duration: Duration(milliseconds: _isCollapsing ? 140 : 190),
      curve: Curves.easeOutCubic,
      child: AnimatedScale(
        scale: _isCollapsing ? 0.92 : 1.0,
        duration: Duration(milliseconds: _isCollapsing ? 180 : 240),
        curve: Curves.easeOutCubic,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.surfaces;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final okGreen = AppColors.statusGreen(isDark);
    final amber = AppColors.statusAmber(isDark);
    final errRed = AppColors.statusRed(isDark);
    final tetraPalette = TetraBrandMark.resolvePalette(context, isDarkOverride: isDark);
    final target = _targetNode;
    final targetTitle = target?.name ?? (_nodes.isEmpty ? context.l10n.hubConnecting : context.l10n.portalUnselectedNode);
    final isTargetOnline = target?.isOnline ?? false;
    final reduceMotion = !_allowAnimations;
    final isTransferring = _stage == _CapsuleStage.transferring;

    final Color ringColor = switch (_stage) {
      _CapsuleStage.done => okGreen,
      _CapsuleStage.error => errRed,
      _CapsuleStage.transferring => primary,
      _CapsuleStage.idle => switch (_inboxUnreadKind) {
          'file' => okGreen,
          'text' => amber,
          _ => tokens.textPrimary.withValues(alpha: 0.14),
        },
    };

    final Color activeBorderColor = switch (_stage) {
      _CapsuleStage.transferring => primary.withValues(alpha: 0.65),
      _CapsuleStage.done => okGreen.withValues(alpha: 0.65),
      _CapsuleStage.error => errRed.withValues(alpha: 0.65),
      _CapsuleStage.idle => tokens.hairlineStrong,
    };

    final dockEdge = DesktopWindowService.instance.capsuleDockNotifier.value;
    final isVerticalEdge =
        dockEdge == CapsuleDockEdge.left || dockEdge == CapsuleDockEdge.right;

    if (!_isAwake && !_expanded) {
      return Material(
        color: Colors.transparent,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapUp: (d) => _showContextMenu(d.globalPosition),
          child: _buildGlowStrip(
            isVerticalEdge: isVerticalEdge,
            reduceMotion: reduceMotion,
          ),
        ),
      );
    }

    final ringWidget = AnimatedBuilder(
      animation: _ringCtrl,
      builder: (_, __) => SizedBox(
        width: 28,
        height: 28,
        child: CustomPaint(
          painter: _PortalRingPainter(
            yaw: (isTransferring && !reduceMotion)
                ? evalPortalTetraSpinYaw(_ringCtrl.value)
                : 0.0,
            progress: _progress,
            trackColor: tokens.textPrimary.withValues(alpha: 0.14),
            accentColor: ringColor,
            faceLight: tetraPalette.light,
            faceDark: tetraPalette.dark,
            edgeColor: tetraPalette.edge,
            isDone: _stage == _CapsuleStage.done,
          ),
        ),
      ),
    );
    final ringWithStatus = _buildRingWithStatus(
      ringWidget: ringWidget,
      isOnline: isTargetOnline,
      showOnlineDot: _stage == _CapsuleStage.idle,
    );

    // 右/左侧贴边竖向药丸（46×144 R23，无多余侧边文字）
    if (!_expanded && isVerticalEdge) {
      return Material(
        color: tokens.canvasBg,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapUp: (d) => _showContextMenu(d.globalPosition),
          child: SizedBox(
            width: 46,
            height: 144,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.canvasBg,
                borderRadius: BorderRadius.circular(23),
                border: Border.all(color: activeBorderColor, width: 1),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: _buildAnimatedContent(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _inboxUnreadKind != 'none' ? _openDefaultOrInboxPanel : null,
                        onPanStart: (_) => DesktopWindowService.instance.startWindowDrag(),
                        onDoubleTap: () =>
                            (widget.onExpandFull ?? DesktopWindowService.instance.enterFullMode)(),
                        child: ringWithStatus,
                      ),
                      Container(
                        width: 18,
                        height: 1,
                        color: tokens.hairline,
                      ),
                      _buildRoundActionButton(
                        key: const ValueKey('capsule_send_text_btn'),
                        icon: Icons.edit_note_rounded,
                        iconSize: 15,
                        onPressed: _openTextComposerPanel,
                      ),
                      _buildRoundActionButton(
                        key: const ValueKey('capsule_toggle_nodes_btn'),
                        icon: Icons.sync_rounded,
                        onPressed: _openDefaultOrInboxPanel,
                      ),
                      _buildRoundActionButton(
                        key: const ValueKey('capsule_expand_full_btn'),
                        icon: Icons.open_in_full_rounded,
                        iconSize: 13,
                        onPressed: () =>
                            (widget.onExpandFull ?? DesktopWindowService.instance.enterFullMode)(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // 顶/底贴边横向药丸（196×44 R22）与展开节点列表面板态
    final showSubStatus = _statusLine.isNotEmpty;
    final pillRadius = _expanded ? 24.0 : 999.0;
    return Material(
      color: tokens.canvasBg,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (d) => _showContextMenu(d.globalPosition),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.canvasBg,
            borderRadius: BorderRadius.circular(pillRadius),
            border: Border.all(color: activeBorderColor, width: 1),
          ),
          child: _buildAnimatedContent(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: _expanded ? 52 : 42,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _inboxUnreadKind != 'none' ? _openDefaultOrInboxPanel : null,
                            onPanStart: (_) => DesktopWindowService.instance.startWindowDrag(),
                            onDoubleTap: () =>
                                (widget.onExpandFull ?? DesktopWindowService.instance.enterFullMode)(),
                            child: Row(
                              children: [
                                ringWithStatus,
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        targetTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: tokens.textPrimary,
                                          height: 1.2,
                                        ),
                                      ),
                                      if (showSubStatus) ...[
                                        const SizedBox(height: 1),
                                        Text(
                                          _statusLine,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontFeatures: const [FontFeature.tabularFigures()],
                                            color: _stage == _CapsuleStage.error
                                                ? errRed
                                                : (_stage == _CapsuleStage.done
                                                    ? okGreen
                                                    : tokens.textSecondary),
                                            height: 1.15,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        _buildRoundActionButton(
                          key: const ValueKey('capsule_send_text_btn'),
                          icon: Icons.edit_note_rounded,
                          iconSize: 15,
                          onPressed: _openTextComposerPanel,
                        ),
                        const SizedBox(width: 4),
                        _buildRoundActionButton(
                          key: const ValueKey('capsule_toggle_nodes_btn'),
                          icon: _expanded ? Icons.keyboard_arrow_up_rounded : Icons.sync_rounded,
                          onPressed: _openDefaultOrInboxPanel,
                        ),
                        const SizedBox(width: 4),
                        _buildRoundActionButton(
                          key: const ValueKey('capsule_expand_full_btn'),
                          icon: Icons.open_in_full_rounded,
                          iconSize: 13,
                          onPressed: () =>
                              (widget.onExpandFull ?? DesktopWindowService.instance.enterFullMode)(),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_expanded)
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: tokens.cardBg,
                        border: Border(top: BorderSide(color: tokens.hairline, width: 1)),
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(23)),
                      ),
                      child: _showTextComposer
                          ? _buildTextComposerBody()
                          : (_showInboxPanel
                              ? _buildInboxPanelBody()
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: _nodes.isEmpty
                                          ? Center(
                                              child: Text(
                                                context.l10n.sidebarNoNodesAvailable,
                                                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                                              ),
                                            )
                                          : ListView.builder(
                                              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                                              itemCount: _nodes.length,
                                              itemBuilder: (_, idx) {
                                                final node = _nodes[idx];
                                                final selected = node.id == _selectedNodeId;
                                                return InkWell(
                                                  borderRadius: BorderRadius.circular(8),
                                                  onTap: !node.isOnline
                                                      ? null
                                                      : () {
                                                          setState(() => _selectedNodeId = node.id);
                                                          if (_pendingPaths.isNotEmpty) {
                                                            final paths = List<String>.from(_pendingPaths);
                                                            unawaited(_transferFilesToNode(node.id, node.name, paths));
                                                          } else {
                                                            unawaited(_toggleExpand(false));
                                                          }
                                                        },
                                                  child: Container(
                                                    height: 32,
                                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                                    decoration: BoxDecoration(
                                                      color: selected
                                                          ? tokens.activeBg
                                                          : Colors.transparent,
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        Container(
                                                          width: 7,
                                                          height: 7,
                                                          decoration: BoxDecoration(
                                                            shape: BoxShape.circle,
                                                            color: node.isOnline
                                                                ? okGreen
                                                                : tokens.textTertiary.withValues(alpha: 0.45),
                                                          ),
                                                        ),
                                                        const SizedBox(width: 8),
                                                        Expanded(
                                                          child: Text(
                                                            node.name,
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: TextStyle(
                                                              fontSize: 12.5,
                                                              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                                                              color: node.isOnline
                                                                  ? tokens.textPrimary
                                                                  : tokens.textTertiary,
                                                            ),
                                                          ),
                                                        ),
                                                        if (!node.isOnline)
                                                          Text(
                                                            context.l10n.hubStatusOffline,
                                                            style: TextStyle(fontSize: 12, color: tokens.textTertiary),
                                                          )
                                                        else if (_pendingPaths.isNotEmpty)
                                                          Text(
                                                            context.l10n.portalSendHere,
                                                            style: TextStyle(fontSize: 12, color: primary),
                                                          )
                                                        else if (selected)
                                                          Icon(Icons.check_rounded, size: 14, color: primary),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                    ),
                                    Container(
                                      height: 30,
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                      decoration: BoxDecoration(
                                        border: Border(top: BorderSide(color: tokens.hairline, width: 0.8)),
                                      ),
                                      child: Row(
                                        children: [
                                          InkWell(
                                            key: const ValueKey('capsule_open_transfer_dir_btn'),
                                            onTap: () => unawaited(_openLocalTransferDir()),
                                            borderRadius: BorderRadius.circular(6),
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.folder_open_rounded, size: 13, color: primary),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    context.l10n.portalOpenInboxBtn,
                                                    style: TextStyle(fontSize: 11, color: primary),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const Spacer(),
                                          InkWell(
                                            key: const ValueKey('capsule_view_transfer_log_btn'),
                                            onTap: () {
                                              setState(() {
                                                _showTextComposer = false;
                                                _showInboxPanel = true;
                                              });
                                              unawaited(_syncNativeCapsuleGeometry());
                                              unawaited(_pollLocalInbox());
                                            },
                                            borderRadius: BorderRadius.circular(6),
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.history_rounded, size: 13, color: tokens.textSecondary),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    context.l10n.portalLogsTitle,
                                                    style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                )),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PortalRingPainter extends CustomPainter {
  final double yaw;
  final double progress;
  final Color trackColor;
  final Color accentColor;
  final Color faceLight;
  final Color faceDark;
  final Color edgeColor;
  final bool isDone;

  const _PortalRingPainter({
    required this.yaw,
    required this.progress,
    required this.trackColor,
    required this.accentColor,
    required this.faceLight,
    required this.faceDark,
    required this.edgeColor,
    required this.isDone,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width * 0.43;
    final strokeW = math.max(1.8, size.width * 0.072);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..isAntiAlias = true;
    canvas.drawCircle(center, outerR, trackPaint);

    final arcPct = isDone ? 1.0 : progress.clamp(0.0, 1.0);
    if (arcPct > 0.005 || accentColor != trackColor) {
      final sweep = arcPct > 0.005 ? 2.0 * math.pi * arcPct : 2.0 * math.pi;
      final progPaint = Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = strokeW
        ..isAntiAlias = true;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerR),
        -math.pi / 2,
        sweep,
        false,
        progPaint,
      );
    }

    if (isDone) {
      final checkPaint = Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = math.max(1.9, size.width * 0.078)
        ..isAntiAlias = true;
      final r = outerR * 0.72;
      final path = Path()
        ..moveTo(center.dx - r * 0.42, center.dy + r * 0.02)
        ..lineTo(center.dx - r * 0.10, center.dy + r * 0.34)
        ..lineTo(center.dx + r * 0.46, center.dy - r * 0.30);
      canvas.drawPath(path, checkPaint);
    } else {
      paintTetraFacetedMark(
        canvas,
        center,
        outerR * 0.62,
        yaw: yaw,
        faceLight: faceLight,
        faceDark: faceDark,
        edgeColor: edgeColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PortalRingPainter old) =>
      old.yaw != yaw ||
      old.progress != progress ||
      old.trackColor != trackColor ||
      old.accentColor != accentColor ||
      old.faceLight != faceLight ||
      old.faceDark != faceDark ||
      old.edgeColor != edgeColor ||
      old.isDone != isDone;
}
