import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class OfflineOutboxItem {
  final String id;
  final String clientMsgId;
  final String nodeId;
  final String sessionId;
  final String content;
  final String deliveryMode;
  final String? model;
  final String? executionModel;
  final String? mode;
  final String? effort;
  final String createdAt;
  final String lastError;
  final int? sentAfterMaxStep;

  const OfflineOutboxItem({
    required this.id,
    this.clientMsgId = '',
    required this.nodeId,
    required this.sessionId,
    required this.content,
    this.deliveryMode = 'queue',
    this.model,
    this.executionModel,
    this.mode,
    this.effort,
    required this.createdAt,
    this.lastError = '',
    this.sentAfterMaxStep,
  });

  String get effectiveClientMsgId => clientMsgId.isNotEmpty ? clientMsgId : id;

  factory OfflineOutboxItem.fromJson(Map<String, dynamic> json) {
    final rawModel = json['model']?.toString().trim();
    final rawExec = json['execution_model']?.toString().trim();
    final rawMode = json['mode']?.toString().trim();
    final rawEffort = json['effort']?.toString().trim();
    final rawStep = json['sent_after_max_step'];
    return OfflineOutboxItem(
      id: json['id']?.toString() ?? '',
      clientMsgId: json['client_msg_id']?.toString().trim() ?? '',
      nodeId: json['node_id']?.toString() ?? '',
      sessionId: json['session_id']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      deliveryMode: json['delivery_mode']?.toString() ?? 'queue',
      model: (rawModel != null && rawModel.isNotEmpty) ? rawModel : null,
      executionModel: (rawExec != null && rawExec.isNotEmpty) ? rawExec : null,
      mode: (rawMode != null && rawMode.isNotEmpty) ? rawMode : null,
      effort: (rawEffort != null && rawEffort.isNotEmpty) ? rawEffort : null,
      createdAt: json['created_at']?.toString() ?? '',
      lastError: json['last_error']?.toString() ?? '',
      sentAfterMaxStep: rawStep is num ? rawStep.toInt() : int.tryParse(rawStep?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (clientMsgId.isNotEmpty) 'client_msg_id': clientMsgId,
        'node_id': nodeId,
        'session_id': sessionId,
        'content': content,
        'delivery_mode': deliveryMode,
        if (model != null && model!.isNotEmpty) 'model': model,
        if (executionModel != null && executionModel!.isNotEmpty) 'execution_model': executionModel,
        if (mode != null && mode!.isNotEmpty) 'mode': mode,
        if (effort != null && effort!.isNotEmpty) 'effort': effort,
        'created_at': createdAt,
        'last_error': lastError,
        if (sentAfterMaxStep != null) 'sent_after_max_step': sentAfterMaxStep,
      };

  OfflineOutboxItem copyWith({
    String? content,
    String? clientMsgId,
    String? lastError,
    int? sentAfterMaxStep,
    bool clearSentAfterMaxStep = false,
  }) {
    return OfflineOutboxItem(
      id: id,
      clientMsgId: clientMsgId ?? this.clientMsgId,
      nodeId: nodeId,
      sessionId: sessionId,
      content: content ?? this.content,
      deliveryMode: deliveryMode,
      model: model,
      executionModel: executionModel,
      mode: mode,
      effort: effort,
      createdAt: createdAt,
      lastError: lastError ?? this.lastError,
      sentAfterMaxStep: clearSentAfterMaxStep ? null : (sentAfterMaxStep ?? this.sentAfterMaxStep),
    );
  }
}

class OfflineOutboxStore {
  static const _prefKey = 'v2_offline_outbox_v1';
  static String _activeScopeKey = '';

  static String scopeKeyFor({required String baseUrl, required String userId}) {
    final normUrl = baseUrl.trim().toLowerCase().replaceFirst(RegExp(r'/+$'), '');
    final normUser = userId.trim().toLowerCase();
    if (normUrl.isEmpty && normUser.isEmpty) return '';
    return Uri.encodeComponent('$normUrl|$normUser');
  }

  static void setActiveScope({required String baseUrl, required String userId}) {
    _activeScopeKey = scopeKeyFor(baseUrl: baseUrl, userId: userId);
  }

  static String _keyFor(String? scopeKey) {
    final s = (scopeKey ?? _activeScopeKey).trim();
    return s.isEmpty ? _prefKey : '${_prefKey}_$s';
  }

  static Future<List<OfflineOutboxItem>> load({String? scopeKey}) async {
    final capturedScope = (scopeKey ?? _activeScopeKey).trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyFor(capturedScope));
      if (raw == null || raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => OfflineOutboxItem.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty && e.nodeId.isNotEmpty && e.sessionId.isNotEmpty && e.content.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _writeChain = Future<void>.value();

  static Future<T> _serializeWrite<T>(Future<T> Function() op) {
    final next = _writeChain.then((_) => op());
    _writeChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  static Future<bool> save(List<OfflineOutboxItem> items, {String? scopeKey}) {
    final capturedScope = (scopeKey ?? _activeScopeKey).trim();
    final snapshot = List<OfflineOutboxItem>.from(items);
    return _serializeWrite(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final key = _keyFor(capturedScope);
        if (snapshot.isEmpty) {
          return await prefs.remove(key);
        } else {
          return await prefs.setString(
            key,
            jsonEncode(snapshot.map((e) => e.toJson()).toList()),
          );
        }
      } catch (_) {
        return false;
      }
    });
  }

  static Future<void> clear({String? scopeKey, bool includeLegacy = true}) {
    final capturedScope = (scopeKey ?? _activeScopeKey).trim();
    return _serializeWrite(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_keyFor(capturedScope));
        if (includeLegacy) {
          await prefs.remove(_prefKey);
        }
      } catch (_) {}
    });
  }
}
