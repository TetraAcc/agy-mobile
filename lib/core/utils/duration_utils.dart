import '../../models/models.dart';
import 'text_utils.dart';

/// Formats a completed task duration into a concise human-readable label.
String formatTaskDuration(Duration duration) {
  final totalSeconds = duration.inSeconds;
  if (totalSeconds < 1) return '';
  if (totalSeconds < 60) return '${totalSeconds}s';
  final totalMinutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  if (totalMinutes < 60) {
    return seconds == 0 ? '${totalMinutes}m' : '${totalMinutes}m ${seconds}s';
  }
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  return minutes == 0 ? '${hours}h' : '${hours}h ${minutes}m';
}

/// Formats an ongoing task elapsed duration as MM:SS or H:MM:SS.
String formatLiveElapsed(Duration duration) {
  final safeSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final hours = safeSeconds ~/ 3600;
  final minutes = (safeSeconds % 3600) ~/ 60;
  final seconds = safeSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss';
  }
  return '$mm:$ss';
}

DateTime? _parseTimestamp(String raw) {
  final cleaned = raw.trim();
  if (cleaned.isEmpty) return null;
  final numeric = num.tryParse(cleaned);
  if (numeric != null && numeric > 0) {
    final millis = numeric >= 1e11 ? numeric.round() : (numeric * 1000).round();
    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  }
  return DateTime.tryParse(cleaned);
}

/// Formats a message timestamp concisely in local time (`HH:mm`, `MM-dd HH:mm`, or `yyyy-MM-dd HH:mm`).
String formatMessageTimestamp(String raw, {DateTime? now}) {
  final parsed = _parseTimestamp(raw);
  if (parsed == null) return '';
  final local = parsed.toLocal();
  final ref = (now ?? DateTime.now()).toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  if (local.year == ref.year && local.month == ref.month && local.day == ref.day) {
    return '$hh:$mm';
  }
  final mo = local.month.toString().padLeft(2, '0');
  final dd = local.day.toString().padLeft(2, '0');
  if (local.year == ref.year) {
    return '$mo-$dd $hh:$mm';
  }
  return '${local.year}-$mo-$dd $hh:$mm';
}

bool _isStandaloneVisibleAi(AgentMessage m) {
  if (m.content.trim().isNotEmpty) return true;
  if (m.status == 'WAITING_APPROVAL' || m.status == 'WAITING_INPUT') return true;
  return m.toolCalls.any((t) => t.name == 'ask_question');
}

/// Computes elapsed turn durations keyed by the last visible AI message index of each turn.
Map<int, Duration> computeTurnDurationsByMsgIdx(List<AgentMessage> messages) {
  if (messages.isEmpty) return const <int, Duration>{};
  final result = <int, Duration>{};
  var i = 0;
  while (i < messages.length) {
    if (messages[i].isUser) {
      i++;
      continue;
    }
    final startIdx = i;
    while (i + 1 < messages.length && !messages[i + 1].isUser) {
      i++;
    }
    final endIdx = i;

    if (startIdx > 0 && messages[startIdx - 1].isUser) {
      final startTime = _parseTimestamp(messages[startIdx - 1].timestamp);
      if (startTime != null) {
        DateTime? endTime;
        for (var k = endIdx; k >= startIdx; k--) {
          final parsed = _parseTimestamp(messages[k].timestamp);
          if (parsed != null) {
            endTime = parsed;
            break;
          }
        }
        if (endTime != null) {
          final diff = endTime.difference(startTime);
          if (diff.inSeconds >= 1) {
            var targetIdx = endIdx;
            for (var k = endIdx; k >= startIdx; k--) {
              if (_isStandaloneVisibleAi(messages[k])) {
                targetIdx = k;
                break;
              }
            }
            result[targetIdx] = diff;
          }
        }
      }
    }
    i++;
  }
  return result;
}

/// Finds the start timestamp of the latest active user turn.
DateTime? findActiveTurnStartTime(List<AgentMessage> messages) {
  for (var i = messages.length - 1; i >= 0; i--) {
    if (messages[i].isUser) {
      final parsed = _parseTimestamp(messages[i].timestamp);
      if (parsed != null) return parsed;
      break;
    }
  }
  for (var i = messages.length - 1; i >= 0; i--) {
    final parsed = _parseTimestamp(messages[i].timestamp);
    if (parsed != null) return parsed;
  }
  return null;
}

/// Represents a contiguous group of intermediate AI process steps within one turn.
class TurnProcessGroup {
  final int leadIdx;
  final List<int> stepIndices;
  final int totalToolCalls;
  final String previewText;
  final bool isLiveTurn;
  final bool forceExpanded;

  const TurnProcessGroup({
    required this.leadIdx,
    required this.stepIndices,
    required this.totalToolCalls,
    required this.previewText,
    required this.isLiveTurn,
    required this.forceExpanded,
  });

  int get stepCount => stepIndices.length;
}

/// Result of classifying turn process groups and final replies across a message list.
class TurnProcessInfo {
  final Map<int, TurnProcessGroup> groupsByLeadIdx;
  final Map<int, TurnProcessGroup> groupsByMsgIdx;
  final Set<int> intermediateIndices;
  final Set<int> finalReplyIndices;

  const TurnProcessInfo({
    this.groupsByLeadIdx = const <int, TurnProcessGroup>{},
    this.groupsByMsgIdx = const <int, TurnProcessGroup>{},
    this.intermediateIndices = const <int>{},
    this.finalReplyIndices = const <int>{},
  });

