import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'platform_bridge.dart';

const _imageExts = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};
const _allowedExternalSchemes = {'http', 'https', 'mailto'};

Future<List<PickedLocalFile>> implPickFiles({required bool imagesOnly}) async {
  final files = await FilePicker.pickFiles(
    type: imagesOnly ? FileType.image : FileType.any,
  );
  final results = <PickedLocalFile>[];
  for (final file in files) {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) continue;
    final ext = file.extension?.toLowerCase() ?? '';
    final isImg = imagesOnly || _imageExts.contains(ext);
    results.add(PickedLocalFile(filename: file.name, bytes: bytes, isImage: isImg));
  }
  return results;
}

Future<PickedLocalFile?> implPickFile({required bool imagesOnly}) async {
  final files = await implPickFiles(imagesOnly: imagesOnly);
  return files.isEmpty ? null : files.first;
}

Future<void> implOpenExternalUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !_allowedExternalSchemes.contains(uri.scheme.toLowerCase())) {
    return;
  }
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.target = '_blank';
  anchor.rel = 'noopener noreferrer';
  anchor.style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
}

const _allowedDownloadSchemes = {'http', 'https', 'blob'};

Future<void> implTriggerDownload(String url, String filename) async {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return;
  final scheme = uri.scheme.toLowerCase();
  if (scheme.isNotEmpty && !_allowedDownloadSchemes.contains(scheme)) {
    return;
  }
  if (scheme.isEmpty && !trimmed.startsWith('/')) {
    return;
  }
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = trimmed;
  final safeName = filename.replaceAll(RegExp(r'[\r\n/\\:*?"<>|]+'), '_').trim();
  if (safeName.isNotEmpty) {
    anchor.download = safeName;
  }
  anchor.rel = 'noopener noreferrer';
  anchor.style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
}

void _readWebFile(web.File file, bool isImage, void Function(PickedLocalFile file) onFile) {
  final reader = web.FileReader();
  reader.onload = ((web.Event _) {
    final result = reader.result;
    if (result != null && result.isA<JSArrayBuffer>()) {
      final buffer = (result as JSArrayBuffer).toDart;
      final bytes = Uint8List.view(buffer);
      final name = file.name.isNotEmpty ? file.name : (isImage ? 'clipboard_image.png' : 'upload.bin');
      onFile(PickedLocalFile(filename: name, bytes: bytes, isImage: isImage));
    }
  }).toJS;
  reader.readAsArrayBuffer(file);
}

VoidCallback implRegisterWebDropAndPaste(void Function(PickedLocalFile file) onFile) {
  final pasteHandler = ((web.Event evt) {
    final clipEvt = evt as web.ClipboardEvent;
    final items = clipEvt.clipboardData?.items;
    if (items == null) return;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.type.contains('image')) {
        final file = item.getAsFile();
        if (file != null) {
          evt.preventDefault();
          _readWebFile(file, true, onFile);
        }
      }
    }
  }).toJS;

  final dragOverHandler = ((web.Event evt) {
    evt.preventDefault();
  }).toJS;

  final dropHandler = ((web.Event evt) {
    evt.preventDefault();
    final dragEvt = evt as web.DragEvent;
    final files = dragEvt.dataTransfer?.files;
    if (files != null && files.length > 0) {
      for (var i = 0; i < files.length; i++) {
        final file = files.item(i);
        if (file != null) {
          final isImg = file.type.contains('image');
          _readWebFile(file, isImg, onFile);
        }
      }
    }
  }).toJS;

  web.window.addEventListener('paste', pasteHandler);
  web.window.addEventListener('dragover', dragOverHandler);
  web.window.addEventListener('drop', dropHandler);

  return () {
    web.window.removeEventListener('paste', pasteHandler);
    web.window.removeEventListener('dragover', dragOverHandler);
    web.window.removeEventListener('drop', dropHandler);
  };
}

