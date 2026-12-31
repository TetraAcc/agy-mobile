import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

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
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<void> implTriggerDownload(String url, String filename) async {
  await implOpenExternalUrl(url);
}

VoidCallback implRegisterWebDropAndPaste(void Function(PickedLocalFile file) onFile) {
  return () {};
}

VoidCallback implRegisterWebZoomShortcuts({
  required void Function(double delta) onStepZoom,
  required VoidCallback onResetZoom,
}) {
  return () {};
}

VoidCallback implRegisterWebOnlineListener(VoidCallback onOnline) {
  return () {};
}

Future<Uint8List?> implReadLocalFileBytes(String path) async {
  if (path.trim().isEmpty) return null;
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}

Future<void> implDeleteLocalFile(String path) async {
  if (path.trim().isEmpty) return;
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}

Future<String?> implComputeFileSha256(String path) async {
  if (path.trim().isEmpty) return null;
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase();
  } catch (_) {
    return null;
  }
}

Future<({bool ok, bool cancelled, String? error})> implDownloadUrlToLocalFile({
  required String url,
  required String savePath,
  void Function(int received, int total)? onProgress,
  Object? cancelToken,
}) async {
  if (url.trim().isEmpty || savePath.trim().isEmpty) {
    return (ok: false, cancelled: false, error: '下载地址或保存路径无效');
  }
  final tmpPath = '$savePath.part';
  try {
    final file = File(savePath);
    await file.parent.create(recursive: true);
    final tmpFile = File(tmpPath);
    if (await tmpFile.exists()) {
      await tmpFile.delete();
    }
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 180),
        followRedirects: true,
        maxRedirects: 8,
        headers: const {'User-Agent': 'tetrasync-android-updater'},
      ),
    );
    try {
      await dio.download(
        url,
        tmpPath,
        cancelToken: cancelToken is CancelToken ? cancelToken : null,
        deleteOnError: true,
        onReceiveProgress: onProgress,
      );
    } finally {
      dio.close();
    }
    if (await file.exists()) {
      await file.delete();
    }
    await tmpFile.rename(savePath);
    return (ok: true, cancelled: false, error: null);
  } on DioException catch (e) {
    await implDeleteLocalFile(tmpPath);
    if (CancelToken.isCancel(e)) {
      return (ok: false, cancelled: true, error: null);
    }
    return (ok: false, cancelled: false, error: _formatDownloadDioError(e));
  } catch (e) {
    await implDeleteLocalFile(tmpPath);
    return (ok: false, cancelled: false, error: '安装包下载失败: $e');
  }
}

String _formatDownloadDioError(DioException e) {
  final code = e.response?.statusCode;
  if (code == 403) {
    return '下载授权链接已过期或被拒绝 (HTTP 403)，请点击「检查更新」刷新后重试';
  }
  if (code == 404) {
    return '未找到对应版本的安装包文件 (HTTP 404)';
  }
  if (code != null) {
    return '下载安装包失败：服务器返回 HTTP $code';
  }
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return '下载连接超时，请检查网络后重试';
    case DioExceptionType.connectionError:
      return '网络连接中断，请检查网络后重试';
    default:
      final msg = (e.message ?? '').trim();
      return msg.isNotEmpty ? '安装包下载失败：$msg' : '安装包下载失败';
  }
}

Future<T> implRunWithCrossTabAuthLock<T>({
  required String lockName,
  required Future<T> Function() task,
}) =>
    task();

int? implReadWebStorageInt(String key) => null;

void implWriteWebStorageInt(String key, int value) {}
