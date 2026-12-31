class AssistantWebClassItem {
  final String course;
  final String title;
  final String deadline;
  final String remaining;
  final String status;

  const AssistantWebClassItem({
    required this.course,
    required this.title,
    this.deadline = '',
    this.remaining = '',
    this.status = '',
  });

  factory AssistantWebClassItem.fromJson(Map<String, dynamic> json) {
    return AssistantWebClassItem(
      course: json['course']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      deadline: json['deadline']?.toString() ?? '',
      remaining: json['remaining']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
    );
  }
}

class AssistantEvent {
  final String id;
  final String title;
  final String time;
  final String sourceKind;

  const AssistantEvent({
    required this.id,
    required this.title,
    required this.time,
    this.sourceKind = '',
  });

  factory AssistantEvent.fromJson(Map<String, dynamic> json) {
    return AssistantEvent(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      time: json['time']?.toString() ?? '',
      sourceKind: json['source_kind']?.toString() ?? '',
    );
  }

  String get shortTimeLabel {
    final t = time.trim();
    if (t.length >= 16 && t.contains('T')) {
      return '${t.substring(5, 7)}/${t.substring(8, 10)} ${t.substring(11, 16)}';
    }
    if (t.length >= 10) {
      return '${t.substring(5, 7)}/${t.substring(8, 10)}';
    }
    return t;
  }
}

class AssistantMailAccount {
  final String account;
  final String lastReadSuccess;
  final String lastOrganizeSuccess;

  const AssistantMailAccount({
    required this.account,
    this.lastReadSuccess = '',
    this.lastOrganizeSuccess = '',
  });

  factory AssistantMailAccount.fromJson(Map<String, dynamic> json) {
    return AssistantMailAccount(
      account: json['account']?.toString() ?? '',
      lastReadSuccess: json['last_read_success']?.toString() ?? '',
      lastOrganizeSuccess: json['last_organize_success']?.toString() ?? '',
    );
  }

  String get shortStatus => shortStatusForLang('zh');

  String shortStatusForLang(String lang) {
    final raw = lastOrganizeSuccess.isNotEmpty ? lastOrganizeSuccess : lastReadSuccess;
    if (raw.isEmpty) {
      return switch (lang) {
        'en' => 'No records',
        'ja' => '記録なし',
        _ => '无记录',
      };
    }
    final okLabel = switch (lang) {
      'en' => 'OK',
      'ja' => '正常',
      _ => '正常',
    };
    final dt = DateTime.tryParse(raw);
    if (dt == null) return okLabel;
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm $okLabel';
  }
}

class AssistantQuotaItem {
  final String service;
  final String keyMasked;
  final String status;
  final String primaryMetric;
  final String primaryLabel;

  const AssistantQuotaItem({
    required this.service,
    this.keyMasked = '',
    this.status = 'ok',
    this.primaryMetric = '',
    this.primaryLabel = '',
  });

  factory AssistantQuotaItem.fromJson(Map<String, dynamic> json) {
    return AssistantQuotaItem(
      service: json['service']?.toString() ?? '',
      keyMasked: json['key_masked']?.toString() ?? '',
      status: json['status']?.toString() ?? 'ok',
      primaryMetric: json['primary_metric']?.toString() ?? '',
      primaryLabel: json['primary_label']?.toString() ?? '',
    );
  }

  String get displayName {
    switch (service) {
      case 'tavily':
        return 'Tavily';
      case 'openrouter':
        return 'OpenRouter';
      case 'deepseek':
        return 'DeepSeek';
      case 'github':
        return 'GitHub Core';
      case 'siliconflow':
        return 'SiliconFlow';
      case 'moonshot':
        return 'Moonshot';
      case 'zhipu':
        return 'Zhipu';
      case 'serper':
        return 'Serper';
      default:
        return service;
    }
  }
}

class AssistantOverview {
  final bool available;
  final String generatedAt;
  final bool webclassAvailable;
  final int webclassCount;
  final List<AssistantWebClassItem> webclassPending;
  final List<AssistantEvent> events;
  final bool mailAvailable;
  final int mailActiveTodos;
  final List<AssistantMailAccount> mailAccounts;
  final bool quotaAvailable;
  final List<AssistantQuotaItem> quotaItems;
  final int quotaAlertsCount;

  const AssistantOverview({
    required this.available,
    this.generatedAt = '',
    this.webclassAvailable = false,
    this.webclassCount = 0,
    this.webclassPending = const [],
    this.events = const [],
    this.mailAvailable = false,
    this.mailActiveTodos = 0,
    this.mailAccounts = const [],
    this.quotaAvailable = false,
    this.quotaItems = const [],
    this.quotaAlertsCount = 0,
  });

  factory AssistantOverview.fromJson(Map<String, dynamic> json) {
    final wc = (json['webclass'] as Map?)?.cast<String, dynamic>() ?? const {};
    final wcItems = (wc['items'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => AssistantWebClassItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final evList = (json['events'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => AssistantEvent.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final mail = (json['mail'] as Map?)?.cast<String, dynamic>() ?? const {};
    final mailAccts = (mail['accounts'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => AssistantMailAccount.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final quota = (json['quota'] as Map?)?.cast<String, dynamic>() ?? const {};
    final qItems = (quota['items'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => AssistantQuotaItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final qAlerts = (quota['alerts'] as List<dynamic>? ?? const []).length;

    return AssistantOverview(
      available: json['available'] == true,
      generatedAt: json['generated_at']?.toString() ?? '',
      webclassAvailable: wc['available'] == true,
      webclassCount: (wc['count'] as num?)?.toInt() ?? wcItems.length,
      webclassPending: wcItems,
      events: evList,
      mailAvailable: mail['available'] == true,
      mailActiveTodos: (mail['active_todos'] as num?)?.toInt() ?? 0,
      mailAccounts: mailAccts,
      quotaAvailable: quota['available'] == true,
      quotaItems: qItems,
      quotaAlertsCount: qAlerts,
    );
  }
}
