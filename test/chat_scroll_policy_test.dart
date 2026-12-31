import 'package:agy_remote/features/chat/chat_scroll_policy.dart';
import 'package:agy_remote/features/chat/prompt_jump_rail.dart';
import 'package:agy_remote/features/hub/home_screen.dart';
import 'package:agy_remote/features/hub/hub_controller.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agy_remote/core/config/app_runtime_config.dart';

AgentMessage _makeUserMsg(int step, String content, {String ts = '2026-11-29T10:00:00Z'}) {
  return AgentMessage(
    stepIndex: step,
    source: 'USER_EXPLICIT',
    msgType: 'USER_INPUT',
    status: 'DONE',
    content: content,
    thinking: '',
    toolCalls: const [],
    timestamp: ts,
  );
}

AgentMessage _makeAiMsg(
  int step,
  String content, {
  String ts = '2026-11-29T10:00:05Z',
  String status = 'DONE',
  List<ToolCallItem> toolCalls = const [],
}) {
  return AgentMessage(
    stepIndex: step,
    source: 'AGENT',
    msgType: 'PLANNER_RESPONSE',
    status: status,
    content: content,
    thinking: '',
    toolCalls: toolCalls,
    timestamp: ts,
  );
}

class _FakeHubController extends HubController {
  final HubState _initial;
  List<AgentMessage> earlierToPrepend = const [];

  _FakeHubController(this._initial);

  @override
  HubState build() => _initial;

  @override
  Future<void> initializeForUser(
    UserProfile user, {
    String? preferredNodeId,
    String? preferredSessionId,
    String? preferredSessionTitle,
    String? preferredRootId,
    String? avoidNodeId,
    String? avoidSessionId,
  }) async {}

  @override
  Future<List<HostNode>> refreshNodes({bool force = false}) async => state.nodes;

  @override
  Future<String?> fetchQuota({bool force = false}) async => null;

  @override
  Future<void> fetchModels() async {}

  @override
  Future<void> loadEarlierMessages() async {
    if (earlierToPrepend.isEmpty) return;
    state = state.copyWith(
      messages: [...earlierToPrepend, ...state.messages],
      hasMoreMessages: false,
      isLoadingMore: false,
    );
  }

  void setTestState(HubState next) {
    state = next;
  }
}

