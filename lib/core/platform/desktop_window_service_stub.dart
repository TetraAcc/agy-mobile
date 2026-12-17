import 'dart:async';

import 'package:flutter/foundation.dart';

import 'desktop_window_service.dart';

class DesktopWindowService {
  DesktopWindowService._();
  static final DesktopWindowService instance = DesktopWindowService._();

  @visibleForTesting
  static bool? debugOverrideIsWindowsDesktop;

  static bool get isWindowsDesktop => debugOverrideIsWindowsDesktop ?? false;

  String? get localAgentNodeId => null;

  final ValueNotifier<DesktopWindowMode> modeNotifier =
      ValueNotifier<DesktopWindowMode>(DesktopWindowMode.full);
  final ValueNotifier<CapsuleDockEdge> capsuleDockNotifier =
      ValueNotifier<CapsuleDockEdge>(CapsuleDockEdge.right);
  final ValueNotifier<bool> maximizedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> alwaysOnTopNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<DesktopCloseAction> closeActionNotifier =
      ValueNotifier<DesktopCloseAction>(DesktopCloseAction.ask);

  Stream<DesktopFileDropEvent> get fileDrops => const Stream<DesktopFileDropEvent>.empty();
  Stream<DesktopCapsuleProximityEvent> get capsuleProximity =>
      const Stream<DesktopCapsuleProximityEvent>.empty();
  Stream<void> get closeRequests => const Stream<void>.empty();

  Future<void> initialize() async {}
  Future<void> setCloseAction(DesktopCloseAction action) async {
    closeActionNotifier.value = action;
  }

  Future<void> enterCapsuleMode({String? defaultNodeId}) async {}
  Future<void> enterFullMode() async {}
  Future<void> resizeCapsule({
    required int width,
    required int height,
    bool expanded = false,
    String? shape,
  }) async {}
  Future<void> setCapsuleAwake({
    required bool awake,
    required int width,
    required int height,
    String shape = 'horizontal_pill',
  }) async {}
  Future<void> setCapsuleAuraAlert(String kind) async {}
  Future<void> startWindowDrag() async {}
  Future<void> minimizeWindow() async {}
  Future<void> toggleMaximizeWindow() async {}
  Future<void> closeWindow() async {}
  Future<void> setAlwaysOnTop(bool enabled) async {}
  Future<void> bringToFront() async {}
  Future<void> closeAndExit() async {}

  Future<DesktopHostInfo?> detectHostInfo() async => null;
  Future<bool> writeLocalAgentConfig({
    required String host,
    required int port,
    required String internalSecret,
  }) async =>
      false;

  Future<Map<String, dynamic>?> probeLocalAgentHealth({
    String host = '127.0.0.1',
    int port = 8765,
  }) async =>
      null;

  Future<bool> launchTrayAgentDaemon() async => false;
  Future<bool> isTrayAutostartEnabled() async => false;
  Future<bool> setTrayAutostartEnabled(bool enabled) async => false;
  Future<void> revealInExplorer(String path) async {}
  Future<void> openFolderInExplorer(String dirPath) async {}
  Future<String?> pickLocalDirectory({String? initialDirectory}) async => null;
  String defaultTransferInboxDir() => '';
  Future<DesktopClipboardAttachment?> readClipboardAttachments() async => null;
  Future<({String filename, int size})?> statLocalFile(String path) async => null;
  Stream<List<int>> openLocalFileStream(String path) => const Stream<List<int>>.empty();
}
