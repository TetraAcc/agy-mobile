import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/utils/latex_math_converter.dart';
import '../../core/utils/search_highlight_utils.dart';
import 'code_block_builder.dart';

class _SearchHighlightInlineSyntax extends md.InlineSyntax {
  _SearchHighlightInlineSyntax(String query)
      : super(RegExp.escape(query), caseSensitive: false);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final matched = match.group(0);
    if (matched == null || matched.isEmpty) return false;
    parser.addNode(md.Element.text('searchmark', matched));
    return true;
  }
}

class _SearchHighlightElementBuilder extends MarkdownElementBuilder {
  final bool isDark;
  final bool isFocusedMatch;

  _SearchHighlightElementBuilder({
    required this.isDark,
    required this.isFocusedMatch,
  });

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final baseStyle = parentStyle ?? preferredStyle ?? const TextStyle();
    return Text.rich(
      TextSpan(
        text: element.textContent,
        style: baseStyle.copyWith(
          backgroundColor: SearchHighlightColors.background(
            isDark: isDark,
            isFocused: isFocusedMatch,
          ),
          color: SearchHighlightColors.foreground(
            isDark: isDark,
            isFocused: isFocusedMatch,
          ),
          fontWeight: isFocusedMatch ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
    );
  }
}

class MarkdownMessageBody extends StatelessWidget {
  final String text;
  final bool isDark;
  final String Function(String rawPath) resolveMediaUrl;
  final Map<String, String>? mediaHeaders;
  final void Function(String url) onOpenUrl;
  final void Function(String rawPath) onDownloadPath;
  final void Function(String rawPath)? onOpenMediaExternal;
  final String highlightQuery;
  final bool isFocusedMatch;

