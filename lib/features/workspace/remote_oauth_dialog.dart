import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';

/// Opens a unified remote OAuth flow dialog/sheet for both MCP servers
/// (paste code/callback URL) and local plugins like Gmail (localhost callback relay).
/// Returns `true` when authorization completed successfully.
Future<bool> showRemoteOAuthDialog(
  BuildContext context, {
  required bool isDark,
  required String title,
  required Future<RemoteOAuthStartData> Function() onStartOAuth,
  required Future<(bool ok, String message)> Function({
    required String targetType,
    required String resolvedName,
    required String codeOrUrl,
  }) onCompleteOAuth,
  bool autoLaunchBrowser = false,
  String? loadingMessage,
  String? submittingMessage,
  VoidCallback? onFallbackManual,
}) async {
  final isWide = ResponsiveLayout.useDesktopWorkbench(context);
  bool? result;
  if (isWide) {
    result = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: _RemoteOAuthBody(
            isDark: isDark,
            title: title,
            onStartOAuth: onStartOAuth,
            onCompleteOAuth: onCompleteOAuth,
            showDragHandle: false,
            autoLaunchBrowser: autoLaunchBrowser,
            loadingMessage: loadingMessage,
            submittingMessage: submittingMessage,
            onFallbackManual: onFallbackManual,
          ),
        ),
      ),
    );
  } else {
    result = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            0,
            12,
            MediaQuery.viewInsetsOf(ctx).bottom + 12,
          ),
          child: _RemoteOAuthBody(
            isDark: isDark,
            title: title,
            onStartOAuth: onStartOAuth,
            onCompleteOAuth: onCompleteOAuth,
            showDragHandle: true,
            autoLaunchBrowser: autoLaunchBrowser,
            loadingMessage: loadingMessage,
            submittingMessage: submittingMessage,
            onFallbackManual: onFallbackManual,
          ),
        ),
      ),
    );
  }
  return result == true;
}

class _RemoteOAuthBody extends StatefulWidget {
  final bool isDark;
  final String title;
  final Future<RemoteOAuthStartData> Function() onStartOAuth;
  final Future<(bool ok, String message)> Function({
    required String targetType,
    required String resolvedName,
    required String codeOrUrl,
  }) onCompleteOAuth;
  final bool showDragHandle;
  final bool autoLaunchBrowser;
  final String? loadingMessage;
  final String? submittingMessage;
  final VoidCallback? onFallbackManual;

  const _RemoteOAuthBody({
    required this.isDark,
    required this.title,
    required this.onStartOAuth,
    required this.onCompleteOAuth,
    required this.showDragHandle,
    this.autoLaunchBrowser = false,
    this.loadingMessage,
    this.submittingMessage,
    this.onFallbackManual,
  });

  @override
  State<_RemoteOAuthBody> createState() => _RemoteOAuthBodyState();
}

class _RemoteOAuthBodyState extends State<_RemoteOAuthBody> {
  final TextEditingController _inputCtrl = TextEditingController();
  bool _loading = true;
  bool _submitting = false;
  RemoteOAuthStartData? _startData;
  String? _errorText;
  bool _copiedUrl = false;
  bool _autoLaunched = false;

  @override
  void initState() {
    super.initState();
    _initFlow();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<void> _initFlow() async {
    setState(() {
      _loading = true;
      _errorText = null;
    });
    try {
      final data = await widget.onStartOAuth();
      if (!mounted) return;
      setState(() {
        _startData = data;
        _loading = false;
        if (!data.ok) {
          _errorText = data.message.isNotEmpty ? data.message : context.l10n.wsOauthLinkGenFailed;
        }
      });
      if (widget.autoLaunchBrowser && !_autoLaunched && data.ok && data.authUrl.isNotEmpty) {
        _autoLaunched = true;
        PlatformBridge.openExternalUrl(data.authUrl);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorText = context.l10n.wsOauthLinkFetchFailed('$e');
      });
    }
  }

