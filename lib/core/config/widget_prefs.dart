import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/android_native_bridge.dart';

/// Supported clock font options for Android desktop widgets.
enum WidgetClockFont {
  pixel('pixel', '点阵像素', '缝合像素 · 纯血全像素'),
  outfit('outfit', '极简细几何', 'Outfit Light'),
  barlow('barlow', '雕塑窄高体', 'Barlow Condensed'),
  dmserif('dmserif', '高雅衬线', 'DM Serif Display'),
  space('space', '科技几何', 'Space Grotesk'),
  quicksand('quicksand', '柔和圆润', 'Quicksand');

  final String id;
  final String label;
  final String subtitle;

  const WidgetClockFont(this.id, this.label, this.subtitle);

  String get previewFontFamily => 'TetraWidgetFont_$id';

  static WidgetClockFont fromId(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final v in values) {
      if (v.id == clean) return v;
    }
    return WidgetClockFont.pixel;
  }
}

/// Locally pinned session shown on the AGY Remote desktop dashboard widget.
class PinnedWidgetSession {
  final String nodeId;
  final String nodeName;
  final String sessionId;
  final String title;
  final String status;
  final String summary;
  final String updatedAt;

  const PinnedWidgetSession({
    required this.nodeId,
    this.nodeName = '',
    required this.sessionId,
    required this.title,
    this.status = 'idle',
    this.summary = '',
    this.updatedAt = '',
  });

  String get compositeKey => '$nodeId::$sessionId';

