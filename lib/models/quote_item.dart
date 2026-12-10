/// A text excerpt quoted or annotated from anywhere in the app (chat messages,
/// code blocks, diff review, file viewer, tool output) and staged in the
/// unified composer dock before sending to the Agent.
class QuoteDraftItem {
  final String id;
  final String source;
  final String excerpt;
  final String note;

  const QuoteDraftItem({
    required this.id,
    required this.source,
    required this.excerpt,
    this.note = '',
  });

  bool get hasNote => note.trim().isNotEmpty;

  QuoteDraftItem copyWith({
    String? source,
    String? excerpt,
    String? note,
  }) {
    return QuoteDraftItem(
      id: id,
      source: source ?? this.source,
      excerpt: excerpt ?? this.excerpt,
      note: note ?? this.note,
    );
  }

  /// Formats staged quotes/annotations together with an optional user message
  /// into a clean, structured Markdown prompt for the Agent.
  static String formatForPrompt(
    List<QuoteDraftItem> items, {
    String userMessage = '',
  }) {
    final trimmedUser = userMessage.trim();
    if (items.isEmpty) return trimmedUser;

    final buf = StringBuffer();
    if (items.length == 1) {
      final item = items.first;
      final cleanSource = item.source.trim();
      if (cleanSource.isNotEmpty) {
        buf.writeln('引用来源：$cleanSource');
      }
      buf.writeln(_quoteBlock(item.excerpt));
      if (item.hasNote) {
        buf.writeln('批注：${item.note.trim()}');
      }
    } else {
      buf.writeln('以下是引用的上下文与标注（共 ${items.length} 条）：');
      buf.writeln();
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final cleanSource = item.source.trim().isNotEmpty ? item.source.trim() : '选中内容';
        buf.writeln('[${i + 1}] 来源：$cleanSource');
        buf.writeln(_quoteBlock(item.excerpt));
        if (item.hasNote) {
          buf.writeln('批注：${item.note.trim()}');
        }
        buf.writeln();
      }
    }

    if (trimmedUser.isNotEmpty) {
      if (!buf.toString().endsWith('\n\n')) {
        buf.writeln();
      }
      buf.write(trimmedUser);
    }
    return buf.toString().trim();
  }

  static String _quoteBlock(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '>';
    final lines = trimmed.split('\n');
    final clipped = lines.length > 18
        ? [...lines.take(18), '...（已省略 ${lines.length - 18} 行）']
        : lines;
    return clipped.map((l) => '> $l').join('\n');
  }
}
