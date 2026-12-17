/// Unicode-safe string truncation utilities that never split UTF-16 surrogate
/// pairs, variation selectors, or ZWJ emoji sequences.
class TextUtils {
  static bool _isExtendingRune(int r) =>
      r == 0x200D || // Zero-width joiner
      (r >= 0xFE00 && r <= 0xFE0F) || // Variation selectors
      (r >= 0x1F3FB && r <= 0x1F3FF) || // Emoji skin tone modifiers
      (r >= 0x0300 && r <= 0x036F); // Combining diacritical marks

  /// Truncates [text] to at most [maxUnits] Unicode scalar values without
  /// splitting UTF-16 surrogate pairs, appending [ellipsis] when truncated.
  static String truncateSafe(
    String text,
    int maxUnits, {
    String ellipsis = '',
  }) {
    if (maxUnits <= 0) return text.isEmpty ? '' : ellipsis;
    final runes = text.runes.toList(growable: false);
    if (runes.length <= maxUnits) return text;
    var cut = maxUnits;
    while (cut > 0 && (_isExtendingRune(runes[cut]) || runes[cut - 1] == 0x200D)) {
      cut--;
    }
    if (cut == 0) cut = maxUnits;
    return '${String.fromCharCodes(runes.sublist(0, cut))}$ellipsis';
  }

  /// Returns the first Unicode scalar character of [text], or [fallback].
  static String firstCharSafe(String text, {String fallback = ''}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return fallback;
    final it = trimmed.runes.iterator;
    if (!it.moveNext()) return fallback;
    return String.fromCharCode(it.current);
  }
}