void main() {
  group('chat_scroll_policy 单元测试', () {
    test('chatMessageIdentity 在流式更新 content 变长时保持稳定', () {
      final chunk1 = _makeAiMsg(10, '第一段');
      final chunk2 = _makeAiMsg(10, '第一段\n第二段\n第三段很长很长');
      expect(chatMessageIdentity(chunk1), equals(chatMessageIdentity(chunk2)));
      expect(chunk1.messageKey, isNot(equals(chunk2.messageKey)));
    });

    test('decideChatScrollAction: 切换会话或空列表首次加载返回 initialSessionPosition', () {
      final msgs = [_makeUserMsg(1, '你好'), _makeAiMsg(2, '回复')];
      final d1 = decideChatScrollAction(
        prevSessionId: 's1',
        nextSessionId: 's2',
        prevMessages: msgs,
        nextMessages: msgs,
        wasNearBottom: true,
      );
      expect(d1.type, ChatScrollActionType.initialSessionPosition);

      final d2 = decideChatScrollAction(
        prevSessionId: 's2',
        nextSessionId: 's2',
        prevMessages: const [],
        nextMessages: msgs,
        wasNearBottom: true,
      );
      expect(d2.type, ChatScrollActionType.initialSessionPosition);
    });

    test('decideChatScrollAction: 底部等待时收到新 AI 回复返回 revealMessageTop', () {
      final prev = [_makeUserMsg(1, '帮我写一份详细方案')];
      final next = [...prev, _makeAiMsg(2, '长回复正文...')];
      final d = decideChatScrollAction(
        prevSessionId: 's1',
        nextSessionId: 's1',
        prevMessages: prev,
        nextMessages: next,
        wasNearBottom: true,
      );
      expect(d.type, ChatScrollActionType.revealMessageTop);
      expect(d.targetMessageId, chatMessageIdentity(next.last));
    });

    test('decideChatScrollAction: 上翻历史时收到新 AI 回复返回 markUnread 不打断阅读', () {
      final prev = [_makeUserMsg(1, '旧问题'), _makeAiMsg(2, '旧回复')];
      final next = [...prev, _makeAiMsg(3, '最新长回复')];
      final d = decideChatScrollAction(
        prevSessionId: 's1',
        nextSessionId: 's1',
        prevMessages: prev,
        nextMessages: next,
        wasNearBottom: false,
      );
      expect(d.type, ChatScrollActionType.markUnread);
      expect(d.targetMessageId, chatMessageIdentity(next.last));
    });

    test('decideChatScrollAction: 同一条 AI 回复流式变长返回 none（不跳到底部）', () {
      final prev = [_makeUserMsg(1, '问题'), _makeAiMsg(2, '第一行')];
      final next = [_makeUserMsg(1, '问题'), _makeAiMsg(2, '第一行\n' * 120)];
      final d = decideChatScrollAction(
        prevSessionId: 's1',
        nextSessionId: 's1',
        prevMessages: prev,
        nextMessages: next,
        wasNearBottom: true,
      );
      expect(d.type, ChatScrollActionType.none);
    });

    test('decideChatScrollAction: 乐观用户消息被服务端确认替换返回 none', () {
      final prev = [_makeUserMsg(-1, 'hello', ts: 'opt')];
      final next = [_makeUserMsg(5, 'hello', ts: 'srv')];
      final d = decideChatScrollAction(
        prevSessionId: 's1',
        nextSessionId: 's1',
        prevMessages: prev,
        nextMessages: next,
        wasNearBottom: true,
      );
      expect(d.type, ChatScrollActionType.none);
    });

    test('decideChatScrollAction: 头部加载更早消息返回 preservePrependAnchor', () {
      final prev = [_makeUserMsg(10, '第10步'), _makeAiMsg(11, '第11步')];
      final next = [_makeUserMsg(1, '更早1'), _makeAiMsg(2, '更早2'), ...prev];
      final d = decideChatScrollAction(
        prevSessionId: 's1',
        nextSessionId: 's1',
        prevMessages: prev,
        nextMessages: next,
        wasNearBottom: false,
      );
      expect(d.type, ChatScrollActionType.preservePrependAnchor);
      expect(d.targetMessageId, chatMessageIdentity(prev.first));
    });

    test('computeRevealMessageScrollOffset: 长消息开头已在视口上半部时原地不动，绝不跳底', () {
      final target = computeRevealMessageScrollOffset(
        currentOffset: 400,
        maxScrollExtent: 2600,
        viewportHeight: 600,
        itemTopInViewport: 120,
        itemHeight: 1800,
      );
      expect(target, isNull);
    });

    test('computeRevealMessageScrollOffset: 长消息开头在视口底边之外时仅滚到消息开头而非最底', () {
      final target = computeRevealMessageScrollOffset(
        currentOffset: 400,
        maxScrollExtent: 2600,
        viewportHeight: 600,
        itemTopInViewport: 620,
        itemHeight: 1800,
      );
      expect(target, closeTo(400 + 620 - 12, 0.01));
      expect(target!, lessThan(2600));
    });

    test('computeRevealMessageScrollOffset: 短消息底部被截断时滚到完整展示且不裁切顶部', () {
      final target = computeRevealMessageScrollOffset(
        currentOffset: 400,
        maxScrollExtent: 800,
        viewportHeight: 600,
        itemTopInViewport: 540,
        itemHeight: 140,
      );
      // 完整展示底部需 400 + 540 + 140 - 600 + 20 = 500；不顶出顶部上限为 400 + 540 - 12 = 928
      expect(target, closeTo(500, 0.01));
    });
  });

  group('HomeScreen 正向智能滚动 Widget 测试', () {
    const testUser = UserProfile(
      id: 1,
      username: 'tester',
      displayName: '测试用户',
      role: 'admin',
      defaultNode: 'node-1',
      allowedNodes: ['node-1'],
    );
    const testNode = HostNode(
      id: 'node-1',
      name: 'Windows',
      isOnline: true,
      engineAlive: true,
      canWrite: true,
      canDelete: true,
    );

    String makeLongText(String header, {int lines = 90}) {
      final buf = StringBuffer('$header\n\n');
      for (var i = 1; i <= lines; i++) {
        buf.writeln('第 $i 行：这是一段用于测试超长消息滚动定位的详细内容示例。');
      }
      buf.writeln('【超长回复结尾标记】');
      return buf.toString();
    }

    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('收到超长 AI 回复及流式变长时停在回复开头，绝不自动跳到底部', (tester) async {
      tester.view.physicalSize = const Size(420, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final initialMsgs = [
        _makeUserMsg(1, '请给我一份非常长的架构说明'),
      ];
      final fakeHub = _FakeHubController(
        HubState(
          nodes: const [testNode],
          selectedNodeId: 'node-1',
          activeSessionId: 'sess-1',
          activeSessionTitle: '滚动测试',
          messages: initialMsgs,
        ),
      );

      await tester.pumpWidget(
        AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
          overrides: [hubControllerProvider.overrideWith(() => fakeHub)],
          child: const MaterialApp(home: HomeScreen(user: testUser)),
        )),
      );
      await tester.pumpAndSettle();

      final listView = tester.widget<ListView>(find.byType(ListView).first);
      expect(listView.reverse, isFalse);

      // 收到一条超长 AI 回复（高度远超一屏）
      final longReply = _makeAiMsg(2, makeLongText('【长回复开头A】', lines: 85));
      fakeHub.setTestState(fakeHub.state.copyWith(messages: [...initialMsgs, longReply]));
      await tester.pumpAndSettle();

      final controller = listView.controller!;
      final pos = controller.position;

      // 确认列表确实很长，但当前视口没有被强制跳到最底部！
      expect(pos.maxScrollExtent, greaterThan(600));
      expect(pos.pixels, lessThan(pos.maxScrollExtent - 300));
      expect(find.textContaining('【长回复开头A】'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat_scroll_floating_btn')), findsOneWidget);

      final offsetAfterArrive = pos.pixels;

      // 模拟同一条 AI 消息继续流式变长 -> 视口必须保持纹丝不动！
      final streamedLonger = _makeAiMsg(2, makeLongText('【长回复开头A】', lines: 140));
      fakeHub.setTestState(fakeHub.state.copyWith(messages: [...initialMsgs, streamedLonger]));
      await tester.pumpAndSettle();

      expect(controller.position.pixels, closeTo(offsetAfterArrive, 1.0));
      expect(find.textContaining('【长回复开头A】'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('上翻看历史时收到新回复不打断阅读，显示「有新消息」点击后定位到新消息开头', (tester) async {
      tester.view.physicalSize = const Size(420, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final historyMsgs = <AgentMessage>[
        for (var i = 1; i <= 12; i++)
          i.isOdd
              ? _makeUserMsg(i, '历史提问 #$i\n内容细节行1\n内容细节行2\n内容细节行3')
              : _makeAiMsg(i, '历史回复 #$i\n${'说明文字行\n' * 6}'),
      ];
      final fakeHub = _FakeHubController(
        HubState(
          nodes: const [testNode],
          selectedNodeId: 'node-1',
          activeSessionId: 'sess-2',
          activeSessionTitle: '历史翻看测试',
          messages: historyMsgs,
        ),
      );

      await tester.pumpWidget(
        AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
          overrides: [hubControllerProvider.overrideWith(() => fakeHub)],
          child: const MaterialApp(home: HomeScreen(user: testUser)),
        )),
      );
      await tester.pumpAndSettle();

      final controller = tester.widget<ListView>(find.byType(ListView).first).controller!;

      // 模拟用户手动翻到最上方看历史消息
      controller.jumpTo(0);
      await tester.pumpAndSettle();
      expect(controller.position.pixels, closeTo(0, 1.0));

      // 此时底部新到达一条超长 AI 回复
      final incomingLong = _makeAiMsg(13, makeLongText('【最新未读开头B】', lines: 85));
      fakeHub.setTestState(
        fakeHub.state.copyWith(messages: [...historyMsgs, incomingLong]),
      );
      await tester.pumpAndSettle();

      // 用户仍在顶部（未被打断），且居中悬浮回底按钮亮起未读红/主色圆点
      expect(controller.position.pixels, closeTo(0, 1.0));
      expect(find.byKey(const ValueKey('chat_scroll_floating_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat_scroll_unread_dot')), findsOneWidget);

      // 点击回底按钮 -> 跳到这条新回复的开头，而不是最底！
      await tester.tap(find.byKey(const ValueKey('chat_scroll_floating_btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('【最新未读开头B】'), findsOneWidget);
      expect(controller.position.pixels, lessThan(controller.position.maxScrollExtent - 300));
      expect(find.byKey(const ValueKey('chat_scroll_unread_dot')), findsNothing);
      expect(find.byKey(const ValueKey('chat_scroll_floating_btn')), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('点击顶部「加载更早消息」后保持原阅读位置不跳回最顶', (tester) async {
      tester.view.physicalSize = const Size(420, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final currentMsgs = [
        _makeUserMsg(10, '【原首条锚点消息】'),
        _makeAiMsg(11, '回复11\n${'正文内容\n' * 10}'),
        _makeUserMsg(12, '问题12'),
        _makeAiMsg(13, '回复13\n${'正文内容\n' * 10}'),
      ];
      final fakeHub = _FakeHubController(
        HubState(
          nodes: const [testNode],
          selectedNodeId: 'node-1',
          activeSessionId: 'sess-3',
          activeSessionTitle: '加载更早测试',
          messages: currentMsgs,
          hasMoreMessages: true,
        ),
      );
      fakeHub.earlierToPrepend = [
        for (var i = 1; i <= 6; i++)
          _makeAiMsg(i, '更早的历史消息 #$i\n${'历史文本行\n' * 8}'),
      ];

      await tester.pumpWidget(
        AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
          overrides: [hubControllerProvider.overrideWith(() => fakeHub)],
          child: const MaterialApp(home: HomeScreen(user: testUser)),
        )),
      );
      await tester.pumpAndSettle();

      final controller = tester.widget<ListView>(find.byType(ListView).first).controller!;

      // 滑到顶部并点击「加载更早消息」
      controller.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('加载更早消息'), findsOneWidget);

      await tester.tap(find.text('加载更早消息'));
      await tester.pumpAndSettle();

      // 加载完成后，偏移量已向右补偿（不再停在 0 跳到最老的那一条），原锚点消息仍在视口内
      expect(controller.position.pixels, greaterThan(200));
      expect(find.textContaining('【原首条锚点消息】'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('进入末尾含超长 AI 回复的已有会话时默认定位到最后一次用户提示词，切走再切回同样定位且与定位条最下锚点一致', (tester) async {
      tester.view.physicalSize = const Size(420, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final msgs = [
        _makeUserMsg(1, '问题1'),
        _makeAiMsg(2, '简短回复1\n第二行\n第三行'),
        _makeUserMsg(3, '问题2'),
        _makeAiMsg(4, '简短回复2\n第二行\n第三行'),
        _makeUserMsg(5, '请给我一份完整总结'),
        _makeAiMsg(6, makeLongText('【末条超长总结开头】', lines: 90)),
      ];
      final fakeHub = _FakeHubController(
        HubState(
          nodes: const [testNode],
          selectedNodeId: 'node-1',
          activeSessionId: 'sess-4',
          activeSessionTitle: '超长末条会话',
          messages: msgs,
        ),
      );

      await tester.pumpWidget(
        AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
          overrides: [hubControllerProvider.overrideWith(() => fakeHub)],
          child: const MaterialApp(home: HomeScreen(user: testUser)),
        )),
      );
      await tester.pumpAndSettle();

      final controller = tester.widget<ListView>(find.byType(ListView).first).controller!;
      expect(controller.position.maxScrollExtent, greaterThan(600));
      expect(find.text('请给我一份完整总结'), findsOneWidget);
      expect(find.textContaining('【末条超长总结开头】'), findsOneWidget);
      expect(controller.position.pixels, lessThan(controller.position.maxScrollExtent - 300));
      expect(find.byKey(const ValueKey('chat_scroll_floating_btn')), findsOneWidget);

      final initialOffset = controller.position.pixels;

      // 用户滑回顶部 0 后，切去 sess-other 再切回 sess-4：不记忆旧位置，重新定位到最后一次用户提示词
      controller.jumpTo(0);
      await tester.pumpAndSettle();

      fakeHub.state = fakeHub.state.copyWith(
        activeSessionId: 'sess-other',
        activeSessionTitle: '其他会话',
        messages: [_makeUserMsg(1, 'hi'), _makeAiMsg(2, 'hello')],
      );
      await tester.pumpAndSettle();

      fakeHub.state = fakeHub.state.copyWith(
        activeSessionId: 'sess-4',
        activeSessionTitle: '超长末条会话',
        messages: msgs,
      );
      await tester.pumpAndSettle();

      expect(controller.position.pixels, closeTo(initialOffset, 2.0));
      expect(find.text('请给我一份完整总结'), findsOneWidget);
      expect(find.textContaining('【末条超长总结开头】'), findsOneWidget);

      // 再次滑回顶部 0，并拖动右侧定位条到最下一个锚点，验证默认定位与定位条最下锚点一致
      controller.jumpTo(0);
      await tester.pumpAndSettle();

      final railRect = tester.getRect(find.byType(PromptJumpRail));
      final gesture = await tester.startGesture(Offset(railRect.right - 20, railRect.center.dy));
      await tester.pump(const Duration(milliseconds: 32));
      await gesture.moveTo(Offset(railRect.right - 20, railRect.center.dy + 22));
      await tester.pump(const Duration(milliseconds: 32));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(controller.position.pixels, closeTo(initialOffset, 2.0));
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('手机端长会话含大量折叠步骤与高差回复时，滑动 PromptJumpRail 松手能精准跨屏定位到目标消息', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var step = 1;
      final msgs = <AgentMessage>[
        _makeUserMsg(step++, '【第一轮锚点提问】'),
        _makeAiMsg(step++, '第一轮简短回复'),
        _makeUserMsg(step++, '【第二轮关键锚点】'),
        _makeAiMsg(step++, '第二轮简短回复'),
      ];
      // 后面 4 轮每轮塞入 12 个中间折叠步骤 + 超长最终回复，严重扭曲 msgIdx 与像素高度比例
      for (var turn = 3; turn <= 6; turn++) {
        msgs.add(_makeUserMsg(step++, '第 $turn 轮复杂指令'));
        for (var k = 0; k < 12; k++) {
          msgs.add(
            _makeAiMsg(
              step++,
              '',
              toolCalls: [
                ToolCallItem(name: 'read_file', args: {'path': 'file_${turn}_$k.dart'}),
              ],
            ),
          );
        }
        msgs.add(_makeAiMsg(step++, makeLongText('第 $turn 轮超长总结', lines: 70)));
      }

      final fakeHub = _FakeHubController(
        HubState(
          nodes: const [testNode],
          selectedNodeId: 'node-1',
          activeSessionId: 'sess-rail',
          activeSessionTitle: '定位条跨屏测试',
          messages: msgs,
        ),
      );

      await tester.pumpWidget(
        AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
          overrides: [hubControllerProvider.overrideWith(() => fakeHub)],
          child: const MaterialApp(home: HomeScreen(user: testUser)),
        )),
      );
      await tester.pumpAndSettle();

      // 初始定位在最后一轮用户提示词，前两轮早已滚出视口被 ListView 卸载
      expect(find.text('【第二轮关键锚点】'), findsNothing);
      expect(find.byType(PromptJumpRail), findsOneWidget);

      // 找到右侧轨道底部圆点位置，模拟右手拇指带弧度（左偏 80px，旧版 >64px 会误取消）向上滑到第 2 个圆点
      final railFinder = find.byType(PromptJumpRail);
      final railRect = tester.getRect(railFinder);
      final startPos = Offset(railRect.right - 14, railRect.center.dy + 36);

      final gesture = await tester.startGesture(startPos);
      await tester.pump(const Duration(milliseconds: 32));
      // 向上滑向顶部第 1~2 个圆点，同时模拟大拇指向左偏移 80px
      await gesture.moveTo(Offset(railRect.right - 94, railRect.center.dy - 36));
      await tester.pump(const Duration(milliseconds: 32));

      // 滑动中预览卡片已显示，且未被误判为取消
      expect(find.textContaining('左滑已取消跳转'), findsNothing);

      await gesture.up();
      await tester.pumpAndSettle();

      // 松手后跨屏二分逼近成功将顶部区域的目标提问滚入视口！
      final landedTop = find.text('【第一轮锚点提问】').evaluate().isNotEmpty ||
          find.text('【第二轮关键锚点】').evaluate().isNotEmpty;
      expect(landedTop, isTrue);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('手机端底部终端浮层收起后能完整播放下滑动画并进入 Offstage 不残留遮挡', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeHub = _FakeHubController(
        HubState(
          nodes: const [testNode],
          selectedNodeId: 'node-1',
          activeSessionId: 'sess-term-hide',
          activeSessionTitle: '终端收起测试',
          messages: [_makeUserMsg(1, 'hello'), _makeAiMsg(2, 'world')],
        ),
      );

      await tester.pumpWidget(
        AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
          overrides: [hubControllerProvider.overrideWith(() => fakeHub)],
          child: const MaterialApp(home: HomeScreen(user: testUser)),
        )),
      );
      await tester.pumpAndSettle();

      // 点击顶栏终端图标展开手机端底部终端浮层
      await tester.tap(find.byIcon(Icons.terminal_rounded).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));

      final offstageFinder = find.byKey(const ValueKey('mobile_terminal_offstage'), skipOffstage: false);
      expect(offstageFinder, findsOneWidget);
      expect(tester.widget<Offstage>(offstageFinder).offstage, isFalse);

      // 点击上方半透明遮罩收起终端（保活后台会话）
      await tester.tapAt(const Offset(40, 100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));

      // 动画结束后必须切入 Offstage(offstage: true)，绝不残留在屏幕底部占据视觉空间
      expect(tester.widget<Offstage>(offstageFinder).offstage, isTrue);

      // 再次点击顶栏终端图标可重新平滑唤出
      await tester.tap(find.byIcon(Icons.terminal_rounded).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(tester.widget<Offstage>(offstageFinder).offstage, isFalse);

      // 卸载前关闭终端释放内部重连定时器
      await tester.tap(find.byIcon(Icons.power_settings_new_rounded));
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