  Future<void> _submit() async {
    final data = _startData;
    final raw = _inputCtrl.text.trim();
    if (data == null || !data.ok || raw.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final (ok, msg) = await widget.onCompleteOAuth(
        targetType: data.resolvedTargetType,
        resolvedName: data.resolvedName,
        codeOrUrl: raw,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _submitting = false;
          _errorText = msg.isNotEmpty ? msg : context.l10n.wsOauthFinishFailed;
        });
        return;
      }
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = context.l10n.wsOauthSubmitFailed('$e');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final bg = isDark ? AppColors.darkBg : AppColors.lightBg;
    final border = isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong;
    final hairline = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final errColor = isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);

    final data = _startData;
    final isLocalhostCallback = data?.mode == 'localhost_callback';

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showDragHandle)
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: border, borderRadius: BorderRadius.circular(999)),
              ),
            ),
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.key_rounded, size: 16, color: primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.l10n.wsOauthTitle(widget.title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: textPrimary),
                ),
              ),
              IconButton(
                onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                icon: Icon(Icons.close_rounded, size: 18, color: textTertiary),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2, color: primary),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    widget.loadingMessage ?? context.l10n.wsOauthLoadingLink,
                    style: TextStyle(fontSize: 12.5, color: textSecondary),
                  ),
                ],
              ),
            )
          else if (data != null && data.ok && data.authUrl.isNotEmpty) ...[
            Text(
              context.l10n.wsOauthStep1,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textPrimary),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => PlatformBridge.openExternalUrl(data.authUrl),
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: Text(context.l10n.wsOauthOpenBrowser, style: const TextStyle(fontWeight: FontWeight.w600)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: AppColors.accentForeground(isDark, primary),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: data.authUrl));
                    if (!mounted) return;
                    setState(() => _copiedUrl = true);
                    Future<void>.delayed(const Duration(seconds: 2), () {
                      if (mounted) setState(() => _copiedUrl = false);
                    });
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textSecondary,
                    side: BorderSide(color: border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  child: Text(_copiedUrl ? context.l10n.chatCodeCopied : context.l10n.wsOauthCopyLink, style: const TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              isLocalhostCallback
                  ? context.l10n.wsOauthStep2Localhost
                  : context.l10n.wsOauthStep2Code,
              style: TextStyle(fontSize: 12, color: textSecondary, height: 1.4),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _inputCtrl,
              maxLines: 2,
              minLines: 1,
              style: TextStyle(fontSize: 12.5, fontFamily: 'monospace', color: textPrimary),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: bg,
                hintText: isLocalhostCallback
                    ? 'http://127.0.0.1:xxxx/callback?code=...'
                    : context.l10n.wsOauthPasteHint,
                hintStyle: TextStyle(fontSize: 12, color: textTertiary),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: hairline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: hairline),
                ),
              ),
            ),
          ],
          if (_submitting && widget.submittingMessage != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(strokeWidth: 1.8, color: primary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.submittingMessage!,
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ),
              ],
            ),
          ],
          if (_errorText != null && _errorText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_errorText!, style: TextStyle(fontSize: 12, color: errColor)),
            if (widget.onFallbackManual != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _submitting
                      ? null
                      : () {
                          Navigator.of(context).pop(false);
                          widget.onFallbackManual?.call();
                        },
                  icon: const Icon(Icons.terminal_rounded, size: 15),
                  label: Text(context.l10n.wsOauthFallbackTerminal, style: const TextStyle(fontSize: 12.5)),
                ),
              ),
            ],
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textSecondary,
                    side: BorderSide(color: border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: Text(context.l10n.commonCancel),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: (_loading || _submitting || data == null || !data.ok) ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: AppColors.accentForeground(isDark, primary),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black54),
                        )
                      : Text(context.l10n.wsOauthFinishBtn, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
