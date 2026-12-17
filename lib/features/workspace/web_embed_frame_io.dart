import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';

class PlatformWebEmbedFrame extends StatelessWidget {
  final String? htmlContent;
  final String? url;
  final bool isDark;
  final Color primaryColor;
  final int reloadNonce;
  final VoidCallback? onOpenExternal;
  final VoidCallback? onSwitchToSource;
  final VoidCallback? onDownload;

  const PlatformWebEmbedFrame({
    super.key,
    this.htmlContent,
    this.url,
    required this.isDark,
    required this.primaryColor,
    this.reloadNonce = 0,
    this.onOpenExternal,
    this.onSwitchToSource,
    this.onDownload,
  });

  bool get _isHtml => htmlContent != null;

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? const Color(0xFFE4E4E7) : const Color(0xFF18181B);
    final muted = isDark ? Colors.white60 : Colors.black54;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _isHtml ? Icons.web_asset_rounded : Icons.picture_as_pdf_rounded,
                  size: 26,
                  color: primaryColor,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _isHtml ? context.l10n.wsEmbedHtmlTitle : context.l10n.wsEmbedPdfTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _isHtml
                    ? context.l10n.wsEmbedHtmlDesc
                    : context.l10n.wsEmbedDesc,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.5, color: muted),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (onOpenExternal != null)
                    FilledButton.icon(
                      onPressed: onOpenExternal,
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: Text(
                        _isHtml ? context.l10n.wsEmbedOpenBrowser : context.l10n.wsEmbedOpenPdf,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  if (_isHtml && onSwitchToSource != null)
                    OutlinedButton.icon(
                      onPressed: onSwitchToSource,
                      icon: const Icon(Icons.code_rounded, size: 15),
                      label: Text(context.l10n.wsEmbedViewSource, style: const TextStyle(fontSize: 12.5)),
                    ),
                  if (!_isHtml && onDownload != null)
                    OutlinedButton.icon(
                      onPressed: onDownload,
                      icon: const Icon(Icons.download_rounded, size: 15),
                      label: Text(context.l10n.wsEmbedDownloadFile, style: const TextStyle(fontSize: 12.5)),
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
