import 'package:agy_remote/features/sessions/quota_drawer.dart';
import 'package:agy_remote/l10n/generated/app_localizations.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapDrawer({
  required bool isPermanentSidebar,
  required List<SessionItem> generalSessions,
  Future<void> Function(List<SessionItem>)? onBatchArchive,
  Future<void> Function(List<SessionItem>)? onBatchDelete,
  ValueChanged<SessionItem>? onSwitchSession,
}) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: QuotaDrawer(
        nodes: const [
          HostNode(
            id: 'win',
            name: 'Windows PC',
            isOnline: true,
            engineAlive: true,
            canWrite: true,
            canDelete: true,
          ),
        ],
        selectedNode: 'win',
        onSwitchNode: (_) {},
        quotaData: null,
        isLoadingQuota: false,
        onRequestQuota: () {},
        canWrite: true,
        canDelete: true,
        isPermanentSidebar: isPermanentSidebar,
        onNewSession: () {},
        projects: const {},
        generalSessions: generalSessions,
        activeSessionId: 's1',
        onSwitchSession: onSwitchSession ?? (_) {},
        onDeleteSession: (_) {},
        onPermanentDeleteSession: (_) {},
        onBatchArchiveSessions: onBatchArchive,
        onBatchPermanentDeleteSessions: onBatchDelete,
        isDark: true,
        onToggleTheme: (_) {},
        onSelectAccentTheme: (_) {},
      ),
    ),
  );
}

void main() {
  const sessions = [
    SessionItem(id: 's1', title: 'Session One', updatedAt: '10:00'),
    SessionItem(id: 's2', title: 'Session Two', updatedAt: '10:01'),
    SessionItem(id: 's3', title: 'Session Three', updatedAt: '10:02'),
  ];

  testWidgets('Mobile long-press enters multi-select and batch archives', (tester) async {
    tester.view.physicalSize = const Size(400, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    List<SessionItem>? archived;
    await tester.pumpWidget(
      _wrapDrawer(
        isPermanentSidebar: false,
        generalSessions: sessions,
        onBatchArchive: (items) async => archived = items,
      ),
    );
    await tester.pumpAndSettle();

    // Mobile keeps switcher clean without desktop multi-select button
    expect(find.byKey(const ValueKey('sidebar_multi_select_btn')), findsNothing);

    // Long-press s1 -> open sheet -> tap "批量选择"
    await tester.longPress(find.text('Session One'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('session_sheet_multi_select')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('sidebar_multi_select_bar')), findsOneWidget);
    expect(find.text('已选 1 项'), findsOneWidget);

    // Tap s2 to toggle select
    await tester.tap(find.text('Session Two'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 项'), findsOneWidget);

    // Batch archive
    await tester.tap(find.byKey(const ValueKey('sidebar_batch_archive_btn')));
    await tester.pumpAndSettle();

    expect(archived?.map((e) => e.id).toList(), ['s1', 's2']);
    expect(find.byKey(const ValueKey('sidebar_multi_select_bar')), findsNothing);
  });

  testWidgets('Desktop supports Ctrl+Click, Shift+Click range select, and confirmed batch delete',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    List<SessionItem>? deleted;
    SessionItem? switched;
    await tester.pumpWidget(
      _wrapDrawer(
        isPermanentSidebar: true,
        generalSessions: sessions,
        onSwitchSession: (s) => switched = s,
        onBatchDelete: (items) async => deleted = items,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('sidebar_multi_select_btn')), findsOneWidget);

    // Ctrl + Click s1 enters multi-select without switching session
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text('Session One'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(switched, isNull);
    expect(find.byKey(const ValueKey('sidebar_multi_select_bar')), findsOneWidget);
    expect(find.text('已选 1 项'), findsOneWidget);

    // Shift + Click s3 selects s1..s3
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(find.text('Session Three'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();

    expect(find.text('已选 3 项'), findsOneWidget);

    // Open confirm dialog and confirm permanent delete
    await tester.tap(find.byKey(const ValueKey('sidebar_batch_delete_btn')));
    await tester.pumpAndSettle();
    expect(find.text('永久删除 3 个会话？'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sidebar_batch_delete_confirm_btn')));
    await tester.pumpAndSettle();

    expect(deleted?.map((e) => e.id).toList(), ['s1', 's2', 's3']);
    expect(find.byKey(const ValueKey('sidebar_multi_select_bar')), findsNothing);
  });
}
