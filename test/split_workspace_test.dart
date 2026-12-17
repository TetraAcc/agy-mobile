import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agy_remote/features/hub/split_workspace_host.dart';
import 'package:agy_remote/features/sessions/quota_drawer.dart';
import 'package:agy_remote/models/models.dart';

void main() {
  group('SplitWorkspaceController', () {
    test('toggleSwapSides mirrors ratio and resets cleanly on close', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final ctrl = container.read(splitWorkspaceProvider.notifier);
      ctrl.updateViewportCapability(true);
      ctrl.syncPrimaryContext(nodeId: 'windows', sessionId: 's1');
      ctrl.openSplit();
      ctrl.setSplitRatio(0.38);

      var s = container.read(splitWorkspaceProvider);
      expect(s.isOpen, isTrue);
      expect(s.isSwapped, isFalse);
      expect(s.splitRatio, closeTo(0.38, 0.001));

      ctrl.toggleSwapSides();
      s = container.read(splitWorkspaceProvider);
      expect(s.isSwapped, isTrue);
      expect(s.splitRatio, closeTo(0.62, 0.001));

      ctrl.setSplitRatio(0.95);
      expect(container.read(splitWorkspaceProvider).splitRatio, closeTo(0.70, 0.001));

      ctrl.closeSplit();
      s = container.read(splitWorkspaceProvider);
      expect(s.isOpen, isFalse);
      expect(s.isSwapped, isFalse);
      expect(s.secondaryNodeId, isEmpty);
      expect(s.secondarySessionId, isEmpty);
    });

    test('openSplit with explicit target increments targetRequestSeq', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final ctrl = container.read(splitWorkspaceProvider.notifier);
      ctrl.openSplit(
        targetNodeId: 'deck',
        targetSessionId: 'sess-deck-1',
        targetSessionTitle: '行程安排',
      );
      final s1 = container.read(splitWorkspaceProvider);
      expect(s1.isOpen, isTrue);
      expect(s1.targetRequestSeq, 1);
      expect(s1.pendingTargetNodeId, 'deck');
      expect(s1.pendingTargetSessionId, 'sess-deck-1');

      ctrl.openSplit(
        targetNodeId: 'windows',
        targetSessionId: 'sess-win-2',
      );
      final s2 = container.read(splitWorkspaceProvider);
      expect(s2.targetRequestSeq, 2);
      expect(s2.pendingTargetNodeId, 'windows');
      expect(s2.pendingTargetSessionId, 'sess-win-2');
    });

    test('closeIfSecondaryMatches closes split only when secondary or pending session matches', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ctrl = container.read(splitWorkspaceProvider.notifier);

      ctrl.openSplit(targetNodeId: 'windows', targetSessionId: 'sess-2');
      ctrl.syncSecondaryContext(nodeId: 'windows', sessionId: 'sess-2');
      expect(container.read(splitWorkspaceProvider).isOpen, isTrue);

      // Deleting an unrelated session leaves split open.
      expect(ctrl.closeIfSecondaryMatches('sess-other'), isFalse);
      expect(container.read(splitWorkspaceProvider).isOpen, isTrue);

      // Deleting the secondary session closes split and clears secondary context.
      expect(ctrl.closeIfSecondaryMatches('sess-2'), isTrue);
      final after = container.read(splitWorkspaceProvider);
      expect(after.isOpen, isFalse);
      expect(after.secondarySessionId, '');
    });
  });

  group('QuotaDrawer split-pane rules', () {
    Widget buildDrawer({required bool allowNewSession}) {
      return MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: QuotaDrawer(
              nodes: const [
                HostNode(id: 'windows', name: 'Windows PC', isOnline: true, canWrite: true),
                HostNode(id: 'deck', name: 'Steam Deck', isOnline: true, canWrite: true),
              ],
              selectedNode: 'windows',
              onSwitchNode: (_) {},
              quotaData: null,
              isLoadingQuota: false,
              onRequestQuota: () {},
              canWrite: true,
              allowNewSession: allowNewSession,
              onNewSession: () {},
              projects: const {
                'TetraSync': [
                  SessionItem(id: 's1', title: '当前对话', workspacePath: '/proj'),
                ],
              },
              generalSessions: const [],
              activeSessionId: 's1',
              onSwitchSession: (_) {},
              onDeleteSession: (_) {},
              isDark: true,
              onToggleTheme: (_) {},
              onSelectAccentTheme: (_) {},
            ),
          ),
        ),
      );
    }

    testWidgets('hides new session CTA when allowNewSession is false (same node)', (tester) async {
      await tester.pumpWidget(buildDrawer(allowNewSession: false));
      await tester.pumpAndSettle();
      expect(find.text('新建会话'), findsNothing);
      expect(find.byTooltip('在此项目内新建会话'), findsNothing);
    });

    testWidgets('shows new session CTA when allowNewSession is true (different node)', (tester) async {
      await tester.pumpWidget(buildDrawer(allowNewSession: true));
      await tester.pumpAndSettle();
      expect(find.text('新建会话'), findsOneWidget);
    });
  });
}
