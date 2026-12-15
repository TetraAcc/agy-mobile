import 'dart:typed_data';

export 'desktop_window_service_stub.dart'
    if (dart.library.io) 'desktop_window_service_io.dart';

class DesktopClipboardAttachment {
  final Uint8List? imageBytes;
  final String filename;
  final List<String> filePaths;

  const DesktopClipboardAttachment({
    this.imageBytes,
    this.filename = '',
    this.filePaths = const [],
  });
}

enum DesktopWindowMode {
  full,
  capsule,
}

enum CapsuleDockEdge {
  left,
  right,
  top,
  bottom,
  floating,
}

enum DesktopCloseAction {
  capsule,
  trayExit,
  ask,
}

class DesktopFileDropEvent {
  final List<String> paths;
  final int x;
  final int y;

  const DesktopFileDropEvent({
    required this.paths,
    required this.x,
    required this.y,
  });
}

class DesktopCapsuleProximityEvent {
  final bool hovered;
  final bool magnetic;
  final bool dragging;

  const DesktopCapsuleProximityEvent({
    required this.hovered,
    required this.magnetic,
    required this.dragging,
  });
}

class DesktopHostInfo {
  final String hostname;
  final String advertiseIp;
  final String configPath;
  final bool hasConfig;
  final String? agentExePath;
  final bool isPackaged;

  const DesktopHostInfo({
    required this.hostname,
    required this.advertiseIp,
    required this.configPath,
    required this.hasConfig,
    this.agentExePath,
    required this.isPackaged,
  });
}
