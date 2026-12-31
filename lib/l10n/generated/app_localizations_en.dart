// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'AGY Remote';

  @override
  String zoomBadge(int percent) {
    return 'Scale $percent%';
  }

  @override
  String get langFollowSystem => 'Follow System';

  @override
  String get langZh => '简体中文';

  @override
  String get langJa => '日本語';

  @override
  String get langEn => 'English';

  @override
  String get loginSubtitle => 'Remote Collaboration Workbench';

  @override
  String get loginUsernameLabel => 'Username';

  @override
  String get loginUsernameHint => 'Enter username';

  @override
  String get loginPasswordLabel => 'Password';

  @override
  String get loginPasswordHint => 'Enter password';

  @override
  String get loginServerLabel => 'Gateway URL';

  @override
  String get loginServerHint => 'https://your-gateway.example.com';

  @override
  String get loginServerShow => 'Configure Gateway URL';

  @override
  String get loginServerHide => 'Hide Gateway URL';

  @override
  String get loginButton => 'Sign In';

  @override
  String get loginLoggingIn => 'Signing in...';

  @override
  String get loginSwitchLanguage => 'Language';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsCatGeneral => 'General';

  @override
  String get settingsCatDesktop => 'Desktop & File Transfer';

  @override
  String get settingsCatNode => 'Nodes & Power';

  @override
  String get settingsCatNetwork => 'Connection & Notifications';

  @override
  String get settingsCatAssistant => 'Personal Assistant';

  @override
  String get settingsCatAccount => 'Account & About';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String get settingsThemeTitle => 'Appearance';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsAccentTitle => 'Accent Color';

  @override
  String get settingsFontModeTitle => 'Font Mode';

  @override
  String get settingsFontModeUnified => 'Unified';

  @override
  String get settingsFontModeMix => 'Mixed';

  @override
  String get settingsFontGlobalLabel => 'Global Font (CJK / Latin / Digits)';

  @override
  String get settingsFontPrimaryLabel => 'Primary Font (CJK)';

  @override
  String get settingsFontLatinLabel => 'Secondary Font (Latin / Digits)';

  @override
  String get settingsFontScaleLabel => 'UI Scale';

  @override
  String get settingsRestoreDefault => 'Reset';

  @override
  String get sidebarNewSession => 'New Session';

  @override
  String get sidebarReadOnlyNoCreate => 'Read-only (cannot create)';

  @override
  String get sidebarAssistant => 'Assistant';

  @override
  String get sidebarAutomations => 'Automations';

  @override
  String get sidebarNodeCapabilities => 'Node Capabilities';

  @override
  String get sidebarGroupByProject => 'By Project';

  @override
  String get sidebarGroupByActivity => 'Recent';

  @override
  String get sidebarPinned => 'Pinned';

  @override
  String get sidebarRunning => 'Running';

  @override
  String get sidebarToday => 'Today';

  @override
  String get sidebarLast7Days => 'Last 7 Days';

  @override
  String get sidebarOlder => 'Older';

  @override
  String get sidebarArchived => 'Archived';

  @override
  String get sidebarCollapse => 'Collapse Sidebar';

  @override
  String get sidebarExpand => 'Expand Sidebar';

  @override
  String get sidebarSearchHint => 'Search sessions...';

  @override
  String get sidebarIncludeArchived => 'Archived';

  @override
  String get sidebarNewSessionInProject => 'New session in this project';

  @override
  String get sidebarSettings => 'Settings';

  @override
  String get workspaceSplitView => 'Split';

  @override
  String get workspacePanel => 'Workspace';

  @override
  String get workspaceTabFiles => 'Files';

  @override
  String get workspaceTabReview => 'Review';

  @override
  String get workspaceTabTerminal => 'Terminal';

  @override
  String get workspaceTabBtw => 'Side Q&A';

  @override
  String get workspaceToggleExpand => 'Expand Workspace';

  @override
  String get workspaceToggleCollapse => 'Collapse Workspace';

  @override
  String get btwTitle => 'Side Question (/btw)';

  @override
  String get btwEmptyTitle => 'Side Question (/btw)';

  @override
  String get btwEmptyDesc =>
      'Ask a quick side question here or via /btw in the main input without interrupting the running task or polluting main history.';

  @override
  String get btwHint => 'Ask a side question...';

  @override
  String get btwReadOnlyHint => 'Read-only access';

  @override
  String get btwNonNativeBanner =>
      'Runs independently without interrupting the main session';

  @override
  String get btwClear => 'Clear';

  @override
  String get btwThinkingLabel => 'Thinking';

  @override
  String get btwThinkingStreaming => 'Thinking...';

  @override
  String get btwGenerating => 'Generating...';

  @override
  String get btwCopyToMain => 'Insert to Input';

  @override
  String get btwCopy => 'Copy';

  @override
  String get btwCopiedToast => 'Copied response';

  @override
  String get btwStopTooltip => 'Stop';

  @override
  String get btwBranchMenuTooltip => 'Switch side thread';

  @override
  String get btwNoBranches =>
      'No side threads yet. Send a question to start one.';

  @override
  String get btwBranchNativeHint => 'Native thread · Full context';

  @override
  String btwBranchNewCount(int count) {
    return 'New thread ($count saved)';
  }

  @override
  String get btwNewBranchTooltip => 'New thread';

  @override
  String get btwDeleteBranchTooltip => 'Delete current thread';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonSave => 'Save';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonClose => 'Close';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonCopy => 'Copy';

  @override
  String get commonRefresh => 'Refresh';

  @override
  String get desktopCloseTitle => 'When closing main window';

  @override
  String get desktopCloseBody =>
      'The tray daemon will keep this local node online in the background. Choose an action:';

  @override
  String get desktopCloseRemember =>
      'Remember my choice (change in Settings → Desktop & File Transfer)';

  @override
  String get desktopCloseTrayOnly => 'Keep tray only';

  @override
  String get desktopCloseCapsule => 'Collapse to Transfer Capsule';

  @override
  String get settingsAccentLabel => 'Accent color';

  @override
  String get settingsFontSingleLabel => 'Interface font';

  @override
  String get settingsFontDecreaseTooltip => 'Decrease font size';

  @override
  String get settingsFontIncreaseTooltip => 'Increase font size';

  @override
  String settingsFontLoadNetworkError(String name) {
    return 'Offline or gateway unreachable; could not download $name, using system fallback';
  }

  @override
  String settingsFontLoadServerUnavailable(String name) {
    return 'Font file unavailable on server ($name); using system fallback';
  }

  @override
  String settingsFontLoadFailed(String name) {
    return 'Failed to load font ($name); using system fallback';
  }

  @override
  String get fontNameSystem => 'System Sans';

  @override
  String get fontNameWenkai => 'Tsanger JinKai';

  @override
  String get fontNamePixel => 'Fusion Pixel';

  @override
  String get fontNameSerif => 'Noto Serif';

  @override
  String get fontNameBizUdpGothic => 'BIZ UDPGothic';

  @override
  String get fontNameShipporiMincho => 'Shippori Mincho';

  @override
  String get fontNameInter => 'Inter';

  @override
  String get fontNameMono => 'JetBrains Mono';

  @override
  String get fontNameLatinSystem => 'System Default';

  @override
  String get accentNameEmerald => 'Matcha Green';

  @override
  String get accentNameAmber => 'Warm Peach';

  @override
  String get accentNameViolet => 'Soft Lavender';

  @override
  String get accentNameSky => 'Glacier Blue';

  @override
  String get accentNameRose => 'Sakura Rose';

  @override
  String get sidebarSecondaryPaneBadge => 'R';

  @override
  String sidebarHistorySearchFailed(String error) {
    return 'History search failed: $error';
  }

  @override
  String get sidebarHistorySearching => 'Searching message history...';

  @override
  String sidebarHistorySearchedCount(int count) {
    return 'Searched $count sessions';
  }

  @override
  String get sidebarHistorySearchedPartial => ' (partial)';

  @override
  String get sidebarSearchScopeHint => 'Local + message history';

  @override
  String sidebarSearchEmpty(String query) {
    return 'No sessions or messages matching \"$query\"';
  }

  @override
  String sidebarSearchTitleHits(int count) {
    return 'Sessions / Projects ($count)';
  }

  @override
  String sidebarSearchBodyHits(int count) {
    return 'Message history hits ($count)';
  }

  @override
  String get sidebarSearchTagSession => 'Session';

  @override
  String get sidebarSearchTagUser => 'You';

  @override
  String get sidebarSearchTagAi => 'AI';

  @override
  String get sidebarUntitledSession => 'Untitled session';

  @override
  String sidebarRunningSessionsTooltip(int count) {
    return '$count running sessions';
  }

  @override
  String sidebarProjectRunningTooltip(int count) {
    return '$count running sessions in project';
  }

  @override
  String get sidebarProjectsTitle => 'Projects';

  @override
  String get sidebarCopyProjectName => 'Copy project name';

  @override
  String get sidebarCopiedProjectName => 'Copied project name';

  @override
  String get sidebarSessionsTitle => 'Sessions';

  @override
  String get sidebarNoSessions => 'No sessions yet';

  @override
  String get sidebarCollapseSearch => 'Close search';

  @override
  String get sidebarGlobalSearch => 'Search all sessions & projects';

  @override
  String get sidebarOpenWorkspaceTooltip => 'Open or create project workspace';

  @override
  String get sidebarSearchAllHint =>
      'Search session titles, projects, or history...';

  @override
  String get sidebarAccountFallback => 'Account';

  @override
  String get sidebarSwitchToLight => 'Switch to light mode';

  @override
  String get sidebarSwitchToDark => 'Switch to dark mode';

  @override
  String get sidebarSettingsWithUpdate => 'Settings (update available)';

  @override
  String get sidebarRefreshNodesQuota => 'Refresh nodes & quota';

  @override
  String get sidebarSwitchAccount => 'Switch account';

  @override
  String get sidebarRestartIde => 'Restart IDE';

  @override
  String get sidebarNodeMenuTooltip => 'Nodes, account & IDE options';

  @override
  String get sidebarNoNodesAvailable => 'No nodes available';

  @override
  String get sidebarCollapseTokenDetails => 'Hide token usage details';

  @override
  String get sidebarCollapseQuotaDetails => 'Hide model quota details';

  @override
  String get sidebarExpandTokenDetails => 'Show token usage details';

  @override
  String get sidebarExpandQuotaDetails => 'Show model quota details';

  @override
  String sidebarTodayTokenOnly(String today) {
    return 'Today $today';
  }

  @override
  String sidebarTodayAndTotalToken(String today, String total) {
    return 'Today $today · Total $total';
  }

  @override
  String get sidebarFetchingQuota => 'Fetching quota...';

  @override
  String get sidebarSyncQuotaHint => 'Click to sync live quota';

  @override
  String get sidebarTodayTokenTitle => 'Today\'s Tokens';

  @override
  String get sidebarTotalTokenTitle => 'Total Tokens';

  @override
  String get sidebarTokenInput => 'Input';

  @override
  String get sidebarTokenCache => 'Cache';

  @override
  String get sidebarTokenOutput => 'Output';

  @override
  String sidebarTokenThinking(String count) {
    return 'Incl. thinking $count';
  }

  @override
  String sidebarTokenTurns(int count) {
    return '$count turns';
  }

  @override
  String get sidebarQuotaGeminiSeries => 'Gemini';

  @override
  String get sidebarQuotaLabel => 'Quota';

  @override
  String get sidebarQuotaWeeklyLabel => 'Weekly';

  @override
  String get sidebarQuota5hLabel => '5h rolling';

  @override
  String get sidebarQuotaRefreshed => 'Refreshed';

  @override
  String sidebarQuotaResetDays(int days, int hours) {
    return 'Resets in ${days}d ${hours}h';
  }

  @override
  String sidebarQuotaResetHours(int hours, int minutes) {
    return 'Resets in ${hours}h ${minutes}m';
  }

  @override
  String sidebarQuotaResetMinutes(int minutes) {
    return 'Resets in ${minutes}m';
  }

  @override
  String get sidebarPinnedWidgetTooltip => 'Pinned to home widget';

  @override
  String get sidebarJustNowRunning => 'Just now · Running';

  @override
  String get sidebarPin => 'Pin';

  @override
  String get sidebarUnpin => 'Unpin';

  @override
  String get sidebarArchive => 'Archive';

  @override
  String get sidebarOpenSplit => 'Open in split view';

  @override
  String get sidebarRename => 'Rename';

  @override
  String get sidebarPinWidget => 'Pin to home widget';

  @override
  String get sidebarUnpinWidget => 'Unpin from widget';

  @override
  String get sidebarCopyTitle => 'Copy title';

  @override
  String get sidebarCopySessionId => 'Copy session ID';

  @override
  String get sidebarSessionActionsTooltip => 'Session actions';

  @override
  String get sidebarCopiedTitle => 'Copied session title';

  @override
  String get sidebarCopiedSessionId => 'Copied session ID';

  @override
  String get sidebarArchiveConfirmTitle => 'Archive session?';

  @override
  String sidebarArchiveConfirmBody(String title) {
    return 'Archive \"$title\"?\nIt will be hidden from the list and can be unarchived anytime.';
  }

  @override
  String get sidebarArchiveConfirmBtn => 'Archive';

  @override
  String get sidebarDeleteConfirmTitle => 'Delete session permanently?';

  @override
  String sidebarDeleteConfirmBody(String title) {
    return 'Permanently delete \"$title\"?\nAll messages and artifacts will be removed and cannot be recovered. Use Archive to hide it instead.';
  }

  @override
  String get sidebarDeleteConfirmBtn => 'Delete permanently';

  @override
  String get sidebarRenameEmptyError => 'Session title cannot be empty';

  @override
  String get sidebarRenameTitle => 'Rename session';

  @override
  String get sidebarRenameHint => 'Enter new session title';

  @override
  String get sidebarSaving => 'Saving...';

  @override
  String archivedRestoredToast(String title) {
    return 'Unarchived \"$title\"';
  }

  @override
  String get archivedTitle => 'Archived sessions';

  @override
  String get archivedRefreshTooltip => 'Refresh archived list';

  @override
  String get archivedSearchHint => 'Search archived sessions or projects...';

  @override
  String get archivedEmpty => 'No archived sessions';

  @override
  String get archivedNoMatch => 'No matching archived sessions';

  @override
  String get archivedRestoreBusy => 'Working';

  @override
  String get archivedRestoreBtn => 'Unarchive';

  @override
  String get chatAttachmentFailed => 'Upload failed';

  @override
  String get chatAttachmentUploading => 'Uploading...';

  @override
  String chatAttachmentReadySize(String sizeKb) {
    return '$sizeKb KB · Ready';
  }

  @override
  String get chatAttachmentReady => 'Ready';

  @override
  String get chatMentionAll => 'All';

  @override
  String get chatMentionFiles => 'Files';

  @override
  String get chatMentionSessions => 'Sessions';

  @override
  String get chatMentionHint => 'Type a filename or session title to mention';

  @override
  String chatMentionNoMatch(String query) {
    return 'No matches for \"$query\"';
  }

  @override
  String get chatInputConnectNodeHint => 'Connect to a node first...';

  @override
  String get chatInputReadOnlyHint => 'Current node has read-only access';

  @override
  String get chatInputRunningQueueHint => 'Running — input will be queued...';

  @override
  String get chatInputRunningSteerHint =>
      'Running — input will send immediately...';

  @override
  String get chatInputCtrlEnterHint =>
      'Send instruction to Agent... (Ctrl+Enter to send)';

  @override
  String get chatInputEnterHint =>
      'Type an instruction, Enter to send, Shift+Enter for newline';

  @override
  String get chatInputDefaultHint => 'Send instruction to Agent...';

  @override
  String chatModelPendingSwitch(String model) {
    return 'Next message will switch to $model';
  }

  @override
  String chatModelCurrentTooltip(String model) {
    return 'Current model: $model (click to switch)';
  }

  @override
  String get chatModelSelectTooltip => 'Select or switch model';

  @override
  String chatModelSwitchChip(String model) {
    return 'Next→ $model';
  }

  @override
  String get chatModelSwitchLabel => 'Switch model';

  @override
  String get chatSendCtrlEnterTooltip => 'Send (Ctrl+Enter)';

  @override
  String get chatSendTooltip => 'Send';

  @override
  String get chatQueueTooltip => 'Add to queue';

  @override
  String get chatSteerTooltip => 'Send now';

  @override
  String get chatStopTaskTooltip => 'Stop current task';

  @override
  String chatCodeLinesSuffix(int count) {
    return ' · $count lines';
  }

  @override
  String get chatCodeCopied => 'Copied';

  @override
  String get chatCodeCollapse => 'Collapse code';

  @override
  String chatCodeExpandAll(int count) {
    return 'Expand all ($count lines)';
  }

  @override
  String get chatMenuTitle => 'Tools & Context';

  @override
  String get chatMenuQuickCommands => 'Quick Commands';

  @override
  String get chatMenuLocalFile => 'Attach Local File';

  @override
  String get chatMenuUploadImage => 'Upload Image';

  @override
  String get chatMenuTakePhoto => 'Take Photo';

  @override
  String get chatMenuWorkspaceFiles => 'Workspace Files';

  @override
  String get chatMenuDiffReview => 'Review Changes (Diff)';

  @override
  String get chatMenuArtifacts => 'Session Artifacts';

  @override
  String get chatCtxStatusHigh => 'Near auto-compact';

  @override
  String get chatCtxStatusMid => 'Watch usage';

  @override
  String get chatCtxStatusOk => 'Healthy';

  @override
  String get chatCtxCatMessages => 'Messages';

  @override
  String get chatCtxCatSkills => 'Skills';

  @override
  String get chatCtxCatTools => 'Tools';

  @override
  String get chatCtxCatSubagents => 'Subagents';

  @override
  String get chatCtxCatSystem => 'System Prompt';

  @override
  String get chatCtxCatUserRules => 'User Rules';

  @override
  String get chatCtxCatPlugins => 'Plugins';

  @override
  String get chatCtxCatMcp => 'MCP Tools';

  @override
  String chatCtxSummary(String pct, String used, String max) {
    return 'Context $pct · $used / $max';
  }

  @override
  String get chatCtxTitle => 'Context Window';

  @override
  String chatCtxLastTurn(String input, String cache, String output) {
    return 'Last turn: In $input · Cache $cache · Out $output';
  }

  @override
  String get chatCtxCompactBtn => 'Run /compact';

  @override
  String get chatLightboxOpenNewTab => 'Open original in new tab';

  @override
  String get chatLightboxCloseHint => 'Close (or drag down)';

  @override
  String get chatThinkingDefault => 'Thinking and executing...';

  @override
  String chatImageNotLoaded(String filename) {
    return 'Not loaded inline: $filename';
  }

  @override
  String get chatDownloadView => 'Download & view';

  @override
  String get chatMsgCopiedRaw => 'Copied raw text to clipboard';

  @override
  String get chatMsgCopyUserRaw => 'Copy message text';

  @override
  String get chatMsgCopyAiRaw => 'Copy Markdown source';

  @override
  String get chatMsgReviewChanges => 'Review changes in this turn';

  @override
  String get chatMsgRewindToHere => 'Revert to this message';

  @override
  String get chatMsgRegenerate => 'Regenerate response';

  @override
  String chatMsgCopyModel(String model) {
    return 'Copy model name ($model)';
  }

  @override
  String chatMsgCopiedModel(String model) {
    return 'Copied model name: $model';
  }

  @override
  String get chatMsgSourceUser => 'User message';

  @override
  String get chatMsgSourceAi => 'AI response';

  @override
  String get chatMsgRewindShort => 'Revert';

  @override
  String get chatMsgTurnEditedBadge => 'Edited';

  @override
  String chatMsgDuration(String duration) {
    return 'Duration $duration';
  }

  @override
  String chatMsgModelTooltip(String model) {
    return 'Model: $model';
  }

  @override
  String get chatMsgRegenerateShort => 'Regenerate';

  @override
  String get chatMsgCopyMarkdownShort => 'Copy Markdown';

  @override
  String chatMsgImageUploaded(String filename) {
    return 'Uploaded image: $filename';
  }

  @override
  String get chatMsgErrQuotaExhausted => 'Model quota exhausted';

  @override
  String get chatMsgErrServiceUnavailable => 'Model service unavailable';

  @override
  String get chatMsgErrTimeout => 'Request timed out';

  @override
  String get chatMsgErrFailed => 'Execution error';

  @override
  String get chatMsgCopyError => 'Copy error';

  @override
  String chatMsgThinkingSearchHit(String preview) {
    return 'Thinking (search hit) · $preview';
  }

  @override
  String chatMsgThinkingPreview(String preview) {
    return 'Thinking · $preview';
  }

  @override
  String get chatMsgPreview => 'Preview';

  @override
  String get chatMsgDownloadFileTooltip => 'Download file';

  @override
  String get chatMsgDownload => 'Download';

  @override
  String get chatMsgConfirmOptionsTitle => 'Confirm selection';

  @override
  String get chatMsgSentBadge => 'Sent';

  @override
  String get chatMsgOptionsExtraHint =>
      'Optional notes or custom instruction...';

  @override
  String get chatMsgSubmitting => 'Submitting';

  @override
  String get chatMsgSubmitOptions => 'Submit';

  @override
  String get chatMsgExecutionProcess => 'Activity';

  @override
  String chatMsgStepsCount(int count) {
    return '$count steps';
  }

  @override
  String chatMsgToolsCount(int count) {
    return '$count tools';
  }

  @override
  String get chatModelPickerTitle => 'Switch Session Model';

  @override
  String get chatModelVariantDefault => 'Default';

  @override
  String get chatModelFollowDefault => 'Follow default model';

  @override
  String chatModelPickerSubtitle(String model) {
    return 'Current: $model · Tap series for thinking effort';
  }

  @override
  String get chatModelCustomBtn => 'Custom';

  @override
  String get chatModelSearchHint =>
      'Search models (e.g. neon / claude / orchestrator)...';

  @override
  String chatModelRevertToast(String model) {
    return 'Cancelled switch; keeping $model';
  }

  @override
  String get chatModelEmptyLoading =>
      'Loading models from node. Retry shortly or tap Custom.';

  @override
  String get chatModelEmptyNoMatch =>
      'No matching models. Tap Custom to enter a model ID.';

  @override
  String get chatModelBadgeCurrent => 'Current';

  @override
  String chatModelBadgeCurrentVariant(String variant) {
    return 'Current·$variant';
  }

  @override
  String get chatModelBadgePending => 'Pending';

  @override
  String chatModelBadgePendingVariant(String variant) {
    return 'Next→$variant';
  }

  @override
  String get chatModelModeAuto => 'Auto';

  @override
  String get chatModelModeAcceptEdits => 'Accept Edits';

  @override
  String get chatModelModePlan => 'Plan Mode';

  @override
  String get chatModelEffortLow => 'Low';

  @override
  String get chatModelEffortMedium => 'Medium';

  @override
  String get chatModelEffortHigh => 'High';

  @override
  String get chatModelEffortMax => 'Max';

  @override
  String get chatModelExecModeTitle => 'Execution mode';

  @override
  String get chatModelExecModeHint => 'Applies to next message';

  @override
  String get chatModelEffortTitle => 'Thinking effort (incl. Orchestrator)';

  @override
  String chatModelEffortCurrent(String effort) {
    return 'Current: $effort';
  }

  @override
  String get chatModelCustomDialogTitle => 'Enter Custom Model ID';

  @override
  String get chatModelCustomDialogHint =>
      'e.g. gemini-4-neon-high or claude-sonnet-5-5-medium';

  @override
  String get chatModelCustomApply => 'Apply';

  @override
  String chatOutboxWaiting(int count) {
    return 'Waiting to reconnect ($count)';
  }

  @override
  String get chatOutboxSending => 'Sending';

  @override
  String get chatOutboxRetryTooltip => 'Retry now';

  @override
  String get chatOutboxEditTooltip => 'Edit';

  @override
  String get chatOutboxRemoveTooltip => 'Remove';

  @override
  String get chatOutboxClear => 'Clear all';

  @override
  String get chatOutboxEditTitle => 'Edit Offline Message';

  @override
  String get chatJumpAttachmentPlaceholder => '[Image / Attachment]';

  @override
  String get chatJumpCodeBlockPlaceholder => ' [Code block] ';

  @override
  String get chatJumpWaiting => 'Waiting or running…';

  @override
  String get chatJumpLoadingOlder => 'Loading older messages…';

  @override
  String get chatJumpLoadOlder => 'Load older messages';

  @override
  String get chatJumpLoadOlderDesc =>
      'Showing recent turns only. Tap or release to load earlier history.';

  @override
  String chatJumpLoadedCount(int count) {
    return '$count turns loaded';
  }

  @override
  String get chatJumpTop => 'Top';

  @override
  String get chatJumpSwipeCancelled => 'Jump cancelled';

  @override
  String get chatQuickCmdTitle => 'Quick Commands';

  @override
  String get chatQuickCmdAdd => 'Add';

  @override
  String get chatQuickCmdGuide =>
      'Tap an item to insert into input; tap the bolt icon to send immediately.';

  @override
  String get chatQuickCmdEmpty =>
      'No quick commands yet. Tap Add to create one.';

  @override
  String get chatQuickCmdSendNow => 'Send now';

  @override
  String get chatQuickCmdEdit => 'Edit';

  @override
  String get chatQuickCmdCreateTitle => 'New Quick Command';

  @override
  String get chatQuickCmdEditTitle => 'Edit Quick Command';

  @override
  String get chatQuickCmdShortLabel => 'Label';

  @override
  String get chatQuickCmdShortHint => 'e.g. Run all tests';

  @override
  String get chatQuickCmdPromptLabel => 'Prompt content';

  @override
  String get chatQuickCmdPromptHint => 'Instruction to insert or send to Agent';

  @override
  String chatQuoteHeader(int count) {
    return 'Quotes & Comments ($count)';
  }

  @override
  String get chatQuoteClearAll => 'Clear all';

  @override
  String chatQuoteNotePrefix(String note) {
    return 'Comment: $note';
  }

  @override
  String get chatQuoteRemoveTooltip => 'Remove quote';

  @override
  String get chatQuoteAddedNoteToast => 'Added comment to input';

  @override
  String get chatQuoteAddedToast => 'Added quote to input';

  @override
  String get chatQuoteAction => 'Quote';

  @override
  String get chatQuoteAnnotateAction => 'Comment';

  @override
  String get chatQuoteCopiedToast => 'Copied selection';

  @override
  String get chatQuoteDialogTitle => 'Add comment';

  @override
  String chatQuoteDialogTitleWithSource(String source) {
    return 'Add comment · $source';
  }

  @override
  String get chatQuoteDialogHint =>
      'Write feedback or a follow-up (leave empty to quote only)...';

  @override
  String get chatQuoteDialogConfirm => 'Add to quotes';

  @override
  String get chatRewindDeleteNew => 'Delete new';

  @override
  String get chatRewindRestoreDel => 'Restore deleted';

  @override
  String get chatRewindRevertMod => 'Revert edit';

  @override
  String get chatRewindTitle => 'Revert to here (/rewind)';

  @override
  String chatRewindSubtitleCount(int count) {
    return '$count trailing messages will be removed';
  }

  @override
  String chatRewindSubtitleStep(int step) {
    return 'Revert to step #$step';
  }

  @override
  String get chatRewindCheckingFiles => 'Checking affected workspace files...';

  @override
  String chatRewindAffectedFiles(int count) {
    return 'Affected file changes ($count files)';
  }

  @override
  String get chatRewindNoFiles =>
      'No workspace file changes to revert after this step.';

  @override
  String get chatRewindConvOnlyTitle => 'Revert conversation only (keep files)';

  @override
  String get chatRewindConvOnlySub =>
      'Safe default: truncates chat history without touching files';

  @override
  String get chatRewindWithCodeTitle => 'Revert conversation and file changes';

  @override
  String chatRewindWithCodeSub(int count) {
    return 'Also restores the $count files above to their state before this step';
  }

  @override
  String get chatRewindConfirmConv => 'Revert chat';

  @override
  String get chatRewindConfirmBoth => 'Revert chat & files';

  @override
  String chatQueueHeader(int count) {
    return 'Queued ($count)';
  }

  @override
  String chatQueuePausedErr(String error) {
    return 'Paused: $error';
  }

  @override
  String get chatQueuePausedAuto => 'Auto-send paused';

  @override
  String get chatQueueAutoSend => 'Sends automatically after current turn';

  @override
  String get chatQueueResume => 'Resume';

  @override
  String get chatQueuePause => 'Pause';

  @override
  String get chatQueueClear => 'Clear';

  @override
  String get chatQueueEditTitle => 'Edit Queued Message';

  @override
  String chatStepsProgress(int done, int total) {
    return 'Progress $done/$total';
  }

  @override
  String get chatSlashTitle => 'Slash Commands';

  @override
  String get chatSlashWorkflows => 'Workflows';

  @override
  String get chatSlashGrillTitle => 'Align requirements';

  @override
  String get chatSlashGrillDesc =>
      'Ask short questions to align edge cases and design before coding';

  @override
  String get chatSlashLearnTitle => 'Save rules / skills';

  @override
  String get chatSlashLearnDesc =>
      'Review lessons learned and propose updates to skills or rules';

  @override
  String get chatSlashPlanTitle => 'Plan before coding';

  @override
  String get chatSlashPlanDesc =>
      'Inspect code first and output a step-by-step plan and checks';

  @override
  String get chatSlashGoalTitle => 'Autonomous goal loop';

  @override
  String get chatSlashGoalDesc =>
      'Execute, test, and fix iteratively until all criteria pass';

  @override
  String get chatSlashReviewTitle => 'Self code review';

  @override
  String get chatSlashReviewDesc =>
      'Review uncommitted changes by severity for bugs and risks';

  @override
  String get chatApprovalAllowOnce => 'Allow once';

  @override
  String get chatApprovalAllowSession => 'Allow for session';

  @override
  String get chatApprovalAllowWorkspace => 'Always allow in workspace';

  @override
  String get chatApprovalAllowProject => 'Allow for project';

  @override
  String get chatApprovalAllowGlobal => 'Always allow globally';

  @override
  String get chatApprovalAllowSessionShort => 'Session';

  @override
  String get chatApprovalAllowWorkspaceShort => 'Workspace';

  @override
  String get chatApprovalAllowProjectShort => 'Project';

  @override
  String get chatApprovalAllowGlobalShort => 'Always';

  @override
  String get chatApprovalAllowOnceShort => 'Allow';

  @override
  String chatApprovalQueueBadge(int total) {
    return 'Queue 1/$total';
  }

  @override
  String get chatApprovalCopyTargetTooltip => 'Copy target';

  @override
  String get chatApprovalCopiedTargetToast => 'Copied approval target';

  @override
  String chatApprovalCwd(String cwd) {
    return 'Working dir: $cwd';
  }

  @override
  String get chatApprovalEditCmdLabel => 'Edit command before running';

  @override
  String get chatApprovalHideArgs => 'Hide arguments';

  @override
  String get chatApprovalShowArgs => 'Show arguments';

  @override
  String get chatApprovalScopeLabel => 'Scope:';

  @override
  String chatApprovalPersistPattern(String pattern) {
    return 'Remember rule: $pattern';
  }

  @override
  String get chatApprovalDenyHint =>
      'Optional: tell Agent why or suggest an alternative...';

  @override
  String get chatApprovalReadOnlyNotice =>
      'Read-only access cannot approve tool execution remotely.';

  @override
  String get chatApprovalCancelEditCmd => 'Cancel editing command';

  @override
  String get chatApprovalEditCmdTooltip => 'Edit command before allowing';

  @override
  String get chatApprovalHideDenyReason => 'Hide reason';

  @override
  String get chatApprovalAddDenyReason => 'Add deny reason';

  @override
  String get chatApprovalDenyBtn => 'Deny';

  @override
  String get chatPresenceAuthTitle => 'Plugin re-authentication required';

  @override
  String chatPresenceAuthDesc(String host) {
    return 'Plugin auth expired. Sign in again via Antigravity → Plugins Manager on $host, then tap retry below.';
  }

  @override
  String get chatPresenceBrowserTitle =>
      'Manual browser action required on host';

  @override
  String chatPresenceBrowserDesc(String host) {
    return 'The web flow hit login, payment, or human verification. Complete it in the browser on $host, then tap continue below.';
  }

  @override
  String get chatPresenceHostFallback => 'the host machine';

  @override
  String get chatPresenceHostShort => 'host';

  @override
  String get chatPresenceMcpDefault => 'MCP Tool Call';

  @override
  String get chatPresencePluginAccount => 'Check plugin accounts';

  @override
  String get chatPresencePluginMarket => 'Search marketplace';

  @override
  String get chatPresenceWebSearch => 'Web search';

  @override
  String chatPresenceWebSearchQuery(String query) {
    return 'Search: $query';
  }

  @override
  String get chatPresenceSubagentStart => 'Launch subagent';

  @override
  String chatPresenceSubagentRole(String role) {
    return 'Subagent: $role';
  }

  @override
  String get chatPresenceBrowserAction => 'Browser action';

  @override
  String get chatPresenceGenImage => 'Generate image';

  @override
  String get chatPresenceSchedule => 'Schedule';

  @override
  String get chatPresenceAskUser => 'Ask user';

  @override
  String get chatPresenceUpdateSteps => 'Update steps';

  @override
  String get chatPresenceUpdateFocus => 'Update focus';

  @override
  String get chatPresenceEnterPlan => 'Enter plan mode';

  @override
  String get chatPresenceSubmitPlan => 'Submit plan';

  @override
  String get chatPresencePluginAuthTag => 'Sign-in needed';

  @override
  String get chatPresencePluginCardTag => 'Plugin';

  @override
  String get chatPresenceCopyPluginId => 'Copy plugin ID';

  @override
  String chatPresenceCopiedPluginId(String id) {
    return 'Copied plugin ID: $id';
  }

  @override
  String get chatPresenceRemoteOauth => 'Remote Sign-in';

  @override
  String get chatPresenceRetriedToast => 'Retry requested';

  @override
  String get chatPresenceBtnReloginRetry => 'I\'ve signed in, retry';

  @override
  String get chatPresenceBtnInstalledContinue => 'Installed, continue';

  @override
  String get chatPresenceContinuedToast => 'Resumed execution';

  @override
  String get chatPresenceBtnHandledContinue => 'Done, continue';

  @override
  String get chatPresenceHtmlPreview => 'Interactive HTML Preview';

  @override
  String get chatPresenceOauthDesc =>
      'This plugin requires OAuth sign-in. Tap Remote Sign-in below to authorize in your browser, then continue.';

  @override
  String chatPresenceHostOauthDesc(String host) {
    return 'OAuth is managed by the host client. Sign in again in Antigravity → Plugins Manager on $host, then tap retry below.';
  }

  @override
  String chatPresenceInstallDesc(String id, String host) {
    return 'Antigravity plugin (ID: $id). Install or enable it in the Marketplace on $host.';
  }

  @override
  String get wsAssistantTitle => 'Assistant';

  @override
  String get wsAssistantBackToChat => 'Back to chat';

  @override
  String get wsAssistantPluginSettings => 'Plugin settings';

  @override
  String get wsAssistantRefreshAll => 'Refresh all';

  @override
  String get wsAssistantNoTools => 'No local assistant tools detected';

  @override
  String get wsAssistantWebclassTitle => 'WebClass & Upcoming Schedule';

  @override
  String wsAssistantWebclassPending(int count) {
    return '$count due';
  }

  @override
  String get wsAssistantScanBtn => 'Scan';

  @override
  String get wsAssistantNoTodos => 'No upcoming todos';

  @override
  String get wsAssistantMailTitle => 'Multi-Mail';

  @override
  String wsAssistantMailTodoBadge(int count) {
    return 'Todos $count';
  }

  @override
  String get wsAssistantMailDigestDialog => '72h Mail Digest';

  @override
  String get wsAssistantMailViewDigest => 'View digest';

  @override
  String get wsAssistantMailOrganizeNow => 'Organize now';

  @override
  String get wsAssistantQuotaTitle => 'API Quota';

  @override
  String wsAssistantQuotaLowBadge(int count) {
    return '$count low';
  }

  @override
  String get wsAssistantDoneToast => 'Done';

  @override
  String get wsAssistantFailedToast => 'Failed';

  @override
  String get wsReviewTitle => 'Review Changes (Diff)';

  @override
  String wsReviewSessionTab(int count) {
    return 'Session Edits ($count)';
  }

  @override
  String get wsReviewGitTab => 'Git Changes';

  @override
  String wsReviewLoadSessionFailed(String error) {
    return 'Failed to load session edits: $error';
  }

  @override
  String wsReviewScanGitFailed(String error) {
    return 'Failed to scan Git repo: $error';
  }

  @override
  String wsReviewLoadGitFailed(String error) {
    return 'Failed to load Git diff: $error';
  }

  @override
  String get wsReviewScopeLabel => 'Scope:';

  @override
  String wsReviewScopeStep(int step) {
    return 'Step #$step';
  }

  @override
  String get wsReviewScopeTurn => 'This turn';

  @override
  String get wsReviewScopeLatest => 'Latest';

  @override
  String get wsReviewScopeAll => 'All edits';

  @override
  String get wsReviewRefreshTooltip => 'Refresh changes';

  @override
  String get wsReviewEmptyScope => 'No file changes in this scope';

  @override
  String get wsReviewEmptyScopeHint =>
      'Switch to All edits or Git Changes above to view full history';

  @override
  String wsReviewTotalFiles(int count) {
    return '$count modified files';
  }

  @override
  String wsReviewEditCount(int count) {
    return '$count edits';
  }

  @override
  String wsReviewAllFilesChip(int count) {
    return 'All files ($count)';
  }

  @override
  String get wsReviewWordDiff => 'Word diff';

  @override
  String get wsReviewLineDiff => 'Line diff';

  @override
  String get wsReviewNoFileDetail => 'No detailed diff available for this file';

  @override
  String get wsReviewWrapTooltipOn =>
      'Wrapping lines (tap for horizontal scroll)';

  @override
  String get wsReviewWrapTooltipOff => 'Horizontal scroll (tap to wrap lines)';

  @override
  String get wsReviewWrapLabel => 'Wrap lines';

  @override
  String get wsReviewScrollLabel => 'Horizontal scroll';

  @override
  String wsReviewExpandDiff(int remaining, int total) {
    return 'Show remaining $remaining lines ($total total)';
  }

  @override
  String get wsReviewNoGitRepo => 'No Git repository found on this node';

  @override
  String get wsReviewNoGitRepoHint =>
      'Non-Git projects can still use Session Edits for word-level diffs';

  @override
  String get wsReviewGitUncommitted => 'Uncommitted';

  @override
  String get wsReviewGitHead => 'Last commit';

  @override
  String get wsReviewGitNoCommits => 'No commits in this repository yet';

  @override
  String get wsReviewGitClean => 'Working tree clean';

  @override
  String get wsReviewGitUntrackedOnly => 'Untracked files only';

  @override
  String get wsReviewGitHint =>
      'Switch to Last commit at top right, or select any diff text to quote or comment';

  @override
  String wsReviewGitSource(String repo) {
    return 'Git Diff · $repo';
  }

  @override
  String wsChangesBarTitle(int count) {
    return 'Review · $count files';
  }

  @override
  String get wsChangesBarReview => 'Review changes';

  @override
  String wsChangesBarReviewCount(int count) {
    return 'Review ($count)';
  }

  @override
  String wsChangesBarFileCount(int count) {
    return '$count files';
  }

  @override
  String wsViewerBinaryRedirect(String name) {
    return '[$name] is a binary file; switched to download';
  }

  @override
  String get wsViewerDownloadNow => 'Download';

  @override
  String wsViewerSavedToast(String name) {
    return 'Saved $name';
  }

  @override
  String get wsViewerConflictErr =>
      'File was modified on disk; reload before editing';

  @override
  String wsViewerSaveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get wsViewerHtmlSourceTooltip => 'View HTML source';

  @override
  String get wsViewerHtmlPreviewTooltip => 'Interactive preview';

  @override
  String get wsViewerRefreshPreviewTooltip => 'Refresh preview';

  @override
  String get wsViewerMdSourceTooltip => 'View source';

  @override
  String get wsViewerMdPreviewTooltip => 'Markdown preview';

  @override
  String get wsViewerOpenNewWindow => 'Open in new window';

  @override
  String get wsViewerQuotePathTooltip => 'Quote path to input';

  @override
  String get wsViewerEditTooltip => 'Edit file';

  @override
  String get wsViewerEditLabel => 'Edit';

  @override
  String get wsViewerShowInExplorer => 'Show in File Explorer';

  @override
  String get wsViewerCopyAll => 'Copy all';

  @override
  String get wsViewerCopiedAll => 'Copied to clipboard';

  @override
  String get wsViewerClosePreview => 'Close preview';

  @override
  String wsViewerEditingSuffix(String name) {
    return '$name (editing)';
  }

  @override
  String get wsViewerPdfBanner => 'Inline PDF Preview';

  @override
  String get wsViewerOfficeTruncated =>
      'Office preview (read-only · truncated; download for full file)';

  @override
  String get wsViewerOfficeBanner =>
      'Office preview (read-only · download for original formatting)';

  @override
  String wsViewerLinesTruncated(int lines) {
    return '$lines lines (first 2000 shown; read-only)';
  }

  @override
  String wsViewerLinesCount(int lines) {
    return '$lines lines';
  }

  @override
  String wsExplorerLoadRootFailed(String error) {
    return 'Failed to load workspace roots: $error';
  }

  @override
  String wsExplorerLoadDirFailed(String error) {
    return 'Failed to load directory: $error';
  }

  @override
  String get wsExplorerOpenPreview => 'Open preview';

  @override
  String get wsExplorerQuotePath => 'Quote path to chat';

  @override
  String get wsExplorerCopyRelPath => 'Copy relative path';

  @override
  String get wsExplorerDownloadLocal => 'Download';

  @override
  String get wsExplorerSendToNode => 'Send to another node...';

  @override
  String wsExplorerQuotedToast(String path) {
    return 'Quoted @file:$path';
  }

  @override
  String wsExplorerCopiedPathToast(String path) {
    return 'Copied path: $path';
  }

  @override
  String get wsExplorerTitle => 'Workspace Files';

  @override
  String get wsExplorerRefreshTree => 'Refresh tree';

  @override
  String get wsExplorerCollapseAll => 'Collapse all folders';

  @override
  String get wsExplorerFilterHint => 'Filter filenames...';

  @override
  String get wsExplorerConnectFirst => 'Connect to a node first';

  @override
  String get wsExplorerNoFilterMatch => 'No matching files in expanded folders';

  @override
  String get wsExplorerEmpty => 'Workspace is empty';

  @override
  String wsExplorerPreviewing(String path) {
    return 'Previewing: $path';
  }

  @override
  String get wsExplorerBackToPreview => 'Back to preview';

  @override
  String get wsExplorerCollapseTree => 'Collapse tree';

  @override
  String get wsExplorerShowTree => 'Tree';

  @override
  String wsPickerTitleRoot(String root) {
    return 'Workspace: $root';
  }

  @override
  String get wsPickerParentDir => 'Parent directory (..)';

  @override
  String get wsPickerEmptyDir => 'Directory is empty';

  @override
  String get wsPickerViewContent => 'View content';

  @override
  String get wsPickerPreviewPdf => 'Preview PDF';

  @override
  String get wsPickerPreviewImage => 'Preview image';

  @override
  String get wsPickerPlayMedia => 'Play media';

  @override
  String get wsPickerPreviewDoc => 'Preview document';

  @override
  String get wsPickerQuoteToInput => 'Quote to input';

  @override
  String wsExtLoadFailed(String error) {
    return 'Failed to load node capabilities: $error';
  }

  @override
  String wsExtTitle(String node) {
    return 'Node Capabilities · $node';
  }

  @override
  String get wsExtCurrentNodeFallback => 'Current node';

  @override
  String get wsExtSyncing => 'Syncing local extensions...';

  @override
  String get wsExtEngineIde => 'IDE Engine · Live status';

  @override
  String get wsExtEngineCli => 'CLI Engine · Local scan';

  @override
  String get wsExtReconnectMcp => 'Reconnect MCP';

  @override
  String wsExtPluginsTab(int count) {
    return 'Plugins ($count)';
  }

  @override
  String get wsExtSearchSkillsHint => 'Search skills by name or purpose...';

  @override
  String get wsExtNoMcp => 'No MCP servers configured on this node';

  @override
  String get wsExtCliNoMcp => 'CLI nodes do not report live MCP status';

  @override
  String wsExtToolCount(int count) {
    return '$count tools';
  }

  @override
  String get wsExtAuthExpired => 'Auth expired';

  @override
  String wsExtAuthRefreshedToast(String name) {
    return 'Authorized $name, refreshing status...';
  }

  @override
  String get wsExtRelogin => 'Re-authenticate';

  @override
  String get wsExtNoPlugins => 'No plugins installed on this node';

  @override
  String wsExtPluginAuthDoneToast(String name) {
    return 'Completed remote sign-in for $name';
  }

  @override
  String get wsExtReloginShort => 'Sign in';

  @override
  String get wsExtNoSkills => 'No skills available on this node';

  @override
  String get wsExtNoSkillMatch => 'No matching skills';

  @override
  String get wsExtTagCustom => 'Custom';

  @override
  String get wsExtTagPlugin => 'Plugin';

  @override
  String get wsExtTagBuiltin => 'Built-in';

  @override
  String wsTransferReadTargetFailed(String error) {
    return 'Failed to read target workspace: $error';
  }

  @override
  String wsTransferFailed(String error) {
    return 'Transfer failed: $error';
  }

  @override
  String get wsTransferTitle => 'Direct LAN Transfer to Node';

  @override
  String wsTransferSourceLabel(String node) {
    return 'Source file ($node)';
  }

  @override
  String get wsTransferTargetLabel => 'Target online node';

  @override
  String get wsTransferNoTarget => 'No other online writable nodes available';

  @override
  String get wsTransferTargetDirLabel => 'Target directory (workspace root)';

  @override
  String get wsTransferSubdirHint =>
      'Optional subfolder (e.g. inbox or docs; blank for root)';

  @override
  String get wsTransferOverwrite => 'Overwrite if target file already exists';

  @override
  String get wsTransferSending => 'Sending...';

  @override
  String get wsTransferSendNow => 'Send now';

  @override
  String wsOpenFailed(String error) {
    return 'Failed to open workspace: $error';
  }

  @override
  String get wsOpenTitle => 'Open / Create Project Workspace';

  @override
  String wsOpenNodeLabel(String node) {
    return 'Node: $node';
  }

  @override
  String get wsOpenLoadingDir => 'Loading directory...';

  @override
  String get wsOpenHideDotDirs => 'Hide dot folders';

  @override
  String get wsOpenShowDotDirs => 'Show hidden folders (e.g. .gemini)';

  @override
  String get wsOpenFilterHint => 'Filter folders in current directory...';

  @override
  String get wsOpenNoSubdirs => 'No subfolders in current directory';

  @override
  String get wsOpenNoMatchSubdirs => 'No matching folders';

  @override
  String get wsOpenAddedBadge => 'Added';

  @override
  String get wsOpenSelectDir => 'Select';

  @override
  String get wsOpenNewFolderHint =>
      'New folder name (created under current directory)';

  @override
  String get wsOpenNameRequired => 'Please enter a project name';

  @override
  String get wsOpenCreateAndOpen => 'Create & Open';

  @override
  String get wsOpenCollapseCreate => 'Cancel new';

  @override
  String get wsOpenNewFolderBtn => 'New folder';

  @override
  String get wsOpenCurrentDirBtn => 'Open current folder';

  @override
  String get wsOauthLinkGenFailed => 'Could not generate sign-in URL';

  @override
  String wsOauthLinkFetchFailed(String error) {
    return 'Failed to fetch sign-in URL: $error';
  }

  @override
  String get wsOauthFinishFailed => 'Failed to complete authorization';

  @override
  String wsOauthSubmitFailed(String error) {
    return 'Submit failed: $error';
  }

  @override
  String wsOauthTitle(String title) {
    return 'Remote Sign-in · $title';
  }

  @override
  String get wsOauthLoadingLink => 'Fetching official sign-in URL from node...';

  @override
  String get wsOauthStep1 =>
      'Step 1: Sign in and authorize in your browser (incl. 2FA)';

  @override
  String get wsOauthOpenBrowser => 'Open in browser';

  @override
  String get wsOauthCopyLink => 'Copy link';

  @override
  String get wsOauthStep2Localhost =>
      'Step 2: After redirecting to 127.0.0.1 (unreachable is normal), copy the full URL from the address bar and paste below:';

  @override
  String get wsOauthStep2Code =>
      'Step 2: Paste the authorization code or callback URL below:';

  @override
  String get wsOauthPasteHint => 'Paste callback URL or code...';

  @override
  String get wsOauthFallbackTerminal => 'Use terminal sign-in instead';

  @override
  String get wsOauthFinishBtn => 'Complete sign-in';

  @override
  String get wsArtifactsFeedbackSent => 'Sent revision feedback';

  @override
  String get wsArtifactsApprovedSent => 'Sent approval to proceed';

  @override
  String get wsArtifactsTitle => 'Session Artifacts';

  @override
  String wsArtifactsLoadFailed(String error) {
    return 'Failed to load: $error';
  }

  @override
  String get wsArtifactsEmpty =>
      'No plans, scripts, or images generated in this session yet';

  @override
  String get wsArtifactsTagPreview => 'Preview';

  @override
  String get wsArtifactsTagPlan => 'Plan';

  @override
  String get wsArtifactsTagWalkthrough => 'Walkthrough';

  @override
  String get wsArtifactsTagTask => 'Task list';

  @override
  String get wsArtifactsTagImage => 'Image';

  @override
  String get wsArtifactsTagDoc => 'Artifact';

  @override
  String get wsArtifactsTagAttachment => 'Attachment';

  @override
  String get wsArtifactsFeedbackBtn => 'Request edits';

  @override
  String get wsArtifactsApproveBtn => 'Approve';

  @override
  String wsArtifactsAnnotateTitle(String name) {
    return 'Comment on $name';
  }

  @override
  String get wsArtifactsAnnotateHint =>
      'Describe what you want Agent to adjust...';

  @override
  String get wsArtifactsSend => 'Send';

  @override
  String wsTermSwitchedNode(String node) {
    return '--- Switched node to $node ---';
  }

  @override
  String wsTermConnError(String error) {
    return 'Terminal connection error: $error';
  }

  @override
  String get wsTermNoPerm =>
      'No permission for remote terminal (admin & write access required)';

  @override
  String get wsTermMaxSessions =>
      'Maximum terminal sessions reached on this node';

  @override
  String get wsTermNodeUnreachable =>
      'Target node unreachable; check if Node Agent is online';

  @override
  String wsTermConnectFailed(String error) {
    return 'Failed to connect terminal: $error';
  }

  @override
  String get wsTermSessionExpired => 'Session expired, please sign in again';

  @override
  String wsTermExited(String code) {
    return '[Terminal exited, exit code: $code]';
  }

  @override
  String get wsTermRunError => 'Terminal error';

  @override
  String get wsTermOauthCallbackTitle => 'Forward OAuth Callback URL';

  @override
  String get wsTermOauthCallbackDesc =>
      'After Google sign-in in browser, redirecting to localhost fails to load. Copy the full address bar URL (http://localhost:...) and paste below:';

  @override
  String get wsTermOauthCallbackSubmit => 'Forward callback';

  @override
  String get wsTermOauthForwarded => 'Callback forwarded';

  @override
  String get wsTermOauthForwardFailed => 'Failed to forward callback';

  @override
  String get wsTermRestartedIde => 'IDE restarted';

  @override
  String get wsTermRestartFailed => 'Restart failed';

  @override
  String get wsTermOauthBarLabel => 'Account:';

  @override
  String get wsTermOauthOpenLink => 'Open sign-in link';

  @override
  String get wsTermOauthStep2 => '2. Forward URL';

  @override
  String get wsTermOauthRestarting => 'Restarting IDE...';

  @override
  String get wsTermOauthStep3Restart => '3. Restart IDE & refresh';

  @override
  String get wsTermOauthStep3Refresh => '3. Refresh quota';

  @override
  String get wsTermCopiedSel => 'Copied terminal selection';

  @override
  String get wsTermNoOutput => 'No terminal output to copy';

  @override
  String get wsTermSelectTitle => 'Select & Copy Terminal Text';

  @override
  String get wsTermCopiedAll => 'Copied all terminal output';

  @override
  String get wsTermCopyAll => 'Copy all';

  @override
  String get wsTermLinksDetected => 'Detected links (tap to open or copy)';

  @override
  String get wsTermCopiedLink => 'Copied link';

  @override
  String get wsTermLongPressHint => 'Long-press text below to select and copy:';

  @override
  String get wsTermHeaderAdmin => ' (Admin)';

  @override
  String wsTermHeaderTitle(String node) {
    return '$node · Terminal';
  }

  @override
  String get wsTermSwitchNormalTip => 'Switch to standard user terminal';

  @override
  String get wsTermSwitchAdminTip => 'Switch to administrator terminal';

  @override
  String get wsTermModeAdmin => 'Admin';

  @override
  String get wsTermModeNormal => 'User';

  @override
  String get wsTermAttachAgyTip =>
      'Attach agy interactive CLI to this session (/rewind)';

  @override
  String get wsTermAttachAgy => 'Attach session';

  @override
  String get wsTermCopySelTip => 'Copy selection / select text';

  @override
  String get wsTermPasteTip => 'Paste';

  @override
  String get wsTermClearTip => 'Clear';

  @override
  String get wsTermReconnectTip => 'Reconnect';

  @override
  String get wsTermMinimizeTip => 'Minimize terminal (keeps running)';

  @override
  String get wsTermKillTip => 'End terminal session';

  @override
  String get wsTermCloseTip => 'Close terminal';

  @override
  String get wsTermAdminBanner =>
      'Running as Admin PowerShell (no UAC prompts). Switch back when done.';

  @override
  String get wsTermBackToNormal => 'Standard';

  @override
  String get wsTermFullKeyboard => 'Keyboard';

  @override
  String get wsTermQuickBar => 'Shortcuts';

  @override
  String get wsToolReloadTip => 'Reload';

  @override
  String get wsToolExecCmd => 'Command';

  @override
  String get wsToolCopiedCmd => 'Copied command';

  @override
  String wsToolSourceLabel(String name) {
    return 'Tool · $name';
  }

  @override
  String get wsToolArgs => 'Arguments';

  @override
  String get wsToolOutputTruncated => 'Output (truncated)';

  @override
  String get wsToolOutput => 'Output';

  @override
  String get wsToolCopiedOutput => 'Copied output';

  @override
  String get wsToolNoOutput => 'No output recorded for this step';

  @override
  String get wsEmbedDesc =>
      'Tap below to open in an external app or download the file.';

  @override
  String get wsEmbedHtmlDesc =>
      'Mobile shows source inline; tap below to render in your system browser.';

  @override
  String get wsEmbedHtmlTitle => 'Open interactive HTML preview in browser';

  @override
  String get wsEmbedPdfTitle => 'Open PDF with system viewer';

  @override
  String get wsEmbedOpenBrowser => 'Open in browser';

  @override
  String get wsEmbedOpenPdf => 'Open PDF';

  @override
  String get wsEmbedViewSource => 'View source';

  @override
  String get wsEmbedDownloadFile => 'Download';

  @override
  String wsBrowserPreparingDl(String name) {
    return 'Preparing download: $name...';
  }

  @override
  String wsBrowserDlFailed(String error) {
    return 'Download failed: $error';
  }

  @override
  String wsBrowserDlStarted(String name) {
    return 'Download started: $name';
  }

  @override
  String get wsBrowserNoPdfLink =>
      'Cannot build PDF preview URL (no active workspace)';

  @override
  String wsBrowserPdfOpenedWeb(String name) {
    return 'Opened PDF in new tab: $name';
  }

  @override
  String wsBrowserPdfOpening(String name) {
    return 'Opening PDF preview: $name...';
  }

  @override
  String wsBrowserPdfOpenedExt(String name) {
    return 'Opened PDF in external app: $name';
  }

  @override
  String get wsBrowserNoImageLink => 'Cannot build image preview URL';

  @override
  String get wsBrowserOpenGallery => 'Open in gallery';

  @override
  String get wsBrowserImageFailed => 'Failed to load image';

  @override
  String get wsBrowserDirectDownload => 'Download file';

  @override
  String get hubNewProject => 'Start new project';

  @override
  String get hubNewLearning => 'Start learning';

  @override
  String get hubNewExplore => 'Start exploring';

  @override
  String get hubNewIdeation => 'Start brainstorming';

  @override
  String get hubNewExperiment => 'Start experiment';

  @override
  String get hubNewBuild => 'Start building';

  @override
  String get hubNewTuning => 'Start a new session';

  @override
  String get hubNewChat => 'Start new chat';

  @override
  String hubRunSkillDesc(String name) {
    return 'Run $name skill';
  }

  @override
  String get hubAddedNoteToast => 'Added comment to input';

  @override
  String get hubAddedQuoteToast => 'Added quote above input';

  @override
  String hubOlderSearchNoMatch(String query) {
    return 'No messages matching \"$query\" in older history';
  }

  @override
  String hubOlderSearchFailed(String error) {
    return 'Failed to search older history: $error';
  }

  @override
  String hubSessionFallback(String id) {
    return 'Session $id';
  }

  @override
  String get hubDropFolderUnsupported =>
      'Folders cannot be dropped directly; compress into a zip first';

  @override
  String hubUploadBlocked(String name) {
    return 'File too large or node is read-only: $name';
  }

  @override
  String hubStreamingToScratch(String name) {
    return 'Streaming $name to workspace scratch...';
  }

  @override
  String hubDeliveredToScratch(String node, String name) {
    return 'Delivered to $node/scratch/$name';
  }

  @override
  String hubTransferFailed(String error) {
    return 'Transfer failed: $error';
  }

  @override
  String hubAttachReady(String name) {
    return '📎 Ready: $name';
  }

  @override
  String hubAttachAddedCount(int count) {
    return '📎 Added $count attachments';
  }

  @override
  String hubAttachPartialFail(int ok, int fail) {
    return '📎 Added $ok attachments, $fail failed';
  }

  @override
  String get hubAttachFailed => 'Attachment upload failed';

  @override
  String get hubSharedTextFilled => 'Inserted shared content';

  @override
  String get hubSharedFileReadOnly =>
      'Read-only access; cannot upload shared files';

  @override
  String get hubPhotoReadFailed => 'Could not read photo';

  @override
  String get hubQueuedToast => 'Added to queue';

  @override
  String get hubStopSentToast => 'Stop signal sent to Agent';

  @override
  String get hubAutomationTask => 'Automation';

  @override
  String get hubArchivedToast => 'Session archived';

  @override
  String get hubUndo => 'Undo';

  @override
  String get hubUndoneArchiveToast => 'Archive undone';

  @override
  String hubArchivedNamedToast(String title) {
    return 'Archived \"$title\"';
  }

  @override
  String hubRestoredNamedToast(String title) {
    return 'Restored \"$title\"';
  }

  @override
  String get hubDeletedPermToast => 'Session permanently deleted';

  @override
  String get hubNoNodeSelected => 'No node selected';

  @override
  String get hubSelectTargetNode => 'Select a target node first';

  @override
  String hubWidgetPinLimit(int max) {
    return 'Up to $max pinned sessions on widget (adjust in Settings)';
  }

  @override
  String get hubWidgetPinnedToast => 'Pinned to home widget';

  @override
  String get hubWidgetUnpinnedToast => 'Unpinned from widget';

  @override
  String get hubPinnedSessionsTitle => 'Pinned sessions';

  @override
  String get hubDefaultScratchDir => 'Default (scratch)';

  @override
  String get hubModeFast => 'Fast';

  @override
  String get hubModeAuto => 'Auto';

  @override
  String get hubSelectWorkspaceTip => 'Select project / workspace';

  @override
  String get hubOpenNewWorkspaceMenu => 'Open / Create Workspace...';

  @override
  String get hubSelectExecModeTip => 'Execution mode';

  @override
  String get hubModeAutoMenu => 'Auto';

  @override
  String get hubModePlanMenu => 'Plan';

  @override
  String get hubModeFastMenu => 'Fast';

  @override
  String get hubTurnChangesSubtitle => 'Turn changes';

  @override
  String get hubHistorySessionTag => 'Session';

  @override
  String get hubModelRestoredDefault => 'Restored default model';

  @override
  String get hubModelRestoredCurrent => 'Keeping current session model';

  @override
  String hubModelSelected(String label) {
    return 'Selected model $label';
  }

  @override
  String hubReadFailed(String msg) {
    return 'Read failed: $msg';
  }

  @override
  String hubReadException(String err) {
    return 'Read error: $err';
  }

  @override
  String hubDocPreviewFailed(String msg) {
    return 'Preview failed: $msg';
  }

  @override
  String hubDocPreviewException(String err) {
    return 'Preview error: $err';
  }

  @override
  String get hubTerminalReadOnly =>
      'Read-only access cannot open remote terminal';

  @override
  String get hubOpenExternal => 'Open externally';

  @override
  String get hubDownloadImage => 'Download image';

  @override
  String get hubImagePreviewFailed => 'Image preview failed';

  @override
  String get hubSwitchToDownload => 'Download instead';

  @override
  String get hubNoBrowseRoots =>
      'No browsable workspace roots configured on this node';

  @override
  String get hubSelectSessionFirst => 'Select a session first';

  @override
  String hubCacheSyncingBanner(String time) {
    return 'Syncing latest messages (showing cache$time)';
  }

  @override
  String hubCacheOfflineBanner(String time) {
    return 'Offline read-only cache (last synced$time)';
  }

  @override
  String get hubReconnectBtn => 'Reconnect';

  @override
  String get hubUnknownSize => 'Unknown size';

  @override
  String hubDownloadedCacheToast(String size) {
    return 'Downloaded to cache ($size)';
  }

  @override
  String get hubForwardShare => 'Share';

  @override
  String hubShareTitle(String name) {
    return 'Share $name';
  }

  @override
  String get hubShareFailed => 'Could not open share sheet';

  @override
  String get hubOpenDirect => 'Open';

  @override
  String get hubNoAppForFile =>
      'No app found for this file type; try sharing instead';

  @override
  String get hubDownloadFailed => 'Download failed';

  @override
  String get hubSystemDownloaderToast =>
      'Downloading in background; see notification bar';

  @override
  String get hubSecureDownloadToast => 'Download started';

  @override
  String hubGatewaySavedToast(String url) {
    return 'Saved gateway URL: $url (applies on reconnect)';
  }

  @override
  String get hubLogoutTitle => 'Sign out';

  @override
  String get hubLogoutConfirm => 'Sign out of the current account?';

  @override
  String get hubLogoutBtn => 'Sign out';

  @override
  String get hubSwitchComputerTip => 'Switch host node';

  @override
  String get hubStatusOffline => 'Offline';

  @override
  String get hubStatusOnline => 'Online';

  @override
  String get hubStatusNotStarted => 'Idle';

  @override
  String hubRefreshQuotaFailed(String err) {
    return 'Failed to refresh quota: $err';
  }

  @override
  String get hubSecondaryPaneBadge => 'R';

  @override
  String get hubSecondaryPaneLeftBadge => 'L';

  @override
  String get hubRestartIdeTitle => 'Restart Antigravity Desktop?';

  @override
  String hubRestartIdeBody(String node) {
    return 'Restarts Antigravity.exe on [$node] via gateway and reconnects (session history is preserved).';
  }

  @override
  String get hubRestartNowBtn => 'Restart now';

  @override
  String hubRestartingIdeToast(String node) {
    return 'Restarting Antigravity on $node...';
  }

  @override
  String hubOfficialSwitchTitle(String node) {
    return '$node · Switch Google Account';
  }

  @override
  String get hubOfficialSwitchLoading =>
      'Signing out agy and fetching Google sign-in URL...';

  @override
  String get hubOfficialSwitchCompletingRestart =>
      'Completing sign-in and restarting desktop IDE...';

  @override
  String get hubOfficialSwitchCompletingRefresh =>
      'Completing sign-in and refreshing quota...';

  @override
  String get hubOfficialSwitchDone => 'Account switched; refreshing quota';

  @override
  String get hubWinUnpinTip => 'Unpin window';

  @override
  String get hubWinPinTip => 'Keep window on top';

  @override
  String get hubWinCapsuleTip => 'Collapse to Transfer Capsule (Ctrl+Shift+M)';

  @override
  String get hubWinMinimizeTip => 'Minimize';

  @override
  String get hubWinRestoreTip => 'Restore';

  @override
  String get hubWinMaximizeTip => 'Maximize';

  @override
  String get hubWinCloseTip => 'Close';

  @override
  String get hubConnecting => 'Connecting...';

  @override
  String get hubDisconnected => 'Disconnected';

  @override
  String get hubSearchInChatTip => 'Search in session';

  @override
  String get hubCloseSplitTip => 'Close split view';

  @override
  String get hubSwapSplitTip => 'Swap left/right panes';

  @override
  String get hubOpenSplitTip =>
      'Open split view (run two sessions side by side)';

  @override
  String get hubExpandWorkspaceTip =>
      'Expand workspace (Files / Review / Terminal)';

  @override
  String get hubTerminalTabTip => 'Terminal (PTY)';

  @override
  String get hubCollapseRightKeepTermTip =>
      'Collapse panel (terminal stays running)';

  @override
  String get hubSessionFallbackTitle => 'Session';

  @override
  String get hubBackTwiceExit => 'Press back again to exit';

  @override
  String get hubStreamConnecting => 'Connecting stream...';

  @override
  String get hubQuickSwitchNodeTip => 'Switch host node';

  @override
  String get hubCollapseTermTip => 'Minimize terminal (keeps running)';

  @override
  String get hubExpandRunningTermTip => 'Expand terminal (running)';

  @override
  String get hubExpandClosedTermTip => 'Expand terminal (disconnected)';

  @override
  String get hubSearchInChatHint => 'Search in current session...';

  @override
  String get hubSearchingOlder => 'Searching...';

  @override
  String get hubSearchOlder => 'Search older history';

  @override
  String get hubSearchPrevTip => 'Previous match (older)';

  @override
  String get hubSearchNextTip => 'Next match (newer)';

  @override
  String get hubSearchCloseTip => 'Close search';

  @override
  String get hubRestoringSession =>
      'Connecting to node and restoring session...';

  @override
  String hubChatSearchEmpty(String query) {
    return 'No messages matching \"$query\"';
  }

  @override
  String get hubNoConfiguredNodes => 'No host nodes configured';

  @override
  String get hubEmptyPromptHint =>
      'Send an instruction to start remote collaboration';

  @override
  String get hubLoadingText => 'Loading...';

  @override
  String get hubLoadMoreMessages => 'Load older messages';

  @override
  String get hubRewoundChatOnly => 'Reverted conversation (files kept)';

  @override
  String get hubRewoundWithCode => 'Reverted conversation and file changes';

  @override
  String get hubRetryNoUserMsg =>
      'No previous user message found to regenerate';

  @override
  String get hubCreatingAndSending => 'Creating new session and sending...';

  @override
  String get hubScrollNewMsgTip => 'New messages — jump to bottom';

  @override
  String get hubScrollBottomTip => 'Jump to bottom';

  @override
  String get hubCompactSentToast => 'Sent /compact';

  @override
  String get hubResizeRightTip =>
      'Drag to resize workspace; double-click to reset';

  @override
  String get hubRightResetToast => 'Workspace width reset';

  @override
  String get hubBtwStoppedMsg => 'Side question stopped';

  @override
  String get hubSelectNodeFirst => 'Select a node first';

  @override
  String get hubBtwEmptyResponse => 'No response from side question';

  @override
  String hubBtwFailed(String error) {
    return 'Side question failed: $error';
  }

  @override
  String get hubTermReleaseTip => 'End terminal session';

  @override
  String get hubOpenWorkspaceReadOnly =>
      'Read-only access cannot open or create workspaces';

  @override
  String hubProjectCreatedToast(String name) {
    return 'Created & opened project: $name';
  }

  @override
  String hubProjectOpenedToast(String name) {
    return 'Opened project: $name';
  }

  @override
  String get hubReadingFile => 'Reading file...';

  @override
  String hubTransferSentToast(String file, String node, String path) {
    return 'Sent $file → $node ($path)';
  }

  @override
  String get hubResizeTermTip =>
      'Drag to resize terminal; double-click for half/full';

  @override
  String get hubRegenerateTitle => 'Regenerate response';

  @override
  String hubRegenerateBody(int step) {
    return 'Rewinds to your prompt (step #$step) and re-sends it.';
  }

  @override
  String get hubRegenerateRevertCode => 'Also revert code edits from this turn';

  @override
  String get hubRegenerateConfirm => 'Regenerate';

  @override
  String get hubPowerTargetFallback => 'Current node';

  @override
  String hubPowerRunning(String target, String action) {
    return '$target is executing $action...';
  }

  @override
  String hubPowerCountdown(String target, int sec, String action) {
    return '$target is idle; $action in ${sec}s';
  }

  @override
  String hubPowerDebounce(String target, int sec, String action) {
    return '$target idle; confirming before $action (${sec}s)';
  }

  @override
  String hubPowerAfterTurn(String target, String action) {
    return 'Scheduled: $action $target after current turn';
  }

  @override
  String hubPowerPartRunning(int count) {
    return '$count running';
  }

  @override
  String hubPowerPartApprovals(int count) {
    return '$count approvals';
  }

  @override
  String hubPowerPartQueued(int count) {
    return '$count queued';
  }

  @override
  String hubPowerScheduled(String target, String action, String detail) {
    return 'Scheduled: $action $target when all tasks finish$detail';
  }

  @override
  String get hubPowerActionReboot => 'restart';

  @override
  String get hubPowerActionSleep => 'sleep';

  @override
  String get hubPowerActionShutdown => 'shutdown';

  @override
  String dlDownloadedBytes(String bytes) {
    return 'Downloaded $bytes...';
  }

  @override
  String get dlConnecting => 'Establishing secure download...';

  @override
  String get dlFetchingPreview => 'Fetching file preview...';

  @override
  String get dlDownloadingFile => 'Downloading file...';

  @override
  String get splitResizeTip => 'Drag to resize split; double-click for 50:50';

  @override
  String get splitResetToast => 'Split ratio reset to 50:50';

  @override
  String get pairingConfigWriteErr =>
      'Failed to write %APPDATA%\\TetraSync\\agent_config.json';

  @override
  String pairingSelfDoneToast(String name) {
    return 'Paired and started local node $name';
  }

  @override
  String pairingSelfFailedToast(String error) {
    return 'Local pairing failed: $error';
  }

  @override
  String pairingCodeGenFailed(String error) {
    return 'Failed to generate pairing code: $error';
  }

  @override
  String get pairingHostTitle => 'Local Host Node Setup';

  @override
  String pairingStatusOnline(String ver) {
    return 'Online $ver';
  }

  @override
  String get pairingStatusStopped => 'Paired (stopped)';

  @override
  String get pairingStatusUnpaired => 'Unpaired';

  @override
  String get pairingRefreshTip => 'Refresh local probe';

  @override
  String get pairingNodeIdLabel => 'Node ID';

  @override
  String get pairingDisplayNameLabel => 'Display name';

  @override
  String get pairingIpLabel => 'Tailscale / LAN IP';

  @override
  String get pairingPortLabel => 'Port';

  @override
  String get pairingSelfBtnBusy => 'Pairing & starting...';

  @override
  String get pairingSelfBtn => 'Pair & Start Local Node';

  @override
  String get pairingTrayStartedToast => 'Tray daemon started';

  @override
  String get pairingTrayNotFoundToast => 'Tray daemon not found';

  @override
  String get pairingLaunchTrayBtn => 'Start Tray';

  @override
  String get pairingAutoStartTitle => 'Launch tray daemon on startup';

  @override
  String get pairingAutoStartErr => 'Failed to update startup registry';

  @override
  String get pairingGenCodeTitle => 'Generate Pairing Code';

  @override
  String get pairingGenerating => 'Generating...';

  @override
  String get pairingGenerateBtn => 'Generate';

  @override
  String get pairingRegenerateBtn => 'Regenerate';

  @override
  String get pairingCodeValid5Min => 'Valid for 5 min';

  @override
  String get pairingCopiedCmdToast => 'Copied pairing command';

  @override
  String get pairingCopyCmdBtn => 'Copy command';

  @override
  String get pluginSavedToast => 'Saved';

  @override
  String get pluginSaveFailedToast => 'Save failed';

  @override
  String pluginSaveErrToast(String error) {
    return 'Save failed: $error';
  }

  @override
  String get pluginNoQuotaTool => 'Local agy-quota tool or config not found';

  @override
  String pluginConfigPathLabel(String path) {
    return 'Config: $path';
  }

  @override
  String get pluginSaveThresholdBtn => 'Save thresholds';

  @override
  String pluginAlertThresholdLabel(String unit) {
    return 'Alert threshold ($unit)';
  }

  @override
  String pluginPasteKeyHint(String label) {
    return 'Paste new $label API Key...';
  }

  @override
  String get pluginAddKeyBtn => 'Add Key';

  @override
  String get pluginNoWebclassConfig => 'WebClass config file not found';

  @override
  String get pluginWcAccountSection => 'Account & Entry';

  @override
  String get pluginWcUserLabel => 'WebClass Username';

  @override
  String get pluginWcPassLabel => 'WebClass Password';

  @override
  String get pluginWcPassSetHint =>
      'Configured; enter new password to overwrite';

  @override
  String get pluginWcPassUnsetHint => 'Not set';

  @override
  String get pluginWcUrlLabel => 'WebClass Entry URL';

  @override
  String get pluginWcScheduleSection => 'Schedule & Cloud Archive';

  @override
  String get pluginWcDailyTimeLabel => 'Daily scan time';

  @override
  String get pluginWcTzLabel => 'Timezone';

  @override
  String get pluginWcEnableSchedule => 'Enable scheduled scan';

  @override
  String get pluginWcRcloneRemote => 'rclone remote';

  @override
  String get pluginWcRootId => 'Archive root ID';

  @override
  String get pluginWcStateId => 'Shared state file ID';

  @override
  String get pluginWcReportId => 'Shared report ID';

  @override
  String get pluginWcSaveBtn => 'Save WebClass Config';

  @override
  String get pluginNoMailConfig => 'Multi-mail config file not found';

  @override
  String get pluginMailAccountSection => 'Mail Accounts';

  @override
  String get pluginMailTokenReady => 'Token ready';

  @override
  String get pluginMailTokenMissing => 'Missing token';

  @override
  String get pluginMailAddressHint => 'Email address';

  @override
  String get pluginMailPolicySection => 'Policy & Scan Window';

  @override
  String get pluginMailDryRun => 'Dry-run mode (read-only)';

  @override
  String get pluginMailAllowTrash => 'Allow moving archived mail to Trash';

  @override
  String get pluginMailEnableDigest => 'Enable daily digest';

  @override
  String get pluginMailEnableBackup => 'Enable auto-backup';

  @override
  String get pluginMailDailyTime => 'Daily time';

  @override
  String get pluginMailBackupRemote => 'Backup remote';

  @override
  String get pluginMailLookbackDays => 'Initial lookback (days)';

  @override
  String get pluginMailOverlapHours => 'Overlap window (h)';

  @override
  String get pluginMailPriorityHours => 'Digest window (h)';

  @override
  String get pluginMailSaveBtn => 'Save Mail Config';

  @override
  String pluginLoadFailed(String error) {
    return 'Failed to load plugin config: $error';
  }

  @override
  String get pluginReloadTip => 'Reload config';

  @override
  String get autoTplDigestName => 'Daily Mail & Schedule Digest';

  @override
  String get autoTplDigestDesc =>
      'Summarize important emails from the last 24h and today\'s todos';

  @override
  String get autoTplDigestTime => 'Daily 08:00';

  @override
  String get autoTplGitName => 'Uncommitted Git & Test Check';

  @override
  String get autoTplGitDesc =>
      'Check workspace git status, static analysis, and recent tests';

  @override
  String get autoTplGitTime => 'Daily 22:00';

  @override
  String get autoTplQuotaName => 'Service Health & API Quota Check';

  @override
  String get autoTplQuotaDesc =>
      'Verify daemon health and warn on low API balances';

  @override
  String get autoTplQuotaTime => 'Daily 09:00';

  @override
  String get autoTplWeeklyName => 'Weekly Git Summary';

  @override
  String get autoTplWeeklyDesc =>
      'Summarize weekly commits and milestones across repositories';

  @override
  String get autoTplWeeklyTime => 'Sundays 20:00';

  @override
  String autoToggledToast(String name, String state) {
    return '$state \"$name\" (synced to config.json)';
  }

  @override
  String get autoStateEnabled => 'Enabled';

  @override
  String get autoStateDisabled => 'Disabled';

  @override
  String autoToggleFailed(String error) {
    return 'Failed to toggle: $error';
  }

  @override
  String get autoRunOnceFailed => 'Failed to trigger run';

  @override
  String autoRunOnceStarted(String node) {
    return 'Started one-off run on $node';
  }

  @override
  String get autoOpenSessionBtn => 'Open session';

  @override
  String autoTriggerFailed(String error) {
    return 'Failed to trigger run: $error';
  }

  @override
  String autoLoadLogFailed(String error) {
    return 'Failed to load logs: $error';
  }

  @override
  String get autoDeleteTitle => 'Delete automation?';

  @override
  String autoDeleteBody(String name, String id) {
    return 'Delete \"$name\" ($id)?\nRemoves sidecar.json and clears config.json (past sessions remain).';
  }

  @override
  String get autoDeleteConfirmBtn => 'Delete';

  @override
  String autoDeletedToast(String name) {
    return 'Deleted \"$name\"';
  }

  @override
  String autoDeleteFailed(String error) {
    return 'Delete failed: $error';
  }

  @override
  String autoCreatedToast(String name) {
    return 'Created automation \"$name\"';
  }

  @override
  String autoUpdatedToast(String name) {
    return 'Updated \"$name\" (permissions preserved)';
  }

  @override
  String get autoCreateVerb => 'Create';

  @override
  String get autoUpdateVerb => 'Update';

  @override
  String autoActionFailed(String verb, String error) {
    return '$verb failed: $error';
  }

  @override
  String get autoUnknownTime => 'Unknown time';

  @override
  String get autoBackToChatTip => 'Back to chat';

  @override
  String get autoTitle => 'Automations';

  @override
  String get autoRefreshTip => 'Refresh automations';

  @override
  String get autoNewBtn => 'New Automation';

  @override
  String get autoEmptyTitle => 'Schedule Recurring Automations';

  @override
  String get autoEmptyWriteDesc =>
      'Run scheduled checks or digests in the background; tap a template below to prefill';

  @override
  String get autoEmptyReadOnlyDesc =>
      'No automations configured on this node (read-only access)';

  @override
  String get autoCreateBlankBtn => 'Create from scratch';

  @override
  String get autoBadgeEnabled => 'Enabled';

  @override
  String get autoBadgeDisabled => 'Disabled';

  @override
  String autoRecentRunStatus(String time, String outcome) {
    return 'Last: $time · $outcome';
  }

  @override
  String get autoRunOk => 'Success';

  @override
  String get autoRunFail => 'Failed';

  @override
  String get autoStatusHealthy => 'Status: OK';

  @override
  String get autoStatusStartFailed => 'Start failed';

  @override
  String autoWorkspaceChip(String name) {
    return 'Workspace: $name';
  }

  @override
  String autoGrantsChip(int count) {
    return 'Grants ×$count';
  }

  @override
  String get autoNoSessionYet => 'No session yet';

  @override
  String get autoLatestSession => 'Latest session';

  @override
  String get autoRunNowBtn => 'Run now';

  @override
  String autoHistoryTab(int count) {
    return 'History ($count)';
  }

  @override
  String get autoLogsTab => 'Logs';

  @override
  String get autoNoHistory => 'No execution history yet';

  @override
  String get autoOpenSessionLink => 'Open session →';

  @override
  String get autoNoLogs => 'No scheduler logs yet';

  @override
  String get autoFormValidationRequired =>
      'Please fill in name, ID, and prompt';

  @override
  String get autoFormValidationCron =>
      'Cron expression must have 5 fields (min hour day month weekday)';

  @override
  String autoFormEditTitle(String name) {
    return 'Edit Automation: $name';
  }

  @override
  String get autoFormNewTitle => 'New Automation';

  @override
  String get autoFormTemplatesTitle => 'Quick Templates (tap to prefill)';

  @override
  String get autoFormNameLabel => 'Name *';

  @override
  String get autoFormIdLabel => 'ID (kebab-case) *';

  @override
  String get autoFormIdImmutableHelper => 'Existing ID cannot be changed';

  @override
  String get autoFormIdPatternHelper =>
      'Lowercase letters, digits, - and _ only';

  @override
  String get autoFormDescLabel => 'Description (optional)';

  @override
  String get autoFormCronHeader => 'Schedule (Cron)';

  @override
  String get autoFormCadenceHourly => 'Hourly';

  @override
  String get autoFormCadenceDaily => 'Daily';

  @override
  String get autoFormCadenceWeekly => 'Weekly';

  @override
  String get autoFormCadenceCustom => 'Custom Cron';

  @override
  String get autoFormMinuteLabel => 'Minute of hour (0-59)';

  @override
  String get autoFormHoursMultiLabel => 'Hours (comma-separated, e.g. 9,21)';

  @override
  String get autoFormWeekdayLabel => 'Weekday';

  @override
  String get autoFormWeekdayMon => 'Monday';

  @override
  String get autoFormWeekdayFri => 'Friday';

  @override
  String get autoFormWeekdayWorkdays => 'Weekdays (Mon–Fri)';

  @override
  String get autoFormWeekdaySun => 'Sunday';

  @override
  String get autoFormHourLabel => 'Hour (0-23)';

  @override
  String get autoFormCronExprLabel => '5-field Cron expression';

  @override
  String get autoFormTzLabel => 'IANA Timezone';

  @override
  String get autoFormPromptLabel => 'Prompt *';

  @override
  String get autoFormWsLabel => 'Workspace path (optional)';

  @override
  String get autoFormPermNotice =>
      'Note: Existing agent_permissions are preserved when saving.';

  @override
  String get portalStatusSendingText => 'Sending text';

  @override
  String portalStatusTextDelivered(String node) {
    return 'Text delivered to $node';
  }

  @override
  String get portalStatusTextFailed => 'Text send failed';

  @override
  String portalStatusDropChooseTarget(int count) {
    return 'Choose target for $count files';
  }

  @override
  String get portalErrFileTooLarge => 'Exceeds 100MB gateway/CF limit';

  @override
  String portalErrNodeOffline(int code) {
    return 'Target node timeout/offline ($code)';
  }

  @override
  String get portalErrTimeout => 'Network transfer timed out';

  @override
  String portalStatusQueued(int count) {
    return 'Queued (+$count)';
  }

  @override
  String portalStatusSendingPct(int pct) {
    return 'Transferring $pct%';
  }

  @override
  String get portalStatusLocalFilesOnly => 'Local files only';

  @override
  String portalStatusSendingFile(String name) {
    return 'Sending $name';
  }

  @override
  String portalStatusDeliveredCount(int count) {
    return 'Delivered $count files';
  }

  @override
  String get portalStatusDeliveredDir => 'Delivered to receive folder';

  @override
  String portalStatusPartialFail(int ok, int fail) {
    return '$ok ok, $fail failed';
  }

  @override
  String get portalStatusTransferFailed => 'Transfer failed';

  @override
  String get portalStatusDropHint => 'Drop files & choose node';

  @override
  String get portalMenuExpandConsole => 'Open full console';

  @override
  String get portalMenuOpenInbox => 'Open receive folder';

  @override
  String get portalMenuViewLogs => 'View transfer logs';

  @override
  String get portalMenuExpressOn => '✓ Drop sends directly to target';

  @override
  String get portalMenuExpressOff => 'Choose target node on drop';

  @override
  String get portalMenuAutoCopyText => 'Auto-copy incoming text';

  @override
  String get portalMenuTrayOnly => 'Close UI (keep tray only)';

  @override
  String portalTextInputHint(String target) {
    return 'Send text to $target...';
  }

  @override
  String get portalTargetFallback => 'target node';

  @override
  String get portalClipboardEmpty => 'Clipboard is empty';

  @override
  String get portalSendClipboardBtn => 'Clipboard';

  @override
  String get portalLogsTitle => 'Transfer Logs';

  @override
  String get portalOpenDirShort => 'Open folder';

  @override
  String get portalMarkAllRead => 'Mark all read';

  @override
  String get portalNoLogs => 'No transfer logs yet';

  @override
  String get portalLogFailBadge => 'FAIL';

  @override
  String get portalCopiedText => 'Copied text';

  @override
  String get portalLocateBtn => 'Show';

  @override
  String get portalUnselectedNode => 'No node';

  @override
  String get portalSendHere => 'Send here';

  @override
  String get portalOpenInboxBtn => 'Open receive folder';

  @override
  String get settingsConnectLocalForDirErr =>
      'Connect local node before changing folder';

  @override
  String get settingsInboxResetToast => 'Restored default receive folder';

  @override
  String get settingsInboxUpdatedToast => 'Updated default receive folder';

  @override
  String settingsInboxUpdateErr(String error) {
    return 'Failed to update folder: $error';
  }

  @override
  String settingsGithubUnreachable(String error) {
    return 'GitHub Releases unreachable: $error';
  }

  @override
  String settingsCheckUpdateErr(String error) {
    return 'Update check failed: $error';
  }

  @override
  String get settingsDownloadingWinUpdate => 'Downloading Windows update...';

  @override
  String get settingsDownloadingAppUpdate => 'Downloading update package...';

  @override
  String get settingsDownloadAppErr => 'Download failed; try browser download';

  @override
  String get settingsAutoUpdateStarted =>
      'Updater launched; app will restart automatically';

  @override
  String get settingsAutoUpdateErr =>
      'Auto-update failed; try browser download';

  @override
  String get settingsInstallerLaunched =>
      'Installer launched; follow prompts to upgrade';

  @override
  String get settingsInstallerErr =>
      'Failed to launch installer; try browser download';

  @override
  String get settingsUnknownSourcesHint =>
      'Enable \'Install unknown apps\' first, then tap Install now';

  @override
  String get settingsBrowserDownloadBtn => 'Browser';

  @override
  String settingsUserPermsSaved(String user) {
    return 'Saved permissions for $user';
  }

  @override
  String settingsUserKicked(String user, int count) {
    return 'Signed out $user ($count sessions revoked)';
  }

  @override
  String settingsOpFailed(String error) {
    return 'Operation failed: $error';
  }

  @override
  String get settingsCreateUserTitle => 'Create Gateway User';

  @override
  String get settingsCreateUserUsername => 'Username (e.g. guest)';

  @override
  String get settingsCreateUserDisplay => 'Display name (optional)';

  @override
  String get settingsCreateUserPass => 'Password (min 8 chars)';

  @override
  String get settingsCreateUserRole => 'Role';

  @override
  String get settingsRoleMember => 'member';

  @override
  String get settingsRoleAdmin => 'admin';

  @override
  String get settingsCreateUserValidation =>
      'Enter username and password (>= 8 chars)';

  @override
  String settingsCreateUserErr(String error) {
    return 'Create failed: $error';
  }

  @override
  String get settingsCreateBtn => 'Create';

  @override
  String get settingsNodeTooOldCheck =>
      'Node too old for remote update (run update_windows_agent.ps1 once)';

  @override
  String settingsCheckFailed(String error) {
    return 'Check failed: $error';
  }

  @override
  String get settingsNodeUpdateSent => 'Node update command sent';

  @override
  String settingsNodeRestartingUpdate(String name) {
    return '$name is restarting to update...';
  }

  @override
  String get settingsNodeUpdateNotRun => 'Update not executed';

  @override
  String get settingsNodeTooOldUpdate => 'Node too old; update manually once';

  @override
  String settingsNodeUpdateErr(String error) {
    return 'Update failed: $error';
  }

  @override
  String get settingsNotifyMinRunErr => 'Completion threshold must be 0–3600s';

  @override
  String get settingsNotifyAskDelayErr => 'Prompt delay must be 1–600s';

  @override
  String get settingsNotifySavedPersisted => 'Notification settings saved';

  @override
  String get settingsNotifySavedMem =>
      'Notification settings applied in memory';

  @override
  String settingsNotifySaveErr(String error) {
    return 'Failed to save notification settings: $error';
  }

  @override
  String settingsNotifyChannelErr(String error) {
    return 'Failed to toggle channel: $error';
  }

  @override
  String get settingsTestNotifySent => 'Test notification sent';

  @override
  String get settingsTestNotifyFail => 'Test notification failed';

  @override
  String settingsTestNotifyErr(String error) {
    return 'Test notification error: $error';
  }

  @override
  String get settingsSummaryDesktopCapsule =>
      'Transfer Capsule · Receive folder';

  @override
  String get settingsSummaryDesktopTray => 'System tray · Receive folder';

  @override
  String settingsSummaryNodePowerArmed(String node, String action) {
    return '$node · Scheduled $action';
  }

  @override
  String get settingsSummaryNodePowerFallback => 'Nodes & Power';

  @override
  String get settingsSummaryNotifyChecking => 'Checking...';

  @override
  String get settingsSummaryNotifyOff => 'Notifications off';

  @override
  String get settingsSummaryAssistant => 'API Quota · WebClass · Multi-Mail';

  @override
  String settingsSummaryAbout(String name, String ver, String updateBadge) {
    return '$name · v$ver$updateBadge';
  }

  @override
  String get settingsHasNewVersionBadge => ' · Update available';

  @override
  String get settingsCloseTip => 'Close settings';

  @override
  String get settingsBackCatTip => 'Back to categories';

  @override
  String get settingsBackTip => 'Back';

  @override
  String get settingsSplashAnimTitle => 'Startup splash animation';

  @override
  String get settingsScaleCompact => 'Compact 85%';

  @override
  String get settingsScaleStandard => 'Standard 100%';

  @override
  String get settingsScaleComfort => 'Comfort 115%';

  @override
  String get settingsScaleLarge => 'Large 130%';

  @override
  String get settingsWebZoomHint =>
      'Web supports Ctrl+Wheel, Ctrl+ / -, and Ctrl+0 to reset';

  @override
  String get settingsAndroidWidgetTitle => 'Android Home Widget';

  @override
  String get settingsWidgetRefreshedToast => 'Triggered widget refresh';

  @override
  String get settingsWidgetRefreshBtn => 'Refresh';

  @override
  String get settingsWidgetClockFont => 'Widget clock font';

  @override
  String settingsWidgetPinnedCount(int count, int max) {
    return 'Pinned sessions ($count/$max)';
  }

  @override
  String get settingsWidgetEmpty => 'No pinned sessions';

  @override
  String get settingsMoveUpTip => 'Move up';

  @override
  String get settingsMoveDownTip => 'Move down';

  @override
  String get settingsUnpinTip => 'Unpin';

  @override
  String get settingsBatteryOptTitle =>
      'Background keep-alive / Ignore battery optimization';

  @override
  String get settingsBatteryAllowed => 'Allowed';

  @override
  String get settingsBatteryGoSet => 'Configure';

  @override
  String get settingsCloseWindowAsk => 'Always ask';

  @override
  String get settingsCloseWindowTray => 'Keep tray only';

  @override
  String get settingsComposerSection => 'Messages & Input';

  @override
  String get settingsRunningSendPolicy => 'While running';

  @override
  String get settingsSendShortcutTitle => 'Send shortcut';

  @override
  String get settingsShortcutCtrlEnter => 'Ctrl+Enter send / Enter newline';

  @override
  String get settingsShortcutEnter => 'Enter send / Shift+Enter newline';

  @override
  String get settingsNodeUpdateSection => 'Node Versions & Remote Update';

  @override
  String get settingsNoRegisteredNodes => 'No registered nodes';

  @override
  String get settingsNodeVersionUnknown => 'Legacy / Unknown';

  @override
  String get settingsCheckingBtn => 'Checking...';

  @override
  String get settingsCheckUpdateBtn => 'Check update';

  @override
  String get settingsUpdatingBtn => 'Updating...';

  @override
  String get settingsForceUpdateBtn => 'Force update';

  @override
  String get settingsOneClickUpdateBtn => 'Update';

  @override
  String get settingsUserMgmtSection => 'Users & Permissions';

  @override
  String get settingsRefreshUsersTip => 'Refresh users';

  @override
  String get settingsNewUserBtn => 'New user';

  @override
  String get settingsNoManageableUsers => 'No manageable users';

  @override
  String settingsDefaultNodePrefix(String node) {
    return 'Default: $node';
  }

  @override
  String get settingsCollapseBtn => 'Collapse';

  @override
  String get settingsEditPermsBtn => 'Permissions';

  @override
  String get settingsPermRead => 'R';

  @override
  String get settingsPermWrite => 'W';

  @override
  String get settingsPermDelete => 'D';

  @override
  String get settingsDefaultBadge => 'Default';

  @override
  String get settingsKickBtn => 'Force sign-out';

  @override
  String get settingsSavePermsBtn => 'Save';

  @override
  String get settingsGatewaySection => 'Gateway Connection';

  @override
  String get settingsSaveUrlBtn => 'Save URL';

  @override
  String get settingsDirectUrlHint =>
      'http://192.168.1.10:8768 or Tailscale URL (optional)';

  @override
  String get settingsNotifySection => 'Task Notifications';

  @override
  String get settingsSendingBtn => 'Sending...';

  @override
  String get settingsTestBtn => 'Test';

  @override
  String settingsNotifyThresholdSummary(int min, int ask) {
    return 'Done ≥ ${min}s / Prompt ≥ ${ask}s';
  }

  @override
  String get settingsNotifyMinRunLabel => 'Completion threshold (sec)';

  @override
  String get settingsNotifyAskDelayLabel => 'Prompt delay (sec)';

  @override
  String get settingsSaveNotifyBtn => 'Save Notification Config';

  @override
  String get settingsRoleAdminLabel => 'Admin';

  @override
  String get settingsRoleMemberLabel => 'Member';

  @override
  String get settingsCurrentAccountSection => 'Current Account';

  @override
  String get settingsAppUpdateSection => 'App Version & Updates';

  @override
  String settingsCurrentVersionLabel(String ver) {
    return 'Current v$ver';
  }

  @override
  String get settingsUpToDate => 'Up to date';

  @override
  String settingsNewVersionFound(String ver, String size) {
    return 'New version v$ver$size';
  }

  @override
  String get settingsUpdateNowRestart => 'Update & restart';

  @override
  String get settingsDownloadAndUpdate => 'Download & update';

  @override
  String get settingsInstallNow => 'Install now';

  @override
  String get settingsDownloadAndInstall => 'Download & install';

  @override
  String get settingsIgnoreVersion => 'Ignore';

  @override
  String settingsPowerBusyRunning(int count) {
    return '$count running';
  }

  @override
  String settingsPowerBusyApprovals(int count) {
    return '$count approvals';
  }

  @override
  String settingsPowerBusyQueued(int count) {
    return '$count queued';
  }

  @override
  String settingsPowerConfirmTitle(String action, String node) {
    return '$action $node now?';
  }

  @override
  String settingsPowerBusyWarning(String details) {
    return 'Warning: $details active; executing now will interrupt tasks.';
  }

  @override
  String settingsPowerConfirmRebootDesc(String node) {
    return '$node will restart in ~5 seconds.';
  }

  @override
  String settingsPowerConfirmShutdownDesc(String node) {
    return '$node will shut down in ~5 seconds.';
  }

  @override
  String settingsPowerConfirmBtn(String action) {
    return 'Confirm $action';
  }

  @override
  String settingsPowerSentToast(String node, String action) {
    return 'Sent $action command to $node (~5s delay)';
  }

  @override
  String get settingsPowerActionSleep => 'sleep';

  @override
  String get settingsPowerSection => 'Node Power Control';

  @override
  String settingsPowerGatewayUnsupported(String node) {
    return 'Gateway host ($node) does not support remote power control';
  }

  @override
  String settingsPowerReadOnly(String node) {
    return 'Read-only access on $node';
  }

  @override
  String get settingsPowerNotEnabled =>
      'Remote power control not enabled on this node';

  @override
  String get settingsPowerCancelArm => 'Cancel schedule';

  @override
  String get settingsPowerSubmitting => 'Submitting...';

  @override
  String settingsPowerEnableAfter(String action) {
    return 'Schedule $action on idle';
  }

  @override
  String get settingsPowerImmediateTitle => 'Immediate Power Action';

  @override
  String get settingsPowerImmediateReboot => 'Restart now';

  @override
  String get settingsPowerImmediateShutdown => 'Shut down now';

  @override
  String get settingsPortalSection => 'Transfer Capsule & Receive Folder';

  @override
  String get settingsPortalInboxCustom => 'Custom';

  @override
  String get settingsPortalInboxDefault => 'Default';

  @override
  String get settingsPortalCopiedDir => 'Copied receive folder path';

  @override
  String get settingsPortalNoLocalDir => 'No local folder detected';

  @override
  String get settingsPortalOpenFolder => 'Open folder';

  @override
  String get settingsPortalChangeDir => 'Change folder';

  @override
  String get settingsPortalLogTitle => 'Transfer Logs';

  @override
  String settingsPortalLogCount(int count) {
    return '$count records';
  }

  @override
  String get settingsPortalViewLogsBtn => 'View logs';

  @override
  String get settingsPortalConnectForLogs => 'Connect local node to view logs';

  @override
  String settingsPortalLoadLogsErr(String error) {
    return 'Failed to load logs: $error';
  }

  @override
  String get settingsPortalClearLogsTip => 'Clear history';

  @override
  String get settingsPortalClearLogsTitle => 'Clear transfer logs?';

  @override
  String get settingsPortalClearLogsBody =>
      'Clears log history only; received files are kept.';

  @override
  String get settingsPortalFilterAll => 'All';

  @override
  String get settingsPortalFilterReceived => 'Received';

  @override
  String get settingsPortalFilterSent => 'Sent';

  @override
  String get settingsPortalNoLogs => 'No transfer logs yet';

  @override
  String get settingsPortalBadgeFail => '✕ Failed';

  @override
  String get settingsPortalBadgeSent => '↑ Sent';

  @override
  String get settingsPortalBadgeRecv => '↓ Received';

  @override
  String settingsPortalErrReason(String reason) {
    return 'Reason: $reason';
  }

  @override
  String get settingsPortalCopiedText => 'Copied text';

  @override
  String get settingsPortalLocateFile => 'Locate file';

  @override
  String get settingsPortalCopyText => 'Copy text';

  @override
  String get errUnauthorized =>
      'Session expired or unauthorized. Please sign in again.';

  @override
  String get errForbidden =>
      'You do not have permission to perform this action.';

  @override
  String get errNotFound => 'Target resource not found or already removed.';

  @override
  String get errBinaryFile => 'Binary files cannot be viewed as text.';

  @override
  String get errNodeOffline => 'Target node is offline or gateway unreachable.';

  @override
  String get errTimeout =>
      'Request timed out. Please check your connection and retry.';

  @override
  String get errNetwork =>
      'Network connection failed. Check gateway URL and network.';

  @override
  String get errUnknown => 'Request failed. Please try again.';

  @override
  String get accentNameNordAmber => 'Nord Gold';

  @override
  String get accentNameTeal => 'Frost Teal';

  @override
  String get accentNameBlue => 'Misty Sky';

  @override
  String get settingsPowerNoNode => 'Please select an available node first';

  @override
  String get settingsNodeUpdateNotGit =>
      'Current node is not a git deployment; remote self-update is unavailable';

  @override
  String settingsNodeUpdatePortableIdle(String version) {
    return 'Windows portable bundle v$version (click to check)';
  }

  @override
  String settingsNodeUpdatePortableUpToDate(String version) {
    return 'Portable v$version is up to date';
  }

  @override
  String settingsNodeUpdatePortableNoAsset(String version) {
    return 'New version v$version found, but Windows archive is missing';
  }

  @override
  String settingsNodeUpdatePortableAvailable(String version) {
    return 'New Windows version v$version available for one-click remote update';
  }

  @override
  String get settingsNodeUpdateDirty =>
      'Uncommitted changes detected; auto-update is locked to avoid overwriting local code';

  @override
  String get settingsNodeUpdateUpToDate => 'Already up to date';

  @override
  String settingsNodeUpdateBehindRunning(int behind, int running) {
    return '$behind new commit(s) available ($running session(s) currently running)';
  }

  @override
  String settingsNodeUpdateBehindReady(int behind) {
    return '$behind new commit(s) available for one-click update';
  }

  @override
  String get onboardingEntryLabel => 'Setup Guide';

  @override
  String get onboardingSettingsTitle => 'Setup Wizard';

  @override
  String get onboardingSettingsSubtitle =>
      'Review virtual mesh (Tailscale / ZeroTier), node pairing, and workflow tips';

  @override
  String get onboardingSettingsAction => 'Open Guide';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingPrev => 'Back';

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingDone => 'Get Started';

  @override
  String get onboardingCopiedToast => 'Command copied';

  @override
  String get onboardingCrumbSingle => 'Single PC';

  @override
  String get onboardingCrumbMulti => 'Multi-PC';

  @override
  String get onboardingCrumbWin => 'Windows';

  @override
  String get onboardingCrumbLinux => 'Linux';

  @override
  String get onboardingCrumbIde => 'Desktop IDE';

  @override
  String get onboardingCrumbCli => 'CLI';

  @override
  String get onboardingS1Title => 'Choose Deployment Mode';

  @override
  String get onboardingS1Sub =>
      'A Gateway service is required, but no extra server is needed for a single PC:';

  @override
  String get onboardingS1SingleTitle => 'Single PC';

  @override
  String get onboardingS1SingleBadge => '1 Host';

  @override
  String get onboardingS1SingleDesc =>
      'Run both Gateway and Node on one PC; connect via virtual mesh or LAN.';

  @override
  String get onboardingS1MultiTitle => 'Multi-PC';

  @override
  String get onboardingS1MultiBadge => 'Multi-Host';

  @override
  String get onboardingS1MultiDesc =>
      'Run Gateway on one always-on host; pair other PCs with a 6-digit code.';

  @override
  String get onboardingS2Title => 'Choose OS & Engine';

  @override
  String get onboardingS2Sub =>
      'Select the environment of the target computer:';

  @override
  String get onboardingS2OsLabel => 'Operating System';

  @override
  String get onboardingS2WinTitle => 'Windows';

  @override
  String get onboardingS2WinBadge => 'Tray App';

  @override
  String get onboardingS2WinDesc =>
      'Includes GUI Windows Tray Node App with one-click pairing.';

  @override
  String get onboardingS2LinuxTitle => 'Linux';

  @override
  String get onboardingS2LinuxBadge => 'CLI + systemd';

  @override
  String get onboardingS2LinuxDesc =>
      'No tray app; pair via CLI and run as a background service.';

  @override
  String get onboardingS2MacNote =>
      'Note: macOS host nodes are not supported yet.';

  @override
  String get onboardingS2EngLabel => 'Antigravity Engine';

  @override
  String get onboardingS2IdeTitle => 'Desktop IDE';

  @override
  String get onboardingS2IdeBadge => 'Best on Windows';

  @override
  String get onboardingS2IdeDesc =>
      'Controls running Antigravity IDE (--engine ide).';

  @override
  String get onboardingS2CliTitle => 'CLI';

  @override
  String get onboardingS2CliBadge => 'Best on Linux';

  @override
  String get onboardingS2CliDesc =>
      'Headless agy CLI process management (--engine cli).';

  @override
  String get onboardingS3Title => 'Setup Checklist';

  @override
  String get onboardingPlanNetTitle => '1. Network & Gateway URL';

  @override
  String get onboardingPlanNetDesc =>
      'Connect via Tailscale / ZeroTier / EasyTier (http://<Mesh-IP>:8768), or self-host a relay (Moon / DERP). If you have your own domain, configure a reverse proxy and enter it under \"Configure Gateway URL\" on the login screen. (Allow ports 8768/8765 in firewall if unreachable.)';

  @override
  String get onboardingPlanGwTitle => '2. Create Admin User & Start Gateway';

  @override
  String get onboardingPlanGwDesc =>
      'Create your first admin account, then start the Gateway on port 8768:';

  @override
  String get onboardingPlanWinSingleTitle => '3. Windows Tray App & Login';

  @override
  String onboardingPlanWinSingleDesc(String engine) {
    return 'Run Windows Tray Node App ($engine), enter your Gateway URL on the login screen, and pair locally. (Install agy CLI as well if you need remote account switching.)';
  }

  @override
  String get onboardingPlanLinuxSingleTitle =>
      '2. Create Admin & Start Gateway / Agent';

  @override
  String get onboardingPlanLinuxSingleDesc =>
      'Create your admin user first, then run Gateway & Agent (systemd recommended):';

  @override
  String get onboardingPlanLinuxSingleLoginTitle => '3. Sign In';

  @override
  String get onboardingPlanLinuxSingleLoginDesc =>
      'Enter your Gateway URL on the login screen to connect.';

  @override
  String get onboardingPlanCodeTitle => '2. Generate 6-Digit Code';

  @override
  String get onboardingPlanCodeDesc =>
      'Log in to your Gateway, then go to Settings → Nodes & Power.';

  @override
  String get onboardingPlanWinMultiTitle => '3. Pair Windows Tray App';

  @override
  String onboardingPlanWinMultiDesc(String engine) {
    return 'Launch Windows Tray Node App ($engine) and enter Gateway URL + 6-digit code. (Install agy CLI as well if you need remote account switching.)';
  }

  @override
  String get onboardingPlanLinuxPairTitle => '2. Pair via CLI';

  @override
  String get onboardingPlanLinuxPairDesc =>
      'Generate a 6-digit code in App Settings, then run on Linux:';

  @override
  String get onboardingPlanLinuxStartTitle => '3. Start Linux Agent';

  @override
  String get onboardingPlanLinuxStartDesc => 'Run as a background service:';

  @override
  String get onboardingS4Title => 'Core Workflow';

  @override
  String get onboardingS4Sub => 'Main features ready after sign-in:';

  @override
  String get onboardingS4ChatTitle => 'Chat & Approvals';

  @override
  String get onboardingS4ChatDesc =>
      'Use / commands, @ mentions, Tool Approval, and Revert / Regenerate.';

  @override
  String get onboardingS4WsTitle => 'Workspace Pane';

  @override
  String get onboardingS4WsDesc =>
      'Files, Diff Review, Remote Terminal, and non-blocking /btw side threads.';

  @override
  String get onboardingS4PortalTitle => 'Transfer Capsule (Desktop)';

  @override
  String get onboardingS4PortalDesc =>
      'Drag-and-drop files or text across nodes from the edge capsule.';

  @override
  String get onboardingS2Prereq =>
      'Prerequisite: Antigravity must be installed & signed in on the target PC (keep IDE open, or sign in via CLI).';

  @override
  String get onboardingWinCliBtn =>
      'Launch session to check / install agy CLI (optional)';

  @override
  String get onboardingWinCliPrompt =>
      'Please check whether Antigravity CLI (agy / agy.exe) is installed and available on PATH on this Windows machine. If not installed, guide or install it automatically and verify agy --version; if already installed, report the version and sign-in status.';

  @override
  String get hubNoNodesTitle => 'No host nodes connected yet';

  @override
  String get hubNoNodesDesc =>
      'Start a node agent on your PC and pair it with a 6-digit code to get started.';

  @override
  String get hubNoNodesPairBtn => 'Pair Node in Settings';

  @override
  String get onboardingAccountTitle => 'Set Gateway Admin Account';

  @override
  String get onboardingAccountSub =>
      'Used only to fill in the next step\'s CLI command locally (never uploaded or saved). Skip ahead if you already have an account.';

  @override
  String get onboardingAccountUserLabel => 'Admin username';

  @override
  String get onboardingAccountPassLabel => 'Admin password';

  @override
  String get onboardingAccountPassHint => 'Enter password or generate';

  @override
  String get onboardingAccountGenPass => 'Generate';

  @override
  String get onboardingBootstrapLockedTitle =>
      'Initial administrator already created';

  @override
  String get onboardingBootstrapLockedDesc =>
      'This gateway has already been initialized. Creating admin accounts through onboarding is disabled. Sign in as an admin and use Settings → Nodes & Power → User Management to add accounts.';

  @override
  String get onboardingBootstrapSubmitBtn => 'Create Admin & Sign In';

  @override
  String get loginBootstrapBannerBtn =>
      'First-time setup? Create initial admin account';

  @override
  String get settingsRenameNodeTitle => 'Rename Node';

  @override
  String get settingsRenameNodeLabel => 'Node name';

  @override
  String get settingsRenameNodeEmptyErr => 'Node name cannot be empty';

  @override
  String settingsRenameNodeErr(String error) {
    return 'Failed to rename node: $error';
  }

  @override
  String get settingsRenameNodeDone => 'Node name updated';

  @override
  String get settingsEditProfileBtn => 'Edit Account';

  @override
  String get settingsEditProfileTitle => 'Edit Account Profile';

  @override
  String get settingsEditProfileEmptyErr => 'Username cannot be empty';

  @override
  String settingsEditProfileErr(String error) {
    return 'Failed to update account: $error';
  }

  @override
  String get settingsEditProfileDone => 'Account profile updated';

  @override
  String get settingsChangePassBtn => 'Change Password';

  @override
  String get settingsChangePassTitle => 'Change Password';

  @override
  String get settingsCurrentPassLabel => 'Current password';

  @override
  String get settingsNewPassLabel => 'New password (min 8 chars)';

  @override
  String get settingsConfirmPassLabel => 'Confirm new password';

  @override
  String get settingsPassMinLenErr => 'Password must be at least 8 characters';

  @override
  String get settingsPassMismatchErr => 'New passwords do not match';

  @override
  String settingsChangePassErr(String error) {
    return 'Failed to change password: $error';
  }

  @override
  String get settingsChangePassDone =>
      'Password updated; other sessions were signed out';

  @override
  String get settingsResetPassBtn => 'Reset Password';

  @override
  String settingsResetPassTitle(String username) {
    return 'Reset password for $username';
  }

  @override
  String settingsResetPassErr(String error) {
    return 'Failed to reset password: $error';
  }

  @override
  String settingsResetPassDone(String username) {
    return 'Password reset for $username';
  }

  @override
  String get settingsGatewayUpdateTitle => 'Gateway Self-Update';

  @override
  String get settingsGatewayApplyBtn => 'Update Gateway';

  @override
  String get settingsGatewayIdleHint =>
      'Tap Check Updates to inspect the latest gateway Release bundle';

  @override
  String get settingsGatewayForceTitle => 'Force update gateway?';

  @override
  String get settingsGatewayForceDesc =>
      'There are active running sessions. Restarting the gateway will briefly disconnect clients (~2s).';

  @override
  String settingsGatewayUpdateErr(String error) {
    return 'Gateway update failed: $error';
  }

  @override
  String get settingsGatewayAutoTitle => 'Auto-update when idle';

  @override
  String get settingsGatewayAutoDesc =>
      'Automatically download, verify SHA256, and restart when a new version is available and all nodes stay idle for 5 min.';

  @override
  String get settingsGatewayAutoOnToast => 'Gateway idle auto-update enabled';

  @override
  String get settingsGatewayAutoOffToast => 'Gateway idle auto-update disabled';

  @override
  String get sidebarBatchSelect => 'Select multiple';

  @override
  String sidebarSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get sidebarSelectAll => 'Select all';

  @override
  String get sidebarDeselectAll => 'Deselect all';

  @override
  String get sidebarSelectGroup => 'Select group';

  @override
  String get sidebarDeselectGroup => 'Clear group';

  @override
  String get sidebarDone => 'Done';

  @override
  String sidebarBatchArchiveBtn(int count) {
    return 'Archive ($count)';
  }

  @override
  String sidebarBatchDeleteBtn(int count) {
    return 'Delete ($count)';
  }

  @override
  String sidebarBatchDeleteTitle(int count) {
    return 'Permanently delete $count sessions?';
  }

  @override
  String get sidebarBatchDeleteDesc =>
      'This permanently removes selected session records and attachments from disk and cannot be undone.';

  @override
  String sidebarBatchDeleteMore(int count) {
    return '... and $count more';
  }

  @override
  String get hubArchiveFailedFallback => 'Failed to archive';

  @override
  String hubBatchArchivedToast(int count) {
    return 'Archived $count sessions';
  }

  @override
  String hubBatchRestoredToast(int count) {
    return 'Restored $count sessions';
  }

  @override
  String hubBatchDeletedToast(int count) {
    return 'Permanently deleted $count sessions';
  }

  @override
  String get settingsInAppNotifySection => 'In-App Notifications';

  @override
  String get settingsInAppTaskBannerTitle =>
      'Background Task Completion Banner';

  @override
  String get settingsInAppTaskBannerDesc =>
      'Show a top banner with quick-jump when a non-focused task finishes';

  @override
  String get settingsPreviewBtn => 'Preview';

  @override
  String get bannerTaskCompleted => 'Task Completed';

  @override
  String get bannerViewBtn => 'View';

  @override
  String get bannerPreviewSampleTitle =>
      'Sample: Background analysis & tests finished';

  @override
  String get hubSplitToHorizontalTip => 'Switch to left/right split';

  @override
  String get hubSplitToVerticalTip => 'Switch to top/bottom split';

  @override
  String get hubSwapVerticalSplitTip => 'Swap top/bottom panes';

  @override
  String get chatMsgForkShort => 'Fork';

  @override
  String get chatMsgForkedToast => 'Forked into new session';

  @override
  String get chatMsgForkedSessionTitle => 'Forked Session';

  @override
  String get chatPlanReviewTitle => 'Plan Review';

  @override
  String get chatPlanProceed => 'Proceed';

  @override
  String get chatPlanProceeded => 'Proceeded';
}
