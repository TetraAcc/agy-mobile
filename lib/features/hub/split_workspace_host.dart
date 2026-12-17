import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/resizable_pill_handle.dart';
import '../../models/models.dart';
import 'home_screen.dart';
import 'hub_controller.dart';

/// Lightweight shared coordinator for native dual-pane HomeScreen split mode.
/// Holds only layout/coordination state; each pane runs its own full native
/// [HubController] and [HomeScreen] via nested [ProviderScope].
class SplitWorkspaceState {
  final bool isOpen;
  final bool isSwapped;
  final Axis splitAxis;
  final double splitRatio;
  final bool canSplitByViewport;
  final String primaryNodeId;
  final String primarySessionId;
  final String secondaryNodeId;
  final String secondarySessionId;
  final String? pendingTargetNodeId;
  final String? pendingTargetSessionId;
  final String? pendingTargetSessionTitle;
  final String? pendingTargetRootId;
  final int targetRequestSeq;

  const SplitWorkspaceState({
    this.isOpen = false,
    this.isSwapped = false,
    this.splitAxis = Axis.horizontal,
    this.splitRatio = 0.5,
    this.canSplitByViewport = false,
    this.primaryNodeId = '',
    this.primarySessionId = '',
    this.secondaryNodeId = '',
    this.secondarySessionId = '',
    this.pendingTargetNodeId,
    this.pendingTargetSessionId,
    this.pendingTargetSessionTitle,
    this.pendingTargetRootId,
    this.targetRequestSeq = 0,
  });

  SplitWorkspaceState copyWith({
    bool? isOpen,
    bool? isSwapped,
    Axis? splitAxis,
    double? splitRatio,
    bool? canSplitByViewport,
    String? primaryNodeId,
    String? primarySessionId,
    String? secondaryNodeId,
    String? secondarySessionId,
    String? pendingTargetNodeId,
    String? pendingTargetSessionId,
    String? pendingTargetSessionTitle,
    String? pendingTargetRootId,
    bool clearPendingTarget = false,
    int? targetRequestSeq,
  }) {
    return SplitWorkspaceState(
      isOpen: isOpen ?? this.isOpen,
      isSwapped: isSwapped ?? this.isSwapped,
      splitAxis: splitAxis ?? this.splitAxis,
      splitRatio: splitRatio ?? this.splitRatio,
      canSplitByViewport: canSplitByViewport ?? this.canSplitByViewport,
      primaryNodeId: primaryNodeId ?? this.primaryNodeId,
      primarySessionId: primarySessionId ?? this.primarySessionId,
      secondaryNodeId: secondaryNodeId ?? this.secondaryNodeId,
      secondarySessionId: secondarySessionId ?? this.secondarySessionId,
      pendingTargetNodeId: clearPendingTarget
          ? null
          : (pendingTargetNodeId ?? this.pendingTargetNodeId),
      pendingTargetSessionId: clearPendingTarget
          ? null
          : (pendingTargetSessionId ?? this.pendingTargetSessionId),
      pendingTargetSessionTitle: clearPendingTarget
          ? null
          : (pendingTargetSessionTitle ?? this.pendingTargetSessionTitle),
      pendingTargetRootId: clearPendingTarget
          ? null
          : (pendingTargetRootId ?? this.pendingTargetRootId),
      targetRequestSeq: targetRequestSeq ?? this.targetRequestSeq,
    );
  }
}

class SplitWorkspaceController extends Notifier<SplitWorkspaceState> {
  @override
  SplitWorkspaceState build() => const SplitWorkspaceState();

  void updateViewportCapability(bool canSplit) {
    if (state.canSplitByViewport == canSplit) return;
    state = state.copyWith(canSplitByViewport: canSplit);
  }

  void syncPrimaryContext({required String nodeId, required String sessionId}) {
    if (state.primaryNodeId == nodeId && state.primarySessionId == sessionId) {
      return;
    }
    state = state.copyWith(primaryNodeId: nodeId, primarySessionId: sessionId);
  }

  void syncSecondaryContext({
    required String nodeId,
    required String sessionId,
  }) {
    if (state.secondaryNodeId == nodeId &&
        state.secondarySessionId == sessionId) {
      return;
    }
    state = state.copyWith(
      secondaryNodeId: nodeId,
      secondarySessionId: sessionId,
    );
  }