  const MarkdownMessageBody({
    super.key,
    required this.text,
    required this.isDark,
    required this.resolveMediaUrl,
    this.mediaHeaders,
    required this.onOpenUrl,
    required this.onDownloadPath,
    this.onOpenMediaExternal,
    this.highlightQuery = '',
    this.isFocusedMatch = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseSheet = MarkdownStyleSheet.fromTheme(theme);
    final primary = theme.colorScheme.primary;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final bodyFallbacks = baseSheet.p?.fontFamilyFallback ?? const <String>[];
    final inlineCodeFallbacks = <String>[
      ...AppFonts.codeFallbacks,
      for (final f in bodyFallbacks)
        if (!AppFonts.codeFallbacks.contains(f)) f,
    ];
    final normalizedText = LatexMathConverter.normalizeMarkdownMath(text);
    final trimmedQuery = highlightQuery.trim();
    final hasSearchMatch = trimmedQuery.isNotEmpty &&
        normalizedText.toLowerCase().contains(trimmedQuery.toLowerCase());
    final extensionSet = hasSearchMatch
        ? md.ExtensionSet(
            md.ExtensionSet.gitHubFlavored.blockSyntaxes,
            [
              ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
              _SearchHighlightInlineSyntax(trimmedQuery),
            ],
          )
        : md.ExtensionSet.gitHubFlavored;

    return MarkdownBody(
      data: normalizedText,
      selectable: true,
      extensionSet: extensionSet,
      builders: {
        'code': CodeElementBuilder(
          isDark: isDark,
          highlightQuery: hasSearchMatch ? trimmedQuery : '',
          isFocusedMatch: isFocusedMatch,
        ),
        if (hasSearchMatch)
          'searchmark': _SearchHighlightElementBuilder(
            isDark: isDark,
            isFocusedMatch: isFocusedMatch,
          ),
      },
      sizedImageBuilder: (MarkdownImageConfig config) {
        return _buildMarkdownImage(context, config.uri, config.title, config.alt);
      },
      onTapLink: (linkText, href, title) {
        if (href == null || href.isEmpty) return;
        if (href.startsWith('http://') || href.startsWith('https://')) {
          onOpenUrl(href);
        } else {
          onDownloadPath(href);
        }
      },
      styleSheet: baseSheet.copyWith(
        blockSpacing: 8.0,
        listIndent: 18.0,
        p: baseSheet.p?.copyWith(
          color: textPrimary,
          fontSize: 13.5,
          height: 1.52,
          letterSpacing: 0.0,
        ),
        h1: baseSheet.h1?.copyWith(
          color: textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          height: 1.35,
          letterSpacing: -0.2,
        ),
        h2: baseSheet.h2?.copyWith(
          color: textPrimary,
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          height: 1.35,
          letterSpacing: -0.15,
        ),
        h3: baseSheet.h3?.copyWith(
          color: textPrimary,
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          height: 1.35,
          letterSpacing: -0.1,
        ),
        strong: baseSheet.strong?.copyWith(
          color: textPrimary,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.0,
        ),
        em: baseSheet.em?.copyWith(
          color: textSecondary,
          fontStyle: FontStyle.italic,
          letterSpacing: 0.0,
        ),
        a: baseSheet.a?.copyWith(
          color: primary,
          decoration: TextDecoration.underline,
          letterSpacing: 0.0,
        ),
        listBullet: baseSheet.listBullet?.copyWith(
          color: textSecondary,
          fontSize: 13.5,
          height: 1.52,
          letterSpacing: 0.0,
        ),
        blockquote: baseSheet.blockquote?.copyWith(
          color: textSecondary,
          fontSize: 13.5,
          height: 1.5,
          letterSpacing: 0.0,
        ),
        blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        blockquoteDecoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border(
            left: BorderSide(
              color: isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong,
              width: 3,
            ),
          ),
        ),
        tableBorder: TableBorder.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          width: 0.8,
        ),
        tableColumnWidth: const IntrinsicColumnWidth(),
        tableScrollbarThumbVisibility: true,
        tablePadding: const EdgeInsets.only(bottom: 6),
        tableHead: baseSheet.tableHead?.copyWith(
          color: textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.0,
        ),
        tableBody: baseSheet.tableBody?.copyWith(
          color: textSecondary,
          fontSize: 13,
          height: 1.45,
          letterSpacing: 0.0,
        ),
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              width: 0.8,
            ),
          ),
        ),
        code: (baseSheet.code ?? const TextStyle()).copyWith(
          backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
          color: textPrimary,
          fontFamily: AppFonts.codeFontFamily,
          fontFamilyFallback: inlineCodeFallbacks,
          fontSize: 12.5,
          letterSpacing: 0.0,
        ),
      ),
    );
  }

  Widget _buildMarkdownImage(BuildContext context, Uri uri, String? title, String? alt) {
    final rawUriStr = uri.toString();
    final isNetwork = rawUriStr.startsWith('http://') || rawUriStr.startsWith('https://');
    final displayCaption = (title != null && title.isNotEmpty)
        ? title
        : ((alt != null && alt.isNotEmpty) ? alt : '');

    final imageUrl = isNetwork ? rawUriStr : resolveMediaUrl(rawUriStr);
    final headers = isNetwork ? null : mediaHeaders;
    final filename = rawUriStr.split(RegExp(r'[\\/]')).last;

    final imageWidget = Image.network(
      imageUrl,
      headers: headers,
      fit: BoxFit.contain,
      loadingBuilder: (ctx, child, progress) {
        if (progress == null) return child;
        return Container(
          height: 160,
          alignment: Alignment.center,
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              value: progress.expectedTotalBytes != null
                  ? progress.cumulativeBytesLoaded / progress.expectedTotalBytes!
                  : null,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        );
      },
      errorBuilder: (ctx, err, stack) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF222226) : const Color(0xFFF4F4F5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
          ),
          child: Row(
            children: [
              Icon(Icons.broken_image_rounded, size: 20, color: isDark ? Colors.white38 : Colors.black38),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayCaption.isNotEmpty ? displayCaption : filename,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '未直接加载: $filename',
                      style: TextStyle(
                        fontSize: 10,
                        color: isDark ? Colors.white38 : Colors.black45,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (!isNetwork)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => onDownloadPath(rawUriStr),
                  icon: const Icon(Icons.download_rounded, size: 14),
                  label: const Text('下载查看', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
        );
      },
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openImageLightbox(context, imageUrl, headers, displayCaption, rawUriStr, isNetwork),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 450),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF111113) : const Color(0xFFF8F8F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? const Color(0xFF2C2C32) : const Color(0xFFE4E4E7),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: imageWidget,
            ),
          ),
          if (displayCaption.isNotEmpty) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                displayCaption,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.white54 : Colors.black45,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _openImageLightbox(
    BuildContext context,
    String imageUrl,
    Map<String, String>? headers,
    String caption,
    String rawPath,
    bool isNetwork,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(12),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(ctx).size.width * 0.95,
              maxHeight: MediaQuery.of(ctx).size.height * 0.85,
            ),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF111113) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isDark ? const Color(0xFF2C2C32) : const Color(0xFFE4E4E7)),
              boxShadow: const [
                BoxShadow(color: Colors.black54, blurRadius: 24, spreadRadius: 4),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: isDark ? const Color(0xFF222226) : const Color(0xFFF8F8F9),
                  child: Row(
                    children: [
                      Icon(Icons.image_outlined, size: 16, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          caption.isNotEmpty ? caption : rawPath.split(RegExp(r'[\\/]')).last,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: '在新标签页打开原图',
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        onPressed: () {
                          if (isNetwork) {
                            onOpenUrl(imageUrl);
                          } else if (onOpenMediaExternal != null) {
                            onOpenMediaExternal!(rawPath);
                          } else {
                            onDownloadPath(rawPath);
                          }
                        },
                      ),
                      IconButton(
                        tooltip: '关闭',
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
                        headers: headers,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
