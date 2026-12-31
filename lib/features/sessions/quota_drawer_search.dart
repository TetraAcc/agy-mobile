part of 'quota_drawer.dart';

extension _QuotaDrawerSearchExt on _QuotaDrawerState {
  Widget _buildSearchResults(BuildContext context) {
    final query = _searchQuery.toLowerCase();
    final List<({SessionItem session, String? projectName})> results = [];

    for (final entry in widget.projects.entries) {
      for (final s in entry.value) {
        if (s.title.toLowerCase().contains(query) ||
            s.preview.toLowerCase().contains(query) ||
            entry.key.toLowerCase().contains(query)) {
          results.add((session: s, projectName: entry.key));
        }
      }
    }

    for (final s in widget.generalSessions) {
      if (s.title.toLowerCase().contains(query) || s.preview.toLowerCase().contains(query)) {
        results.add((session: s, projectName: null));
      }
    }
    results.sort((a, b) => (b.session.isPinned ? 1 : 0).compareTo(a.session.isPinned ? 1 : 0));

    final localIds = results.map((e) => e.session.id).toSet();
    final remoteHits = (_remoteSearchResult?.query.toLowerCase() == query)
        ? _remoteSearchResult!.hits.where((h) => h.stepIndex != null || !localIds.contains(h.sessionId)).toList()
        : const <SessionSearchHit>[];
    final primary = Theme.of(context).colorScheme.primary;
    final secondaryText = context.surfaces.textSecondary;
    final tertiaryText = context.surfaces.textTertiary;

    Widget buildSearchBarHeader() {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 12, 4),
        child: Row(
          children: [
            if (_isRemoteSearching) ...[
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.8, color: primary),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.l10n.sidebarHistorySearching,
                  style: TextStyle(fontSize: 11, color: tertiaryText),
                ),
              ),
            ] else
              Expanded(
                child: Text(
                  _remoteSearchResult != null
                      ? '${context.l10n.sidebarHistorySearchedCount(_remoteSearchResult!.searchedSessions)}${_remoteSearchResult!.truncated ? context.l10n.sidebarHistorySearchedPartial : ''}'
                      : context.l10n.sidebarSearchScopeHint,
                  style: TextStyle(fontSize: 11, color: tertiaryText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (widget.onSearchHistory != null)
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  _updateState(() => _includeArchivedInSearch = !_includeArchivedInSearch);
                  _scheduleRemoteSearch(_searchQuery, immediate: true);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _includeArchivedInSearch
                        ? primary.withValues(alpha: 0.16)
                        : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _includeArchivedInSearch
                          ? primary.withValues(alpha: 0.45)
                          : (context.surfaces.hairline),
                    ),
                  ),
                  child: Text(
                    context.l10n.sidebarIncludeArchived,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: _includeArchivedInSearch ? FontWeight.w600 : FontWeight.w500,
                      color: _includeArchivedInSearch ? primary : secondaryText,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (results.isEmpty && remoteHits.isEmpty && !_isRemoteSearching) {
      return Column(
        children: [
          buildSearchBarHeader(),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_off_rounded, size: 36, color: isDark ? Colors.white24 : Colors.black26),
                    const SizedBox(height: 10),
                    Text(
                      _remoteSearchError.isNotEmpty
                          ? _remoteSearchError
                          : context.l10n.sidebarSearchEmpty(_searchQuery),
                      style: TextStyle(fontSize: 12, color: context.surfaces.textTertiary),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        buildSearchBarHeader(),
        if (results.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            child: Text(
              context.l10n.sidebarSearchTitleHits(results.length),
              style: TextStyle(
                color: tertiaryText,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (final item in results)
            _buildSessionTile(context, item.session, isIndented: false, projectTag: item.projectName),
        ],
        if (remoteHits.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 5),
            child: Text(
              context.l10n.sidebarSearchBodyHits(remoteHits.length),
              style: TextStyle(
                color: tertiaryText,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (final hit in remoteHits) _buildRemoteHitTile(context, hit),
        ],
      ],
    );
  }

  Widget _buildRemoteHitTile(BuildContext context, SessionSearchHit hit) {
    final primary = Theme.of(context).colorScheme.primary;
    final titleColor = context.surfaces.textPrimary;
    final subColor = context.surfaces.textSecondary;
    final tertiary = context.surfaces.textTertiary;
    final roleTag = hit.stepIndex == null
        ? context.l10n.sidebarSearchTagSession
        : (hit.isUser ? context.l10n.sidebarSearchTagUser : context.l10n.sidebarSearchTagAi);
    final snippetStyle = TextStyle(fontSize: 11.8, height: 1.38, color: subColor);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.025),
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            _closeIfDrawer(context);
            widget.onSelectSearchHit?.call(hit);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: hit.isUser
                            ? primary.withValues(alpha: 0.16)
                            : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        roleTag,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: hit.isUser ? primary : subColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        hit.sessionTitle.isNotEmpty ? hit.sessionTitle : context.l10n.sidebarUntitledSession,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w600, color: titleColor),
                      ),
                    ),
                    if (hit.isArchived) ...[
                      const SizedBox(width: 4),
                      Text(context.l10n.sidebarArchived, style: TextStyle(fontSize: 10, color: tertiary)),
                    ] else if (hit.projectName.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 72),
                        child: Text(
                          hit.projectName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: tertiary),
                        ),
                      ),
                    ],
                  ],
                ),
                if (hit.snippet.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text.rich(
                    buildHighlightedTextSpan(
                      text: hit.snippet,
                      query: _searchQuery,
                      baseStyle: snippetStyle,
                      isDark: isDark,
                      isFocused: false,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
