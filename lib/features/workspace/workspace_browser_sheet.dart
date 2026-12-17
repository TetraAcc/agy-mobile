import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_utils.dart';
import '../../models/models.dart';
import 'workspace_file_picker_dialog.dart';

class WorkspaceBrowserSheet extends StatefulWidget {
  final List<FileRootItem> roots;
  final String initialRootId;
  final bool isDark;
  final Future<FileTreeData> Function(String rootId, String subPath) onBrowse;
  final Future<String?> Function(String rootId, String relPath) onReadFile;
  final Future<String?> Function(String rootId, String relPath)? onReadOfficeFile;
  final void Function(String rootId, String relPath)? onOpenPdfInline;
  final Future<String?> Function(String rootId, String relPath) onDownload;
  final Future<String?> Function(String rootId, String relPath) onOpenMediaExternal;
  final String? Function(String rootId, String relPath) buildDirectMediaUrl;
  final Map<String, String>? mediaHeaders;
  final ValueChanged<String> onInsertRef;

  const WorkspaceBrowserSheet({
    super.key,
    required this.roots,
    required this.initialRootId,
    required this.isDark,
    required this.onBrowse,
    required this.onReadFile,
    this.onReadOfficeFile,
    this.onOpenPdfInline,
    required this.onDownload,
    required this.onOpenMediaExternal,
    required this.buildDirectMediaUrl,
    this.mediaHeaders,
    required this.onInsertRef,
  });

  @override
  State<WorkspaceBrowserSheet> createState() => _WorkspaceBrowserSheetState();
}

class _WorkspaceBrowserSheetState extends State<WorkspaceBrowserSheet> {
  late String _rootId;
  String _rootName = '';
  String _subPath = '';
  List<FileItem> _files = const [];
  bool _isLoading = true;
  String? _error;
  String? _statusMessage;
  bool _statusIsError = false;
  bool _statusIsBusy = false;

  @override
  void initState() {
    super.initState();
    _rootId = widget.initialRootId;
    _loadDir(_rootId, '');
  }

  String _basename(String relPath) {
    final parts = relPath.split(RegExp(r'[\\/]'));
    return parts.isEmpty ? relPath : parts.last;
  }