  void openSplit({
    String? targetNodeId,
    String? targetSessionId,
    String? targetSessionTitle,
    String? targetRootId,
    Axis? axis,
  }) {
    final hasExplicitTarget =
        (targetNodeId != null && targetNodeId.isNotEmpty) ||
            (targetSessionId != null && targetSessionId.isNotEmpty);
    state = state.copyWith(
      isOpen: true,
      splitAxis: axis ?? state.splitAxis,
      pendingTargetNodeId: hasExplicitTarget ? targetNodeId : null,
      pendingTargetSessionId: hasExplicitTarget ? targetSessionId : null,
      pendingTargetSessionTitle: hasExplicitTarget ? targetSessionTitle : null,
      pendingTargetRootId: hasExplicitTarget ? targetRootId : null,
      clearPendingTarget: !hasExplicitTarget,
      targetRequestSeq:
          hasExplicitTarget ? state.targetRequestSeq + 1 : state.targetRequestSeq,
    );
  }

  void closeSplit() {
    if (!state.isOpen) return;
    state = state.copyWith(
      isOpen: false,
      isSwapped: false,
      secondaryNodeId: '',
      secondarySessionId: '',
      clearPendingTarget: true,
    );
  }

  /// Closes the secondary pane if it is currently viewing [sessionId]
  /// (or has [sessionId] pending as its target).
  bool closeIfSecondaryMatches(String sessionId) {
    if (sessionId.isEmpty || !state.isOpen) return false;
    final matchesSecondary = state.secondarySessionId == sessionId;
    final matchesPending = state.pendingTargetSessionId == sessionId;
    if (!matchesSecondary && !matchesPending) return false;
    closeSplit();
    return true;
  }

  void toggleSplit() {
    if (state.isOpen) {
      closeSplit();
    } else {
      openSplit();
    }
  }

  void toggleSwapSides() {
    if (!state.isOpen) return;
    state = state.copyWith(
      isSwapped: !state.isSwapped,
      splitRatio: (1.0 - state.splitRatio).clamp(0.30, 0.70).toDouble(),
    );
  }

  void toggleSplitAxis() {
    final nextAxis = state.splitAxis == Axis.horizontal
        ? Axis.vertical
        : Axis.horizontal;
    state = state.copyWith(splitAxis: nextAxis);
  }

  void setSplitAxis(Axis axis) {
    if (state.splitAxis == axis) return;
    state = state.copyWith(splitAxis: axis);
  }

  void setSplitRatio(double ratio) {
    final clamped = ratio.clamp(0.30, 0.70).toDouble();
    if ((clamped - state.splitRatio).abs() < 0.002) return;
    state = state.copyWith(splitRatio: clamped);
  }
}

final splitWorkspaceProvider =
    NotifierProvider<SplitWorkspaceController, SplitWorkspaceState>(
  SplitWorkspaceController.new,
);

/// Hosts either a single full-width [HomeScreen] or two fully equivalent native
/// [HomeScreen] instances side-by-side (each with its own independent
/// [HubController], native [Drawer], search, terminal, diff review, and WebSocket).
class SplitWorkspaceHost extends ConsumerWidget {
  final UserProfile user;

  const SplitWorkspaceHost({super.key, required this.user});

