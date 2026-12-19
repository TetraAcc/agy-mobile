import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agy_remote/core/config/app_update_service.dart';
import 'package:agy_remote/core/config/offline_outbox_store.dart';
import 'package:agy_remote/core/config/server_config.dart';
import 'package:agy_remote/core/config/session_cache_store.dart';
import 'package:agy_remote/features/chat/message_card.dart';
import 'package:agy_remote/features/hub/split_workspace_host.dart';
import 'package:agy_remote/models/agent_message.dart';
import 'package:agy_remote/models/host_node.dart';
import 'package:agy_remote/models/session_item.dart';

void main() {
  test('P1-14: ServerConfig.normalizeBaseUrl defaults remote hosts to https and LAN to http', () {
    expect(ServerConfig.normalizeBaseUrl('192.168.0.21:8768'), 'http://192.168.0.21:8768');
    expect(ServerConfig.normalizeBaseUrl('100.64.0.10:8768'), 'http://100.64.0.10:8768');
    expect(ServerConfig.normalizeBaseUrl('localhost:8768'), 'http://localhost:8768');
    expect(ServerConfig.normalizeBaseUrl('agy.example.com'), 'https://agy.example.com');
    expect(ServerConfig.normalizeBaseUrl('agy.example.com:8768'), 'https://agy.example.com:8768');
    expect(ServerConfig.normalizeBaseUrl('100.example.com'), 'https://100.example.com');
  });

  test('P0-04: SessionCacheStore and OfflineOutboxStore isolate data by gateway + user scope', () async {
    SharedPreferences.setMockInitialValues({});

    OfflineOutboxStore.setActiveScope(baseUrl: 'https://gw1.example.com', userId: 'alice');
    SessionCacheStore.setActiveScope(baseUrl: 'https://gw1.example.com', userId: 'alice');

    await OfflineOutboxStore.save([
      const OfflineOutboxItem(
        id: 'm1',
        nodeId: 'local',
        sessionId: 's1',
        content: 'alice secret',
        deliveryMode: 'queue',
        createdAt: '2026-12-17T00:00:00Z',
      ),
    ]);
    await SessionCacheStore.saveSessionTree(
      'local',
      {},
      [const SessionItem(id: 's1', title: 'Alice Session')],
    );

    // Switch to Bob on the same gateway -> must see empty outbox and empty cache
    OfflineOutboxStore.setActiveScope(baseUrl: 'https://gw1.example.com', userId: 'bob');
    SessionCacheStore.setActiveScope(baseUrl: 'https://gw1.example.com', userId: 'bob');

    expect(await OfflineOutboxStore.load(), isEmpty);
    final bobSnap = await SessionCacheStore.loadSnapshot();
    expect(bobSnap.treesByNode, isEmpty);

    // Switch back to Alice -> Alice's scope still has her data until cleared
    OfflineOutboxStore.setActiveScope(baseUrl: 'https://gw1.example.com', userId: 'alice');
    SessionCacheStore.setActiveScope(baseUrl: 'https://gw1.example.com', userId: 'alice');
    expect((await OfflineOutboxStore.load()).length, 1);

    // Clear Alice's scope on logout
    await OfflineOutboxStore.clear();
    await SessionCacheStore.clear();
    expect(await OfflineOutboxStore.load(), isEmpty);
  });

  test('P1-06: AgentMessage.fromJson handles malformed tool_calls and string step_index safely', () {
    final msg = AgentMessage.fromJson({
      'step_index': '7',
      'source': 'AGENT',
      'msg_type': 'TEXT',
      'content': 'ok',
      'tool_calls': {'unexpected': 'map'},
    });
    expect(msg.stepIndex, 7);
    expect(msg.toolCalls, isEmpty);
  });

  test('isPlatformAppUpdateAvailable ignores release until current platform asset is uploaded', () {
    const winOnlyRelease = AppReleaseInfo(
      latestVersion: '2.9.6',
      windowsUrl: 'https://example.com/win.zip',
      apkUrl: '',
    );
    expect(
      isPlatformAppUpdateAvailable('2.9.5', winOnlyRelease, isAndroid: true, isWindows: false),
      isFalse,
    );
    expect(
      isPlatformAppUpdateAvailable('2.9.5', winOnlyRelease, isAndroid: false, isWindows: true),
      isTrue,
    );
  });

  test('SplitWorkspaceController toggles horizontal and vertical split axis', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(splitWorkspaceProvider).splitAxis, Axis.horizontal);
    container.read(splitWorkspaceProvider.notifier).toggleSplitAxis();
    expect(container.read(splitWorkspaceProvider).splitAxis, Axis.vertical);
    container.read(splitWorkspaceProvider.notifier).toggleSplitAxis();
    expect(container.read(splitWorkspaceProvider).splitAxis, Axis.horizontal);
  });

  test('extractFeedbackArtifacts parses write_file RequestFeedback=true and ignores false', () {
    final items = extractFeedbackArtifacts([
      const ToolCallItem(
        name: 'write_file',
        args: {
          'ArtifactMetadata':
              '{"RequestFeedback":true,"Summary":"Plan summary","UserFacing":true}',
          'Path': '"C:\\\\Users\\\\demo\\\\implementation_plan.md"',
        },
      ),
      const ToolCallItem(
        name: 'write_file',
        args: {
          'ArtifactMetadata': {'RequestFeedback': false, 'Summary': 'Ignored'},
          'Path': 'ignored.md',
        },
      ),
    ]);
    expect(items.length, 1);
    expect(items.first.title, 'Implementation Plan');
    expect(items.first.path, r'C:\Users\demo\implementation_plan.md');
    expect(items.first.summary, 'Plan summary');
  });

  test('AgentMessage.fromJson / toJson preserves external media attachments and classifies type', () {
    final msg = AgentMessage.fromJson({
      'step_index': 12,
      'source': 'USER_EXPLICIT',
      'msg_type': 'USER_INPUT',
      'content': '看这张图',
      'media': [
        {'mime_type': 'image/png', 'uri': 'C:/brain/s1/.user_uploaded/pic.jpg', 'filename': 'pic.jpg'},
        {'mime_type': 'audio/wav', 'uri': 'C:/brain/s1/.user_uploaded/voice.wav'},
      ],
    });
    expect(msg.media.length, 2);
    expect(msg.media[0].isImage, isTrue);
    expect(msg.media[0].displayName, 'pic.jpg');
    expect(msg.media[1].isAudio, isTrue);
    expect(msg.media[1].displayName, 'voice.wav');
    final dumped = msg.toJson();
    expect((dumped['media'] as List).length, 2);
  });

  test('N-03 & P1-06: normalizeBaseUrl handles hostless input without recursion and SessionTreeData handles non-map projects', () {
    expect(ServerConfig.normalizeBaseUrl('http://:8768'), ServerConfig.defaultBaseUrl());
    expect(ServerConfig.normalizeBaseUrl(''), ServerConfig.defaultBaseUrl());
    final tree = SessionTreeData.fromJson({
      'projects': ['unexpected-list'],
      'general_sessions': 'unexpected-string',
      'running_session_ids': 'unexpected-string',
    });
    expect(tree.projects, isEmpty);
    expect(tree.generalSessions, isEmpty);
    expect(tree.runningSessionIds, isEmpty);
  });

  test('P0-04: SessionCacheStore captures immutable scopeKey across async gaps', () async {
    SharedPreferences.setMockInitialValues({});
    SessionCacheStore.setActiveScope(baseUrl: 'https://gw.example.com', userId: 'alice');
    final saveFuture = SessionCacheStore.saveNodes([
      const HostNode(id: 'n1', name: 'Node 1', isOnline: true),
    ]);
    // Immediately switch active user before async save completes
    SessionCacheStore.setActiveScope(baseUrl: 'https://gw.example.com', userId: 'bob');
    await saveFuture;

    final aliceScope = SessionCacheStore.scopeKeyFor(baseUrl: 'https://gw.example.com', userId: 'alice');
    final bobScope = SessionCacheStore.scopeKeyFor(baseUrl: 'https://gw.example.com', userId: 'bob');
    final aliceSnap = await SessionCacheStore.loadSnapshot(scopeKey: aliceScope);
    final bobSnap = await SessionCacheStore.loadSnapshot(scopeKey: bobScope);
    expect(aliceSnap.nodes.length, 1);
    expect(bobSnap.nodes, isEmpty);
  });

  test('R-02 & P0-04: concurrent saveNodes and saveSessionTree preserve both, and removeSession/clear isolate scopes', () async {
    SharedPreferences.setMockInitialValues({});
    final aliceScope = SessionCacheStore.scopeKeyFor(baseUrl: 'https://gw.example.com', userId: 'alice');
    final bobScope = SessionCacheStore.scopeKeyFor(baseUrl: 'https://gw.example.com', userId: 'bob');

    SessionCacheStore.setActiveScope(baseUrl: 'https://gw.example.com', userId: 'alice');
    await Future.wait([
      SessionCacheStore.saveNodes([const HostNode(id: 'n1', name: 'Node 1', isOnline: true)]),
      SessionCacheStore.saveSessionTree(
        'n1',
        const {},
        [SessionItem(id: 's1', title: 'Alice S1')],
      ),
    ]);
    await SessionCacheStore.saveSessionMessages(
      nodeId: 'n1',
      sessionId: 's1',
      title: 'Alice S1',
      rootId: 'scratch',
      activeModel: 'm',
      messages: [
        const AgentMessage(
          stepIndex: 1,
          source: 'USER_EXPLICIT',
          msgType: 'USER_INPUT',
          status: 'SENT',
          content: 'hi',
          thinking: '',
          toolCalls: [],
          timestamp: '2026-12-19T00:00:00Z',
        ),
      ],
    );

    final aliceLoaded = await SessionCacheStore.loadSnapshot(scopeKey: aliceScope);
    expect(aliceLoaded.nodes.length, 1);
    expect(aliceLoaded.treesByNode['n1']?.generalSessions.length, 1);
    expect(aliceLoaded.sessionsByKey.length, 1);

    // Populate bob and ensure alice clear does not wipe bob
    SessionCacheStore.setActiveScope(baseUrl: 'https://gw.example.com', userId: 'bob');
    await SessionCacheStore.saveNodes([const HostNode(id: 'n2', name: 'Node 2', isOnline: true)]);
    await SessionCacheStore.saveSessionMessages(
      nodeId: 'n2',
      sessionId: 'b1',
      title: 'Bob B1',
      rootId: 'scratch',
      activeModel: 'm',
      messages: [
        const AgentMessage(
          stepIndex: 1,
          source: 'USER_EXPLICIT',
          msgType: 'USER_INPUT',
          status: 'SENT',
          content: 'bob',
          thinking: '',
          toolCalls: [],
          timestamp: '2026-12-19T00:00:00Z',
        ),
      ],
    );

    // Start removeSession for alice, immediately switch active scope to bob
    final rmFuture = SessionCacheStore.removeSession('n1', 's1', scopeKey: aliceScope);
    SessionCacheStore.setActiveScope(baseUrl: 'https://gw.example.com', userId: 'bob');
    await rmFuture;

    final bobAfterRm = await SessionCacheStore.loadSnapshot(scopeKey: bobScope);
    expect(bobAfterRm.sessionsByKey.length, 1);
    expect(bobAfterRm.lastSessionIdByNode['n2'], 'b1');

    // Start clear for alice while switching to bob
    final clrFuture = SessionCacheStore.clear(scopeKey: aliceScope, includeLegacy: false);
    SessionCacheStore.setActiveScope(baseUrl: 'https://gw.example.com', userId: 'bob');
    await clrFuture;
    expect((await SessionCacheStore.loadSnapshot(scopeKey: aliceScope)).nodes, isEmpty);
    expect((await SessionCacheStore.loadSnapshot(scopeKey: bobScope)).nodes.length, 1);
  });

  test('P1-02: OfflineOutboxItem preserves execution options across JSON round-trip', () {
    const item = OfflineOutboxItem(
      id: 'out_1',
      nodeId: 'n1',
      sessionId: 's1',
      content: 'hello',
      deliveryMode: 'queue',
      model: 'gemini-4-neon-high',
      executionModel: 'gemini-4-hydrogen-medium',
      mode: 'plan',
      effort: 'high',
      createdAt: '2026-12-19T00:00:00Z',
    );
    final decoded = OfflineOutboxItem.fromJson(item.toJson());
    expect(decoded.model, 'gemini-4-neon-high');
    expect(decoded.executionModel, 'gemini-4-hydrogen-medium');
    expect(decoded.mode, 'plan');
    expect(decoded.effort, 'high');
  });
}
