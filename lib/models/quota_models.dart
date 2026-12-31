class QuotaBucket {
  final String bucketId;
  final String displayName;
  final String window;
  final double remainingFraction;
  final bool disabled;
  final String resetTime;

  const QuotaBucket({
    required this.bucketId,
    required this.displayName,
    required this.window,
    required this.remainingFraction,
    this.disabled = false,
    this.resetTime = '',
  });

  factory QuotaBucket.fromJson(Map<String, dynamic> json) {
    return QuotaBucket(
      bucketId: (json['bucket_id'] ?? json['bucketId'])?.toString() ?? '',
      displayName: (json['display_name'] ?? json['displayName'])?.toString() ?? '',
      window: json['window']?.toString() ?? '',
      remainingFraction: ((json['remaining_fraction'] ?? json['remainingFraction']) as num?)?.toDouble() ?? 1.0,
      disabled: json['disabled'] == true,
      resetTime: (json['reset_time'] ?? json['resetTime'])?.toString() ?? '',
    );
  }
}

class QuotaGroup {
  final String displayName;
  final String description;
  final List<QuotaBucket> buckets;

  const QuotaGroup({
    required this.displayName,
    this.description = '',
    this.buckets = const [],
  });

  factory QuotaGroup.fromJson(Map<String, dynamic> json) {
    final rawBuckets = json['buckets'] as List<dynamic>? ?? const [];
    return QuotaGroup(
      displayName: (json['display_name'] ?? json['displayName'])?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      buckets: rawBuckets
          .whereType<Map>()
          .map((e) => QuotaBucket.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class TokenUsageBucket {
  final int inputTokens;
  final int cacheReadTokens;
  final int outputTokens;
  final int thinkingTokens;
  final int turns;

  const TokenUsageBucket({
    this.inputTokens = 0,
    this.cacheReadTokens = 0,
    this.outputTokens = 0,
    this.thinkingTokens = 0,
    this.turns = 0,
  });

  int get totalTokens => inputTokens + cacheReadTokens + outputTokens;

  bool get hasAny => totalTokens > 0 || turns > 0;

  static int _parseInt(dynamic raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim()) ?? 0;
    return 0;
  }

  factory TokenUsageBucket.fromJson(Map<String, dynamic> json) {
    return TokenUsageBucket(
      inputTokens: _parseInt(json['input_tokens'] ?? json['inputTokens']),
      cacheReadTokens:
          _parseInt(json['cache_read_tokens'] ?? json['cacheReadTokens']),
      outputTokens: _parseInt(json['output_tokens'] ?? json['outputTokens']),
      thinkingTokens:
          _parseInt(json['thinking_tokens'] ?? json['thinkingTokens']),
      turns: _parseInt(json['turns']),
    );
  }
}

class TokenUsageSummary {
  final TokenUsageBucket? today;
  final TokenUsageBucket? total;

  const TokenUsageSummary({
    this.today,
    this.total,
  });

  bool get hasAny => (today?.hasAny ?? false) || (total?.hasAny ?? false);

  factory TokenUsageSummary.fromJson(Map<String, dynamic> json) {
    final rawToday = json['today'];
    final rawTotal = json['total'];
    return TokenUsageSummary(
      today: rawToday is Map
          ? TokenUsageBucket.fromJson(Map<String, dynamic>.from(rawToday))
          : null,
      total: rawTotal is Map
          ? TokenUsageBucket.fromJson(Map<String, dynamic>.from(rawTotal))
          : null,
    );
  }
}

class QuotaData {
  final List<QuotaGroup> groups;
  final String description;
  final String accountEmail;
  final String accountTier;
  final String accountMode;
  final TokenUsageSummary? tokenUsage;

  const QuotaData({
    this.groups = const [],
    this.description = '',
    this.accountEmail = '',
    this.accountTier = '',
    this.accountMode = '',
    this.tokenUsage,
  });

  bool get isAgentPlatform {
    final mode = accountMode.trim().toLowerCase();
    if (mode == 'agent_platform') return true;
    return accountTier.trim().toLowerCase().contains('agent platform');
  }

  factory QuotaData.fromJson(Map<String, dynamic> json) {
    final rawGroups = json['groups'] as List<dynamic>? ?? const [];
    final rawTokenUsage = json['token_usage'] ?? json['tokenUsage'];
    return QuotaData(
      groups: rawGroups
          .whereType<Map>()
          .map((e) => QuotaGroup.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      description: json['description']?.toString() ?? '',
      accountEmail: (json['account_email'] ?? json['accountEmail'])?.toString() ?? '',
      accountTier: (json['account_tier'] ?? json['accountTier'])?.toString() ?? '',
      accountMode: (json['account_mode'] ?? json['accountMode'])?.toString() ?? '',
      tokenUsage: rawTokenUsage is Map
          ? TokenUsageSummary.fromJson(Map<String, dynamic>.from(rawTokenUsage))
          : null,
    );
  }
}
