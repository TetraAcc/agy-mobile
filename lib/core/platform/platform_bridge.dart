import 'package:flutter/foundation.dart';

import 'platform_bridge_io.dart' if (dart.library.js_interop) 'platform_bridge_web.dart' as impl;

class PickedLocalFile {
  final String filename;
  final Uint8List bytes;
  final bool isImage;

  const PickedLocalFile({
    required this.filename,
    required this.bytes,
    required this.isImage,
  });
}

class PlatformBridge {
  static Future<PickedLocalFile?> pickFile({required bool imagesOnly}) =>
      impl.implPickFile(imagesOnly: imagesOnly);

  static Future<List<PickedLocalFile>> pickFiles({required bool imagesOnly}) =>
      impl.implPickFiles(imagesOnly: imagesOnly);

  static Future<void> openExternalUrl(String url) => impl.implOpenExternalUrl(url);

  static Future<void> triggerDownload(String url, String filename) =>
      impl.implTriggerDownload(url, filename);

  static VoidCallback registerWebDropAndPaste(void Function(PickedLocalFile file) onFile) =>
      impl.implRegisterWebDropAndPaste(onFile);

  static VoidCallback registerWebZoomShortcuts({
    required void Function(double delta) onStepZoom,
    required VoidCallback onResetZoom,
  }) =>
      impl.implRegisterWebZoomShortcuts(
        onStepZoom: onStepZoom,
        onResetZoom: onResetZoom,
      );

  static VoidCallback registerWebOnlineListener(VoidCallback onOnline) =>
      impl.implRegisterWebOnlineListener(onOnline);

  static Future<Uint8List?> readLocalFileBytes(String path) =>
      impl.implReadLocalFileBytes(path);

  static Future<void> deleteLocalFile(String path) =>
      impl.implDeleteLocalFile(path);

  static Future<String?> computeFileSha256(String path) =>
      impl.implComputeFileSha256(path);

  static Future<({bool ok, bool cancelled, String? error})> downloadUrlToLocalFile({
    required String url,
    required String savePath,
    void Function(int received, int total)? onProgress,
    Object? cancelToken,
  }) =>
      impl.implDownloadUrlToLocalFile(
        url: url,
        savePath: savePath,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
}