  PinnedWidgetSession copyWith({
    String? nodeName,
    String? title,
    String? status,
    String? summary,
    String? updatedAt,
  }) {
    return PinnedWidgetSession(
      nodeId: nodeId,
      nodeName: nodeName ?? this.nodeName,
      sessionId: sessionId,
      title: title ?? this.title,
      status: status ?? this.status,
      summary: summary ?? this.summary,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'node_id': nodeId,
        'node_name': nodeName,
        'session_id': sessionId,
        'title': title,
        'status': status,
        'summary': summary,
        'updated_at': updatedAt,
      };

  factory PinnedWidgetSession.fromJson(Map<String, dynamic> json) {
    return PinnedWidgetSession(
      nodeId: json['node_id']?.toString() ?? '',
      nodeName: json['node_name']?.toString() ?? '',
      sessionId: json['session_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '未命名会话',
      status: json['status']?.toString() ?? 'idle',
      summary: json['summary']?.toString() ?? '',
      updatedAt: json['updated_at']?.toString() ?? '',
    );
  }
}

class WidgetPrefsState {
  static const int maxPinnedSessions = 5;

  final WidgetClockFont clockFont;
  final List<PinnedWidgetSession> pinnedSessions;
  final bool loaded;

  const WidgetPrefsState({
    this.clockFont = WidgetClockFont.pixel,
    this.pinnedSessions = const [],
    this.loaded = false,
  });

  bool isPinned(String nodeId, String sessionId) {
    return pinnedSessions.any((s) => s.nodeId == nodeId && s.sessionId == sessionId);
  }

  WidgetPrefsState copyWith({
    WidgetClockFont? clockFont,
    List<PinnedWidgetSession>? pinnedSessions,
    bool? loaded,
  }) {
    return WidgetPrefsState(
      clockFont: clockFont ?? this.clockFont,
      pinnedSessions: pinnedSessions ?? this.pinnedSessions,
      loaded: loaded ?? this.loaded,
    );
  }
}

class WidgetPrefsController extends StateNotifier<WidgetPrefsState> {
  static const String clockFontPrefKey = 'agy_widget_clock_font';
  static const String pinnedSessionsPrefKey = 'agy_widget_pinned_sessions';

  WidgetPrefsController() : super(const WidgetPrefsState()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final font = WidgetClockFont.fromId(prefs.getString(clockFontPrefKey));
      final rawList = prefs.getString(pinnedSessionsPrefKey);
      final parsed = <PinnedWidgetSession>[];
      if (rawList != null && rawList.trim().isNotEmpty) {
        final decoded = jsonDecode(rawList);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final entry = PinnedWidgetSession.fromJson(
                item.map((k, v) => MapEntry(k.toString(), v)),
              );
              if (entry.nodeId.isNotEmpty && entry.sessionId.isNotEmpty) {
                parsed.add(entry);
              }
            }
            if (parsed.length >= WidgetPrefsState.maxPinnedSessions) break;
          }
        }
      }
      state = WidgetPrefsState(
        clockFont: font,
        pinnedSessions: List.unmodifiable(parsed),
        loaded: true,
      );
      await _syncNative();
    } catch (_) {
      state = state.copyWith(loaded: true);
    }
  }

  Future<void> _persistAndSync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(clockFontPrefKey, state.clockFont.id);
      await prefs.setString(
        pinnedSessionsPrefKey,
        jsonEncode(state.pinnedSessions.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
    await _syncNative();
  }

  Future<void> _syncNative() async {
    await AndroidNativeBridge.syncWidgetState(
      clockFont: state.clockFont.id,
      pinnedSessions: state.pinnedSessions.map((e) => e.toJson()).toList(),
    );
  }

  Future<void> setClockFont(WidgetClockFont font) async {
    if (state.clockFont == font) return;
    state = state.copyWith(clockFont: font);
    await _persistAndSync();
  }

  /// Returns `true` if pinned, `false` if unpinned, or `null` if max limit reached.
  Future<bool?> togglePin(PinnedWidgetSession target) async {
    if (target.nodeId.isEmpty || target.sessionId.isEmpty) return false;
    final current = List<PinnedWidgetSession>.from(state.pinnedSessions);
    final idx = current.indexWhere(
      (s) => s.nodeId == target.nodeId && s.sessionId == target.sessionId,
    );
    if (idx >= 0) {
      current.removeAt(idx);
      state = state.copyWith(pinnedSessions: List.unmodifiable(current));
      await _persistAndSync();
      return false;
    }
    if (current.length >= WidgetPrefsState.maxPinnedSessions) {
      return null;
    }
    current.add(target);
    state = state.copyWith(pinnedSessions: List.unmodifiable(current));
    await _persistAndSync();
    return true;
  }

  Future<void> removePin(String nodeId, String sessionId) async {
    final current = List<PinnedWidgetSession>.from(state.pinnedSessions);
    final before = current.length;
    current.removeWhere((s) => s.nodeId == nodeId && s.sessionId == sessionId);
    if (current.length == before) return;
    state = state.copyWith(pinnedSessions: List.unmodifiable(current));
    await _persistAndSync();
  }

  Future<void> movePin(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= state.pinnedSessions.length ||
        newIndex < 0 ||
        newIndex >= state.pinnedSessions.length ||
        oldIndex == newIndex) {
      return;
    }
    final current = List<PinnedWidgetSession>.from(state.pinnedSessions);
    final item = current.removeAt(oldIndex);
    current.insert(newIndex, item);
    state = state.copyWith(pinnedSessions: List.unmodifiable(current));
    await _persistAndSync();
  }

  Future<void> updateCachedSessionsMeta(List<PinnedWidgetSession> updates) async {
    if (updates.isEmpty || state.pinnedSessions.isEmpty) return;
    final byKey = {for (final u in updates) u.compositeKey: u};
    var changed = false;
    final next = state.pinnedSessions.map((item) {
      final u = byKey[item.compositeKey];
      if (u == null) return item;
      if (u.title == item.title &&
          u.status == item.status &&
          u.summary == item.summary &&
          u.nodeName == item.nodeName) {
        return item;
      }
      changed = true;
      return item.copyWith(
        nodeName: u.nodeName.isNotEmpty ? u.nodeName : item.nodeName,
        title: u.title.isNotEmpty ? u.title : item.title,
        status: u.status,
        summary: u.summary,
        updatedAt: u.updatedAt.isNotEmpty ? u.updatedAt : item.updatedAt,
      );
    }).toList();
    if (!changed) return;
    state = state.copyWith(pinnedSessions: List.unmodifiable(next));
    await _persistAndSync();
  }
}

final widgetPrefsProvider =
    StateNotifierProvider<WidgetPrefsController, WidgetPrefsState>((ref) {
  return WidgetPrefsController();
});

class WidgetFontPreviewLoader {
  static final Set<String> _loaded = <String>{};
  static Future<bool>? _inFlight;

  static bool isLoaded(WidgetClockFont font) => _loaded.contains(font.id);

  static Future<bool> ensureAllLoaded() {
    if (!AndroidNativeBridge.isAndroidNative) return Future.value(false);
    final existing = _inFlight;
    if (existing != null) return existing;
    final future = _loadAll();
    _inFlight = future;
    return future.whenComplete(() => _inFlight = null);
  }

  static Future<bool> _loadAll() async {
    var anyNew = false;
    for (final font in WidgetClockFont.values) {
      if (_loaded.contains(font.id)) continue;
      final bytes = await AndroidNativeBridge.getWidgetFontBytes(font.id);
      if (bytes == null || bytes.length < 1024) continue;
      try {
        final loader = FontLoader(font.previewFontFamily);
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
        await loader.load();
        _loaded.add(font.id);
        anyNew = true;
      } catch (_) {}
    }
    return anyNew;
  }
}
