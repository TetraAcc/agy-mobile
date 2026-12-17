import 'dart:convert';

import 'tool_approval.dart';

class ToolCallItem {
  final String name;
  final Map<String, dynamic> args;

  const ToolCallItem({
    required this.name,
    this.args = const {},
  });

  factory ToolCallItem.fromJson(Map<String, dynamic> json) {
    final rawArgs = json['args'] ?? json['arguments'];
    Map<String, dynamic> parsedArgs = const {};
    if (rawArgs is Map<String, dynamic>) {
      parsedArgs = rawArgs;
    } else if (rawArgs is Map) {
      parsedArgs = Map<String, dynamic>.from(rawArgs);
    } else if (rawArgs is String) {
      try {
        final decoded = jsonDecode(rawArgs);
        if (decoded is Map) {
          parsedArgs = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    return ToolCallItem(
      name: json['name']?.toString() ?? 'tool',
      args: parsedArgs,
    );
  }

  Map<String, dynamic> toJson({int maxArgValueChars = 400}) {
    final compactArgs = <String, dynamic>{};
    args.forEach((key, value) {
      if (value is String && value.length > maxArgValueChars) {
        compactArgs[key] = '${value.substring(0, maxArgValueChars)}...';
      } else if (value is String || value is num || value is bool || value == null) {
        compactArgs[key] = value;
      } else {
        try {
          final encoded = jsonEncode(value);
          if (encoded.length <= maxArgValueChars) {
            compactArgs[key] = value;
          }
        } catch (_) {}
      }
    });
    return {
      'name': name,
      if (compactArgs.isNotEmpty) 'args': compactArgs,
    };
  }
}

class MediaAttachment {
  final String mimeType;
  final String uri;
  final String filename;

  const MediaAttachment({
    this.mimeType = '',
    required this.uri,
    this.filename = '',
  });

  String get displayName {
    if (filename.trim().isNotEmpty) return filename.trim();
    final parts = uri.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? uri : parts.last;
  }

  String get _ext {
    final name = displayName.toLowerCase();
    final dot = name.lastIndexOf('.');
    return dot >= 0 ? name.substring(dot + 1) : '';
  }

  bool get isImage =>
      mimeType.toLowerCase().startsWith('image/') ||
      const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'svg'}.contains(_ext);

  bool get isAudio =>
      mimeType.toLowerCase().startsWith('audio/') ||
      const {'mp3', 'wav', 'ogg', 'm4a', 'flac', 'aac', 'opus', 'weba'}.contains(_ext);

  bool get isVideo =>
      mimeType.toLowerCase().startsWith('video/') ||
      const {'mp4', 'mkv', 'avi', 'mov', 'webm', 'm4v'}.contains(_ext);

  factory MediaAttachment.fromJson(Map<String, dynamic> json) {
    final rawUri = (json['uri'] ?? json['path'] ?? '').toString().trim();
    return MediaAttachment(
      mimeType: (json['mime_type'] ?? json['mimeType'] ?? '').toString().trim(),
      uri: rawUri,
      filename: (json['filename'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (mimeType.isNotEmpty) 'mime_type': mimeType,
        'uri': uri,
        if (filename.isNotEmpty) 'filename': filename,
      };
}

class AgentMessage {
  final int stepIndex;
  final String source;
  final String msgType;
  final String status;
  final String content;
  final String thinking;
  final List<ToolCallItem> toolCalls;
  final List<MediaAttachment> media;
  final String timestamp;
  final String model;

  const AgentMessage({
    required this.stepIndex,
    required this.source,
    required this.msgType,
    required this.status,
    required this.content,
    required this.thinking,
    required this.toolCalls,
    this.media = const [],
    required this.timestamp,
    this.model = '',
  });

  bool get isUser => source == 'USER_EXPLICIT' || msgType == 'USER_INPUT';
  bool get isPureToolStep => content.isEmpty && thinking.isEmpty && toolCalls.isNotEmpty;

  String get messageKey => media.isEmpty
      ? '${stepIndex}_${timestamp}_${content.length}'
      : '${stepIndex}_${timestamp}_${content.length}_m${media.length}';

  factory AgentMessage.fromJson(Map<String, dynamic> json) {
    String rawContent = json['content']?.toString() ?? '';
    if (rawContent.contains('<USER_REQUEST>')) {
      final reg = RegExp(r'<USER_REQUEST>\s*(.*?)\s*</USER_REQUEST>', dotAll: true);
      final match = reg.firstMatch(rawContent);
      if (match != null) {
        rawContent = match.group(1)?.trim() ?? rawContent;
      }
    }
    rawContent = rawContent
        .replaceAll(RegExp(r'<ADDITIONAL_METADATA>.*?</ADDITIONAL_METADATA>', dotAll: true), '')
        .trim();
    rawContent = rawContent
        .replaceAll(RegExp(r'<SYSTEM_MESSAGE>.*?</SYSTEM_MESSAGE>', dotAll: true), '')
        .trim();

    final rawTools = json['tool_calls'] is List ? json['tool_calls'] as List<dynamic> : const <dynamic>[];
    final parsedTools = rawTools
        .whereType<Map>()
        .map((e) => ToolCallItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final rawMedia = json['media'] is List ? json['media'] as List<dynamic> : const <dynamic>[];
    final parsedMedia = rawMedia
        .whereType<Map>()
        .map((e) => MediaAttachment.fromJson(Map<String, dynamic>.from(e)))
        .where((m) => m.uri.isNotEmpty)
        .toList();

    final rawStep = json['step_index'];
    final parsedStep = rawStep is num
        ? rawStep.toInt()
        : int.tryParse(rawStep?.toString() ?? '') ?? 0;

    return AgentMessage(
      stepIndex: parsedStep,
      source: json['source']?.toString() ?? 'AGENT',
      msgType: json['msg_type']?.toString() ?? 'UNKNOWN',
      status: json['status']?.toString() ?? '',
      content: rawContent,
      thinking: json['thinking']?.toString() ?? '',
      toolCalls: parsedTools,
      media: parsedMedia,
      timestamp: json['timestamp']?.toString() ?? '',
      model: json['model']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson({
    int maxContentChars = 12000,
    int maxThinkingChars = 2500,
  }) {
    final trimmedContent = content.length > maxContentChars
        ? '${content.substring(0, maxContentChars)}\n...(缓存预览已截断)'
        : content;
    final trimmedThinking = thinking.length > maxThinkingChars
        ? '${thinking.substring(0, maxThinkingChars)}...'
        : thinking;
    return {
      'step_index': stepIndex,
      'source': source,
      'msg_type': msgType,
      'status': status,
      'content': trimmedContent,
      if (trimmedThinking.isNotEmpty) 'thinking': trimmedThinking,
      if (toolCalls.isNotEmpty) 'tool_calls': toolCalls.map((t) => t.toJson()).toList(),
      if (media.isNotEmpty) 'media': media.map((m) => m.toJson()).toList(),
      if (timestamp.isNotEmpty) 'timestamp': timestamp,
      if (model.isNotEmpty) 'model': model,
    };
  }
}

class ContextTokenGroup {
  final String name;
  final int tokens;
  final String tokenType;

  const ContextTokenGroup({
    required this.name,
    this.tokens = 0,
    this.tokenType = '',
  });

  factory ContextTokenGroup.fromJson(Map<String, dynamic> json) {
    return ContextTokenGroup(
      name: json['name']?.toString() ?? '',
      tokens: (json['tokens'] as num?)?.toInt() ?? 0,
      tokenType: json['token_type']?.toString() ?? '',
    );
  }
}

class ContextLastTurnUsage {
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int thinkingTokens;

  const ContextLastTurnUsage({
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadTokens = 0,
    this.thinkingTokens = 0,
  });

  factory ContextLastTurnUsage.fromJson(Map<String, dynamic> json) {
    return ContextLastTurnUsage(
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      cacheReadTokens: (json['cache_read_tokens'] as num?)?.toInt() ?? 0,
      thinkingTokens: (json['thinking_tokens'] as num?)?.toInt() ?? 0,
    );
  }
}

class ContextWindowUsage {
  final int usedTokens;
  final int maxTokens;
  final double percent;
  final List<ContextTokenGroup> groups;
  final ContextLastTurnUsage? lastTurn;

  const ContextWindowUsage({
    this.usedTokens = 0,
    this.maxTokens = 0,
    this.percent = 0.0,
    this.groups = const [],
    this.lastTurn,
  });

  bool get isValid => maxTokens > 0;

  factory ContextWindowUsage.fromJson(Map<String, dynamic> json) {
    final rawGroups = json['groups'] as List<dynamic>? ?? const [];
    final rawLast = json['last_turn'];
    return ContextWindowUsage(
      usedTokens: (json['used_tokens'] as num?)?.toInt() ?? 0,
      maxTokens: (json['max_tokens'] as num?)?.toInt() ?? 0,
      percent: (json['percent'] as num?)?.toDouble() ?? 0.0,
      groups: rawGroups
          .whereType<Map>()
          .map((e) => ContextTokenGroup.fromJson(Map<String, dynamic>.from(e)))
          .where((g) => g.name.isNotEmpty && g.tokens > 0)
          .toList(),
      lastTurn: rawLast is Map
          ? ContextLastTurnUsage.fromJson(Map<String, dynamic>.from(rawLast))
          : null,
    );
  }
}

class RevertPreviewFile {
  final String filePath;
  final String action;

  const RevertPreviewFile({
    required this.filePath,
    this.action = 'modify',
  });

  factory RevertPreviewFile.fromJson(Map<String, dynamic> json) {
    return RevertPreviewFile(
      filePath: json['file_path']?.toString() ?? '',
      action: json['action']?.toString() ?? 'modify',
    );
  }
}

class RevertPreviewData {
  final bool ok;
  final bool supported;
  final String sessionId;
  final int stepIndex;
  final List<RevertPreviewFile> files;
  final String message;

  const RevertPreviewData({
    this.ok = true,
    this.supported = true,
    this.sessionId = '',
    this.stepIndex = 0,
    this.files = const [],
    this.message = '',
  });

  factory RevertPreviewData.fromJson(Map<String, dynamic> json) {
    final rawFiles = json['files'] as List<dynamic>? ?? const [];
    return RevertPreviewData(
      ok: json['ok'] == true,
      supported: json['supported'] != false,
      sessionId: json['session_id']?.toString() ?? '',
      stepIndex: (json['step_index'] as num?)?.toInt() ?? 0,
      files: rawFiles
          .whereType<Map>()
          .map((e) => RevertPreviewFile.fromJson(Map<String, dynamic>.from(e)))
          .where((f) => f.filePath.isNotEmpty)
          .toList(),
      message: json['message']?.toString() ?? '',
    );
  }
}

class SessionMessagesPage {
  final String sessionId;
  final List<AgentMessage> messages;
  final bool hasMore;
  final int? nextBeforeStep;
  final bool isRunning;
  final String activeModel;
  final List<ToolApprovalItem> pendingApprovals;
  final bool supportsToolApproval;
  final bool supportsRewind;
  final ContextWindowUsage? contextWindow;

  const SessionMessagesPage({
    required this.sessionId,
    required this.messages,
    this.hasMore = false,
    this.nextBeforeStep,
    this.isRunning = false,
    this.activeModel = '',
    this.pendingApprovals = const [],
    this.supportsToolApproval = true,
    this.supportsRewind = false,
    this.contextWindow,
  });

  factory SessionMessagesPage.fromJson(Map<String, dynamic> json) {
    final rawMsgs = json['messages'] as List<dynamic>? ?? const [];
    final rawApprovals = json['pending_approvals'] as List<dynamic>? ?? const [];
    final rawContext = json['context_window'];
    return SessionMessagesPage(
      sessionId: json['session_id']?.toString() ?? '',
      messages: rawMsgs
          .whereType<Map>()
          .map((e) => AgentMessage.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      hasMore: json['has_more'] == true,
      nextBeforeStep: (json['next_before_step'] as num?)?.toInt(),
      isRunning: json['is_running'] == true,
      activeModel: json['active_model']?.toString() ?? '',
      pendingApprovals: rawApprovals
          .whereType<Map>()
          .map((e) => ToolApprovalItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      supportsToolApproval: json['supports_tool_approval'] != false,
      supportsRewind: json['supports_rewind'] == true,
      contextWindow: rawContext is Map
          ? ContextWindowUsage.fromJson(Map<String, dynamic>.from(rawContext))
          : null,
    );
  }
}