  Future<void> _loadDir(String rootId, String subPath) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final tree = await widget.onBrowse(rootId, subPath);
      if (!mounted) return;
      setState(() {
        _rootId = tree.rootId;
        _rootName = tree.rootName;
        _subPath = tree.currentPath;
        _files = tree.items;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = context.l10n.wsExplorerLoadDirFailed('$e');
      });
    }
  }

  Future<void> _handleDownload(String relPath) async {
    final name = _basename(relPath);
    setState(() {
      _statusMessage = context.l10n.wsBrowserPreparingDl(name);
      _statusIsError = false;
      _statusIsBusy = true;
    });
    final err = await widget.onDownload(_rootId, relPath);
    if (!mounted) return;
    setState(() {
      _statusIsBusy = false;
      if (err != null) {
        _statusMessage = context.l10n.wsBrowserDlFailed('$err');
        _statusIsError = true;
      } else {
        _statusMessage = context.l10n.wsBrowserDlStarted(name);
        _statusIsError = false;
      }
    });
  }

  Future<void> _handleReadFile(String relPath) async {
    final err = FileUtils.isOfficePreviewableFile(relPath) && widget.onReadOfficeFile != null
        ? await widget.onReadOfficeFile!(_rootId, relPath)
        : await widget.onReadFile(_rootId, relPath);
    if (!mounted || err == null) return;
    setState(() {
      _statusIsBusy = false;
      _statusMessage = err;
      _statusIsError = true;
    });
  }

  Future<void> _handlePreviewPdf(String relPath) async {
    final name = _basename(relPath);
    if (kIsWeb && FileUtils.isPdfFile(relPath) && widget.onOpenPdfInline != null) {
      widget.onOpenPdfInline!(_rootId, relPath);
      return;
    }
    if (kIsWeb) {
      final directUrl = widget.buildDirectMediaUrl(_rootId, relPath);
      if (directUrl == null) {
        setState(() {
          _statusMessage = context.l10n.wsBrowserNoPdfLink;
          _statusIsError = true;
          _statusIsBusy = false;
        });
        return;
      }
      // Synchronous call preserves browser user-gesture context so popup blocker stays happy.
      PlatformBridge.openExternalUrl(directUrl);
      setState(() {
        _statusMessage = context.l10n.wsBrowserPdfOpenedWeb(name);
        _statusIsError = false;
        _statusIsBusy = false;
      });
      return;
    }

    setState(() {
      _statusMessage = context.l10n.wsBrowserPdfOpening(name);
      _statusIsError = false;
      _statusIsBusy = true;
    });
    final err = await widget.onOpenMediaExternal(_rootId, relPath);
    if (!mounted) return;
    setState(() {
      _statusIsBusy = false;
      if (err != null) {
        _statusMessage = err;
        _statusIsError = true;
      } else {
        _statusMessage = context.l10n.wsBrowserPdfOpenedExt(name);
        _statusIsError = false;
      }
    });
  }

  void _handlePreviewImage(String relPath) {
    final name = _basename(relPath);
    final imageUrl = widget.buildDirectMediaUrl(_rootId, relPath);
    if (imageUrl == null) {
      setState(() {
        _statusMessage = context.l10n.wsBrowserNoImageLink;
        _statusIsError = true;
        _statusIsBusy = false;
      });
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(ctx).size.width * 0.95,
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          decoration: BoxDecoration(
            color: widget.isDark ? AppColors.darkBg : AppColors.lightBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: widget.isDark ? AppColors.darkBorder : AppColors.lightBorder,
            ),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, spreadRadius: 4)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                color: widget.isDark ? AppColors.darkSurface : AppColors.lightSurface,
                child: Row(
                  children: [
                    Icon(
                      Icons.image_outlined,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: widget.isDark ? Colors.white : Colors.black87,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.wsExplorerDownloadLocal,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      onPressed: () => _handleDownload(relPath),
                    ),
                    IconButton(
                      tooltip: kIsWeb ? context.l10n.chatLightboxOpenNewTab : context.l10n.wsBrowserOpenGallery,
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      onPressed: () {
                        if (kIsWeb) {
                          PlatformBridge.openExternalUrl(imageUrl);
                        } else {
                          Navigator.of(ctx).pop();
                          widget.onOpenMediaExternal(_rootId, relPath);
                        }
                      },
                    ),
                    IconButton(
                      tooltip: context.l10n.commonClose,
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  panEnabled: true,
                  scaleEnabled: true,
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Center(
                    child: Image.network(
                      imageUrl,
                      headers: widget.mediaHeaders,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.broken_image_rounded, size: 42, color: Colors.grey),
                            const SizedBox(height: 8),
                            Text(context.l10n.wsBrowserImageFailed, style: const TextStyle(fontSize: 13)),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () => _handleDownload(relPath),
                              icon: const Icon(Icons.download_rounded, size: 16),
                              label: Text(context.l10n.wsBrowserDirectDownload),
                            ),
                          ],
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return WorkspaceFilePickerDialog(
      roots: widget.roots,
      activeRootId: _rootId,
      rootName: _rootName.isEmpty ? _rootId : _rootName,
      currentSubPath: _subPath,
      files: _files,
      isLoading: _isLoading,
      errorMessage: _error,
      statusMessage: _statusMessage,
      statusIsError: _statusIsError,
      statusIsBusy: _statusIsBusy,
      onDismissStatus: () => setState(() => _statusMessage = null),
      isDark: widget.isDark,
      onSelectRoot: (newRoot) => _loadDir(newRoot, ''),
      onNavigate: (sub) => _loadDir(_rootId, sub),
      onDownload: _handleDownload,
      onReadFile: _handleReadFile,
      onPreviewPdf: _handlePreviewPdf,
      onPreviewImage: _handlePreviewImage,
      onPreviewMedia: _handlePreviewPdf,
      onInsertRef: widget.onInsertRef,
    );
  }
}
