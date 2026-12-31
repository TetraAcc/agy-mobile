import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/utils/latex_math_converter.dart';
import '../../core/utils/search_highlight_utils.dart';
import 'code_block_builder.dart';
import 'image_lightbox_dialog.dart';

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

class _LatexBlockSyntax extends md.BlockSyntax {
  static final RegExp _openPattern = RegExp(r'^[ ]{0,3}(\$\$|(?<!\\)\\\[)(.*)$');

  @override
  RegExp get pattern => _openPattern;

  const _LatexBlockSyntax();

  @override
  bool canParse(md.BlockParser parser) {
    final m = _openPattern.firstMatch(parser.current.content);
    if (m == null) return false;
    final openDelim = m.group(1)!;
    final closeDelim = openDelim == r'$$' ? r'$$' : r'\]';
    final rest = (m.group(2) ?? '').trimRight();
    if (rest.endsWith(closeDelim) && rest.length >= closeDelim.length) {
      final body = rest.substring(0, rest.length - closeDelim.length).trim();
      if (body.isEmpty) return false;
      if (openDelim != r'$$' && !LatexMathConverter.looksLikeMathBody(body)) {
        return false;
      }
      return true;
    }
    if (rest.contains(closeDelim)) return false;
    for (var i = 1; i <= 200; i++) {
      final line = parser.peek(i);
      if (line == null) return false;
      if (line.content.trimRight().endsWith(closeDelim)) return true;
    }
    return false;
  }

  @override
  md.Node? parse(md.BlockParser parser) {
    final m = _openPattern.firstMatch(parser.current.content);
    if (m == null) return null;
    final openDelim = m.group(1)!;
    final closeDelim = openDelim == r'$$' ? r'$$' : r'\]';
    final rest = (m.group(2) ?? '').trimRight();

    if (rest.endsWith(closeDelim) && rest.length >= closeDelim.length) {
      final body = rest.substring(0, rest.length - closeDelim.length).trim();
      parser.advance();
      return md.Element('p', [
        md.Element('latex', [md.Text(body)])..attributes['display'] = 'block',
      ]);
    }

    final lines = <String>[];
    if (rest.isNotEmpty) lines.add(rest);
    parser.advance();

    while (!parser.isDone) {
      final raw = parser.current.content;
      final trimmedRight = raw.trimRight();
      if (trimmedRight.endsWith(closeDelim)) {
        final tail = trimmedRight
            .substring(0, trimmedRight.length - closeDelim.length)
            .trimRight();
        if (tail.isNotEmpty) lines.add(tail);
        parser.advance();
        break;
      }
      lines.add(raw);
      parser.advance();
    }

    final body = lines.join('\n').trim();
    return md.Element('p', [
      md.Element('latex', [md.Text(body)])..attributes['display'] = 'block',
    ]);
  }
}

class _DoubleDollarInlineSyntax extends md.InlineSyntax {
  _DoubleDollarInlineSyntax() : super(r'\$\$([^\n]+?)\$\$');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final body = (match.group(1) ?? '').trim();
    if (body.isEmpty) return false;
    final el = md.Element('latex', [md.Text(body)])
      ..attributes['display'] = 'block';
    parser.addNode(el);
    return true;
  }
}

class _ParenBracketInlineMathSyntax extends md.InlineSyntax {
  _ParenBracketInlineMathSyntax()
      : super(r'(?<!\\)\\\(([^\n]+?)(?<!\\)\\\)|(?<!\\)\\\[([^\n]+?)(?<!\\)\\\]');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final isBracket = match.group(1) == null;
    final body = (match.group(1) ?? match.group(2) ?? '').trim();
    if (body.isEmpty || !LatexMathConverter.looksLikeMathBody(body)) {
      return false;
    }
    final el = md.Element('latex', [md.Text(body)])
      ..attributes['display'] = isBracket ? 'block' : 'inline';
    parser.addNode(el);
    return true;
  }
}

