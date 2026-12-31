import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:flutter_highlight/themes/atom-one-light.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:highlight/highlight.dart' show Node, highlight;
import 'package:markdown/markdown.dart' as md;

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/utils/search_highlight_utils.dart';

class CodeBlockWidget extends StatefulWidget {
  final String code;
  final String language;
  final bool isDark;
  final String highlightQuery;
  final bool isFocusedMatch;

  const CodeBlockWidget({
    super.key,
    required this.code,
    required this.language,
    required this.isDark,
    this.highlightQuery = '',
    this.isFocusedMatch = false,
  });

  @override
  State<CodeBlockWidget> createState() => _CodeBlockWidgetState();
}

class _CodeBlockWidgetState extends State<CodeBlockWidget> {
  static const int _maxAstCacheEntries = 96;
  static const int _maxCacheableCodeLength = 65536;
  static const int _collapseLineThreshold = 28;
  static const double _collapsedMaxHeight = 320.0;
  static final LinkedHashMap<String, List<Node>?> _parsedAstCache =
      LinkedHashMap<String, List<Node>?>();

  bool _copied = false;
  bool _expanded = false;
  Object? _cachedSpanSignature;
  TextSpan? _cachedSpan;

  static List<Node>? _parseCachedHighlightNodes(String normalizedCode, String lang) {
    final canCache = normalizedCode.length <= _maxCacheableCodeLength;
    final cacheKey = '$lang\x00$normalizedCode';
    if (canCache && _parsedAstCache.containsKey(cacheKey)) {
      final hit = _parsedAstCache.remove(cacheKey);
      _parsedAstCache[cacheKey] = hit;
      return hit;
    }
    List<Node>? parsed;
    try {
      final result = highlight.parse(
        normalizedCode,
        language: lang.isEmpty ? null : lang,
        autoDetection: lang.isEmpty,
      );
      parsed = result.nodes;
    } catch (_) {
      parsed = null;
    }
    if (canCache) {
      if (_parsedAstCache.length >= _maxAstCacheEntries) {
        _parsedAstCache.remove(_parsedAstCache.keys.first);
      }
      _parsedAstCache[cacheKey] = parsed;
    }
    return parsed;
  }

