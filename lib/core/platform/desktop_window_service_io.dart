import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desktop_window_service.dart';

class DesktopWindowService {
  DesktopWindowService._();
  static final DesktopWindowService instance = DesktopWindowService._();

  static const MethodChannel _channel = MethodChannel('tetrasync/desktop_window');
  static const String _prefCloseAction = 'desktop_close_action_v1';
  static const String _prefBounds = 'desktop_full_bounds_v1';
  static const String _prefAlwaysOnTop = 'desktop_always_on_top_v1';
  static const String _prefCapsulePos = 'desktop_capsule_pos_v1';
  static const String _runRegKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const String _runRegValue = 'TetraSyncAgent';

  String? _cachedLocalNodeId;
  bool _localNodeIdLoaded = false;

  /// Returns the local Windows Agent node_id from `%APPDATA%/TetraSync/agent_config.json`, if present.
  String? get localAgentNodeId {
    if (!isWindowsDesktop) return null;
    if (_localNodeIdLoaded) return _cachedLocalNodeId;
    _localNodeIdLoaded = true;
    try {
      final appdata = Platform.environment['APPDATA'] ?? '';
      final cfgPath = appdata.isNotEmpty
          ? '$appdata${Platform.pathSeparator}TetraSync${Platform.pathSeparator}agent_config.json'
          : '${Platform.environment['USERPROFILE'] ?? '.'}\\AppData\\Roaming\\TetraSync\\agent_config.json';
      final file = File(cfgPath);
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map) {
        final raw = decoded['node_id']?.toString().trim() ?? '';
        if (raw.isNotEmpty) _cachedLocalNodeId = raw;
      }
    } catch (_) {}
    return _cachedLocalNodeId;
  }

  @visibleForTesting
  static bool? debugOverrideIsWindowsDesktop;

  static bool get isWindowsDesktop =>
      debugOverrideIsWindowsDesktop ?? (!kIsWeb && Platform.isWindows);

  final ValueNotifier<DesktopWindowMode> modeNotifier =
      ValueNotifier<DesktopWindowMode>(DesktopWindowMode.full);
  final ValueNotifier<CapsuleDockEdge> capsuleDockNotifier =
      ValueNotifier<CapsuleDockEdge>(CapsuleDockEdge.right);
  final ValueNotifier<bool> maximizedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> alwaysOnTopNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<DesktopCloseAction> closeActionNotifier =
      ValueNotifier<DesktopCloseAction>(DesktopCloseAction.ask);

  final StreamController<DesktopFileDropEvent> _dropCtrl =
      StreamController<DesktopFileDropEvent>.broadcast();
  final StreamController<DesktopCapsuleProximityEvent> _proximityCtrl =
      StreamController<DesktopCapsuleProximityEvent>.broadcast();
  final StreamController<void> _closeCtrl = StreamController<void>.broadcast();

  Stream<DesktopFileDropEvent> get fileDrops => _dropCtrl.stream;
  Stream<DesktopCapsuleProximityEvent> get capsuleProximity => _proximityCtrl.stream;
  Stream<void> get closeRequests => _closeCtrl.stream;

  bool _initialized = false;

  Future<void> initialize() async {
    if (!isWindowsDesktop || _initialized) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onFilesDropped':
          final raw = call.arguments;
          if (raw is Map) {
            final paths = (raw['paths'] as List? ?? const [])
                .map((e) => e.toString())
                .where((s) => s.isNotEmpty)
                .toList();
            if (paths.isNotEmpty) {
              _dropCtrl.add(
                DesktopFileDropEvent(
                  paths: paths,
                  x: (raw['x'] as num?)?.toInt() ?? 0,
                  y: (raw['y'] as num?)?.toInt() ?? 0,
                ),
              );
            }
          }
          break;
        case 'onCloseRequested':
          _closeCtrl.add(null);
          break;
        case 'onExternalCommand':
          final raw = call.arguments;
          final mode = (raw is Map ? raw['mode']?.toString() : null) ?? 'full';
          if (mode == 'capsule') {
            await enterCapsuleMode();
          } else {
            await enterFullMode();
          }
          break;
        case 'onCapsuleDockChanged':
          final raw = call.arguments;
          final edgeStr = (raw is Map ? raw['edge']?.toString() : null) ?? 'right';
          capsuleDockNotifier.value = switch (edgeStr) {
            'left' => CapsuleDockEdge.left,
            'right' => CapsuleDockEdge.right,
            'top' => CapsuleDockEdge.top,
            'bottom' => CapsuleDockEdge.bottom,
            _ => CapsuleDockEdge.right,
          };
          break;
        case 'onCapsuleProximityChanged':
          final raw = call.arguments;
          if (raw is Map) {
            _proximityCtrl.add(
              DesktopCapsuleProximityEvent(
                hovered: raw['hovered'] == true,
                magnetic: raw['magnetic'] == true,
                dragging: raw['dragging'] == true,
              ),
            );
          }
          break;
      }
      return null;
    });

    final prefs = await SharedPreferences.getInstance();
    final savedAction = prefs.getString(_prefCloseAction) ?? 'ask';
    closeActionNotifier.value = switch (savedAction) {
      'capsule' => DesktopCloseAction.capsule,
      'trayExit' => DesktopCloseAction.trayExit,
      _ => DesktopCloseAction.ask,
    };

    try {
      final st = await _channel.invokeMapMethod<String, dynamic>('getWindowState');
      final asCapsule = st?['launchedAsCapsule'] == true || st?['mode'] == 'capsule';
      modeNotifier.value = asCapsule ? DesktopWindowMode.capsule : DesktopWindowMode.full;

      if (!asCapsule) {
        final rawBounds = prefs.getString(_prefBounds);
        if (rawBounds != null && rawBounds.isNotEmpty) {
          final b = jsonDecode(rawBounds);
          if (b is Map) {
            await _channel.invokeMethod<bool>('setBounds', {
              'x': (b['x'] as num?)?.toInt() ?? 40,
              'y': (b['y'] as num?)?.toInt() ?? 40,
              'width': (b['width'] as num?)?.toInt() ?? 1360,
              'height': (b['height'] as num?)?.toInt() ?? 860,
            });
          }
        }
        final top = prefs.getBool(_prefAlwaysOnTop) ?? false;
        alwaysOnTopNotifier.value = top;
        if (top) {
          await _channel.invokeMethod<bool>('setAlwaysOnTop', {'enabled': true});
        }
      }
      await _channel.invokeMethod<bool>('setInterceptClose', {'enabled': true});
      final isMax = await _channel.invokeMethod<bool>('isWindowMaximized');
      maximizedNotifier.value = isMax == true;
    } catch (_) {}

    unawaited(_ensureLocalAgentRunningIfConfigured());
  }

  Future<void> _ensureLocalAgentRunningIfConfigured() async {
    try {
      final info = await detectHostInfo();
      if (info == null || !info.hasConfig) return;
      int port = 8765;
      try {
        final raw = jsonDecode(await File(info.configPath).readAsString());
        if (raw is Map && raw['port'] != null) {
          port = (raw['port'] as num).toInt();
        }
      } catch (_) {}
      final health = await probeLocalAgentHealth(host: info.advertiseIp, port: port);
      if (health == null) {
        await launchTrayAgentDaemon();
      }
    } catch (_) {}
  }

  Future<void> setCloseAction(DesktopCloseAction action) async {
    closeActionNotifier.value = action;
    if (!isWindowsDesktop) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCloseAction, action.name);
  }

  Future<void> _saveCurrentFullBounds() async {
    if (!isWindowsDesktop || modeNotifier.value != DesktopWindowMode.full) return;
    try {
      final st = await _channel.invokeMapMethod<String, dynamic>('getWindowState');
      if (st == null) return;
      final w = (st['width'] as num?)?.toInt() ?? 0;
      final h = (st['height'] as num?)?.toInt() ?? 0;
      if (w >= 640 && h >= 480) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _prefBounds,
          jsonEncode({
            'x': (st['x'] as num?)?.toInt() ?? 40,
            'y': (st['y'] as num?)?.toInt() ?? 40,
            'width': w,
            'height': h,
          }),
        );
      }
    } catch (_) {}
  }

  Future<void> enterCapsuleMode({String? defaultNodeId}) async {
    if (!isWindowsDesktop) return;
    await _saveCurrentFullBounds();
    try {
      final prefs = await SharedPreferences.getInstance();
      final posRaw = prefs.getString(_prefCapsulePos);
      var edge = CapsuleDockEdge.right;
      int? savedX;
      int? savedY;
      if (posRaw != null && posRaw.isNotEmpty) {
        final pos = jsonDecode(posRaw);
        if (pos is Map) {
          if (pos['x'] != null && pos['y'] != null) {
            savedX = (pos['x'] as num).toInt();
            savedY = (pos['y'] as num).toInt();
          }
          edge = switch (pos['edge']?.toString()) {
            'left' => CapsuleDockEdge.left,
            'right' => CapsuleDockEdge.right,
            'top' => CapsuleDockEdge.top,
            'bottom' => CapsuleDockEdge.bottom,
            'floating' => CapsuleDockEdge.floating,
            _ => CapsuleDockEdge.right,
          };
        }
      }
      capsuleDockNotifier.value = edge;
      final isVertical = edge == CapsuleDockEdge.left || edge == CapsuleDockEdge.right;
      final args = <String, dynamic>{
        'mode': 'capsule',
        'width': isVertical ? 46 : 224,
        'height': isVertical ? 144 : 44,
      };
      if (savedX != null && savedY != null) {
        args['x'] = savedX;
        args['y'] = savedY;
      }
      modeNotifier.value = DesktopWindowMode.capsule;
      await _channel.invokeMapMethod<String, dynamic>('setWindowMode', args);
    } catch (_) {}
  }

  Future<void> enterFullMode() async {
    if (!isWindowsDesktop) return;
    try {
      if (modeNotifier.value == DesktopWindowMode.capsule) {
        final st = await _channel.invokeMapMethod<String, dynamic>('getWindowState');
        if (st != null && st['x'] != null && st['y'] != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _prefCapsulePos,
            jsonEncode({
              'x': st['x'],
              'y': st['y'],
              'edge': capsuleDockNotifier.value.name,
            }),
          );
        }
      }
      modeNotifier.value = DesktopWindowMode.full;
      await _channel.invokeMapMethod<String, dynamic>('setWindowMode', {
        'mode': 'full',
        'width': 1360,
        'height': 860,
      });
      final isMax = await _channel.invokeMethod<bool>('isWindowMaximized');
      maximizedNotifier.value = isMax == true;
    } catch (_) {}
  }

  Future<void> setCapsuleAwake({
    required bool awake,
    required int width,
    required int height,
    String shape = 'horizontal_pill',
  }) async {
    if (!isWindowsDesktop || modeNotifier.value != DesktopWindowMode.capsule) return;
    try {
      await _channel.invokeMethod<bool>('setCapsuleAwake', {
        'awake': awake,
        'width': width,
        'height': height,
        'shape': shape,
      });
    } catch (_) {}
  }

  Future<void> setCapsuleAuraAlert(String kind) async {
    if (!isWindowsDesktop || modeNotifier.value != DesktopWindowMode.capsule) return;
    try {
      await _channel.invokeMethod<bool>('setCapsuleAuraAlert', {
        'kind': kind,
      });
    } catch (_) {}
  }

  Future<void> resizeCapsule({
    required int width,
    required int height,
    bool expanded = false,
    String? shape,
  }) async {
    if (!isWindowsDesktop || modeNotifier.value != DesktopWindowMode.capsule) return;
    try {
      await _channel.invokeMethod<bool>('resizeCapsule', {
        'width': width,
        'height': height,
        'expanded': expanded,
        if (shape != null) 'shape': shape,
      });
    } catch (_) {}
  }

  Future<void> minimizeWindow() async {
    if (!isWindowsDesktop) return;
    try {
      await _channel.invokeMethod<bool>('minimizeWindow');
    } catch (_) {}
  }

  Future<void> toggleMaximizeWindow() async {
    if (!isWindowsDesktop) return;
    try {
      final isMax = await _channel.invokeMethod<bool>('toggleMaximizeWindow');
      maximizedNotifier.value = isMax == true;
    } catch (_) {}
  }

  Future<void> closeWindow() async {
    if (!isWindowsDesktop) return;
    try {
      await _channel.invokeMethod<bool>('closeWindow');
    } catch (_) {}
  }

  Future<void> startWindowDrag() async {
    if (!isWindowsDesktop) return;
    try {
      await _channel.invokeMethod<bool>('startWindowDrag');
    } catch (_) {}
  }

  Future<void> setAlwaysOnTop(bool enabled) async {
    alwaysOnTopNotifier.value = enabled;
    if (!isWindowsDesktop) return;
    try {
      await _channel.invokeMethod<bool>('setAlwaysOnTop', {'enabled': enabled});
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefAlwaysOnTop, enabled);
    } catch (_) {}
  }

  Future<void> bringToFront() async {
    if (!isWindowsDesktop) return;
    try {
      await _channel.invokeMethod<bool>('bringToFront');
    } catch (_) {}
  }

  Future<void> closeAndExit() async {
    if (!isWindowsDesktop) return;
    await _saveCurrentFullBounds();
    try {
      await _channel.invokeMethod<bool>('closeAndExit');
    } catch (_) {
      exit(0);
    }
  }

  static bool _isTailscaleIpv4(String addr) {
    final parts = addr.split('.');
    if (parts.length != 4) return false;
    final p0 = int.tryParse(parts[0]) ?? -1;
    final p1 = int.tryParse(parts[1]) ?? -1;
    return p0 == 100 && p1 >= 64 && p1 <= 127;
  }

  static bool _isPrivateIpv4(String addr) {
    final parts = addr.split('.');
    if (parts.length != 4) return false;
    final p0 = int.tryParse(parts[0]) ?? -1;
    final p1 = int.tryParse(parts[1]) ?? -1;
    return p0 == 10 ||
        (p0 == 172 && p1 >= 16 && p1 <= 31) ||
        (p0 == 192 && p1 == 168);
  }

  Future<DesktopHostInfo?> detectHostInfo() async {
    if (!isWindowsDesktop) return null;
    final hostname = Platform.localHostname;
    final appdata = Platform.environment['APPDATA'] ?? '';
    final cfgPath = appdata.isNotEmpty
        ? '$appdata${Platform.pathSeparator}TetraSync${Platform.pathSeparator}agent_config.json'
        : '${Platform.environment['USERPROFILE'] ?? '.'}\\AppData\\Roaming\\TetraSync\\agent_config.json';

    String? tailscaleIp;
    String? privateIp;
    try {
      final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address.trim();
          if (ip.isEmpty || ip.startsWith('127.') || ip.startsWith('169.254.')) continue;
          if (_isTailscaleIpv4(ip)) {
            tailscaleIp ??= ip;
          } else if (_isPrivateIpv4(ip)) {
            privateIp ??= ip;
          }
        }
      }
    } catch (_) {}

    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final agentCandidate = '$exeDir\\agent\\TetraSyncAgent.exe';
    final hasAgentExe = await File(agentCandidate).exists();

    return DesktopHostInfo(
      hostname: hostname,
      advertiseIp: tailscaleIp ?? privateIp ?? '127.0.0.1',
      configPath: cfgPath,
      hasConfig: await File(cfgPath).exists(),
      agentExePath: hasAgentExe ? agentCandidate : null,
      isPackaged: hasAgentExe,
    );
  }

  Future<bool> writeLocalAgentConfig({
    required String host,
    required int port,
    required String internalSecret,
  }) async {
    if (!isWindowsDesktop) return false;
    final info = await detectHostInfo();
    if (info == null) return false;
    try {
      final cfgFile = File(info.configPath);
      await cfgFile.parent.create(recursive: true);
      Map<String, dynamic> existing = {};
      if (await cfgFile.exists()) {
        try {
          final parsed = jsonDecode(await cfgFile.readAsString());
          if (parsed is Map) existing = Map<String, dynamic>.from(parsed);
        } catch (_) {}
      }
      final payload = <String, dynamic>{
        ...existing,
        'platform': existing['platform'] ?? 'windows',
        'engine': existing['engine'] ?? 'auto',
        'host': host.trim(),
        'port': port,
        'internal_secret': internalSecret.trim(),
      };
      final tmp = File('${info.configPath}.tmp');
      await tmp.writeAsString('${const JsonEncoder.withIndent('  ').convert(payload)}\n');
      await tmp.rename(info.configPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> probeLocalAgentHealth({
    String host = '127.0.0.1',
    int port = 8765,
  }) async {
    if (!isWindowsDesktop) return null;
    final probes = <String>{'127.0.0.1', if (host.isNotEmpty) host};
    for (final h in probes) {
      final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 700);
      try {
        final req = await client.getUrl(Uri.parse('http://$h:$port/internal/health'));
        final resp = await req.close().timeout(const Duration(seconds: 1));
        if (resp.statusCode == 200) {
          final text = await resp.transform(utf8.decoder).join();
          final decoded = jsonDecode(text);
          if (decoded is Map) {
            return Map<String, dynamic>.from(decoded);
          }
        }
      } catch (_) {
      } finally {
        client.close(force: true);
      }
    }
    return null;
  }

  Future<bool> launchTrayAgentDaemon() async {
    if (!isWindowsDesktop) return false;
    final info = await detectHostInfo();
    if (info == null) return false;
    try {
      if (info.agentExePath != null) {
        await Process.start(
          info.agentExePath!,
          const [],
          workingDirectory: File(info.agentExePath!).parent.path,
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      // Dev fallback: look for server/tray_main.py in parent dirs
      Directory cur = File(Platform.resolvedExecutable).parent;
      for (int i = 0; i < 8; i++) {
        final trayPy = File('${cur.path}\\server\\tray_main.py');
        final pyw = File('${cur.path}\\server\\.venv\\Scripts\\pythonw.exe');
        if (await trayPy.exists() && await pyw.exists()) {
          await Process.start(
            pyw.path,
            [trayPy.path],
            workingDirectory: '${cur.path}\\server',
            mode: ProcessStartMode.detached,
          );
          return true;
        }
        cur = cur.parent;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> isTrayAutostartEnabled() async {
    if (!isWindowsDesktop) return false;
    try {
      final res = await Process.run('reg', ['query', _runRegKey, '/v', _runRegValue]);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setTrayAutostartEnabled(bool enabled) async {
    if (!isWindowsDesktop) return false;
    try {
      if (enabled) {
        final info = await detectHostInfo();
        final agentExe = info?.agentExePath;
        if (agentExe == null) return false;
        final res = await Process.run(
          'reg',
          ['add', _runRegKey, '/v', _runRegValue, '/t', 'REG_SZ', '/d', '"$agentExe"', '/f'],
        );
        return res.exitCode == 0;
      } else {
        final res = await Process.run(
          'reg',
          ['delete', _runRegKey, '/v', _runRegValue, '/f'],
        );
        return res.exitCode == 0 || (res.stderr.toString().contains('unable to find'));
      }
    } catch (_) {
      return false;
    }
  }

  Future<void> revealInExplorer(String path) async {
    if (!isWindowsDesktop || path.trim().isEmpty) return;
    try {
      await Process.start('explorer.exe', ['/select,${path.replaceAll('/', '\\')}']);
    } catch (_) {}
  }

  Future<void> openFolderInExplorer(String dirPath) async {
    if (!isWindowsDesktop || dirPath.trim().isEmpty) return;
    try {
      final norm = dirPath.trim().replaceAll('/', '\\');
      final dir = Directory(norm);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      await Process.start('explorer.exe', [norm]);
    } catch (_) {}
  }

  Future<String?> pickLocalDirectory({String? initialDirectory}) async {
    if (!isWindowsDesktop) return null;
    try {
      return await FilePicker.getDirectoryPath(
        dialogTitle: '选择跨节点文件默认接收目录',
        initialDirectory: initialDirectory?.trim().isEmpty ?? true
            ? null
            : initialDirectory!.trim(),
      );
    } catch (_) {
      return null;
    }
  }

  String defaultTransferInboxDir() {
    if (!isWindowsDesktop) return '';
    final home = (Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '').trim();
    if (home.isEmpty) return '';
    return '$home\\Downloads\\TetraSync';
  }

  Future<DesktopClipboardAttachment?> readClipboardAttachments() async {
    if (!isWindowsDesktop) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('readClipboardAttachments');
      if (raw == null) return null;
      final kind = raw['kind']?.toString() ?? '';
      if (kind == 'files') {
        final paths = (raw['paths'] as List? ?? const [])
            .map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList();
        if (paths.isEmpty) return null;
        return DesktopClipboardAttachment(filePaths: paths);
      }
      if (kind == 'png') {
        final rawBytes = raw['bytes'];
        final Uint8List? bytes = rawBytes is Uint8List
            ? rawBytes
            : (rawBytes is List
                ? Uint8List.fromList(rawBytes.map((e) => (e as num).toInt()).toList())
                : null);
        if (bytes == null || bytes.isEmpty) {
          return null;
        }
        return DesktopClipboardAttachment(
          imageBytes: bytes,
          filename: 'clipboard_${DateTime.now().millisecondsSinceEpoch}.png',
        );
      }
      if (kind == 'image') {
        final width = (raw['width'] as num?)?.toInt() ?? 0;
        final height = (raw['height'] as num?)?.toInt() ?? 0;
        final bgra = raw['bgra'];
        if (width <= 0 || height <= 0 || bgra is! Uint8List || bgra.isEmpty) {
          return null;
        }
        final completer = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          bgra,
          width,
          height,
          ui.PixelFormat.bgra8888,
          completer.complete,
        );
        final img = await completer.future;
        try {
          final pngData = await img.toByteData(format: ui.ImageByteFormat.png);
          if (pngData == null) return null;
          return DesktopClipboardAttachment(
            imageBytes: pngData.buffer.asUint8List(),
            filename: 'clipboard_${DateTime.now().millisecondsSinceEpoch}.png',
          );
        } finally {
          img.dispose();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<({String filename, int size})?> statLocalFile(String path) async {
    try {
      final f = File(path);
      final st = await f.stat();
      if (st.type != FileSystemEntityType.file) return null;
      final name = path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).last;
      return (filename: name, size: st.size);
    } catch (_) {
      return null;
    }
  }

  Stream<List<int>> openLocalFileStream(String path) {
    return File(path).openRead();
  }
}