VoidCallback implRegisterWebZoomShortcuts({
  required void Function(double delta) onStepZoom,
  required VoidCallback onResetZoom,
}) {
  var pinchAccum = 0.0;
  var lastWheelMs = 0;

  final wheelHandler = ((web.Event evt) {
    final wheelEvt = evt as web.WheelEvent;
    if (!wheelEvt.ctrlKey && !wheelEvt.metaKey) return;
    evt.preventDefault();
    evt.stopPropagation();

    final dy = wheelEvt.deltaY;
    if (dy == 0) return;

    // 触控板双指捏合会高频产生小幅度 Ctrl+Wheel，累加后再步进；鼠标滚轮使用 40ms 节流
    if (dy.abs() < 20) {
      pinchAccum += dy;
      if (pinchAccum.abs() >= 18) {
        final step = pinchAccum < 0 ? 0.05 : -0.05;
        pinchAccum = 0.0;
        onStepZoom(step);
      }
      return;
    }

    pinchAccum = 0.0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - lastWheelMs < 40) return;
    lastWheelMs = nowMs;
    onStepZoom(dy < 0 ? 0.05 : -0.05);
  }).toJS;

  final keyHandler = ((web.Event evt) {
    final keyEvt = evt as web.KeyboardEvent;
    if (!(keyEvt.ctrlKey || keyEvt.metaKey) || keyEvt.altKey) return;

    final key = keyEvt.key;
    final code = keyEvt.code;
    if (key == '+' || key == '=' || code == 'Equal' || code == 'NumpadAdd') {
      evt.preventDefault();
      evt.stopPropagation();
      onStepZoom(0.05);
    } else if (!keyEvt.shiftKey &&
        (key == '-' || code == 'Minus' || code == 'NumpadSubtract')) {
      evt.preventDefault();
      evt.stopPropagation();
      onStepZoom(-0.05);
    } else if (!keyEvt.shiftKey && (key == '0' || code == 'Digit0' || code == 'Numpad0')) {
      evt.preventDefault();
      evt.stopPropagation();
      onResetZoom();
    }
  }).toJS;

  final captureOptions = web.AddEventListenerOptions(capture: true, passive: false);
  web.window.addEventListener('wheel', wheelHandler, captureOptions);
  web.window.addEventListener('keydown', keyHandler, captureOptions);

  return () {
    web.window.removeEventListener('wheel', wheelHandler, true.toJS);
    web.window.removeEventListener('keydown', keyHandler, true.toJS);
  };
}

VoidCallback implRegisterWebOnlineListener(VoidCallback onOnline) {
  final onlineHandler = ((web.Event _) {
    onOnline();
  }).toJS;
  web.window.addEventListener('online', onlineHandler);
  return () {
    web.window.removeEventListener('online', onlineHandler);
  };
}

Future<Uint8List?> implReadLocalFileBytes(String path) async => null;

Future<void> implDeleteLocalFile(String path) async {}

Future<String?> implComputeFileSha256(String path) async => null;

Future<({bool ok, bool cancelled, String? error})> implDownloadUrlToLocalFile({
  required String url,
  required String savePath,
  void Function(int received, int total)? onProgress,
  Object? cancelToken,
}) async {
  return (ok: false, cancelled: false, error: 'Web 端不支持本地安装包下载');
}

extension type _JsWebLockManager._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> request(String name, JSFunction callback);
}

Future<T> implRunWithCrossTabAuthLock<T>({
  required String lockName,
  required Future<T> Function() task,
}) async {
  try {
    final nav = web.window.navigator as JSObject;
    final locksAny = nav.getProperty('locks'.toJS);
    if (locksAny != null && locksAny.isA<JSObject>()) {
      final lockManager = locksAny as _JsWebLockManager;
      final resultCompleter = Completer<T>();
      final cb = ((JSAny? _) {
        return (() async {
          try {
            final res = await task();
            if (!resultCompleter.isCompleted) {
              resultCompleter.complete(res);
            }
          } catch (e, st) {
            if (!resultCompleter.isCompleted) {
              resultCompleter.completeError(e, st);
            }
          }
        })()
            .toJS;
      }).toJS;
      await lockManager.request(lockName, cb).toDart;
      return await resultCompleter.future;
    }
  } catch (_) {
    // Fallback cleanly if Navigator Web Locks API is unavailable (e.g. non-secure HTTP origin).
  }
  return task();
}

int? implReadWebStorageInt(String key) {
  try {
    final raw = web.window.localStorage.getItem(key);
    if (raw == null || raw.isEmpty) return null;
    return int.tryParse(raw);
  } catch (_) {
    return null;
  }
}

void implWriteWebStorageInt(String key, int value) {
  try {
    web.window.localStorage.setItem(key, '$value');
  } catch (_) {}
}