  void _handleCopy() {
    Clipboard.setData(ClipboardData(text: widget.code));
    setState(() => _copied = true);
    HapticFeedback.lightImpact();
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Map<String, TextStyle> _buildSeamlessHighlightTheme(AppSurfaceTokens tokens) {
    final base = widget.isDark ? atomOneDarkTheme : atomOneLightTheme;
    final syn = tokens.syntax;
    final keyStyle = TextStyle(color: syn.key);
    final strStyle = TextStyle(color: syn.string);
    final numStyle = TextStyle(color: syn.number);
    final commentStyle = TextStyle(color: syn.comment, fontStyle: FontStyle.italic);
    return {
      ...base,
      'root': TextStyle(
        color: syn.plain,
        backgroundColor: Colors.transparent,
      ),
      'keyword': keyStyle,
      'selector-tag': keyStyle,
      'section': keyStyle,
      'title': keyStyle,
      'built_in': keyStyle,
      'attribute': keyStyle,
      'attr': keyStyle,
      'name': keyStyle,
      'tag': keyStyle,
      'meta': keyStyle,
      'string': strStyle,
      'regexp': strStyle,
      'symbol': strStyle,
      'bullet': strStyle,
      'addition': strStyle,
      'number': numStyle,
      'literal': numStyle,
      'type': numStyle,
      'variable': numStyle,
      'template-variable': numStyle,
      'params': numStyle,
      'comment': commentStyle,
      'quote': commentStyle,
    };
  }

  List<TextSpan> _convertHighlightNodes(
    List<Node> nodes,
    Map<String, TextStyle> theme,
  ) {
    final spans = <TextSpan>[];
    var currentSpans = spans;
    final stack = <List<TextSpan>>[];

    void traverse(Node node) {
      if (node.value != null) {
        currentSpans.add(
          node.className == null
              ? TextSpan(text: node.value)
              : TextSpan(text: node.value, style: theme[node.className!]),
        );
      } else if (node.children != null && node.children!.isNotEmpty) {
        final tmp = <TextSpan>[];
        currentSpans.add(TextSpan(children: tmp, style: theme[node.className!]));
        stack.add(currentSpans);
        currentSpans = tmp;
        for (final child in node.children!) {
          traverse(child);
        }
        currentSpans = stack.isEmpty ? spans : stack.removeLast();
      }
    }

    for (final node in nodes) {
      traverse(node);
    }
    return spans;
  }

  void _flattenHighlightLeaves(
    List<Node> nodes,
    Map<String, TextStyle> theme,
    List<({String text, TextStyle? style})> out, [
    TextStyle? inheritedStyle,
  ]) {
    for (final node in nodes) {
      final nodeStyle = node.className != null ? theme[node.className!] : null;
      final effectiveStyle = inheritedStyle == null
          ? nodeStyle
          : (nodeStyle != null ? inheritedStyle.merge(nodeStyle) : inheritedStyle);
      if (node.value != null && node.value!.isNotEmpty) {
        out.add((text: node.value!, style: effectiveStyle));
      } else if (node.children != null && node.children!.isNotEmpty) {
        _flattenHighlightLeaves(node.children!, theme, out, effectiveStyle);
      }
    }
  }

  TextSpan _overlaySearchOnSyntaxLeaves({
    required List<({String text, TextStyle? style})> leaves,
    required String fullText,
    required String query,
    required TextStyle mergedStyle,
  }) {
    final lowerText = fullText.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final matches = <({int start, int end})>[];
    var searchCursor = 0;
    while (true) {
      final idx = lowerText.indexOf(lowerQuery, searchCursor);
      if (idx < 0) break;
      matches.add((start: idx, end: idx + query.length));
      searchCursor = idx + query.length;
    }
    if (matches.isEmpty) {
      return TextSpan(
        style: mergedStyle,
        children: [
          for (final leaf in leaves) TextSpan(text: leaf.text, style: leaf.style),
        ],
      );
    }

    final highlightBg = SearchHighlightColors.background(
      isDark: widget.isDark,
      isFocused: widget.isFocusedMatch,
    );
    final highlightFg = SearchHighlightColors.foreground(
      isDark: widget.isDark,
      isFocused: widget.isFocusedMatch,
    );
    final highlightWeight = widget.isFocusedMatch ? FontWeight.w700 : FontWeight.w600;

    final spans = <TextSpan>[];
    var globalPos = 0;
    var matchIdx = 0;

    for (final leaf in leaves) {
      final leafText = leaf.text;
      final leafLen = leafText.length;
      final leafStart = globalPos;
      final leafEnd = leafStart + leafLen;
      globalPos = leafEnd;

      while (matchIdx < matches.length && matches[matchIdx].end <= leafStart) {
        matchIdx++;
      }

      var localPos = 0;
      var scanMatchIdx = matchIdx;
      while (localPos < leafLen && scanMatchIdx < matches.length) {
        final m = matches[scanMatchIdx];
        if (m.start >= leafEnd) break;
        final segStart = (m.start - leafStart).clamp(0, leafLen);
        final segEnd = (m.end - leafStart).clamp(0, leafLen);
        if (segStart > localPos) {
          spans.add(
            TextSpan(
              text: leafText.substring(localPos, segStart),
              style: leaf.style,
            ),
          );
        }
        if (segEnd > segStart) {
          final baseLeafStyle = leaf.style ?? mergedStyle;
          spans.add(
            TextSpan(
              text: leafText.substring(segStart, segEnd),
              style: baseLeafStyle.copyWith(
                backgroundColor: highlightBg,
                color: highlightFg,
                fontWeight: highlightWeight,
              ),
            ),
          );
        }
        localPos = segEnd;
        if (m.end <= leafEnd) {
          scanMatchIdx++;
        } else {
          break;
        }
      }
      if (localPos < leafLen) {
        spans.add(
          TextSpan(
            text: leafText.substring(localPos),
            style: leaf.style,
          ),
        );
      }
    }

    return TextSpan(style: mergedStyle, children: spans);
  }

  TextSpan _buildSelectableHighlightedSpan(
    AppSurfaceTokens tokens,
    TextStyle baseStyle,
    String trimmedQuery,
  ) {
    final fallbacksSig = (baseStyle.fontFamilyFallback ?? const <String>[]).join(',');
    final sig = (
      widget.code,
      widget.language,
      widget.isDark,
      tokens.style,
      tokens.syntax.key.toARGB32(),
      trimmedQuery,
      widget.isFocusedMatch,
      baseStyle.fontFamily,
      fallbacksSig,
    );
    if (_cachedSpan != null && _cachedSpanSignature == sig) {
      return _cachedSpan!;
    }

    final theme = _buildSeamlessHighlightTheme(tokens);
    final rootColor = theme['root']?.color ?? tokens.syntax.plain;
    final mergedStyle = baseStyle.copyWith(color: rootColor);
    final normalizedCode = widget.code.replaceAll('\t', '  ');
    final lang = widget.language.trim().toLowerCase();
    final nodes = _parseCachedHighlightNodes(normalizedCode, lang);
    final hasCodeMatch = trimmedQuery.isNotEmpty &&
        normalizedCode.toLowerCase().contains(trimmedQuery.toLowerCase());

    TextSpan built;
    if (nodes != null && nodes.isNotEmpty) {
      if (hasCodeMatch) {
        final leaves = <({String text, TextStyle? style})>[];
        _flattenHighlightLeaves(nodes, theme, leaves);
        final joinedLen = leaves.fold<int>(0, (sum, e) => sum + e.text.length);
        if (joinedLen == normalizedCode.length) {
          built = _overlaySearchOnSyntaxLeaves(
            leaves: leaves,
            fullText: normalizedCode,
            query: trimmedQuery,
            mergedStyle: mergedStyle,
          );
        } else {
          built = buildHighlightedTextSpan(
            text: normalizedCode,
            query: trimmedQuery,
            baseStyle: mergedStyle,
            isDark: widget.isDark,
            isFocused: widget.isFocusedMatch,
          );
        }
      } else {
        built = TextSpan(
          style: mergedStyle,
          children: _convertHighlightNodes(nodes, theme),
        );
      }
    } else if (hasCodeMatch) {
      built = buildHighlightedTextSpan(
        text: normalizedCode,
        query: trimmedQuery,
        baseStyle: mergedStyle,
        isDark: widget.isDark,
        isFocused: widget.isFocusedMatch,
      );
    } else {
      built = TextSpan(text: normalizedCode, style: mergedStyle);
    }

    _cachedSpanSignature = sig;
    _cachedSpan = built;
    return built;
  }

  @override
  Widget build(BuildContext context) {
    final displayLang = widget.language.isEmpty ? 'CODE' : widget.language.toUpperCase();
    final tokens = context.surfaces;
    final headerBg = tokens.cardBg;
    final bodyBg = tokens.codeBg;
    final borderColor = tokens.hairline;
    final mutedText = tokens.textSecondary;
    final tertiaryText = tokens.textTertiary;
    final statusOk = AppColors.statusGreen(widget.isDark);
    final primary = Theme.of(context).colorScheme.primary;
    final lineCount = widget.code.isEmpty ? 0 : ('\n'.allMatches(widget.code).length + 1);
    final trimmedQuery = widget.highlightQuery.trim();
    final hasCodeMatch =
        trimmedQuery.isNotEmpty && widget.code.toLowerCase().contains(trimmedQuery.toLowerCase());
    final canCollapse = lineCount > _collapseLineThreshold && !hasCodeMatch;
    final isCollapsed = canCollapse && !_expanded;

    final isHeaderless = tokens.useHeaderlessCodeBlocks;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: bodyBg,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: tokens.showStructuralBorders
            ? Border.all(color: tokens.structuralBorder, width: 1.0)
            : null,
        boxShadow: tokens.cardShadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isHeaderless)
            SelectionContainer.disabled(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 10, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      lineCount >= 10
                          ? '$displayLang${context.l10n.chatCodeLinesSuffix(lineCount)}'
                          : displayLang,
                      style: TextStyle(
                        fontFamily: AppFonts.codeFontFamily,
                        fontFamilyFallback: AppFonts.codeFallbacks,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                        color: tertiaryText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: _handleCopy,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: tokens.cardBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: borderColor, width: 0.7),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _copied ? Icons.check_rounded : Icons.copy_rounded,
                              size: 12,
                              color: _copied ? statusOk : mutedText,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _copied ? context.l10n.chatCodeCopied : context.l10n.commonCopy,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: _copied ? statusOk : mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SelectionContainer.disabled(
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: headerBg,
                  border: Border(bottom: BorderSide(color: borderColor, width: 0.9)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayLang,
                          style: TextStyle(
                            fontFamily: AppFonts.codeFontFamily,
                            fontFamilyFallback: AppFonts.codeFallbacks,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.0,
                            color: mutedText,
                          ),
                        ),
                        if (lineCount >= 10)
                          Text(
                            context.l10n.chatCodeLinesSuffix(lineCount),
                            style: TextStyle(
                              fontFamily: AppFonts.codeFontFamily,
                              fontFamilyFallback: AppFonts.codeFallbacks,
                              fontSize: 11,
                              color: tertiaryText,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                      ],
                    ),
                    InkWell(
                      onTap: _handleCopy,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _copied ? Icons.check_rounded : Icons.copy_rounded,
                              size: 13,
                              color: _copied ? statusOk : mutedText,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _copied ? context.l10n.chatCodeCopied : context.l10n.commonCopy,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: _copied ? statusOk : mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final bodyFallbacks =
                  Theme.of(context).textTheme.bodyMedium?.fontFamilyFallback ?? const <String>[];
              final codeTextStyle = TextStyle(
                fontFamily: AppFonts.codeFontFamily,
                fontFamilyFallback: <String>[
                  ...AppFonts.codeFallbacks,
                  for (final f in bodyFallbacks)
                    if (!AppFonts.codeFallbacks.contains(f)) f,
                ],
                fontSize: 12.5,
                height: 1.55,
                letterSpacing: 0.0,
              );
              final codeScrollView = SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isHeaderless ? 16 : 14,
                      isHeaderless ? 6 : 12,
                      isHeaderless ? 16 : 14,
                      isCollapsed ? 40 : (isHeaderless ? 14 : 12),
                    ),
                    child: Text.rich(
                      _buildSelectableHighlightedSpan(tokens, codeTextStyle, trimmedQuery),
                    ),
                  ),
                ),
              );

