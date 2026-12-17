import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../models/models.dart';

class NodeTransferDialog extends StatefulWidget {
  final bool isDark;
  final String sourceNodeName;
  final String sourcePath;
  final List<HostNode> targetNodes;
  final Future<List<FileRootItem>> Function(String nodeId) onLoadTargetRoots;
  final Future<NodeFileTransferResult> Function({
    required String targetNodeId,
    required String targetRootId,
    required String targetDir,
    required bool overwrite,
  }) onTransfer;

  const NodeTransferDialog({
    super.key,
    required this.isDark,
    required this.sourceNodeName,
    required this.sourcePath,
    required this.targetNodes,
    required this.onLoadTargetRoots,
    required this.onTransfer,
  });

  static Future<NodeFileTransferResult?> show(
    BuildContext context, {
    required bool isDark,
    required String sourceNodeName,
    required String sourcePath,
    required List<HostNode> targetNodes,
    required Future<List<FileRootItem>> Function(String nodeId) onLoadTargetRoots,
    required Future<NodeFileTransferResult> Function({
      required String targetNodeId,
      required String targetRootId,
      required String targetDir,
      required bool overwrite,
    }) onTransfer,
  }) {
    return showDialog<NodeFileTransferResult>(
      context: context,
      builder: (_) => NodeTransferDialog(
        isDark: isDark,
        sourceNodeName: sourceNodeName,
        sourcePath: sourcePath,
        targetNodes: targetNodes,
        onLoadTargetRoots: onLoadTargetRoots,
        onTransfer: onTransfer,
      ),
    );
  }

  @override
  State<NodeTransferDialog> createState() => _NodeTransferDialogState();
}

class _NodeTransferDialogState extends State<NodeTransferDialog> {
  final TextEditingController _subDirController = TextEditingController();
  late String _selectedNodeId;
  List<FileRootItem> _roots = const [];
  String _selectedRootId = '';
  bool _loadingRoots = true;
  bool _transferring = false;
  bool _overwrite = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedNodeId =
        widget.targetNodes.isNotEmpty ? widget.targetNodes.first.id : '';
    if (_selectedNodeId.isNotEmpty) {
      unawaited(_loadRoots(_selectedNodeId));
    } else {
      _loadingRoots = false;
    }
  }

  @override
  void dispose() {
    _subDirController.dispose();
    super.dispose();
  }

  Future<void> _loadRoots(String nodeId) async {
    setState(() {
      _loadingRoots = true;
      _error = null;
      _roots = const [];
      _selectedRootId = '';
    });
    try {
      final list = await widget.onLoadTargetRoots(nodeId);
      if (!mounted || _selectedNodeId != nodeId) return;
      final defaultRoot = list.any((r) => r.id == 'scratch')
          ? 'scratch'
          : (list.isNotEmpty ? list.first.id : '');
      setState(() {
        _roots = list;
        _selectedRootId = defaultRoot;
        _loadingRoots = false;
      });
    } on ApiException catch (e) {
      if (!mounted || _selectedNodeId != nodeId) return;
      setState(() {
        _loadingRoots = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted || _selectedNodeId != nodeId) return;
      setState(() {
        _loadingRoots = false;
        _error = context.l10n.wsTransferReadTargetFailed('$e');
      });
    }
  }

  Future<void> _submit() async {
    if (_selectedNodeId.isEmpty || _selectedRootId.isEmpty || _transferring) {
      return;
    }
    setState(() {
      _transferring = true;
      _error = null;
    });
    try {
      final res = await widget.onTransfer(
        targetNodeId: _selectedNodeId,
        targetRootId: _selectedRootId,
        targetDir: _subDirController.text.trim(),
        overwrite: _overwrite,
      );
      if (!mounted) return;
      Navigator.pop(context, res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _transferring = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _transferring = false;
        _error = context.l10n.wsTransferFailed('$e');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary =
        isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    return Dialog(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.swap_horiz_rounded, size: 20, color: primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.l10n.wsTransferTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 19, color: textSecondary),
                    onPressed: _transferring ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.wsTransferSourceLabel(widget.sourceNodeName),
                      style: TextStyle(fontSize: 11, color: textTertiary),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.sourcePath,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: AppFonts.codeFontFamily,
                        fontFamilyFallback: AppFonts.codeFallbacks,
                        color: textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                context.l10n.wsTransferTargetLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              if (widget.targetNodes.isEmpty)
                Text(
                  context.l10n.wsTransferNoTarget,
                  style: TextStyle(fontSize: 12.5, color: textTertiary),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedNodeId,
                      isExpanded: true,
                      dropdownColor: isDark ? AppColors.darkCard : Colors.white,
                      items: widget.targetNodes
                          .map(
                            (n) => DropdownMenuItem<String>(
                              value: n.id,
                              child: Text(
                                '${n.name} (${n.id})',
                                style: TextStyle(fontSize: 13, color: textPrimary),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _transferring
                          ? null
                          : (val) {
                              if (val == null || val == _selectedNodeId) return;
                              setState(() => _selectedNodeId = val);
                              unawaited(_loadRoots(val));
                            },
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                context.l10n.wsTransferTargetDirLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              if (_loadingRoots)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (_roots.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedRootId,
                      isExpanded: true,
                      dropdownColor: isDark ? AppColors.darkCard : Colors.white,
                      items: _roots
                          .map(
                            (r) => DropdownMenuItem<String>(
                              value: r.id,
                              child: Text(
                                '${r.name} (${r.id})',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: textPrimary),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _transferring
                          ? null
                          : (val) {
                              if (val != null) setState(() => _selectedRootId = val);
                            },
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _subDirController,
                enabled: !_transferring,
                style: TextStyle(fontSize: 12.5, color: textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: context.l10n.wsTransferSubdirHint,
                  hintStyle: TextStyle(fontSize: 12, color: textTertiary),
                  filled: true,
                  fillColor: isDark ? AppColors.darkBg : AppColors.lightBg,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: _transferring
                    ? null
                    : () => setState(() => _overwrite = !_overwrite),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Checkbox(
                        value: _overwrite,
                        onChanged: _transferring
                            ? null
                            : (v) => setState(() => _overwrite = v == true),
                        visualDensity: VisualDensity.compact,
                      ),
                      Text(
                        context.l10n.wsTransferOverwrite,
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.statusRed(isDark),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _transferring ? null : () => Navigator.pop(context),
                    child: Text(context.l10n.commonCancel),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: (_transferring ||
                            _selectedNodeId.isEmpty ||
                            _selectedRootId.isEmpty)
                        ? null
                        : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: Colors.white,
                    ),
                    icon: _transferring
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 15),
                    label: Text(_transferring ? context.l10n.wsTransferSending : context.l10n.wsTransferSendNow),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