  Widget _wrapPaneViewport({
    required BuildContext context,
    required double paneWidth,
    required double paneHeight,
    required bool isVertical,
    required bool isFirstPane,
    required bool isSplit,
    required Widget child,
  }) {
    final mq = MediaQuery.of(context);
    final effectiveMq = isSplit
        ? mq.copyWith(
            size: Size(paneWidth, paneHeight),
            padding: isVertical
                ? mq.padding.copyWith(
                    top: isFirstPane ? mq.padding.top : 0,
                    bottom: isFirstPane ? 0 : mq.padding.bottom,
                  )
                : mq.padding.copyWith(
                    left: isFirstPane ? mq.padding.left : 0,
                    right: isFirstPane ? 0 : mq.padding.right,
                  ),
            viewPadding: isVertical
                ? mq.viewPadding.copyWith(
                    top: isFirstPane ? mq.viewPadding.top : 0,
                    bottom: isFirstPane ? 0 : mq.viewPadding.bottom,
                  )
                : mq.viewPadding.copyWith(
                    left: isFirstPane ? mq.viewPadding.left : 0,
                    right: isFirstPane ? 0 : mq.viewPadding.right,
                  ),
          )
        : mq;
    return ClipRect(
      child: MediaQuery(
        data: effectiveMq,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final split = ref.watch(splitWorkspaceProvider);
    final splitNotifier = ref.read(splitWorkspaceProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const dividerThickness = 8.0;

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final totalWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(ctx).width;
        final totalHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(ctx).height;
        final canSplitHorizontal =
            totalWidth >= ResponsiveLayout.splitPaneBreakpoint;
        final canSplitVertical = totalHeight >= 520.0;
        final canSplit = canSplitHorizontal || canSplitVertical;
        if (split.canSplitByViewport != canSplit) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            splitNotifier.updateViewportCapability(canSplit);
          });
        }

        final effectiveAxis = (split.splitAxis == Axis.horizontal &&
                !canSplitHorizontal &&
                canSplitVertical)
            ? Axis.vertical
            : split.splitAxis;
        final isVertical = effectiveAxis == Axis.vertical;
        final showSplit = canSplit &&
            split.isOpen &&
            (isVertical ? canSplitVertical : canSplitHorizontal);

        final usableExtent = math.max(
          200.0,
          (isVertical ? totalHeight : totalWidth) -
              (showSplit ? dividerThickness : 0.0),
        );
        final firstRatio = split.splitRatio.clamp(0.30, 0.70);
        final firstExtent = showSplit
            ? usableExtent * firstRatio
            : (isVertical ? totalHeight : totalWidth);
        final secondExtent = showSplit ? usableExtent - firstExtent : 0.0;

        final primaryIsFirst = !split.isSwapped;
        final primaryWidth = isVertical
            ? totalWidth
            : (showSplit ? (primaryIsFirst ? firstExtent : secondExtent) : totalWidth);
        final primaryHeight = isVertical
            ? (showSplit ? (primaryIsFirst ? firstExtent : secondExtent) : totalHeight)
            : totalHeight;
        final secondaryWidth = isVertical
            ? totalWidth
            : (primaryIsFirst ? secondExtent : firstExtent);
        final secondaryHeight = isVertical
            ? (primaryIsFirst ? secondExtent : firstExtent)
            : totalHeight;

        final primaryFlex = showSplit
            ? ((primaryIsFirst ? firstRatio : (1.0 - firstRatio)) * 1000)
                .round()
                .clamp(300, 700)
            : 1;
        final secondaryFlex =
            ((primaryIsFirst ? (1.0 - firstRatio) : firstRatio) * 1000)
                .round()
                .clamp(300, 700);

        final primaryPane = Expanded(
          key: const ValueKey('split_host_primary_slot'),
          flex: primaryFlex,
          child: _wrapPaneViewport(
            context: ctx,
            paneWidth: primaryWidth,
            paneHeight: primaryHeight,
            isVertical: isVertical,
            isFirstPane: primaryIsFirst,
            isSplit: showSplit,
            child: HomeScreen(
              key: ValueKey('primary_home_${user.username}'),
              user: user,
              isSecondaryPane: false,
            ),
          ),
        );

        if (!showSplit) {
          return Row(children: [primaryPane]);
        }

        final divider = ResizablePillHandle(
          key: const ValueKey('split_host_drag_divider'),
          axis: isVertical ? Axis.horizontal : Axis.vertical,
          isDark: isDark,
          hitThickness: dividerThickness,
          tooltip: context.l10n.splitResizeTip,
          onDoubleTap: () {
            splitNotifier.setSplitRatio(0.5);
            AppTopToast.show(
              ctx,
              context.l10n.splitResetToast,
              duration: const Duration(milliseconds: 1400),
            );
          },
          onDragUpdate: (details) {
            final prev = split.splitRatio;
            final delta = isVertical ? details.delta.dy : details.delta.dx;
            var next = (prev + (delta / usableExtent))
                .clamp(0.30, 0.70)
                .toDouble();
            // Gentle center magnetic snap at 50:50
            if ((next - 0.50).abs() < 0.016) {
              if ((prev - 0.50).abs() >= 0.016) {
                HapticFeedback.selectionClick();
              }
              next = 0.50;
            }
            splitNotifier.setSplitRatio(next);
          },
        );

        final secondaryPane = Expanded(
          key: const ValueKey('split_host_secondary_slot'),
          flex: secondaryFlex,
          child: _wrapPaneViewport(
            context: ctx,
            paneWidth: secondaryWidth,
            paneHeight: secondaryHeight,
            isVertical: isVertical,
            isFirstPane: !primaryIsFirst,
            isSplit: true,
            child: ProviderScope(
              key: ValueKey('secondary_scope_${user.username}'),
              overrides: [
                hubControllerProvider.overrideWith(
                  () => HubController(isSecondaryPane: true),
                ),
              ],
              child: HomeScreen(
                key: ValueKey('secondary_home_${user.username}'),
                user: user,
                isSecondaryPane: true,
              ),
            ),
          ),
        );

        final paneChildren = split.isSwapped
            ? [secondaryPane, divider, primaryPane]
            : [primaryPane, divider, secondaryPane];
        return isVertical
            ? Column(children: paneChildren)
            : Row(children: paneChildren);
      },
    );
  }
}