  bool isProcessStep(int msgIdx) => groupsByMsgIdx.containsKey(msgIdx);
  bool isIntermediateStep(int msgIdx) => intermediateIndices.contains(msgIdx);
}

bool _hasProcessContent(AgentMessage m) {
  return m.content.trim().isNotEmpty ||
      m.thinking.trim().isNotEmpty ||
      m.toolCalls.isNotEmpty ||
      m.msgType == 'ERROR' ||
      m.msgType == 'ERROR_MESSAGE' ||
      m.status == 'ERROR' ||
      m.status == 'WAITING_APPROVAL' ||
      m.status == 'WAITING_INPUT';
}

bool _requiresVisibleInteraction(AgentMessage m) {
  if (m.msgType == 'ERROR' ||
      m.msgType == 'ERROR_MESSAGE' ||
      m.status == 'ERROR' ||
      m.status == 'WAITING_APPROVAL' ||
      m.status == 'WAITING_INPUT') {
    return true;
  }
  return m.toolCalls.any(
    (t) =>
        t.name == 'ask_question' ||
        (t.name == 'notify_user' &&
            (t.args['BlockedOnUser'] == true || t.args['blocked_on_user'] == true)),
  );
}

String _buildProcessPreview(List<AgentMessage> messages, List<int> stepIndices) {
  for (final idx in stepIndices) {
    final text = messages[idx].content.trim();
    if (text.isNotEmpty) {
      final firstLine = text.split('\n').first.replaceFirst(RegExp(r'^[#>*\-\s]+'), '').trim();
      if (firstLine.isNotEmpty) {
        return TextUtils.truncateSafe(firstLine, 48, ellipsis: '…');
      }
    }
  }
  for (final idx in stepIndices) {
    final think = messages[idx].thinking.trim();
    if (think.isNotEmpty) {
      final firstLine = think.split('\n').first.trim();
      if (firstLine.isNotEmpty) {
        return TextUtils.truncateSafe(firstLine, 48, ellipsis: '…');
      }
    }
  }
  for (final idx in stepIndices) {
    if (messages[idx].toolCalls.isNotEmpty) {
      return messages[idx].toolCalls.first.name;
    }
  }
  return '';
}

/// Groups intermediate process steps per turn so they can be rendered as a collapsible summary.
TurnProcessInfo computeTurnProcessInfo(
  List<AgentMessage> messages, {
  bool isActiveSessionRunning = false,
}) {
  if (messages.isEmpty) return const TurnProcessInfo();
  final groupsByLeadIdx = <int, TurnProcessGroup>{};
  final groupsByMsgIdx = <int, TurnProcessGroup>{};
  final intermediateIndices = <int>{};
  final finalReplyIndices = <int>{};

  var i = 0;
  while (i < messages.length) {
    if (messages[i].isUser) {
      i++;
      continue;
    }
    final startIdx = i;
    while (i + 1 < messages.length && !messages[i + 1].isUser) {
      i++;
    }
    final endIdx = i;
    final isLiveTailTurn = (endIdx == messages.length - 1) && isActiveSessionRunning;

    var finalIdx = -1;
    for (var k = endIdx; k >= startIdx; k--) {
      if (_isStandaloneVisibleAi(messages[k])) {
        finalIdx = k;
        break;
      }
    }

    // While a turn is actively running and the latest visible step invoked tools,
    // keep it in the process group until the final summary reply arrives.
    if (isLiveTailTurn && finalIdx != -1 && messages[finalIdx].toolCalls.isNotEmpty) {
      finalIdx = -1;
    }

    if (finalIdx != -1) {
      finalReplyIndices.add(finalIdx);
    }

    final processEnd = finalIdx != -1 ? finalIdx - 1 : endIdx;
    final stepIndices = <int>[];
    var totalToolCalls = 0;
    var hasInteraction = false;
    var hasThinkingOrTools = false;

    for (var k = startIdx; k <= processEnd; k++) {
      final msg = messages[k];
      if (!_hasProcessContent(msg)) continue;
      stepIndices.add(k);
      totalToolCalls += msg.toolCalls.length;
      if (msg.thinking.trim().isNotEmpty || msg.toolCalls.isNotEmpty) {
        hasThinkingOrTools = true;
      }
      if (_requiresVisibleInteraction(msg)) {
        hasInteraction = true;
      }
    }

    if (stepIndices.isNotEmpty && (hasThinkingOrTools || hasInteraction)) {
      intermediateIndices.addAll(stepIndices);
      final group = TurnProcessGroup(
        leadIdx: stepIndices.first,
        stepIndices: List<int>.unmodifiable(stepIndices),
        totalToolCalls: totalToolCalls,
        previewText: _buildProcessPreview(messages, stepIndices),
        isLiveTurn: isLiveTailTurn,
        forceExpanded: hasInteraction,
      );
      groupsByLeadIdx[group.leadIdx] = group;
      for (final idx in stepIndices) {
        groupsByMsgIdx[idx] = group;
      }
    }

    i++;
  }

  return TurnProcessInfo(
    groupsByLeadIdx: groupsByLeadIdx,
    groupsByMsgIdx: groupsByMsgIdx,
    intermediateIndices: intermediateIndices,
    finalReplyIndices: finalReplyIndices,
  );
}
