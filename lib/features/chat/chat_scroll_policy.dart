import 'dart:math' as math;

import '../../models/models.dart';

/// 稳定的消息身份标识。
/// 相比 [AgentMessage.messageKey]（包含 content.length），同一条消息在流式输出
/// 期间保持不变，避免重建 GlobalKey 或误判为“新到达消息”。
String chatMessageIdentity(AgentMessage msg) {
  if (msg.stepIndex >= 0) {
    return '${msg.stepIndex}_${msg.msgType}';
  }
  return 'opt_${msg.stepIndex}_${msg.msgType}_${msg.timestamp}';
}

/// 判断消息末尾是否包含需要用户立即操作的交互状态（审批 / 提问卡片等）。
bool messageNeedsBottomAttention(AgentMessage msg) {
  if (msg.status == 'WAITING_APPROVAL' || msg.status == 'WAITING_INPUT') {
    return true;
  }
  return msg.toolCalls.any((t) => t.name == 'ask_question');
}

enum ChatScrollActionType {
  none,
  initialSessionPosition,
  scrollToBottom,
  revealMessageTop,
  markUnread,
  preservePrependAnchor,
}

class ChatScrollDecision {
  final ChatScrollActionType type;
  final String? targetMessageId;

  const ChatScrollDecision(this.type, {this.targetMessageId});

  static const none = ChatScrollDecision(ChatScrollActionType.none);
}

/// 根据消息列表前后快照与当前滚动状态，决定正向聊天列表应执行的滚动动作。
///
/// 核心原则：
/// 1. 收到新 AI 回复或流式变长时，绝不强制把长消息拽到最底部；
/// 2. 用户在底部等待回复时，仅温和露出新消息开头（不越过开头滚到底）；
/// 3. 用户正在上滑看历史时，完全不打断阅读，仅标记有新消息；
/// 4. 自己发出新消息时，滚动到底部展示刚发的消息与思考指示器。
ChatScrollDecision decideChatScrollAction({
  required String prevSessionId,
  required String nextSessionId,
  required List<AgentMessage> prevMessages,
  required List<AgentMessage> nextMessages,
  required bool wasNearBottom,
}) {
  if (nextSessionId.isEmpty || nextMessages.isEmpty) {
    return ChatScrollDecision.none;
  }

  // 1. 切换会话或首次加载出消息
  if (prevSessionId != nextSessionId || prevMessages.isEmpty) {
    return ChatScrollDecision(
      ChatScrollActionType.initialSessionPosition,
      targetMessageId: chatMessageIdentity(nextMessages.last),
    );
  }

  final prevIds = prevMessages.map(chatMessageIdentity).toList(growable: false);
  final nextIds = nextMessages.map(chatMessageIdentity).toList(growable: false);
  final prevIdSet = prevIds.toSet();

  // 2. 头部加载更早历史消息（原首条消息整体向后平移）
  final prevFirstId = prevIds.first;
  final shiftedFirstIdx = nextIds.indexOf(prevFirstId);
  if (shiftedFirstIdx > 0 && nextMessages.length > prevMessages.length) {
    return ChatScrollDecision(
      ChatScrollActionType.preservePrependAnchor,
      targetMessageId: prevFirstId,
    );
  }

  // 3. 检测末尾新增的消息（按稳定 ID 过滤，流式原地更新不会命中）
  final newTailMessages = <AgentMessage>[];
  for (var i = nextMessages.length - 1; i >= 0; i--) {
    final msg = nextMessages[i];
    final id = nextIds[i];
    if (prevIdSet.contains(id)) {
      break;
    }
    // 排除乐观用户消息被服务端确认后的同一条用户消息替换
    final replacedOptimisticUser = msg.isUser &&
        msg.stepIndex >= 0 &&
        prevMessages.any(
          (p) => p.stepIndex < 0 && p.isUser && p.content == msg.content,
        );
    if (replacedOptimisticUser) {
      continue;
    }
    newTailMessages.add(msg);
  }

  if (newTailMessages.isEmpty) {
    // 同一条消息流式变长或历史更新：保持视口绝对稳定，不跳动
    return ChatScrollDecision.none;
  }

  // 恢复时间顺序（最早的新增消息在前，最新的在后）
  final orderedNew = newTailMessages.reversed.toList(growable: false);
  final latestNew = orderedNew.last;

  // 4. 用户自己刚发出消息 -> 滚动到底部展示
  if (latestNew.isUser) {
    return ChatScrollDecision(
      ChatScrollActionType.scrollToBottom,
      targetMessageId: chatMessageIdentity(latestNew),
    );
  }

  // 5. 收到 AI 新消息：优先锚定本批次第一条非纯工具 AI 正文消息，否则锚定首条新消息
  final firstAnchorMsg = orderedNew.firstWhere(
    (m) => !m.isUser && !m.isPureToolStep,
    orElse: () => orderedNew.firstWhere(
      (m) => !m.isUser,
      orElse: () => latestNew,
    ),
  );
  final anchorId = chatMessageIdentity(firstAnchorMsg);

  if (!wasNearBottom) {
    return ChatScrollDecision(
      ChatScrollActionType.markUnread,
      targetMessageId: anchorId,
    );
  }

  return ChatScrollDecision(
    ChatScrollActionType.revealMessageTop,
    targetMessageId: anchorId,
  );
}

