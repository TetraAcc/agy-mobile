class OfficialModelOption {
  final String id;
  final String displayName;
  final String group;
  final String thinkingBadge;
  final String icon;
  final String iconUrl;
  final double? remainingFraction;
  final String resetTime;
  final bool isDefault;

  const OfficialModelOption({
    required this.id,
    required this.displayName,
    required this.group,
    this.thinkingBadge = "",
    this.icon = "⚡",
    this.iconUrl = "",
    this.remainingFraction,
    this.resetTime = "",
    this.isDefault = false,
  });

  static String iconForGroup(String group) {
    switch (group.toLowerCase()) {
      case 'claude':
        return '🧠';
      case 'orchestrator':
        return '🧭';
      case 'gpt':
        return '🌐';
      case 'gemini':
        return '✦';
      default:
        return '⚡';
    }
  }

  factory OfficialModelOption.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString().trim() ?? '';
    final label = (json['label'] ?? json['display_name'])?.toString().trim() ?? '';
    final group = json['group']?.toString().trim() ?? '';
    final tag = (json['tag'] ?? json['thinking_badge'])?.toString().trim() ?? '';
    final remRaw = json['remaining_fraction'] ?? json['remainingFraction'];
    return OfficialModelOption(
      id: id,
      displayName: label.isNotEmpty ? label : formatModelDisplayName(id, const []),
      group: group.isNotEmpty ? group : 'Other',
      thinkingBadge: tag,
      icon: iconForGroup(group),
      iconUrl: (json['icon_url'] ?? json['iconUrl'])?.toString() ?? '',
      remainingFraction: remRaw is num ? remRaw.toDouble() : null,
      resetTime: (json['reset_time'] ?? json['resetTime'])?.toString() ?? '',
      isDefault: json['is_default'] == true,
    );
  }
}

String formatModelDisplayName(String modelId, List<OfficialModelOption> catalog) {
  final clean = modelId.trim();
  if (clean.isEmpty) return '';
  for (final opt in catalog) {
    if (opt.id == clean && opt.displayName.isNotEmpty) {
      return opt.displayName;
    }
  }
  for (final opt in kAllOfficialModels) {
    if (opt.id == clean && opt.displayName.isNotEmpty) {
      return opt.displayName;
    }
  }
  const tierLabels = {
    'xhigh': 'XHigh',
    'high': 'High',
    'medium': 'Medium',
    'low': 'Low',
    'thinking': 'Thinking',
    'tiered': 'Tiered',
  };
  final parts = clean.split('-').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return clean;
  String? trailingTier;
  if (parts.length > 1 && tierLabels.containsKey(parts.last.toLowerCase())) {
    trailingTier = tierLabels[parts.removeLast().toLowerCase()];
  }
  final words = <String>[];
  for (final p in parts) {
    final low = p.toLowerCase();
    if (low == 'gpt') {
      words.add('GPT');
    } else if (low == 'oss') {
      words.add('OSS');
    } else if (low.endsWith('b') && int.tryParse(low.substring(0, low.length - 1)) != null) {
      words.add(low.toUpperCase());
    } else {
      words.add('${p[0].toUpperCase()}${p.substring(1)}');
    }
  }
  final collapsed = <String>[];
  for (var i = 0; i < words.length; i++) {
    if (i + 1 < words.length &&
        int.tryParse(words[i]) != null &&
        int.tryParse(words[i + 1]) != null &&
        words[i + 1].length == 1) {
      collapsed.add('${words[i]}.${words[i + 1]}');
      i += 1;
    } else {
      collapsed.add(words[i]);
    }
  }
  final title = collapsed.join(' ');
  return trailingTier != null ? '$title ($trailingTier)' : title;
}

bool isOrchestratorModel(String modelId, List<OfficialModelOption> catalog) {
  final full = formatModelDisplayName(modelId, catalog).toLowerCase();
  final raw = modelId.trim().toLowerCase();
  return full.contains('orchestrator') || raw.contains('orchestrator');
}

String inferModelBrand(String modelId, List<OfficialModelOption> catalog) {
  final full = formatModelDisplayName(modelId, catalog).toLowerCase();
  final raw = modelId.trim().toLowerCase();
  final combined = '$full $raw';
  if (combined.contains('claude') || combined.contains('opus') || combined.contains('sonnet') || combined.contains('haiku')) {
    return 'claude';
  }
  if (combined.contains('gpt') || combined.contains('openai')) {
    return 'gpt';
  }
  if (combined.contains('gemini') ||
      combined.contains('orchestrator') ||
      combined.contains('neon') ||
      combined.contains('carbon') ||
      combined.contains('hydrogen') ||
      combined.contains('helium') ||
      combined.contains('argon')) {
    return 'gemini';
  }
  return 'other';
}

