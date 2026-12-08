import 'dart:typed_data';

class UploadedAttachment {
  final String filename;
  final bool isImage;
  String? serverPath;
  String? absPath;
  String? rootId;
  String? uploadedNodeId;
  String? uploadedSessionId;
  bool isUploading;
  bool hasError;
  bool isCancelled;
  int size;
  Uint8List? imageBytes;

  UploadedAttachment({
    required this.filename,
    required this.isImage,
    this.serverPath,
    this.absPath,
    this.rootId,
    this.uploadedNodeId,
    this.uploadedSessionId,
    this.isUploading = true,
    this.hasError = false,
    this.isCancelled = false,
    this.size = 0,
    this.imageBytes,
  });
}
