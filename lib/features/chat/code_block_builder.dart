import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:flutter_highlight/themes/atom-one-light.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:highlight/highlight.dart' show Node, highlight;
import 'package:markdown/markdown.dart' as md;

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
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
  bool _copied = false;

  void _handleCopy() {
    Clipboard.setData(ClipboardData(text: widget.code));
    setState(() => _copied = true);
    HapticFeedback.lightImpact();
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Map<String, TextStyle> _buildSeamlessHighlightTheme() {
    final base = widget.isDark ? atomOneDarkTheme : atomOneLightTheme;
    final rootStyle = base['root'];
    return {
      ...base,
      'root': TextStyle(
        color: rootStyle?.color ?? (widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
        backgroundColor: Colors.transparent,
      ),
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

  TextSpan _buildSelectableHighlightedSpan(TextStyle baseStyle) {
    final theme = _buildSeamlessHighlightTheme();
    final rootColor = theme['root']?.color ??
        (widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155));
    final mergedStyle = baseStyle.copyWith(color: rootColor);
    final normalizedCode = widget.code.replaceAll('\t', '  ');
    try {
      final lang = widget.language.trim().toLowerCase();
      final result = highlight.parse(
        normalizedCode,
        language: lang.isEmpty ? null : lang,
        autoDetection: lang.isEmpty,
      );
      final nodes = result.nodes;
      if (nodes != null && nodes.isNotEmpty) {
        return TextSpan(
          style: mergedStyle,
          children: _convertHighlightNodes(nodes, theme),
        );
      }
    } catch (_) {
      // Unknown language fallback: plain selectable text with base style.
    }
    return TextSpan(text: normalizedCode, style: mergedStyle);
  }

  @override
  Widget build(BuildContext context) {
    final displayLang = widget.language.isEmpty ? 'CODE' : widget.language.toUpperCase();
    final headerBg = widget.isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final bodyBg = widget.isDark ? AppColors.darkCodeBg : AppColors.lightCodeBg;
    final borderColor = widget.isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final mutedText = widget.isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final statusOk = AppColors.statusGreen(widget.isDark);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: bodyBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: headerBg,
              border: Border(bottom: BorderSide(color: borderColor, width: 0.9)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          _copied ? '已复制' : '复制',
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
          LayoutBuilder(
            builder: (context, constraints) {
              final trimmedQuery = widget.highlightQuery.trim();
              final hasCodeMatch = trimmedQuery.isNotEmpty &&
                  widget.code.toLowerCase().contains(trimmedQuery.toLowerCase());
              final bodyFallbacks =
                  Theme.of(context).textTheme.bodyMedium?.fontFamilyFallback ?? const <String>[];
              final codeTextStyle = TextStyle(
                fontFamily: AppFonts.codeFontFamily,
                fontFamilyFallback: <String>[
                  ...AppFonts.codeFallbacks,
                  for (final f in bodyFallbacks)
                    if (!AppFonts.codeFallbacks.contains(f)) f,
                ],
                fontSize: 13,
                height: 1.55,
                letterSpacing: 0.0,
              );
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: hasCodeMatch
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: SelectableText.rich(
                            buildHighlightedTextSpan(
                              text: widget.code,
                              query: trimmedQuery,
                              baseStyle: codeTextStyle.copyWith(
                                color: widget.isDark
                                    ? const Color(0xFFE2E8F0)
                                    : const Color(0xFF334155),
                              ),
                              isDark: widget.isDark,
                              isFocused: widget.isFocusedMatch,
                            ),
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: SelectableText.rich(
                            _buildSelectableHighlightedSpan(
                              codeTextStyle.copyWith(fontSize: 12.5),
                            ),
                          ),
                        ),
                ),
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
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final textContent = element.textContent;
    final className = element.attributes['class'] ?? '';
    final isBlock = textContent.contains('\n') || className.startsWith('language-');
    if (!isBlock) {
      final trimmedQuery = highlightQuery.trim();
      if (trimmedQuery.isNotEmpty &&
          textContent.toLowerCase().contains(trimmedQuery.toLowerCase())) {
        final baseStyle = preferredStyle ??
            TextStyle(
              backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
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