              if (!canCollapse) {
                return codeScrollView;
              }

              return Stack(
                children: [
                  if (isCollapsed)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: _collapsedMaxHeight),
                      child: ClipRect(
                        child: SingleChildScrollView(
                          physics: const NeverScrollableScrollPhysics(),
                          child: codeScrollView,
                        ),
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        codeScrollView,
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Center(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => setState(() => _expanded = false),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                decoration: BoxDecoration(
                                  color: tokens.cardBg,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: borderColor, width: 0.9),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.unfold_less_rounded, size: 14, color: mutedText),
                                    const SizedBox(width: 4),
                                    Text(
                                      context.l10n.chatCodeCollapse,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                        color: mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (isCollapsed)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.only(top: 34, bottom: 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              bodyBg.withValues(alpha: 0.0),
                              bodyBg.withValues(alpha: 0.88),
                              bodyBg,
                            ],
                          ),
                        ),
                        child: Center(
                          child: InkWell(
                            key: const ValueKey('code_block_expand_btn'),
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => setState(() => _expanded = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: tokens.elevatedBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: tokens.hairlineStrong,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: widget.isDark ? 0.35 : 0.08),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.unfold_more_rounded, size: 14, color: primary),
                                  const SizedBox(width: 5),
                                  Text(
                                    context.l10n.chatCodeExpandAll(lineCount),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class CodeElementBuilder extends MarkdownElementBuilder {
  final bool isDark;
  final String highlightQuery;
  final bool isFocusedMatch;

  CodeElementBuilder({
    required this.isDark,
    this.highlightQuery = '',
    this.isFocusedMatch = false,
  });

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final textContent = element.textContent;
    final className = element.attributes['class'] ?? '';
    final isBlock = textContent.contains('\n') || className.startsWith('language-');
    if (!isBlock) {
      final trimmedQuery = highlightQuery.trim();
      if (trimmedQuery.isNotEmpty &&
          textContent.toLowerCase().contains(trimmedQuery.toLowerCase())) {
        final baseStyle = preferredStyle ??
            TextStyle(
              backgroundColor: AppColors.inlineCodeBg(isDark),
              color: context.surfaces.textPrimary,
              fontFamily: AppFonts.codeFontFamily,
              fontFamilyFallback: AppFonts.codeFallbacks,
              fontSize: 12.5,
              letterSpacing: 0.0,
            );
        return Text.rich(
          buildHighlightedTextSpan(
            text: textContent,
            query: trimmedQuery,
            baseStyle: baseStyle,
            isDark: isDark,
            isFocused: isFocusedMatch,
          ),
        );
      }
      return null;
    }
    var language = '';
    if (className.startsWith('language-')) {
      language = className.replaceFirst('language-', '').trim();
    }
    final cleanCode =
        textContent.endsWith('\n') ? textContent.substring(0, textContent.length - 1) : textContent;
    return CodeBlockWidget(
      code: cleanCode,
      language: language,
      isDark: isDark,
      highlightQuery: highlightQuery,
      isFocusedMatch: isFocusedMatch,
    );
  }
}
