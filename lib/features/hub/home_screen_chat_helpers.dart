part of 'home_screen.dart';

extension _HomeScreenChatHelpersExt on _HomeScreenState {
  Widget _buildDraftOptionsRow(
    BuildContext context,
    HubState hubState,
    HubController hubNotifier,
    bool isDark,
  ) {
    final borderColor = context.surfaces.hairline;
    final surface = context.surfaces.cardBg;
    final textPrimary = context.surfaces.textPrimary;
    final textSecondary = context.surfaces.textSecondary;
    final primary = Theme.of(context).colorScheme.primary;

    final projectMap = <String, ({String workspacePath, String rootId})>{};
    for (final entry in hubState.projects.entries) {
      final lowName = entry.key.trim().toLowerCase();
      if (lowName == 'cli project' || lowName == 'default-cli-project') {
        continue;
      }
      if (entry.value.isEmpty) continue;
      final firstWithWs = entry.value.firstWhere(
        (s) => s.workspacePath.isNotEmpty,
        orElse: () => entry.value.first,
      );
      if (firstWithWs.workspacePath.isNotEmpty) {
        projectMap[entry.key] = (
          workspacePath: firstWithWs.workspacePath,
          rootId: firstWithWs.rootId.isNotEmpty ? firstWithWs.rootId : 'scratch',
        );
      }
    }

    final activeProjectLabel = hubState.draftProjectName.isNotEmpty
        ? hubState.draftProjectName
        : context.l10n.hubDefaultScratchDir;

    final isCliNode = hubState.currentNode?.engine == 'cli' ||
        hubState.selectedNodeId == 'deck';
    final effectiveDraftMode =
        (!isCliNode && hubState.selectedMode == 'accept-edits')
            ? 'auto'
            : hubState.selectedMode;
    final modeLabel = switch (effectiveDraftMode) {
      'turbo' => 'Turbo',
      'plan' => context.l10n.chatModelModePlan,
      'accept-edits' => context.l10n.chatModelModeAcceptEdits,
      _ => context.l10n.chatModelModeAuto,
    };

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        PopupMenuButton<String>(
          key: const ValueKey('draft_project_picker'),
          tooltip: context.l10n.hubSelectWorkspaceTip,
          onSelected: (value) {
            if (value == '__open_new_workspace__') {
              unawaited(_openNewProjectDialog());
              return;
            }
            if (value == '__scratch__') {
              hubNotifier.setDraftProject();
              return;
            }
            final target = projectMap[value];
            if (target != null) {
              hubNotifier.setDraftProject(
                projectName: value,
                workspacePath: target.workspacePath,
                rootId: target.rootId,
              );
            }
          },
          itemBuilder: (_) => [
            if (hubState.canWrite && hubState.selectedNodeId.isNotEmpty) ...[
              PopupMenuItem<String>(
                value: '__open_new_workspace__',
                child: Row(
                  children: [
                    Icon(Icons.create_new_folder_outlined, size: 16, color: primary),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.hubOpenNewWorkspaceMenu,
                      style: TextStyle(color: primary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
            ],
            PopupMenuItem<String>(
              value: '__scratch__',
              child: Text(context.l10n.hubDefaultScratchDir),
            ),
            for (final name in projectMap.keys)
              PopupMenuItem<String>(
                value: name,
                child: Text(name, overflow: TextOverflow.ellipsis),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: hubState.draftProjectName.isNotEmpty ? primary.withValues(alpha: 0.45) : borderColor,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: 14,
                  color: hubState.draftProjectName.isNotEmpty ? primary : textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  activeProjectLabel,
                  style: TextStyle(fontSize: 12, color: textPrimary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded, size: 15, color: textSecondary),
              ],
            ),
          ),
        ),
        PopupMenuButton<String>(
          key: const ValueKey('draft_mode_picker'),
          tooltip: context.l10n.hubSelectExecModeTip,
          onSelected: hubNotifier.setSelectedMode,
          itemBuilder: (_) {
            final lang = Localizations.localeOf(context).languageCode;
            final turboLabel = switch (lang) {
              'zh' => '极速 (Turbo · 自动执行命令)',
              'ja' => 'ターボ (Turbo · コマンド自動実行)',
              _ => 'Turbo (Auto-run commands)',
            };
            return [
              PopupMenuItem<String>(value: 'auto', child: Text(context.l10n.chatModelModeAuto)),
              PopupMenuItem<String>(value: 'turbo', child: Text(turboLabel)),
              if (isCliNode)
                PopupMenuItem<String>(value: 'accept-edits', child: Text(context.l10n.chatModelModeAcceptEdits)),
              PopupMenuItem<String>(value: 'plan', child: Text(context.l10n.chatModelModePlan)),
            ];
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune_rounded, size: 14, color: textSecondary),
                const SizedBox(width: 6),
                Text(
                  modeLabel,
                  style: TextStyle(fontSize: 12, color: textPrimary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded, size: 15, color: textSecondary),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _ensureMentionWorkspaceFiles(HubState hubState) async {
    final nodeId = hubState.selectedNodeId;
    final rootId = hubState.activeRootId.isNotEmpty ? hubState.activeRootId : 'scratch';
    final cacheKey = '$nodeId::$rootId';
    if (nodeId.isEmpty || _loadingMentionFiles || _mentionFilesCacheKey == cacheKey) {
      return;
    }
    _loadingMentionFiles = true;
    try {
      final api = ref.read(apiClientProvider);
      final tree = await api.getFileTree(nodeId, rootId);
      final collected = <String>[];
      for (final entry in tree.items) {
        if (entry.path.isNotEmpty) {
          collected.add(entry.path);
        }
      }
      if (!mounted) return;
      _updateState(() {
        _mentionFilesCacheKey = cacheKey;
        _mentionFilesCache = collected;
      });
    } catch (_) {
      // Non-fatal: still show session changes & recent sessions
    } finally {
      _loadingMentionFiles = false;
    }
  }

  Widget _buildAtMentionPopup({
    required TextEditingValue val,
    required HubState hubState,
    required bool isDark,
  }) {
    if (hubState.selectedNodeId.isEmpty || !hubState.canWrite) {
      return const SizedBox.shrink();
    }
    final sel = val.selection;
    final cursor = (sel.isValid && sel.baseOffset >= 0 && sel.baseOffset <= val.text.length)
        ? sel.baseOffset
        : val.text.length;
    final prefix = val.text.substring(0, cursor);

    // Leading "/" slash command workflow & node Skills menu
    final slashMatch = RegExp(r'^/([^\s]{0,24})$').firstMatch(prefix.trimLeft());
    if (slashMatch != null && !prefix.contains('\n')) {
      if (!_dismissedSlashMenu) {
        final nodeId = ref.read(hubControllerProvider).selectedNodeId;
        _ensureNodeSlashSkillsLoaded(nodeId);
        final sq = (slashMatch.group(1) ?? '').toLowerCase();
        final allCommands = <SlashCommandOption>[
          ...kBuiltinSlashCommands,
          ...(_nodeSlashSkillsCache[nodeId] ?? const <SlashCommandOption>[]),
        ];
        final matched = allCommands
            .where((c) =>
                sq.isEmpty ||
                c.command.substring(1).toLowerCase().contains(sq) ||
                c.title.toLowerCase().contains(sq) ||
                c.description.toLowerCase().contains(sq))
            .take(10)
            .toList();
        if (matched.isNotEmpty) {
          return SlashCommandPopup(
            isDark: isDark,
            query: sq,
            items: matched,
            onDismiss: () => _updateState(() => _dismissedSlashMenu = true),
            onSelect: (cmd) {
              final nextText = cmd.expandedPrompt;
              _inputController.value = TextEditingValue(
                text: nextText,
                selection: TextSelection.collapsed(offset: nextText.length),
              );
            },
          );
        }
      }
    } else if (_dismissedSlashMenu) {
      _dismissedSlashMenu = false;
    }

    final match = RegExp(r'(?:^|\s)@([^\s@]{0,60})$').firstMatch(prefix);
    if (match == null) {
      _dismissedMentionAnchor = -1;
      return const SizedBox.shrink();
    }
    final atOffset = prefix.lastIndexOf('@');
    if (atOffset < 0 || atOffset == _dismissedMentionAnchor) {
      return const SizedBox.shrink();
    }
    final query = (match.group(1) ?? '').trim();
    final qLow = query.toLowerCase();

    unawaited(_ensureMentionWorkspaceFiles(hubState));

    final candidates = <AtMentionCandidate>[];
    final seenPaths = <String>{};

    if (_mentionCategory == 'all' || _mentionCategory == 'file') {
      for (final f in hubState.sessionChanges.files) {
        final p = f.filePath.trim();
        if (p.isEmpty || !seenPaths.add(p)) continue;
        if (qLow.isEmpty || p.toLowerCase().contains(qLow)) {
          final norm = p.replaceAll('\\', '/');
          final base = norm.split('/').last;
          candidates.add(AtMentionCandidate(
            category: 'file',
            title: base,
            subtitle: context.l10n.hubTurnChangesSubtitle,
            insertText: '@$p',
          ));
        }
      }
      for (final p in _mentionFilesCache) {
        if (!seenPaths.add(p)) continue;
        if (qLow.isEmpty || p.toLowerCase().contains(qLow)) {
          final norm = p.replaceAll('\\', '/');
          final parts = norm.split('/');
          final base = parts.last;
          final dir = parts.length > 1 ? parts.sublist(0, parts.length - 1).join('/') : '';
          candidates.add(AtMentionCandidate(
            category: 'file',
            title: base,
            subtitle: dir,
            insertText: '@$p',
          ));
        }
      }
    }

    if (_mentionCategory == 'all' || _mentionCategory == 'session') {
      final allSessions = <(SessionItem, String)>[
        for (final s in hubState.generalSessions) (s, context.l10n.hubHistorySessionTag),
        for (final entry in hubState.projects.entries)
          for (final s in entry.value) (s, entry.key),
      ];
      final seenSids = <String>{};
      for (final (s, projLabel) in allSessions) {
        if (s.id == hubState.activeSessionId || !seenSids.add(s.id)) continue;
        final title = s.title.trim().isNotEmpty ? s.title.trim() : s.id;
        if (qLow.isEmpty ||
            title.toLowerCase().contains(qLow) ||
            s.id.toLowerCase().contains(qLow)) {
          candidates.add(AtMentionCandidate(
            category: 'session',
            title: title,
            subtitle: projLabel,
            insertText: '@session:${s.id}',
          ));
        }
      }
    }

    final limited = candidates.take(12).toList();
    return AtMentionPopup(
      isDark: isDark,
      query: query,
      selectedCategory: _mentionCategory,
      onCategoryChanged: (cat) => _updateState(() => _mentionCategory = cat),
      items: limited,
      onDismiss: () => _updateState(() => _dismissedMentionAnchor = atOffset),
      onSelect: (item) {
        final before = val.text.substring(0, atOffset);
        final after = val.text.substring(cursor);
        final inserted = '${item.insertText} ';
        final nextText = '$before$inserted$after';
        final nextCursor = before.length + inserted.length;
        _inputController.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextCursor),
        );
      },
    );
  }
}