/// Concise family/model codename for tight lists and composer pills
/// (e.g. "Orchestrator (Neon)" -> "Neon", "Gemini 4 Carbon (High)" -> "Carbon",
/// "Claude Opus 5.5 (Thinking)" -> "Opus 5.5").
String formatCompactFamilyName(String rawName) {
  var name = rawName.trim();
  if (name.isEmpty) return '';
  if (name.toLowerCase() == 'orchestrator') return 'Orchestrator';

  // Unwrap "Orchestrator (Neon)" -> "Neon"
  final orchMatch = RegExp(r'^Orchestrator\s*\(([^)]+)\)$', caseSensitive: false).firstMatch(name);
  if (orchMatch != null) {
    name = orchMatch.group(1)!.trim();
  }

  // Strip trailing effort/thinking parenthetical like "(High)", "(Medium)", "(Thinking)", "(Low)"
  name = name
      .replaceAll(RegExp(r'\s*\((?:XHigh|High|Medium|Low|Thinking|Tiered|Preview)\)\s*$', caseSensitive: false), '')
      .trim();

  // Named codenames: "Gemini 4 Neon" -> "Neon", "Gemini 3.8 Carbon" -> "Carbon", "Gemini 4 Hydrogen" -> "Hydrogen"
  final codenameMatch = RegExp(
    r'^(?:Gemini\s+[\d.]+\s+)?(Neon|Carbon|Hydrogen|Helium|Lithium|Boron|Argon)\b',
    caseSensitive: false,
  ).firstMatch(name);
  if (codenameMatch != null) {
    final cn = codenameMatch.group(1)!;
    return '${cn[0].toUpperCase()}${cn.substring(1).toLowerCase()}';
  }

  // "Claude Opus 5.5" -> "Opus 5.5", "Claude Sonnet 4.6" -> "Sonnet 4.6", "Claude Haiku 4.5" -> "Haiku 4.5"
  final claudeMatch = RegExp(r'^Claude\s+(.+)$', caseSensitive: false).firstMatch(name);
  if (claudeMatch != null) {
    return claudeMatch.group(1)!.trim();
  }

  // "Gemini 3.1 Pro" -> "Pro 3.1", "Gemini 3.1 Flash Lite" -> "Flash Lite"
  final geminiVerMatch = RegExp(r'^Gemini\s+([\d.]+)\s+(.+)$', caseSensitive: false).firstMatch(name);
  if (geminiVerMatch != null) {
    final ver = geminiVerMatch.group(1)!;
    final variant = geminiVerMatch.group(2)!.trim();
    if (variant.split(' ').length == 1) {
      return '$variant $ver';
    }
    return variant;
  }

  // "GPT OSS 120B" -> "GPT-120B"
  final gptOssMatch = RegExp(r'^GPT[\s-]+OSS[\s-]+(\d+[A-Z])$', caseSensitive: false).firstMatch(name);
  if (gptOssMatch != null) {
    return 'GPT-${gptOssMatch.group(1)!.toUpperCase()}';
  }

  return name;
}

/// Concise model name for tight mobile/desktop composer pills
/// (e.g. "Orchestrator (Neon)" -> "Neon", "Gemini 4 Carbon (High)" -> "Carbon",
/// "Claude Opus 5.5 (Thinking)" -> "Opus 5.5").
String formatCompactModelName(String modelId, List<OfficialModelOption> catalog) {
  final display = formatModelDisplayName(modelId, catalog);
  if (display.trim().isEmpty) return '';
  return formatCompactFamilyName(display);
}

String formatModeShortLabel(String mode, {String localeCode = 'zh'}) {
  if (localeCode == 'en') {
    switch (mode) {
      case 'plan':
        return 'Plan';
      case 'accept-edits':
        return 'Edit';
      case 'turbo':
        return 'Turbo';
      default:
        return 'Auto';
    }
  }
  if (localeCode == 'ja') {
    switch (mode) {
      case 'plan':
        return 'プラン';
      case 'accept-edits':
        return '編集許可';
      case 'turbo':
        return 'ターボ';
      default:
        return '自動';
    }
  }
  switch (mode) {
    case 'plan':
      return '规划';
    case 'accept-edits':
      return '改码';
    case 'turbo':
      return '极速';
    default:
      return '自动';
  }
}

String formatEffortShortLabel(String effort, {String localeCode = 'zh'}) {
  if (localeCode == 'en') {
    switch (effort) {
      case 'low':
        return 'Low';
      case 'medium':
        return 'Med';
      case 'high':
        return 'High';
      case 'xhigh':
      case 'max':
        return 'Max';
      default:
        return 'Default';
    }
  }
  if (localeCode == 'ja') {
    switch (effort) {
      case 'low':
        return '低';
      case 'medium':
        return '中';
      case 'high':
        return '高';
      case 'xhigh':
      case 'max':
        return '最高';
      default:
        return '既定';
    }
  }
  switch (effort) {
    case 'low':
      return '低';
    case 'medium':
      return '中';
    case 'high':
      return '高';
    case 'xhigh':
    case 'max':
      return '最高';
    default:
      return '默认';
  }
}

const List<OfficialModelOption> kAllOfficialModels = [
  OfficialModelOption(
    id: "gemini-4-neon-high",
    displayName: "Gemini 4 Neon (High)",
    group: "Gemini",
    thinkingBadge: "New",
    icon: "✦",
    isDefault: true,
  ),
  OfficialModelOption(
    id: "gemini-4-hydrogen-medium",
    displayName: "Gemini 4 Hydrogen (Medium)",
    group: "Gemini",
    thinkingBadge: "New",
    icon: "✦",
  ),
  OfficialModelOption(
    id: "gemini-4-hydrogen-low",
    displayName: "Gemini 4 Hydrogen (Low)",
    group: "Gemini",
    thinkingBadge: "Fast",
    icon: "✦",
  ),
  OfficialModelOption(
    id: "claude-sonnet-5-5-medium",
    displayName: "Claude Sonnet 5.5 (Medium)",
    group: "Claude",
    thinkingBadge: "New",
    icon: "🧠",
  ),
  OfficialModelOption(
    id: "claude-opus-5-5-medium",
    displayName: "Claude Opus 5.5 (Medium)",
    group: "Claude",
    thinkingBadge: "New",
    icon: "🧠",
  ),
  OfficialModelOption(
    id: "gemini-3.8-flash-high",
    displayName: "Gemini 3.8 Flash (High)",
    group: "Gemini",
    thinkingBadge: "High",
    icon: "⚡",
  ),
  OfficialModelOption(
    id: "gpt-oss-120b-medium",
    displayName: "GPT-OSS 120B (Medium)",
    group: "GPT",
    thinkingBadge: "120B",
    icon: "🌐",
  ),
];
