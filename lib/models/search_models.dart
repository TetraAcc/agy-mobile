class SessionSearchHit {
  final String sessionId;
  final String sessionTitle;
  final String projectName;
  final bool isArchived;
  final int? stepIndex;
  final String source;
  final String matchField;
  final String snippet;
  final String timestamp;
  final String updatedAt;
  final String workspacePath;
  final String rootId;

  const SessionSearchHit({
    required this.sessionId,
    required this.sessionTitle,
    this.projectName = '',
    this.isArchived = false,
    this.stepIndex,
    this.source = '',
    this.matchField = 'content',
    this.snippet = '',
    this.timestamp = '',
    this.updatedAt = '',
    this.workspacePath = '',
    this.rootId = 'scratch',
  });

  bool get isUser => source == 'USER_EXPLICIT' || source == 'USER_INPUT';

  factory SessionSearchHit.fromJson(Map<String, dynamic> json) {
    return SessionSearchHit(
      sessionId: json['session_id']?.toString() ?? '',
      sessionTitle: json['session_title']?.toString() ?? '',
      projectName: json['project_name']?.toString() ?? '',
      isArchived: json['is_archived'] == true,
      stepIndex: (json['step_index'] as num?)?.toInt(),
      source: json['source']?.toString() ?? '',
      matchField: json['match_field']?.toString() ?? 'content',
      snippet: json['snippet']?.toString() ?? '',
      timestamp: json['timestamp']?.toString() ?? '',
      updatedAt: json['updated_at']?.toString() ?? '',
      workspacePath: json['workspace_path']?.toString() ?? '',
      rootId: json['root_id']?.toString() ?? 'scratch',
    );
  }
}

class SessionSearchResult {
  final String query;
  final List<SessionSearchHit> hits;
  final int searchedSessions;
  final bool truncated;

  const SessionSearchResult({
    required this.query,
    this.hits = const [],
    this.searchedSessions = 0,
    this.truncated = false,
  });

  factory SessionSearchResult.fromJson(Map<String, dynamic> json) {
    final rawHits = json['hits'] as List<dynamic>? ?? const [];
    return SessionSearchResult(
      query: json['query']?.toString() ?? '',
      hits: rawHits
          .whereType<Map>()
          .map((e) => SessionSearchHit.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      searchedSessions: (json['searched_sessions'] as num?)?.toInt() ?? 0,
      truncated: json['truncated'] == true,
    );
  }
}