class _DollarInlineSyntax extends md.InlineSyntax {
  _DollarInlineSyntax()
      : super(
          r'(?<![\\\$])\$(?!\s|\$)([^\$\n]*?[^\s\\\$])\$(?![0-9\$])|(?<![\\\$])\$([^\s\$\n])\$(?![0-9\$])',
        );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final body = (match.group(1) ?? match.group(2) ?? '').trim();
    if (body.isEmpty) return false;
    final el = md.Element('latex', [md.Text(body)])
      ..attributes['display'] = 'inline';
    parser.addNode(el);
    return true;
  }
}

class _LatexElementBuilder extends MarkdownElementBuilder {
  final bool isDark;

  _LatexElementBuilder({required this.isDark});

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final tex = element.textContent.trim();
    if (tex.isEmpty) return null;
    final isBlock = element.attributes['display'] == 'block';
    final baseStyle = (parentStyle ?? preferredStyle ?? DefaultTextStyle.of(context).style)
        .copyWith(
      color: context.surfaces.textPrimary,
    );
    final mathWidget = Math.tex(
      tex,
      mathStyle: isBlock ? MathStyle.display : MathStyle.text,
      textStyle: baseStyle,
      onErrorFallback: (_) => Text(
        LatexMathConverter.convertMathExpression(tex),
        style: baseStyle,
      ),
    );
    if (!isBlock) {
      return mathWidget;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: mathWidget,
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

  static final md.ExtensionSet _defaultExtensionSet = md.ExtensionSet(
    [
      const _LatexBlockSyntax(),
      ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
    ],
    [
      _DoubleDollarInlineSyntax(),
      _ParenBracketInlineMathSyntax(),
      _DollarInlineSyntax(),
      ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.surfaces;
    final baseSheet = MarkdownStyleSheet.fromTheme(theme);
    final textPrimary = tokens.textPrimary;
    final textSecondary = tokens.textSecondary;
    final bodyFallbacks = baseSheet.p?.fontFamilyFallback ?? const <String>[];
    final inlineCodeFallbacks = <String>[
      ...AppFonts.codeFallbacks,
      for (final f in bodyFallbacks)
        if (!AppFonts.codeFallbacks.contains(f)) f,
    ];
    final trimmedQuery = highlightQuery.trim();
    final hasSearchMatch = trimmedQuery.isNotEmpty &&
        text.toLowerCase().contains(trimmedQuery.toLowerCase());
    final extensionSet = hasSearchMatch
        ? md.ExtensionSet(
            _defaultExtensionSet.blockSyntaxes,
            [
              ..._defaultExtensionSet.inlineSyntaxes,
              _SearchHighlightInlineSyntax(trimmedQuery),
            ],
          )
        : _defaultExtensionSet;

    return MarkdownBody(
      data: text,
      selectable: false,
      extensionSet: extensionSet,
      builders: {
        'code': CodeElementBuilder(
          isDark: isDark,
          highlightQuery: hasSearchMatch ? trimmedQuery : '',
          isFocusedMatch: isFocusedMatch,
        ),
        'latex': _LatexElementBuilder(isDark: isDark),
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
        final trimmed = href.trim();
        final lower = trimmed.toLowerCase();
        if (lower.startsWith('javascript:') || lower.startsWith('data:') || lower.startsWith('vbscript:')) {
          return;
        }
        if (lower.startsWith('http://') ||
            lower.startsWith('https://') ||
            lower.startsWith('mailto:')) {
          onOpenUrl(trimmed);
        } else {
          onDownloadPath(trimmed);
        }
      },
      styleSheet: baseSheet.copyWith(
        blockSpacing: tokens.isEditorial ? 12.0 : 8.0,
        listIndent: 18.0,
        p: baseSheet.p?.copyWith(
          color: textPrimary,
          fontSize: tokens.bodyFontSize,
          height: tokens.bodyLineHeight,
          letterSpacing: 0.0,
        ),
        h1: tokens.headingStyle(
          (baseSheet.h1 ?? const TextStyle()).copyWith(
            color: textPrimary,
            fontSize: tokens.isEditorial ? 20.0 : 18.0,
            fontWeight: FontWeight.w700,
            height: 1.35,
            letterSpacing: -0.2,
          ),
          Theme.of(context),
        ),
        h2: tokens.headingStyle(
          (baseSheet.h2 ?? const TextStyle()).copyWith(
            color: textPrimary,
            fontSize: tokens.isEditorial ? 17.5 : 16.0,
            fontWeight: FontWeight.w600,
            height: 1.35,
            letterSpacing: -0.15,
          ),
          Theme.of(context),
        ),
        h3: tokens.headingStyle(
          (baseSheet.h3 ?? const TextStyle()).copyWith(
            color: textPrimary,
            fontSize: tokens.isEditorial ? 15.5 : 14.5,
            fontWeight: FontWeight.w600,
            height: 1.35,
            letterSpacing: -0.1,
          ),
          Theme.of(context),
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
          color: tokens.linkColor,
          decoration: TextDecoration.underline,
          letterSpacing: 0.0,
        ),
        listBullet: baseSheet.listBullet?.copyWith(
          color: textSecondary,
          fontSize: tokens.bodyFontSize,
          height: tokens.bodyLineHeight,
          letterSpacing: 0.0,
        ),
        blockquote: baseSheet.blockquote?.copyWith(
          color: textSecondary,
          fontSize: tokens.bodyFontSize - 0.5,
          height: tokens.bodyLineHeight,
          letterSpacing: 0.0,
        ),
        blockquotePadding: tokens.isEditorial
            ? const EdgeInsets.fromLTRB(14, 6, 8, 6)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        blockquoteDecoration: tokens.isEditorial
            ? BoxDecoration(
                color: tokens.cardBg,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                border: Border(
                  left: BorderSide(
                    color: tokens.styleAccent.withValues(alpha: 0.55),
                    width: 2.5,
                  ),
                ),
              )
            : BoxDecoration(
                color: tokens.cardBg,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                border: Border(
                  left: BorderSide(
                    color: tokens.structuralBorder,
                    width: 3,
                  ),
                ),
              ),
        tableBorder: TableBorder.all(
          color: tokens.hairline,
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
              color: tokens.hairline,
              width: 0.8,
            ),
          ),
        ),
        code: (baseSheet.code ?? const TextStyle()).copyWith(
          backgroundColor: tokens.textPrimary.withValues(alpha: isDark ? 0.11 : 0.075),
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
            color: context.surfaces.cardBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: context.surfaces.hairline),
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
                      context.l10n.chatImageNotLoaded(filename),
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
                  label: Text(context.l10n.chatDownloadView, style: const TextStyle(fontSize: 11)),
                ),
            ],
          ),
        );
      },
    );

    final heroTag = 'md_img_${imageUrl}_${alt ?? ''}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openImageLightbox(
              context,
              imageUrl,
              headers,
              displayCaption,
              rawUriStr,
              isNetwork,
              heroTag,
            ),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 450),
              decoration: BoxDecoration(
                color: context.surfaces.shellBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: context.surfaces.hairline,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Hero(tag: heroTag, child: imageWidget),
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
    Object heroTag,
  ) {
    final title = caption.isNotEmpty ? caption : rawPath.split(RegExp(r'[\\/]')).last;
    showImmersiveImageLightbox(
      context,
      imageUrl: imageUrl,
      title: title,
      headers: headers,
      heroTag: heroTag,
      onOpenExternal: () {
        if (isNetwork) {
          onOpenUrl(imageUrl);
        } else if (onOpenMediaExternal != null) {
          onOpenMediaExternal!(rawPath);
        } else {
          onDownloadPath(rawPath);
        }
      },
    );
  }
}