/// 计算“露出指定消息开头（绝不把开头顶出屏幕上沿）”所需的目标滚动偏移。
///
/// 返回 `null` 表示当前视口已经合适，无需滚动。
/// - [currentOffset] 当前 ScrollController.offset
/// - [maxScrollExtent] 当前列表 maxScrollExtent
/// - [viewportHeight] 列表视口高度
/// - [itemTopInViewport] 目标消息顶部相对视口顶部的偏移（可为负或超出 viewportHeight）
/// - [itemHeight] 目标消息渲染高度
/// - [alignTopDirectly] 若为 true（如点击“有新消息”或进会话定位超长回复），始终将消息顶部对齐视口顶部留白处（若整体很短则自然停在底部）
double? computeRevealMessageScrollOffset({
  required double currentOffset,
  required double maxScrollExtent,
  required double viewportHeight,
  required double itemTopInViewport,
  required double itemHeight,
  double topPadding = 12.0,
  double bottomPadding = 20.0,
  bool alignTopDirectly = false,
}) {
  if (maxScrollExtent <= 0 || viewportHeight <= 0) {
    return null;
  }

  final itemTopScrollOffset = currentOffset + itemTopInViewport;
  final itemBottomScrollOffset = itemTopScrollOffset + itemHeight;
  final topAlignedTarget = (itemTopScrollOffset - topPadding).clamp(0.0, maxScrollExtent);
  final isLongMessage = itemHeight + topPadding + bottomPadding > viewportHeight;

  if (alignTopDirectly) {
    // 始终优先将目标消息顶部对齐视口顶部留白处；
    // 若该消息位于列表末尾且较短，clamp(0, maxScrollExtent) 会自然停在底部并完整展示它。
    if ((topAlignedTarget - currentOffset).abs() < 4.0) return null;
    return topAlignedTarget;
  }

  // 自动温和露出新到达的消息：
  if (!isLongMessage) {
    // 短消息若已完整在视口内，不动
    final isTopVisible = itemTopInViewport >= 0;
    final isBottomVisible = itemTopInViewport + itemHeight <= viewportHeight - bottomPadding;
    if (isTopVisible && isBottomVisible) {
      return null;
    }
    final desiredForFull = (itemBottomScrollOffset - viewportHeight + bottomPadding)
        .clamp(0.0, maxScrollExtent);
    final target = math.min(desiredForFull, topAlignedTarget);
    if ((target - currentOffset).abs() < 4.0) return null;
    return target;
  }

  // 长消息（超过一屏）：
  // 只要开头已经在视口上 65% 范围内，就绝对原地不动，让用户直接从第一行开始读！
  if (itemTopInViewport >= 0 && itemTopInViewport <= viewportHeight * 0.65) {
    return null;
  }

  // 若开头太靠下或已被挤出视口底边，或意外在上方被裁切，仅滚到开头对齐顶部，绝不滚到末尾
  if ((topAlignedTarget - currentOffset).abs() < 4.0) return null;
  return topAlignedTarget;
}
