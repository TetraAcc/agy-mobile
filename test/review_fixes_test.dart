import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agy_remote/core/config/offline_outbox_store.dart';
import 'package:agy_remote/core/config/server_config.dart';
import 'package:agy_remote/core/config/session_cache_store.dart';
import 'package:agy_remote/models/agent_message.dart';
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
}
