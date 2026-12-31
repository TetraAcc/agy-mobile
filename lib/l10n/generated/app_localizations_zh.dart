// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'AGY Remote';

  @override
  String zoomBadge(int percent) {
    return '字号 $percent%';
  }

  @override
  String get langFollowSystem => '跟随系统';

  @override
  String get langZh => '简体中文';

  @override
  String get langJa => '日本語';

  @override
  String get langEn => 'English';

  @override
  String get loginSubtitle => '远程协同工作台';

  @override
  String get loginUsernameLabel => '账号';

  @override
  String get loginUsernameHint => '输入用户名';

  @override
  String get loginPasswordLabel => '密码';

  @override
  String get loginPasswordHint => '输入密码';

  @override
  String get loginServerLabel => '网关地址';

  @override
  String get loginServerHint => 'https://your-gateway.example.com';

  @override
  String get loginServerShow => '配置网关地址';

  @override
  String get loginServerHide => '收起网关地址';

  @override
  String get loginButton => '立即登录';

  @override
  String get loginLoggingIn => '正在登录...';

  @override
  String get loginSwitchLanguage => '切换语言';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsCatGeneral => '通用';

  @override
  String get settingsCatDesktop => '桌面与传送门';

  @override
  String get settingsCatNode => '节点与电源';

  @override
  String get settingsCatNetwork => '连接与通知';

  @override
  String get settingsCatAssistant => '个人助理';

  @override
  String get settingsCatAccount => '账号与关于';

  @override
  String get settingsLanguageTitle => '界面语言';

  @override
  String get settingsThemeTitle => '主题外观';

  @override
  String get settingsThemeSystem => '跟随系统';

  @override
  String get settingsThemeLight => '日间';

  @override
  String get settingsThemeDark => '夜间';

  @override
  String get settingsAccentTitle => '主题色';

  @override
  String get settingsFontModeTitle => '字体模式';

  @override
  String get settingsFontModeUnified => '全局统一';

  @override
  String get settingsFontModeMix => '组合混排';

  @override
  String get settingsFontGlobalLabel => '全局字体（中 / 日 / 英 / 数字）';

  @override
  String get settingsFontPrimaryLabel => '主语言字体（中文 / 日文）';

  @override
  String get settingsFontLatinLabel => '次语言字体（英文 / 数字）';

  @override
  String get settingsFontScaleLabel => '界面字号';

  @override
  String get settingsRestoreDefault => '恢复默认';

  @override
  String get sidebarNewSession => '新建会话';

  @override
  String get sidebarReadOnlyNoCreate => '只读权限 (不可新建)';

  @override
  String get sidebarAssistant => '个人助理';

  @override
  String get sidebarAutomations => '自动化';

  @override
  String get sidebarNodeCapabilities => '节点能力';

  @override
  String get sidebarGroupByProject => '按项目';

  @override
  String get sidebarGroupByActivity => '按活跃';

  @override
  String get sidebarPinned => '已置顶';

  @override
  String get sidebarRunning => '运行中';

  @override
  String get sidebarToday => '今日活跃';

  @override
  String get sidebarLast7Days => '近 7 天';

  @override
  String get sidebarOlder => '更早';

  @override
  String get sidebarArchived => '已归档';

  @override
  String get sidebarCollapse => '收起侧边栏';

  @override
  String get sidebarExpand => '展开侧边栏';

  @override
  String get sidebarSearchHint => '搜索会话...';

  @override
  String get sidebarIncludeArchived => '含已归档';

  @override
  String get sidebarNewSessionInProject => '在此项目内新建会话';

  @override
  String get sidebarSettings => '设置';

  @override
  String get workspaceSplitView => '分屏';

  @override
  String get workspacePanel => '工作区';

  @override
  String get workspaceTabFiles => '文件';

  @override
  String get workspaceTabReview => '评审';

  @override
  String get workspaceTabTerminal => '终端';

  @override
  String get workspaceTabBtw => '顺便问';

  @override
  String get workspaceToggleExpand => '展开右侧工作区';

  @override
  String get workspaceToggleCollapse => '收起右侧工作区';

  @override
  String get btwTitle => '顺便问 (/btw)';

  @override
  String get btwEmptyTitle => '顺便问一句 (/btw)';

  @override
  String get btwEmptyDesc =>
      '主对话正在跑任务或不想打断当前上下文时，可在此或主输入框输入 /btw 问题，快速获得基于当前背景的简明回答。';

  @override
  String get btwHint => '顺便问一句...';

  @override
  String get btwReadOnlyHint => '只读权限，无法提问';

  @override
  String get btwNonNativeBanner => '旁路提问独立执行，不打断主对话且不写入主历史';

  @override
  String get btwClear => '清空';

  @override
  String get btwThinkingLabel => '思考过程';

  @override
  String get btwThinkingStreaming => '正在思考旁路回答...';

  @override
  String get btwGenerating => '正在生成...';

  @override
  String get btwCopyToMain => '填入主输入框';

  @override
  String get btwCopy => '复制';

  @override
  String get btwCopiedToast => '已复制旁路回答';

  @override
  String get btwStopTooltip => '停止生成';

  @override
  String get btwBranchMenuTooltip => '切换旁路分支对话';

  @override
  String get btwNoBranches => '暂无历史分支，发送问题即新建';

  @override
  String get btwBranchNativeHint => '原生分支 · 继承完整上下文';

  @override
  String btwBranchNewCount(int count) {
    return '新旁路分支 ($count 条历史)';
  }

  @override
  String get btwNewBranchTooltip => '新建旁路分支';

  @override
  String get btwDeleteBranchTooltip => '删除当前分支';

  @override
  String get commonCancel => '取消';

  @override
  String get commonConfirm => '确定';

  @override
  String get commonSave => '保存';

  @override
  String get commonDelete => '删除';

  @override
  String get commonClose => '关闭';

  @override
  String get commonRetry => '重试';

  @override
  String get commonCopy => '复制';

  @override
  String get commonRefresh => '刷新';

  @override
  String get desktopCloseTitle => '关闭主窗口时';

  @override
  String get desktopCloseBody => '托盘守护将继续在后台保持本机节点在线。你可以选择：';

  @override
  String get desktopCloseRemember => '记住我的选择（可在 设置 → 桌面与传送门 中修改）';

  @override
  String get desktopCloseTrayOnly => '销毁前端仅留托盘';

  @override
  String get desktopCloseCapsule => '收起为传送门小胶囊';

  @override
  String get settingsAccentLabel => '护眼强调色';

  @override
  String get settingsFontSingleLabel => '界面字体';

  @override
  String get settingsFontDecreaseTooltip => '减小字号';

  @override
  String get settingsFontIncreaseTooltip => '增大字号';

  @override
  String settingsFontLoadNetworkError(String name) {
    return '当前无网络或无法连接网关，无法下载字体 ($name)，已暂用系统相近字体';
  }

  @override
  String settingsFontLoadServerUnavailable(String name) {
    return '服务端暂未提供该字体文件 ($name)，已切换为系统相近字体';
  }

  @override
  String settingsFontLoadFailed(String name) {
    return '字体加载失败，已切换为系统相近字体 ($name)';
  }

  @override
  String get fontNameSystem => '系统黑体';

  @override
  String get fontNameWenkai => '仓耳今楷';

  @override
  String get fontNamePixel => '缝合像素';

  @override
  String get fontNameSerif => '人文宋体';

  @override
  String get fontNameBizUdpGothic => 'BIZ UDP 黑体';

  @override
  String get fontNameShipporiMincho => '日文明朝体';

  @override
  String get fontNameInter => 'Inter 现代';

  @override
  String get fontNameMono => 'JetBrains Mono';

  @override
  String get fontNameLatinSystem => '跟随系统';

  @override
  String get accentNameEmerald => '抹茶柔绿';

  @override
  String get accentNameAmber => '蜜桃暖杏';

  @override
  String get accentNameViolet => '藕荷柔紫';

  @override
  String get accentNameSky => '冰川浅蓝';

  @override
  String get accentNameRose => '樱花绯红';

  @override
  String get sidebarSecondaryPaneBadge => '右';

  @override
  String sidebarHistorySearchFailed(String error) {
    return '历史检索失败：$error';
  }

  @override
  String get sidebarHistorySearching => '正在检索历史正文...';

  @override
  String sidebarHistorySearchedCount(int count) {
    return '已搜 $count 个会话';
  }

  @override
  String get sidebarHistorySearchedPartial => '（部分）';

  @override
  String get sidebarSearchScopeHint => '本地 + 历史正文搜索';

  @override
  String sidebarSearchEmpty(String query) {
    return '未找到包含「$query」的会话或历史消息';
  }

  @override
  String sidebarSearchTitleHits(int count) {
    return '会话标题 / 工程 ($count)';
  }

  @override
  String sidebarSearchBodyHits(int count) {
    return '历史对话正文命中 ($count)';
  }

  @override
  String get sidebarSearchTagSession => '会话';

  @override
  String get sidebarSearchTagUser => '你';

  @override
  String get sidebarSearchTagAi => 'AI';

  @override
  String get sidebarUntitledSession => '未命名会话';

  @override
  String sidebarRunningSessionsTooltip(int count) {
    return '当前有 $count 个运行中会话';
  }

  @override
  String sidebarProjectRunningTooltip(int count) {
    return '项目内有 $count 个运行中会话';
  }

  @override
  String get sidebarProjectsTitle => '项目列表';

  @override
  String get sidebarCopyProjectName => '复制项目名称';

  @override
  String get sidebarCopiedProjectName => '已复制项目名称';

  @override
  String get sidebarSessionsTitle => '会话列表';

  @override
  String get sidebarNoSessions => '暂无会话';

  @override
  String get sidebarCollapseSearch => '收起会话搜索';

  @override
  String get sidebarGlobalSearch => '全局搜索会话与工程';

  @override
  String get sidebarOpenWorkspaceTooltip => '打开或新建项目工作区';

  @override
  String get sidebarSearchAllHint => '搜索会话标题、工程或历史对话...';

  @override
  String get sidebarAccountFallback => '账号';

  @override
  String get sidebarSwitchToLight => '切换为日间模式';

  @override
  String get sidebarSwitchToDark => '切换为夜间模式';

  @override
  String get sidebarSettingsWithUpdate => '设置（有新版本可用）';

  @override
  String get sidebarRefreshNodesQuota => '刷新节点与配额';

  @override
  String get sidebarSwitchAccount => '切换账号';

  @override
  String get sidebarRestartIde => '重启 IDE';

  @override
  String get sidebarNodeMenuTooltip => '切换节点、账号与 IDE 选项';

  @override
  String get sidebarNoNodesAvailable => '暂无可用节点';

  @override
  String get sidebarCollapseTokenDetails => '收起 Token 用量详情';

  @override
  String get sidebarCollapseQuotaDetails => '收起多模型详细配额';

  @override
  String get sidebarExpandTokenDetails => '点击展开 Token 用量详情';

  @override
  String get sidebarExpandQuotaDetails => '点击展开多模型详细配额';

  @override
  String sidebarTodayTokenOnly(String today) {
    return '今日 $today';
  }

  @override
  String sidebarTodayAndTotalToken(String today, String total) {
    return '今日 $today · 累计 $total';
  }

  @override
  String get sidebarFetchingQuota => '正在拉取配额...';

  @override
  String get sidebarSyncQuotaHint => '点击同步官方实时配额';

  @override
  String get sidebarTodayTokenTitle => '今日 Token 用量';

  @override
  String get sidebarTotalTokenTitle => '累计总用量';

  @override
  String get sidebarTokenInput => '输入';

  @override
  String get sidebarTokenCache => '缓存';

  @override
  String get sidebarTokenOutput => '输出';

  @override
  String sidebarTokenThinking(String count) {
    return '含思考输出 $count';
  }

  @override
  String sidebarTokenTurns(int count) {
    return '$count 轮对话';
  }

  @override
  String get sidebarQuotaGeminiSeries => 'Gemini 系列';

  @override
  String get sidebarQuotaLabel => '额度';

  @override
  String get sidebarQuotaWeeklyLabel => '周额度';

  @override
  String get sidebarQuota5hLabel => '5小时滑动';

  @override
  String get sidebarQuotaRefreshed => '已刷新';

  @override
  String sidebarQuotaResetDays(int days, int hours) {
    return '$days天$hours时重置';
  }

  @override
  String sidebarQuotaResetHours(int hours, int minutes) {
    return '$hours时$minutes分重置';
  }

  @override
  String sidebarQuotaResetMinutes(int minutes) {
    return '$minutes分重置';
  }

  @override
  String get sidebarPinnedWidgetTooltip => '已关注到桌面小组件';

  @override
  String get sidebarJustNowRunning => '刚刚 · 运行中';

  @override
  String get sidebarPin => '置顶';

  @override
  String get sidebarUnpin => '取消置顶';

  @override
  String get sidebarArchive => '归档';

  @override
  String get sidebarOpenSplit => '在右侧分屏打开';

  @override
  String get sidebarRename => '重命名';

  @override
  String get sidebarPinWidget => '固定到桌面小组件';

  @override
  String get sidebarUnpinWidget => '取消桌面关注';

  @override
  String get sidebarCopyTitle => '复制标题';

  @override
  String get sidebarCopySessionId => '复制会话 ID';

  @override
  String get sidebarSessionActionsTooltip => '会话操作';

  @override
  String get sidebarCopiedTitle => '已复制会话标题';

  @override
  String get sidebarCopiedSessionId => '已复制会话 ID';

  @override
  String get sidebarArchiveConfirmTitle => '归档会话？';

  @override
  String sidebarArchiveConfirmBody(String title) {
    return '确定要归档「$title」吗？\n归档后将从会话列表隐藏，可随时在「已归档」中召回。';
  }

  @override
  String get sidebarArchiveConfirmBtn => '确认归档';

  @override
  String get sidebarDeleteConfirmTitle => '永久删除会话？';

  @override
  String sidebarDeleteConfirmBody(String title) {
    return '确定要彻底删除「$title」吗？\n该操作会永久移除此会话的对话记录与产物且不可恢复。若只想暂时隐藏，请改用「归档」。';
  }

  @override
  String get sidebarDeleteConfirmBtn => '永久删除';

  @override
  String get sidebarRenameEmptyError => '会话标题不能为空';

  @override
  String get sidebarRenameTitle => '重命名会话';

  @override
  String get sidebarRenameHint => '输入新的会话标题';

  @override
  String get sidebarSaving => '保存中...';

  @override
  String archivedRestoredToast(String title) {
    return '已召回「$title」';
  }

  @override
  String get archivedTitle => '已归档会话';

  @override
  String get archivedRefreshTooltip => '刷新已归档列表';

  @override
  String get archivedSearchHint => '搜索已归档会话标题或项目...';

  @override
  String get archivedEmpty => '暂无已归档会话';

  @override
  String get archivedNoMatch => '未找到匹配的已归档会话';

  @override
  String get archivedRestoreBusy => '处理中';

  @override
  String get archivedRestoreBtn => '召回';

  @override
  String get chatAttachmentFailed => '上传失败';

  @override
  String get chatAttachmentUploading => '正在上传...';

  @override
  String chatAttachmentReadySize(String sizeKb) {
    return '$sizeKb KB · 就绪';
  }

  @override
  String get chatAttachmentReady => '已就绪';

  @override
  String get chatMentionAll => '全部';

  @override
  String get chatMentionFiles => '文件';

  @override
  String get chatMentionSessions => '会话';

  @override
  String get chatMentionHint => '输入文件名或会话标题关键字进行提及';

  @override
  String chatMentionNoMatch(String query) {
    return '未匹配到「$query」';
  }

  @override
  String get chatInputConnectNodeHint => '请先连接到节点...';

  @override
  String get chatInputReadOnlyHint => '当前节点为只读权限';

  @override
  String get chatInputRunningQueueHint => '执行中，输入后将排队入列...';

  @override
  String get chatInputRunningSteerHint => '执行中，输入后将立即发送...';

  @override
  String get chatInputCtrlEnterHint => '向 Agent 发送指令... (Ctrl+Enter 发送)';

  @override
  String get chatInputEnterHint => '输入指令，回车发送，Shift + Enter 换行';

  @override
  String get chatInputDefaultHint => '向 Agent 发送指令...';

  @override
  String chatModelPendingSwitch(String model) {
    return '下一条消息将切换为 $model';
  }

  @override
  String chatModelCurrentTooltip(String model) {
    return '当前模型：$model（点击切换）';
  }

  @override
  String get chatModelSelectTooltip => '选择或切换会话模型';

  @override
  String chatModelSwitchChip(String model) {
    return '切换→ $model';
  }

  @override
  String get chatModelSwitchLabel => '切换模型';

  @override
  String get chatSendCtrlEnterTooltip => '发送 (Ctrl+Enter)';

  @override
  String get chatSendTooltip => '发送';

  @override
  String get chatQueueTooltip => '排队入列';

  @override
  String get chatSteerTooltip => '立即发送';

  @override
  String get chatStopTaskTooltip => '停止当前任务';

  @override
  String chatCodeLinesSuffix(int count) {
    return ' · $count 行';
  }

  @override
  String get chatCodeCopied => '已复制';

  @override
  String get chatCodeCollapse => '收起长代码';

  @override
  String chatCodeExpandAll(int count) {
    return '展开全部（共 $count 行）';
  }

  @override
  String get chatMenuTitle => '工具与上下文';

  @override
  String get chatMenuQuickCommands => '快捷指令';

  @override
  String get chatMenuLocalFile => '添加本地文件';

  @override
  String get chatMenuUploadImage => '上传图片';

  @override
  String get chatMenuTakePhoto => '拍照上传';

  @override
  String get chatMenuWorkspaceFiles => '工作区文件';

  @override
  String get chatMenuDiffReview => '变更评审 (Diff)';

  @override
  String get chatMenuArtifacts => '会话文档 (Artifacts)';

  @override
  String get chatCtxStatusHigh => '即将自动压缩';

  @override
  String get chatCtxStatusMid => '建议关注';

  @override
  String get chatCtxStatusOk => '空间充裕';

  @override
  String get chatCtxCatMessages => '对话消息';

  @override
  String get chatCtxCatSkills => '技能定义';

  @override
  String get chatCtxCatTools => '工具定义';

  @override
  String get chatCtxCatSubagents => '子代理';

  @override
  String get chatCtxCatSystem => '系统提示词';

  @override
  String get chatCtxCatUserRules => '用户规则';

  @override
  String get chatCtxCatPlugins => '插件';

  @override
  String get chatCtxCatMcp => 'MCP 工具';

  @override
  String chatCtxSummary(String pct, String used, String max) {
    return '上下文 $pct · $used / $max';
  }

  @override
  String get chatCtxTitle => '上下文容量';

  @override
  String chatCtxLastTurn(String input, String cache, String output) {
    return '上轮: 输$input · 缓$cache · 出$output';
  }

  @override
  String get chatCtxCompactBtn => '执行 /compact';

  @override
  String get chatLightboxOpenNewTab => '在新标签页打开原图';

  @override
  String get chatLightboxCloseHint => '关闭（或向下拖动图片）';

  @override
  String get chatThinkingDefault => '正在思考并执行...';

  @override
  String chatImageNotLoaded(String filename) {
    return '未直接加载: $filename';
  }

  @override
  String get chatDownloadView => '下载查看';

  @override
  String get chatMsgCopiedRaw => '已复制原文到剪贴板';

  @override
  String get chatMsgCopyUserRaw => '复制消息原文';

  @override
  String get chatMsgCopyAiRaw => '复制 Markdown 原文';

  @override
  String get chatMsgReviewChanges => '审查本轮代码变更';

  @override
  String get chatMsgRewindToHere => '回退到此步';

  @override
  String get chatMsgRegenerate => '重做此轮回复';

  @override
  String chatMsgCopyModel(String model) {
    return '复制模型名 ($model)';
  }

  @override
  String chatMsgCopiedModel(String model) {
    return '已复制模型名: $model';
  }

  @override
  String get chatMsgSourceUser => '用户消息';

  @override
  String get chatMsgSourceAi => 'AI 回复';

  @override
  String get chatMsgRewindShort => '回退';

  @override
  String get chatMsgTurnEditedBadge => '本轮修改';

  @override
  String chatMsgDuration(String duration) {
    return '耗时 $duration';
  }

  @override
  String chatMsgModelTooltip(String model) {
    return '使用模型: $model';
  }

  @override
  String get chatMsgRegenerateShort => '重做';

  @override
  String get chatMsgCopyMarkdownShort => '复制 Markdown';

  @override
  String chatMsgImageUploaded(String filename) {
    return '图片已上传: $filename';
  }

  @override
  String get chatMsgErrQuotaExhausted => '模型额度已用尽';

  @override
  String get chatMsgErrServiceUnavailable => '模型服务暂不可用';

  @override
  String get chatMsgErrTimeout => '请求超时';

  @override
  String get chatMsgErrFailed => '执行出错';

  @override
  String get chatMsgCopyError => '复制错误';

  @override
  String chatMsgThinkingSearchHit(String preview) {
    return '思考过程（命中搜索）· $preview';
  }

  @override
  String chatMsgThinkingPreview(String preview) {
    return '思考过程 · $preview';
  }

  @override
  String get chatMsgPreview => '预览';

  @override
  String get chatMsgDownloadFileTooltip => '下载文件';

  @override
  String get chatMsgDownload => '下载';

  @override
  String get chatMsgConfirmOptionsTitle => '请确认选项';

  @override
  String get chatMsgSentBadge => '已发送';

  @override
  String get chatMsgOptionsExtraHint => '可选补充说明或自定义方案...';

  @override
  String get chatMsgSubmitting => '提交中';

  @override
  String get chatMsgSubmitOptions => '提交选择';

  @override
  String get chatMsgExecutionProcess => '执行过程';

  @override
  String chatMsgStepsCount(int count) {
    return '$count 步';
  }

  @override
  String chatMsgToolsCount(int count) {
    return '$count 个工具';
  }

  @override
  String get chatModelPickerTitle => '切换当前会话模型';

  @override
  String get chatModelVariantDefault => '默认';

  @override
  String get chatModelFollowDefault => '跟随默认模型';

  @override
  String chatModelPickerSubtitle(String model) {
    return '当前：$model · 点击系列选思考强度';
  }

  @override
  String get chatModelCustomBtn => '自定义';

  @override
  String get chatModelSearchHint => '搜索模型（如 neon / claude / orchestrator）...';

  @override
  String chatModelRevertToast(String model) {
    return '取消待切换，恢复沿用 $model';
  }

  @override
  String get chatModelEmptyLoading => '正在加载当前节点可用模型，请稍后重试或点击右上角「自定义」输入模型 ID';

  @override
  String get chatModelEmptyNoMatch => '未找到匹配的模型，可点击右上角「自定义」直接输入模型 ID';

  @override
  String get chatModelBadgeCurrent => '当前';

  @override
  String chatModelBadgeCurrentVariant(String variant) {
    return '当前·$variant';
  }

  @override
  String get chatModelBadgePending => '待切换';

  @override
  String chatModelBadgePendingVariant(String variant) {
    return '切→$variant';
  }

  @override
  String get chatModelModeAuto => '自动';

  @override
  String get chatModelModeAcceptEdits => '接受编辑';

  @override
  String get chatModelModePlan => '规划模式';

  @override
  String get chatModelEffortLow => '低';

  @override
  String get chatModelEffortMedium => '中';

  @override
  String get chatModelEffortHigh => '高';

  @override
  String get chatModelEffortMax => '最高';

  @override
  String get chatModelExecModeTitle => '执行模式';

  @override
  String get chatModelExecModeHint => '对下条消息生效';

  @override
  String get chatModelEffortTitle => '思考强度（含 Orchestrator）';

  @override
  String chatModelEffortCurrent(String effort) {
    return '当前：$effort';
  }

  @override
  String get chatModelCustomDialogTitle => '输入自定义模型 ID';

  @override
  String get chatModelCustomDialogHint =>
      '如 gemini-4-neon-high 或 claude-sonnet-5-5-medium';

  @override
  String get chatModelCustomApply => '应用';

  @override
  String chatOutboxWaiting(int count) {
    return '等待重连 ($count)';
  }

  @override
  String get chatOutboxSending => '发送中';

  @override
  String get chatOutboxRetryTooltip => '立即重试';

  @override
  String get chatOutboxEditTooltip => '编辑内容';

  @override
  String get chatOutboxRemoveTooltip => '撤回删除';

  @override
  String get chatOutboxClear => '清空暂存';

  @override
  String get chatOutboxEditTitle => '编辑离线暂存指令';

  @override
  String get chatJumpAttachmentPlaceholder => '[图片 / 附件]';

  @override
  String get chatJumpCodeBlockPlaceholder => ' [代码块] ';

  @override
  String get chatJumpWaiting => '等待或执行中…';

  @override
  String get chatJumpLoadingOlder => '正在加载更早历史消息…';

  @override
  String get chatJumpLoadOlder => '加载更早历史消息';

  @override
  String get chatJumpLoadOlderDesc => '当前仅显示最近加载的对话轮次，点击或松手向上拉取更早记录。';

  @override
  String chatJumpLoadedCount(int count) {
    return '共已加载 $count 轮';
  }

  @override
  String get chatJumpTop => '顶部';

  @override
  String get chatJumpSwipeCancelled => '左滑已取消跳转';

  @override
  String get chatQuickCmdTitle => '快捷指令';

  @override
  String get chatQuickCmdAdd => '新增';

  @override
  String get chatQuickCmdGuide => '点按指令条目可填入输入框微调；点击右侧闪电发送按钮可直接送出。';

  @override
  String get chatQuickCmdEmpty => '暂无快捷指令，点击右上角「新增」创建。';

  @override
  String get chatQuickCmdSendNow => '直接发送';

  @override
  String get chatQuickCmdEdit => '编辑';

  @override
  String get chatQuickCmdCreateTitle => '新增快捷指令';

  @override
  String get chatQuickCmdEditTitle => '编辑快捷指令';

  @override
  String get chatQuickCmdShortLabel => '简称';

  @override
  String get chatQuickCmdShortHint => '例如：跑全量测试';

  @override
  String get chatQuickCmdPromptLabel => '完整指令内容';

  @override
  String get chatQuickCmdPromptHint => '输入要填入或发送给 Agent 的常用指令';

  @override
  String chatQuoteHeader(int count) {
    return '已引用 / 标注 ($count)';
  }

  @override
  String get chatQuoteClearAll => '清空全部';

  @override
  String chatQuoteNotePrefix(String note) {
    return '批注：$note';
  }

  @override
  String get chatQuoteRemoveTooltip => '移除引用';

  @override
  String get chatQuoteAddedNoteToast => '已添加标注到输入框';

  @override
  String get chatQuoteAddedToast => '已引用到输入框';

  @override
  String get chatQuoteAction => '引用';

  @override
  String get chatQuoteAnnotateAction => '标注';

  @override
  String get chatQuoteCopiedToast => '已复制选中内容';

  @override
  String get chatQuoteDialogTitle => '添加标注';

  @override
  String chatQuoteDialogTitleWithSource(String source) {
    return '添加标注 · $source';
  }

  @override
  String get chatQuoteDialogHint => '写下针对这段内容的修改意见或追问（留空则按纯引用加入）...';

  @override
  String get chatQuoteDialogConfirm => '加入引用栏';

  @override
  String get chatRewindDeleteNew => '删除新建';

  @override
  String get chatRewindRestoreDel => '恢复删除';

  @override
  String get chatRewindRevertMod => '还原修改';

  @override
  String get chatRewindTitle => '回退到此处（/rewind）';

  @override
  String chatRewindSubtitleCount(int count) {
    return '将撤回此步骤之后的 $count 条消息';
  }

  @override
  String chatRewindSubtitleStep(int step) {
    return '将回退到步骤 #$step';
  }

  @override
  String get chatRewindCheckingFiles => '正在检查受影响的代码文件...';

  @override
  String chatRewindAffectedFiles(int count) {
    return '涉及的代码修改（$count 个文件）';
  }

  @override
  String get chatRewindNoFiles => '此步骤之后没有需要撤回的工作区代码修改。';

  @override
  String get chatRewindConvOnlyTitle => '仅回退对话（保留当前代码）';

  @override
  String get chatRewindConvOnlySub => '安全默认：只截断对话历史，不动工作区文件';

  @override
  String get chatRewindWithCodeTitle => '回退对话并撤回代码修改';

  @override
  String chatRewindWithCodeSub(int count) {
    return '同步将上述 $count 个文件还原到此步骤前的状态';
  }

  @override
  String get chatRewindConfirmConv => '确认回退对话';

  @override
  String get chatRewindConfirmBoth => '回退并撤回代码';

  @override
  String chatQueueHeader(int count) {
    return '待发队列 ($count)';
  }

  @override
  String chatQueuePausedErr(String error) {
    return '已暂停：$error';
  }

  @override
  String get chatQueuePausedAuto => '已暂停自动发送';

  @override
  String get chatQueueAutoSend => '当前回合结束后自动发送';

  @override
  String get chatQueueResume => '继续';

  @override
  String get chatQueuePause => '暂停';

  @override
  String get chatQueueClear => '清空';

  @override
  String get chatQueueEditTitle => '编辑队列消息';

  @override
  String chatStepsProgress(int done, int total) {
    return '任务进度 $done/$total';
  }

  @override
  String get chatSlashTitle => '斜杠指令';

  @override
  String get chatSlashWorkflows => '工作流';

  @override
  String get chatSlashGrillTitle => '访谈对齐需求';

  @override
  String get chatSlashGrillDesc => '先不写代码，用多轮简短提问把边界与方案全部对齐';

  @override
  String get chatSlashLearnTitle => '沉淀规则/技能';

  @override
  String get chatSlashLearnDesc => '复盘本轮纠偏与经验，先出修改提案待确认后再落盘';

  @override
  String get chatSlashPlanTitle => '先规划再改码';

  @override
  String get chatSlashPlanDesc => '先读源码与现状，输出分步方案和验收标准';

  @override
  String get chatSlashGoalTitle => '自主闭环推进';

  @override
  String get chatSlashGoalDesc => '持续执行、自测修复，直到全部验收条件通过';

  @override
  String get chatSlashReviewTitle => '代码自查评审';

  @override
  String get chatSlashReviewDesc => '审查当前改动，按严重程度列出逻辑与边界风险';

  @override
  String get chatApprovalAllowOnce => '仅允许此次';

  @override
  String get chatApprovalAllowSession => '本会话允许';

  @override
  String get chatApprovalAllowWorkspace => '工作区始终允许';

  @override
  String get chatApprovalAllowProject => '本项目允许';

  @override
  String get chatApprovalAllowGlobal => '全局始终允许';

  @override
  String get chatApprovalAllowSessionShort => '本会话允许';

  @override
  String get chatApprovalAllowWorkspaceShort => '工作区允许';

  @override
  String get chatApprovalAllowProjectShort => '项目允许';

  @override
  String get chatApprovalAllowGlobalShort => '全局允许';

  @override
  String get chatApprovalAllowOnceShort => '允许此次';

  @override
  String chatApprovalQueueBadge(int total) {
    return '队列 1/$total';
  }

  @override
  String get chatApprovalCopyTargetTooltip => '复制目标内容';

  @override
  String get chatApprovalCopiedTargetToast => '已复制审批目标内容';

  @override
  String chatApprovalCwd(String cwd) {
    return '工作目录: $cwd';
  }

  @override
  String get chatApprovalEditCmdLabel => '编辑后执行命令';

  @override
  String get chatApprovalHideArgs => '收起参数明细';

  @override
  String get chatApprovalShowArgs => '查看工具参数';

  @override
  String get chatApprovalScopeLabel => '授权范围：';

  @override
  String chatApprovalPersistPattern(String pattern) {
    return '将记住规则：$pattern';
  }

  @override
  String get chatApprovalDenyHint => '可选：告诉 Agent 拒绝原因或替代方案...';

  @override
  String get chatApprovalReadOnlyNotice => '当前账号为只读权限，无权远程审批此操作。';

  @override
  String get chatApprovalCancelEditCmd => '取消编辑命令';

  @override
  String get chatApprovalEditCmdTooltip => '编辑命令后再允许';

  @override
  String get chatApprovalHideDenyReason => '隐藏拒绝附言';

  @override
  String get chatApprovalAddDenyReason => '添加拒绝附言';

  @override
  String get chatApprovalDenyBtn => '拒绝';

  @override
  String get chatPresenceAuthTitle => '插件账号需要重新授权';

  @override
  String chatPresenceAuthDesc(String host) {
    return '检测到插件鉴权失效。请在$host的 Antigravity → Plugins Manager 中重新登录对应账号，完成后点击下方按钮让 Agent 继续。';
  }

  @override
  String get chatPresenceBrowserTitle => '需要宿主机浏览器人工接管';

  @override
  String chatPresenceBrowserDesc(String host) {
    return '当前网页流程遇到登录、支付或人机验证，无法自动绕过。请在$host的浏览器窗口完成操作后点击下方按钮继续。';
  }

  @override
  String get chatPresenceHostFallback => '对应宿主机';

  @override
  String get chatPresenceHostShort => '宿主机';

  @override
  String get chatPresenceMcpDefault => 'MCP 工具调用';

  @override
  String get chatPresencePluginAccount => '检查插件账号';

  @override
  String get chatPresencePluginMarket => '搜索插件市场';

  @override
  String get chatPresenceWebSearch => '网页搜索';

  @override
  String chatPresenceWebSearchQuery(String query) {
    return '搜索: $query';
  }

  @override
  String get chatPresenceSubagentStart => '启动子代理';

  @override
  String chatPresenceSubagentRole(String role) {
    return '子代理: $role';
  }

  @override
  String get chatPresenceBrowserAction => '浏览器操作';

  @override
  String get chatPresenceGenImage => '生成图片';

  @override
  String get chatPresenceSchedule => '定时任务';

  @override
  String get chatPresenceAskUser => '交互确认';

  @override
  String get chatPresenceUpdateSteps => '更新进度';

  @override
  String get chatPresenceUpdateFocus => '更新焦点';

  @override
  String get chatPresenceEnterPlan => '进入规划模式';

  @override
  String get chatPresenceSubmitPlan => '提交执行计划';

  @override
  String get chatPresencePluginAuthTag => '需重新登录';

  @override
  String get chatPresencePluginCardTag => '插件卡片';

  @override
  String get chatPresenceCopyPluginId => '复制插件 ID';

  @override
  String chatPresenceCopiedPluginId(String id) {
    return '已复制插件 ID: $id';
  }

  @override
  String get chatPresenceRemoteOauth => '远程登录授权';

  @override
  String get chatPresenceRetriedToast => '已通知重试';

  @override
  String get chatPresenceBtnReloginRetry => '我已登录，重试';

  @override
  String get chatPresenceBtnInstalledContinue => '已安装，继续';

  @override
  String get chatPresenceContinuedToast => '已通知继续执行';

  @override
  String get chatPresenceBtnHandledContinue => '我已处理，继续';

  @override
  String get chatPresenceHtmlPreview => 'HTML 交互预览';

  @override
  String get chatPresenceOauthDesc =>
      '该插件需要重新完成 OAuth 登录。可直接点下方「远程登录授权」在手机/浏览器完成授权，完成后再通知 Agent 继续。';

  @override
  String chatPresenceHostOauthDesc(String host) {
    return 'OAuth 授权由宿主机客户端托管，远程端暂无法直接登录。请在$host的 Antigravity → Plugins Manager 中重新点击 Sign in，完成后可点下方按钮重试。';
  }

  @override
  String chatPresenceInstallDesc(String id, String host) {
    return '该卡片对应 Antigravity 插件（ID: $id）。请在$host的 Antigravity 插件市场中安装或启用。';
  }

  @override
  String get wsAssistantTitle => '个人助理';

  @override
  String get wsAssistantBackToChat => '返回对话';

  @override
  String get wsAssistantPluginSettings => '插件设置';

  @override
  String get wsAssistantRefreshAll => '刷新全部';

  @override
  String get wsAssistantNoTools => '未检测到本地助理工具';

  @override
  String get wsAssistantWebclassTitle => 'WebClass 与近期日程';

  @override
  String wsAssistantWebclassPending(int count) {
    return '$count 项未交';
  }

  @override
  String get wsAssistantScanBtn => '巡检';

  @override
  String get wsAssistantNoTodos => '近期无待办日程';

  @override
  String get wsAssistantMailTitle => '多邮箱';

  @override
  String wsAssistantMailTodoBadge(int count) {
    return '待办 $count';
  }

  @override
  String get wsAssistantMailDigestDialog => '72 小时邮箱日报';

  @override
  String get wsAssistantMailViewDigest => '查看日报';

  @override
  String get wsAssistantMailOrganizeNow => '立即整理';

  @override
  String get wsAssistantQuotaTitle => 'API 额度';

  @override
  String wsAssistantQuotaLowBadge(int count) {
    return '$count 项低额';
  }

  @override
  String get wsAssistantDoneToast => '已执行';

  @override
  String get wsAssistantFailedToast => '执行失败';

  @override
  String get wsReviewTitle => '变更评审 (Diff)';

  @override
  String wsReviewSessionTab(int count) {
    return '本会话修改 ($count)';
  }

  @override
  String get wsReviewGitTab => '工程 Git 变更';

  @override
  String wsReviewLoadSessionFailed(String error) {
    return '加载本会话修改失败: $error';
  }

  @override
  String wsReviewScanGitFailed(String error) {
    return '扫描 Git 仓库失败: $error';
  }

  @override
  String wsReviewLoadGitFailed(String error) {
    return '加载 Git Diff 失败: $error';
  }

  @override
  String get wsReviewScopeLabel => '范围:';

  @override
  String wsReviewScopeStep(int step) {
    return '单步 #$step';
  }

  @override
  String get wsReviewScopeTurn => '本轮修改';

  @override
  String get wsReviewScopeLatest => '最新修改';

  @override
  String get wsReviewScopeAll => '全部修改';

  @override
  String get wsReviewRefreshTooltip => '刷新修改记录';

  @override
  String get wsReviewEmptyScope => '当前范围暂无文件修改记录';

  @override
  String get wsReviewEmptyScopeHint => '可切换上方「全部修改」或「Git 变更」查看完整历史';

  @override
  String wsReviewTotalFiles(int count) {
    return '共 $count 个修改文件';
  }

  @override
  String wsReviewEditCount(int count) {
    return '$count 次修改';
  }

  @override
  String wsReviewAllFilesChip(int count) {
    return '全部文件 ($count)';
  }

  @override
  String get wsReviewWordDiff => '句词对比';

  @override
  String get wsReviewLineDiff => '行级 Diff';

  @override
  String get wsReviewNoFileDetail => '暂无该文件的具体改动详情';

  @override
  String get wsReviewWrapTooltipOn => '当前自动换行（点击切换单行横滚）';

  @override
  String get wsReviewWrapTooltipOff => '当前单行横滚（点击切换自动换行）';

  @override
  String get wsReviewWrapLabel => '自动换行';

  @override
  String get wsReviewScrollLabel => '单行横滚';

  @override
  String wsReviewExpandDiff(int remaining, int total) {
    return '展开剩余 $remaining 行（共 $total 行）';
  }

  @override
  String get wsReviewNoGitRepo => '当前节点未扫描到 Git 仓库';

  @override
  String get wsReviewNoGitRepoHint => '普通文稿/小说项目可直接在「本会话修改」查看逐句 Diff';

  @override
  String get wsReviewGitUncommitted => '未提交';

  @override
  String get wsReviewGitHead => '最近提交';

  @override
  String get wsReviewGitNoCommits => '该 Git 仓库尚无任何提交记录';

  @override
  String get wsReviewGitClean => '工作区干净 (Clean)';

  @override
  String get wsReviewGitUntrackedOnly => '当前仅有未跟踪文件';

  @override
  String get wsReviewGitHint => '可切换右上角「最近提交」查看上次 commit，划选任意 Diff 文字即可引用或标注';

  @override
  String wsReviewGitSource(String repo) {
    return 'Git Diff · $repo';
  }

  @override
  String wsChangesBarTitle(int count) {
    return '审查变更 · $count 个文件';
  }

  @override
  String get wsChangesBarReview => '审查变更';

  @override
  String wsChangesBarReviewCount(int count) {
    return '审查变更 ($count)';
  }

  @override
  String wsChangesBarFileCount(int count) {
    return '$count 个文件';
  }

  @override
  String wsViewerBinaryRedirect(String name) {
    return '文件 [$name] 为二进制文件，已转为下载通道';
  }

  @override
  String get wsViewerDownloadNow => '立即下载';

  @override
  String wsViewerSavedToast(String name) {
    return '已保存 $name';
  }

  @override
  String get wsViewerConflictErr => '文件在磁盘上已被修改，请重新加载后再编辑';

  @override
  String wsViewerSaveFailed(String error) {
    return '保存失败: $error';
  }

  @override
  String get wsViewerHtmlSourceTooltip => '查看 HTML 源码';

  @override
  String get wsViewerHtmlPreviewTooltip => '切换交互预览';

  @override
  String get wsViewerRefreshPreviewTooltip => '刷新预览';

  @override
  String get wsViewerMdSourceTooltip => '切换源码视图';

  @override
  String get wsViewerMdPreviewTooltip => '切换 Markdown 预览';

  @override
  String get wsViewerOpenNewWindow => '在新窗口打开';

  @override
  String get wsViewerQuotePathTooltip => '引用路径到输入框';

  @override
  String get wsViewerEditTooltip => '编辑文件';

  @override
  String get wsViewerEditLabel => '编辑';

  @override
  String get wsViewerShowInExplorer => '在文件夹中显示';

  @override
  String get wsViewerCopyAll => '复制全文';

  @override
  String get wsViewerCopiedAll => '已复制到剪贴板';

  @override
  String get wsViewerClosePreview => '关闭预览';

  @override
  String wsViewerEditingSuffix(String name) {
    return '$name（编辑中）';
  }

  @override
  String get wsViewerPdfBanner => 'PDF 内嵌预览';

  @override
  String get wsViewerOfficeTruncated => 'Office 文档预览（只读 · 内容已截断，完整版请下载）';

  @override
  String get wsViewerOfficeBanner => 'Office 文档内容预览（只读 · 如需原版排版请下载）';

  @override
  String wsViewerLinesTruncated(int lines) {
    return '共 $lines 行 (已显示前 2000 行，暂不可编辑)';
  }

  @override
  String wsViewerLinesCount(int lines) {
    return '共 $lines 行';
  }

  @override
  String wsExplorerLoadRootFailed(String error) {
    return '加载工作区根目录失败: $error';
  }

  @override
  String wsExplorerLoadDirFailed(String error) {
    return '加载目录失败: $error';
  }

  @override
  String get wsExplorerOpenPreview => '打开预览';

  @override
  String get wsExplorerQuotePath => '引用路径到对话';

  @override
  String get wsExplorerCopyRelPath => '复制相对路径';

  @override
  String get wsExplorerDownloadLocal => '下载到本地';

  @override
  String get wsExplorerSendToNode => '发送到其他节点...';

  @override
  String wsExplorerQuotedToast(String path) {
    return '已引用 @file:$path';
  }

  @override
  String wsExplorerCopiedPathToast(String path) {
    return '已复制路径：$path';
  }

  @override
  String get wsExplorerTitle => '工作区文件';

  @override
  String get wsExplorerRefreshTree => '刷新目录树';

  @override
  String get wsExplorerCollapseAll => '折叠全部文件夹';

  @override
  String get wsExplorerFilterHint => '过滤文件名...';

  @override
  String get wsExplorerConnectFirst => '请先连接节点';

  @override
  String get wsExplorerNoFilterMatch => '未匹配到已展开目录中的文件';

  @override
  String get wsExplorerEmpty => '当前工作区为空';

  @override
  String wsExplorerPreviewing(String path) {
    return '正在预览：$path';
  }

  @override
  String get wsExplorerBackToPreview => '回到预览';

  @override
  String get wsExplorerCollapseTree => '收起目录树';

  @override
  String get wsExplorerShowTree => '目录树';

  @override
  String wsPickerTitleRoot(String root) {
    return '工作区: $root';
  }

  @override
  String get wsPickerParentDir => '返回上一层目录 (..)';

  @override
  String get wsPickerEmptyDir => '当前目录为空';

  @override
  String get wsPickerViewContent => '查看内容';

  @override
  String get wsPickerPreviewPdf => '在线预览 PDF';

  @override
  String get wsPickerPreviewImage => '预览图片';

  @override
  String get wsPickerPlayMedia => '播放音视频';

  @override
  String get wsPickerPreviewDoc => '预览文档内容';

  @override
  String get wsPickerQuoteToInput => '引用到输入框';

  @override
  String wsExtLoadFailed(String error) {
    return '加载节点能力失败: $error';
  }

  @override
  String wsExtTitle(String node) {
    return '节点能力 · $node';
  }

  @override
  String get wsExtCurrentNodeFallback => '当前节点';

  @override
  String get wsExtSyncing => '正在同步本机扩展...';

  @override
  String get wsExtEngineIde => 'IDE 引擎 · 实时状态';

  @override
  String get wsExtEngineCli => 'CLI 引擎 · 本地目录扫描';

  @override
  String get wsExtReconnectMcp => '重连 MCP';

  @override
  String wsExtPluginsTab(int count) {
    return '插件 ($count)';
  }

  @override
  String get wsExtSearchSkillsHint => '搜索 Skill 名称或用途...';

  @override
  String get wsExtNoMcp => '当前节点暂无已配置的 MCP 服务';

  @override
  String get wsExtCliNoMcp => 'CLI 节点暂不支持读取 MCP 运行状态';

  @override
  String wsExtToolCount(int count) {
    return '$count 工具';
  }

  @override
  String get wsExtAuthExpired => '掉授权';

  @override
  String wsExtAuthRefreshedToast(String name) {
    return '已完成 $name 授权，正在刷新状态...';
  }

  @override
  String get wsExtRelogin => '重新授权登录';

  @override
  String get wsExtNoPlugins => '当前节点暂无已安装的插件';

  @override
  String wsExtPluginAuthDoneToast(String name) {
    return '已完成 $name 远程授权';
  }

  @override
  String get wsExtReloginShort => '重登';

  @override
  String get wsExtNoSkills => '当前节点暂无可用 Skills';

  @override
  String get wsExtNoSkillMatch => '未找到匹配的 Skill';

  @override
  String get wsExtTagCustom => '自定义';

  @override
  String get wsExtTagPlugin => '插件';

  @override
  String get wsExtTagBuiltin => '内置';

  @override
  String wsTransferReadTargetFailed(String error) {
    return '读取目标工作区失败: $error';
  }

  @override
  String wsTransferFailed(String error) {
    return '互传失败: $error';
  }

  @override
  String get wsTransferTitle => '内网直传到其他节点';

  @override
  String wsTransferSourceLabel(String node) {
    return '源文件（$node）';
  }

  @override
  String get wsTransferTargetLabel => '目标在线节点';

  @override
  String get wsTransferNoTarget => '当前没有其他在线且有写权限的目标节点';

  @override
  String get wsTransferTargetDirLabel => '目标保存目录（工作区根目录）';

  @override
  String get wsTransferSubdirHint => '可选子目录（如 inbox 或 docs，留空直存根目录）';

  @override
  String get wsTransferOverwrite => '若目标已存在同名文件则直接覆盖';

  @override
  String get wsTransferSending => '传输中...';

  @override
  String get wsTransferSendNow => '立即发送';

  @override
  String wsOpenFailed(String error) {
    return '打开工作区失败: $error';
  }

  @override
  String get wsOpenTitle => '打开 / 新建项目工作区';

  @override
  String wsOpenNodeLabel(String node) {
    return '节点：$node';
  }

  @override
  String get wsOpenLoadingDir => '正在加载目录...';

  @override
  String get wsOpenHideDotDirs => '隐藏 . 开头文件夹';

  @override
  String get wsOpenShowDotDirs => '显示隐藏文件夹（如 .gemini）';

  @override
  String get wsOpenFilterHint => '过滤当前目录下的文件夹...';

  @override
  String get wsOpenNoSubdirs => '当前目录下没有子文件夹';

  @override
  String get wsOpenNoMatchSubdirs => '没有匹配的文件夹';

  @override
  String get wsOpenAddedBadge => '已添加';

  @override
  String get wsOpenSelectDir => '选此目录';

  @override
  String get wsOpenNewFolderHint => '输入新项目文件夹名称（将在当前目录下创建）';

  @override
  String get wsOpenNameRequired => '请输入新项目名称';

  @override
  String get wsOpenCreateAndOpen => '创建并打开';

  @override
  String get wsOpenCollapseCreate => '收起新建';

  @override
  String get wsOpenNewFolderBtn => '新建文件夹';

  @override
  String get wsOpenCurrentDirBtn => '打开当前目录';

  @override
  String get wsOauthLinkGenFailed => '无法生成授权链接';

  @override
  String wsOauthLinkFetchFailed(String error) {
    return '获取授权链接失败: $error';
  }

  @override
  String get wsOauthFinishFailed => '完成授权失败';

  @override
  String wsOauthSubmitFailed(String error) {
    return '提交失败: $error';
  }

  @override
  String wsOauthTitle(String title) {
    return '远程授权登录 · $title';
  }

  @override
  String get wsOauthLoadingLink => '正在从节点获取官方授权链接...';

  @override
  String get wsOauthStep1 => '第 1 步：在浏览器中完成账号登录与授权（含二次验证）';

  @override
  String get wsOauthOpenBrowser => '打开浏览器授权';

  @override
  String get wsOauthCopyLink => '复制链接';

  @override
  String get wsOauthStep2Localhost =>
      '第 2 步：授权后浏览器跳转到 127.0.0.1（显示无法访问属正常），直接复制地址栏完整链接粘贴到下方：';

  @override
  String get wsOauthStep2Code => '第 2 步：授权完成后，复制页面上的授权码或回调链接粘贴到下方：';

  @override
  String get wsOauthPasteHint => '粘贴回调 URL 或授权码...';

  @override
  String get wsOauthFallbackTerminal => '改用手动终端切号';

  @override
  String get wsOauthFinishBtn => '完成授权';

  @override
  String get wsArtifactsFeedbackSent => '已发送文档修改意见';

  @override
  String get wsArtifactsApprovedSent => '已发送批准执行指令';

  @override
  String get wsArtifactsTitle => '会话文档与产物 (Artifacts)';

  @override
  String wsArtifactsLoadFailed(String error) {
    return '加载失败: $error';
  }

  @override
  String get wsArtifactsEmpty => '当前会话暂无生成的方案、脚本或图片产物';

  @override
  String get wsArtifactsTagPreview => '交互预览';

  @override
  String get wsArtifactsTagPlan => '方案文档';

  @override
  String get wsArtifactsTagWalkthrough => '验收总结';

  @override
  String get wsArtifactsTagTask => '任务清单';

  @override
  String get wsArtifactsTagImage => '配图';

  @override
  String get wsArtifactsTagDoc => '交付文档';

  @override
  String get wsArtifactsTagAttachment => '附件';

  @override
  String get wsArtifactsFeedbackBtn => '修改意见';

  @override
  String get wsArtifactsApproveBtn => '批准执行';

  @override
  String wsArtifactsAnnotateTitle(String name) {
    return '批注 $name';
  }

  @override
  String get wsArtifactsAnnotateHint => '输入希望 Agent 调整的地方...';

  @override
  String get wsArtifactsSend => '发送';

  @override
  String wsTermSwitchedNode(String node) {
    return '--- 已切换节点至 $node ---';
  }

  @override
  String wsTermConnError(String error) {
    return '终端连接异常: $error';
  }

  @override
  String get wsTermNoPerm => '无权限访问远程终端（需管理员及写权限）';

  @override
  String get wsTermMaxSessions => '当前节点终端会话数已达上限';

  @override
  String get wsTermNodeUnreachable => '目标节点不可达，请确认 Node Agent 在线';

  @override
  String wsTermConnectFailed(String error) {
    return '无法连接终端: $error';
  }

  @override
  String get wsTermSessionExpired => '登录态已过期，请重新登录';

  @override
  String wsTermExited(String code) {
    return '[终端进程已退出，exit code: $code]';
  }

  @override
  String get wsTermRunError => '终端运行出错';

  @override
  String get wsTermOauthCallbackTitle => '转发官方 OAuth 回调链接';

  @override
  String get wsTermOauthCallbackDesc =>
      '在手机/平板浏览器完成 Google 登录后，页面跳转到 localhost 会提示无法访问。复制地址栏里的完整链接（http://localhost:...）粘贴到下方即可完成本机回调：';

  @override
  String get wsTermOauthCallbackSubmit => '转发完成登录';

  @override
  String get wsTermOauthForwarded => '回调已转发';

  @override
  String get wsTermOauthForwardFailed => '回调转发失败';

  @override
  String get wsTermRestartedIde => '已重启桌面端';

  @override
  String get wsTermRestartFailed => '重启失败';

  @override
  String get wsTermOauthBarLabel => '官方切号：';

  @override
  String get wsTermOauthOpenLink => '打开登录链接';

  @override
  String get wsTermOauthStep2 => '2. 转发回调';

  @override
  String get wsTermOauthRestarting => '正在重启 IDE...';

  @override
  String get wsTermOauthStep3Restart => '3. 重启 IDE 并刷新';

  @override
  String get wsTermOauthStep3Refresh => '3. 刷新配额';

  @override
  String get wsTermCopiedSel => '已复制终端选中内容';

  @override
  String get wsTermNoOutput => '当前终端暂无可复制的输出';

  @override
  String get wsTermSelectTitle => '终端文本选择与复制';

  @override
  String get wsTermCopiedAll => '已复制终端全部输出';

  @override
  String get wsTermCopyAll => '复制全部';

  @override
  String get wsTermLinksDetected => '检测到链接（点击直接打开或复制）';

  @override
  String get wsTermCopiedLink => '已复制链接';

  @override
  String get wsTermLongPressHint => '长按下方任意文本即可原生拖选并局部复制：';

  @override
  String get wsTermHeaderAdmin => ' (管理员)';

  @override
  String wsTermHeaderTitle(String node) {
    return '$node · 远程终端';
  }

  @override
  String get wsTermSwitchNormalTip => '切回普通权限终端';

  @override
  String get wsTermSwitchAdminTip => '切换为管理员权限终端';

  @override
  String get wsTermModeAdmin => '管理员';

  @override
  String get wsTermModeNormal => '普通';

  @override
  String get wsTermAttachAgyTip => '在终端打开当前会话的 agy 交互界面（可执行 /rewind）';

  @override
  String get wsTermAttachAgy => '接入当前会话';

  @override
  String get wsTermCopySelTip => '复制选中 / 选择终端文本';

  @override
  String get wsTermPasteTip => '粘贴剪贴板';

  @override
  String get wsTermClearTip => '清屏';

  @override
  String get wsTermReconnectTip => '重新连接终端';

  @override
  String get wsTermMinimizeTip => '收起终端（后台保持运行）';

  @override
  String get wsTermKillTip => '结束终端会话';

  @override
  String get wsTermCloseTip => '关闭终端';

  @override
  String get wsTermAdminBanner => '当前为管理员 PowerShell（无 UAC 拦截），用完请切回普通模式';

  @override
  String get wsTermBackToNormal => '切回普通';

  @override
  String get wsTermFullKeyboard => '全键盘';

  @override
  String get wsTermQuickBar => '快捷栏';

  @override
  String get wsToolReloadTip => '重新加载';

  @override
  String get wsToolExecCmd => '执行命令';

  @override
  String get wsToolCopiedCmd => '已复制命令';

  @override
  String wsToolSourceLabel(String name) {
    return '工具 · $name';
  }

  @override
  String get wsToolArgs => '调用参数';

  @override
  String get wsToolOutputTruncated => '工具输出（已截断）';

  @override
  String get wsToolOutput => '工具输出';

  @override
  String get wsToolCopiedOutput => '已复制工具输出';

  @override
  String get wsToolNoOutput => '该步骤暂无可展示的工具输出';

  @override
  String get wsEmbedDesc => '点击下方按钮调用外部应用查看，或下载原文件到本地。';

  @override
  String get wsEmbedHtmlDesc => '当前移动端原生容器直接展示源码，也可一键拉起系统浏览器渲染完整交互页面。';

  @override
  String get wsEmbedHtmlTitle => '交互式 HTML 预览可在浏览器中打开';

  @override
  String get wsEmbedPdfTitle => 'PDF 文档请使用系统查看器打开';

  @override
  String get wsEmbedOpenBrowser => '在浏览器中打开';

  @override
  String get wsEmbedOpenPdf => '打开 PDF';

  @override
  String get wsEmbedViewSource => '查看源码';

  @override
  String get wsEmbedDownloadFile => '下载文件';

  @override
  String wsBrowserPreparingDl(String name) {
    return '正在准备下载: $name...';
  }

  @override
  String wsBrowserDlFailed(String error) {
    return '下载失败: $error';
  }

  @override
  String wsBrowserDlStarted(String name) {
    return '已发起下载: $name';
  }

  @override
  String get wsBrowserNoPdfLink => '无法生成 PDF 预览链接（未选中有效工作区）';

  @override
  String wsBrowserPdfOpenedWeb(String name) {
    return '已在新标签页打开 PDF 预览: $name（若被拦截请允许弹窗或点右侧下载）';
  }

  @override
  String wsBrowserPdfOpening(String name) {
    return '正在打开 PDF 预览: $name...';
  }

  @override
  String wsBrowserPdfOpenedExt(String name) {
    return '已调用外部应用打开 PDF: $name';
  }

  @override
  String get wsBrowserNoImageLink => '无法生成图片预览链接';

  @override
  String get wsBrowserOpenGallery => '用系统相册打开';

  @override
  String get wsBrowserImageFailed => '图片加载失败';

  @override
  String get wsBrowserDirectDownload => '直接下载文件';

  @override
  String get hubNewProject => '开始新项目';

  @override
  String get hubNewLearning => '开始新学习';

  @override
  String get hubNewExplore => '开始新探索';

  @override
  String get hubNewIdeation => '开始新构思';

  @override
  String get hubNewExperiment => '开始新实验';

  @override
  String get hubNewBuild => '开始新构建';

  @override
  String get hubNewTuning => '开始新调优';

  @override
  String get hubNewChat => '开始新对话';

  @override
  String hubRunSkillDesc(String name) {
    return '运行 $name 技能';
  }

  @override
  String get hubAddedNoteToast => '已加入待发标注';

  @override
  String get hubAddedQuoteToast => '已引用到输入框上方';

  @override
  String hubOlderSearchNoMatch(String query) {
    return '更早历史中未找到包含「$query」的消息';
  }

  @override
  String hubOlderSearchFailed(String error) {
    return '检索更早历史失败: $error';
  }

  @override
  String hubSessionFallback(String id) {
    return '会话 $id';
  }

  @override
  String get hubDropFolderUnsupported => '暂不支持直接拖入文件夹，请先压缩后传送';

  @override
  String hubUploadBlocked(String name) {
    return '文件较大或当前节点只读，无法上传：$name';
  }

  @override
  String hubStreamingToScratch(String name) {
    return '正在流式传送 $name 至工作区 scratch...';
  }

  @override
  String hubDeliveredToScratch(String node, String name) {
    return '已送达 $node/scratch/$name';
  }

  @override
  String hubTransferFailed(String error) {
    return '传送失败: $error';
  }

  @override
  String hubAttachReady(String name) {
    return '📎 附件已就绪: $name';
  }

  @override
  String hubAttachAddedCount(int count) {
    return '📎 已添加 $count 个附件';
  }

  @override
  String hubAttachPartialFail(int ok, int fail) {
    return '📎 已添加 $ok 个附件，$fail 个上传失败';
  }

  @override
  String get hubAttachFailed => '附件上传失败';

  @override
  String get hubSharedTextFilled => '已填入来自其他应用的分享内容';

  @override
  String get hubSharedFileReadOnly => '当前节点为只读权限，无法上传分享的文件';

  @override
  String get hubPhotoReadFailed => '未能读取拍摄的照片';

  @override
  String get hubQueuedToast => '已加入待发队列';

  @override
  String get hubStopSentToast => '已向 Agent 发送停止指令';

  @override
  String get hubAutomationTask => '自动化任务';

  @override
  String get hubArchivedToast => '已归档会话';

  @override
  String get hubUndo => '撤销';

  @override
  String get hubUndoneArchiveToast => '已撤销归档';

  @override
  String hubArchivedNamedToast(String title) {
    return '已归档「$title」';
  }

  @override
  String hubRestoredNamedToast(String title) {
    return '已恢复「$title」';
  }

  @override
  String get hubDeletedPermToast => '已永久删除会话';

  @override
  String get hubNoNodeSelected => '尚未选择控制节点';

  @override
  String get hubSelectTargetNode => '请先选择目标节点';

  @override
  String hubWidgetPinLimit(int max) {
    return '桌面最多关注 $max 个会话，可在设置中调整';
  }

  @override
  String get hubWidgetPinnedToast => '已固定到桌面小组件';

  @override
  String get hubWidgetUnpinnedToast => '已取消桌面关注';

  @override
  String get hubPinnedSessionsTitle => '已关注会话';

  @override
  String get hubDefaultScratchDir => '默认目录 (scratch)';

  @override
  String get hubModeFast => '快速模式';

  @override
  String get hubModeAuto => '自动模式';

  @override
  String get hubSelectWorkspaceTip => '选择目标项目/工作区';

  @override
  String get hubOpenNewWorkspaceMenu => '打开 / 新建项目工作区...';

  @override
  String get hubSelectExecModeTip => '选择执行模式';

  @override
  String get hubModeAutoMenu => '自动模式 (Auto)';

  @override
  String get hubModePlanMenu => '规划模式 (Plan)';

  @override
  String get hubModeFastMenu => '快速模式 (Fast)';

  @override
  String get hubTurnChangesSubtitle => '本轮变更';

  @override
  String get hubHistorySessionTag => '历史会话';

  @override
  String get hubModelRestoredDefault => '已恢复默认模型';

  @override
  String get hubModelRestoredCurrent => '已恢复沿用当前会话模型';

  @override
  String hubModelSelected(String label) {
    return '已选择模型 $label';
  }

  @override
  String hubReadFailed(String msg) {
    return '读取失败: $msg';
  }

  @override
  String hubReadException(String err) {
    return '读取异常: $err';
  }

  @override
  String hubDocPreviewFailed(String msg) {
    return '文档预览失败: $msg';
  }

  @override
  String hubDocPreviewException(String err) {
    return '文档预览异常: $err';
  }

  @override
  String get hubTerminalReadOnly => '当前节点为只读权限，无法打开远程终端';

  @override
  String get hubOpenExternal => '外部打开';

  @override
  String get hubDownloadImage => '下载图片';

  @override
  String get hubImagePreviewFailed => '图片预览加载失败';

  @override
  String get hubSwitchToDownload => '转为下载';

  @override
  String get hubNoBrowseRoots => '当前节点没有配置可浏览的文件根目录';

  @override
  String get hubSelectSessionFirst => '请先选择一个会话';

  @override
  String hubCacheSyncingBanner(String time) {
    return '正在同步最新对话（当前显示本地缓存$time）';
  }

  @override
  String hubCacheOfflineBanner(String time) {
    return '离线只读缓存（电脑断联时可浏览最近对话$time）';
  }

  @override
  String get hubReconnectBtn => '重连';

  @override
  String get hubUnknownSize => '未知大小';

  @override
  String hubDownloadedCacheToast(String size) {
    return '已下载到本地缓存 ($size)';
  }

  @override
  String get hubForwardShare => '转发 / 分享';

  @override
  String hubShareTitle(String name) {
    return '分享 $name';
  }

  @override
  String get hubShareFailed => '未能唤起系统分享面板';

  @override
  String get hubOpenDirect => '直接打开';

  @override
  String get hubNoAppForFile => '未找到可打开此类型文件的应用，可尝试转发给其他应用';

  @override
  String get hubDownloadFailed => '下载失败';

  @override
  String get hubSystemDownloaderToast => '已交由系统下载器后台下载，进度请见通知栏';

  @override
  String get hubSecureDownloadToast => '已发起安全下载';

  @override
  String hubGatewaySavedToast(String url) {
    return '已保存网关地址: $url（下次重连生效）';
  }

  @override
  String get hubLogoutTitle => '退出登录';

  @override
  String get hubLogoutConfirm => '确定要退出当前账号吗？';

  @override
  String get hubLogoutBtn => '退出';

  @override
  String get hubSwitchComputerTip => '切换目标电脑';

  @override
  String get hubStatusOffline => '离线';

  @override
  String get hubStatusOnline => '在线';

  @override
  String get hubStatusNotStarted => '未启动';

  @override
  String hubRefreshQuotaFailed(String err) {
    return '刷新配额失败: $err';
  }

  @override
  String get hubSecondaryPaneBadge => '右';

  @override
  String get hubSecondaryPaneLeftBadge => '左';

  @override
  String get hubRestartIdeTitle => '重启 Antigravity 桌面端？';

  @override
  String hubRestartIdeBody(String node) {
    return '将通过网关重启【$node】的 Antigravity.exe 进程并等待重新连接（当前会话历史不会丢失）。';
  }

  @override
  String get hubRestartNowBtn => '立即重启';

  @override
  String hubRestartingIdeToast(String node) {
    return '正在重启 $node 的 Antigravity 桌面端...';
  }

  @override
  String hubOfficialSwitchTitle(String node) {
    return '$node · 官方账号切换';
  }

  @override
  String get hubOfficialSwitchLoading => '正在后台驱动 agy 登出并拉取官方 Google 登录链接...';

  @override
  String get hubOfficialSwitchCompletingRestart => '正在完成官方登录并自动重启桌面端 IDE...';

  @override
  String get hubOfficialSwitchCompletingRefresh => '正在完成官方登录并刷新配额...';

  @override
  String get hubOfficialSwitchDone => '官方账号切换完成，正在刷新配额';

  @override
  String get hubWinUnpinTip => '取消窗口置顶';

  @override
  String get hubWinPinTip => '窗口置顶';

  @override
  String get hubWinCapsuleTip => '收起为传送门小胶囊 (Ctrl+Shift+M)';

  @override
  String get hubWinMinimizeTip => '最小化';

  @override
  String get hubWinRestoreTip => '还原窗口';

  @override
  String get hubWinMaximizeTip => '最大化';

  @override
  String get hubWinCloseTip => '关闭窗口';

  @override
  String get hubConnecting => '连接中...';

  @override
  String get hubDisconnected => '未连接';

  @override
  String get hubSearchInChatTip => '搜索对话内容';

  @override
  String get hubCloseSplitTip => '关闭分屏';

  @override
  String get hubSwapSplitTip => '互换左右窗格位置';

  @override
  String get hubOpenSplitTip => '开启双栏分屏（跨节点 / 跨会话独立并行）';

  @override
  String get hubExpandWorkspaceTip => '展开右侧工作区（文件与预览 / 评审 / 远程终端）';

  @override
  String get hubTerminalTabTip => '远程终端 (PTY)';

  @override
  String get hubCollapseRightKeepTermTip => '收起右侧栏（终端后台保持运行）';

  @override
  String get hubSessionFallbackTitle => '会话';

  @override
  String get hubBackTwiceExit => '再按一次返回键退出应用';

  @override
  String get hubStreamConnecting => '事件流连接中...';

  @override
  String get hubQuickSwitchNodeTip => '快速切换控制节点';

  @override
  String get hubCollapseTermTip => '收起终端（后台保持运行）';

  @override
  String get hubExpandRunningTermTip => '展开后台终端（运行中）';

  @override
  String get hubExpandClosedTermTip => '展开后台终端（已断开）';

  @override
  String get hubSearchInChatHint => '在当前会话内搜索...';

  @override
  String get hubSearchingOlder => '检索中...';

  @override
  String get hubSearchOlder => '搜更早历史';

  @override
  String get hubSearchPrevTip => '上一条匹配（更早）';

  @override
  String get hubSearchNextTip => '下一条匹配（更新）';

  @override
  String get hubSearchCloseTip => '关闭搜索';

  @override
  String get hubRestoringSession => '正在连接节点并恢复最近对话...';

  @override
  String hubChatSearchEmpty(String query) {
    return '未找到包含「$query」的消息';
  }

  @override
  String get hubNoConfiguredNodes => '尚未配置可用控制节点';

  @override
  String get hubEmptyPromptHint => '输入指令，开始远程协作';

  @override
  String get hubLoadingText => '加载中...';

  @override
  String get hubLoadMoreMessages => '加载更早消息';

  @override
  String get hubRewoundChatOnly => '已回退对话（保留当前代码）';

  @override
  String get hubRewoundWithCode => '已回退对话并撤回代码修改';

  @override
  String get hubRetryNoUserMsg => '未找到可重做的上一条用户提问';

  @override
  String get hubCreatingAndSending => '正在创建新对话并发送指令...';

  @override
  String get hubScrollNewMsgTip => '有新消息，点击回到底部';

  @override
  String get hubScrollBottomTip => '回到底部';

  @override
  String get hubCompactSentToast => '已发送 /compact 压缩指令';

  @override
  String get hubResizeRightTip => '拖动调节右侧面板宽度，双击复位默认宽度';

  @override
  String get hubRightResetToast => '右侧面板已复位默认宽度';

  @override
  String get hubBtwStoppedMsg => '已停止本次旁路提问';

  @override
  String get hubSelectNodeFirst => '请先选择节点';

  @override
  String get hubBtwEmptyResponse => '旁路提问未返回有效结果';

  @override
  String hubBtwFailed(String error) {
    return '旁路提问失败: $error';
  }

  @override
  String get hubTermReleaseTip => '结束终端会话并释放';

  @override
  String get hubOpenWorkspaceReadOnly => '当前节点为只读权限，无法打开或新建项目工作区';

  @override
  String hubProjectCreatedToast(String name) {
    return '已创建并打开项目：$name';
  }

  @override
  String hubProjectOpenedToast(String name) {
    return '已打开项目工作区：$name';
  }

  @override
  String get hubReadingFile => '正在读取文件内容...';

  @override
  String hubTransferSentToast(String file, String node, String path) {
    return '已发送 $file → $node ($path)';
  }

  @override
  String get hubResizeTermTip => '上下拖动调节终端高度，双击切换半屏/全屏';

  @override
  String get hubRegenerateTitle => '重做此轮回复';

  @override
  String hubRegenerateBody(int step) {
    return '将回退至用户提问（第 #$step 步）并重新发送指令生成回复。';
  }

  @override
  String get hubRegenerateRevertCode => '同时撤回本轮代码修改';

  @override
  String get hubRegenerateConfirm => '确认重做';

  @override
  String get hubPowerTargetFallback => '当前节点';

  @override
  String hubPowerRunning(String target, String action) {
    return '$target 正在执行$action...';
  }

  @override
  String hubPowerCountdown(String target, int sec, String action) {
    return '$target 已空闲，将在 ${sec}s 后自动$action';
  }

  @override
  String hubPowerDebounce(String target, int sec, String action) {
    return '$target 任务已清空，防抖确认中 (${sec}s 后进入$action倒计时)';
  }

  @override
  String hubPowerAfterTurn(String target, String action) {
    return '已预约：$target 在下轮任务全部完成后自动$action';
  }

  @override
  String hubPowerPartRunning(int count) {
    return '$count 个运行中';
  }

  @override
  String hubPowerPartApprovals(int count) {
    return '$count 个待审批';
  }

  @override
  String hubPowerPartQueued(int count) {
    return '$count 条排队';
  }

  @override
  String hubPowerScheduled(String target, String action, String detail) {
    return '已预约：$target 全部任务完成后自动$action$detail';
  }

  @override
  String get hubPowerActionReboot => '重启';

  @override
  String get hubPowerActionSleep => '睡眠';

  @override
  String get hubPowerActionShutdown => '关机';

  @override
  String dlDownloadedBytes(String bytes) {
    return '已下载 $bytes...';
  }

  @override
  String get dlConnecting => '正在建立安全下载连接...';

  @override
  String get dlFetchingPreview => '正在获取文件预览...';

  @override
  String get dlDownloadingFile => '正在下载文件...';

  @override
  String get splitResizeTip => '拖动调节分屏比例，双击恢复 50:50 等分';

  @override
  String get splitResetToast => '分屏比例已复位 50:50';

  @override
  String get pairingConfigWriteErr =>
      '写入本机 %APPDATA%\\TetraSync\\agent_config.json 失败';

  @override
  String pairingSelfDoneToast(String name) {
    return '本机节点 $name 已完成一键配对并拉起';
  }

  @override
  String pairingSelfFailedToast(String error) {
    return '本机配对失败: $error';
  }

  @override
  String pairingCodeGenFailed(String error) {
    return '生成配对码失败: $error';
  }

  @override
  String get pairingHostTitle => '本机节点一体化托管';

  @override
  String pairingStatusOnline(String ver) {
    return '本机在线 $ver';
  }

  @override
  String get pairingStatusStopped => '已配对(未运行)';

  @override
  String get pairingStatusUnpaired => '未配对';

  @override
  String get pairingRefreshTip => '刷新本机探测';

  @override
  String get pairingNodeIdLabel => '节点 ID';

  @override
  String get pairingDisplayNameLabel => '显示名称';

  @override
  String get pairingIpLabel => 'Tailscale / 内网 IP';

  @override
  String get pairingPortLabel => '端口';

  @override
  String get pairingSelfBtnBusy => '配对并启动中...';

  @override
  String get pairingSelfBtn => '一键配对并启动本机节点';

  @override
  String get pairingTrayStartedToast => '已拉起托盘守护';

  @override
  String get pairingTrayNotFoundToast => '未找到守护程序';

  @override
  String get pairingLaunchTrayBtn => '拉起托盘';

  @override
  String get pairingAutoStartTitle => '开机自动启动托盘守护';

  @override
  String get pairingAutoStartErr => '修改自启注册表失败';

  @override
  String get pairingGenCodeTitle => '生成配对码';

  @override
  String get pairingGenerating => '生成中...';

  @override
  String get pairingGenerateBtn => '生成';

  @override
  String get pairingRegenerateBtn => '重新生成';

  @override
  String get pairingCodeValid5Min => '5 分钟有效';

  @override
  String get pairingCopiedCmdToast => '已复制配对命令';

  @override
  String get pairingCopyCmdBtn => '复制命令';

  @override
  String get pluginSavedToast => '已保存';

  @override
  String get pluginSaveFailedToast => '保存失败';

  @override
  String pluginSaveErrToast(String error) {
    return '保存失败: $error';
  }

  @override
  String get pluginNoQuotaTool => '未检测到本地 agy-quota 工具或配置';

  @override
  String pluginConfigPathLabel(String path) {
    return '配置文件：$path';
  }

  @override
  String get pluginSaveThresholdBtn => '保存阈值';

  @override
  String pluginAlertThresholdLabel(String unit) {
    return '预警阈值($unit)';
  }

  @override
  String pluginPasteKeyHint(String label) {
    return '粘贴新的 $label API Key...';
  }

  @override
  String get pluginAddKeyBtn => '添加 Key';

  @override
  String get pluginNoWebclassConfig => '未检测到 WebClass 配置文件';

  @override
  String get pluginWcAccountSection => '账号与入口';

  @override
  String get pluginWcUserLabel => 'WebClass 账号';

  @override
  String get pluginWcPassLabel => 'WebClass 密码';

  @override
  String get pluginWcPassSetHint => '已配置，输入新密码可覆盖';

  @override
  String get pluginWcPassUnsetHint => '尚未设置密码';

  @override
  String get pluginWcUrlLabel => 'WebClass 入口 URL';

  @override
  String get pluginWcScheduleSection => '定时巡检与云端归档';

  @override
  String get pluginWcDailyTimeLabel => '每日巡检时间';

  @override
  String get pluginWcTzLabel => '时区';

  @override
  String get pluginWcEnableSchedule => '启用定时巡检';

  @override
  String get pluginWcRcloneRemote => 'rclone 远端';

  @override
  String get pluginWcRootId => '归档根目录 ID';

  @override
  String get pluginWcStateId => '共享状态文件 ID';

  @override
  String get pluginWcReportId => '共享总表 ID';

  @override
  String get pluginWcSaveBtn => '保存 WebClass 配置';

  @override
  String get pluginNoMailConfig => '未检测到多邮箱配置文件';

  @override
  String get pluginMailAccountSection => '邮箱账号配置';

  @override
  String get pluginMailTokenReady => 'Token 就绪';

  @override
  String get pluginMailTokenMissing => '缺少 Token';

  @override
  String get pluginMailAddressHint => '邮箱地址';

  @override
  String get pluginMailPolicySection => '整理策略与扫描窗口';

  @override
  String get pluginMailDryRun => '只读试跑模式（不移动邮件）';

  @override
  String get pluginMailAllowTrash => '允许归档移入废纸篓';

  @override
  String get pluginMailEnableDigest => '启用日报推送';

  @override
  String get pluginMailEnableBackup => '启用自动备份';

  @override
  String get pluginMailDailyTime => '每日时间';

  @override
  String get pluginMailBackupRemote => '备份远端';

  @override
  String get pluginMailLookbackDays => '首次回溯(天)';

  @override
  String get pluginMailOverlapHours => '增量重叠(h)';

  @override
  String get pluginMailPriorityHours => '重点日报(h)';

  @override
  String get pluginMailSaveBtn => '保存多邮箱配置';

  @override
  String pluginLoadFailed(String error) {
    return '加载插件配置失败：$error';
  }

  @override
  String get pluginReloadTip => '重新加载配置';

  @override
  String get autoTplDigestName => '每日邮件与日程早报';

  @override
  String get autoTplDigestDesc => '汇总最近 24 小时重要新邮件与当日日程待办';

  @override
  String get autoTplDigestTime => '每天 08:00';

  @override
  String get autoTplGitName => '工程未提交与测试巡检';

  @override
  String get autoTplGitDesc => '检查工作区 Git 改动、静态分析与近期测试状态';

  @override
  String get autoTplGitTime => '每天 22:00';

  @override
  String get autoTplQuotaName => '常驻服务与 API 额度巡检';

  @override
  String get autoTplQuotaDesc => '核查关键后台服务活性与 API 剩余配额预警';

  @override
  String get autoTplQuotaTime => '每天 09:00';

  @override
  String get autoTplWeeklyName => '本周 Git 变更周报整理';

  @override
  String get autoTplWeeklyDesc => '按仓库汇总本周提交记录与阶段里程碑摘要';

  @override
  String get autoTplWeeklyTime => '每周日 20:00';

  @override
  String autoToggledToast(String name, String state) {
    return '已将「$name」$state（同步写入桌面端 config.json）';
  }

  @override
  String get autoStateEnabled => '启用';

  @override
  String get autoStateDisabled => '停用';

  @override
  String autoToggleFailed(String error) {
    return '切换状态失败: $error';
  }

  @override
  String get autoRunOnceFailed => '触发单次运行失败';

  @override
  String autoRunOnceStarted(String node) {
    return '已在 $node 发起单次运行';
  }

  @override
  String get autoOpenSessionBtn => '打开会话';

  @override
  String autoTriggerFailed(String error) {
    return '触发运行失败: $error';
  }

  @override
  String autoLoadLogFailed(String error) {
    return '加载调度日志失败: $error';
  }

  @override
  String get autoDeleteTitle => '删除自动化任务？';

  @override
  String autoDeleteBody(String name, String id) {
    return '确定要删除「$name」($id) 吗？\n将移除 sidecar.json 并在 config.json 中清理其配置（历史对话仍保留）。';
  }

  @override
  String get autoDeleteConfirmBtn => '确认删除';

  @override
  String autoDeletedToast(String name) {
    return '已删除「$name」';
  }

  @override
  String autoDeleteFailed(String error) {
    return '删除失败: $error';
  }

  @override
  String autoCreatedToast(String name) {
    return '已创建自动化「$name」';
  }

  @override
  String autoUpdatedToast(String name) {
    return '已更新「$name」（保留既有权限授权）';
  }

  @override
  String get autoCreateVerb => '创建';

  @override
  String get autoUpdateVerb => '更新';

  @override
  String autoActionFailed(String verb, String error) {
    return '$verb失败: $error';
  }

  @override
  String get autoUnknownTime => '未知时间';

  @override
  String get autoBackToChatTip => '返回会话';

  @override
  String get autoTitle => 'Automations 自动化';

  @override
  String get autoRefreshTip => '刷新自动化列表';

  @override
  String get autoNewBtn => '新建自动化';

  @override
  String get autoEmptyTitle => '安排定时自动化任务';

  @override
  String get autoEmptyWriteDesc => '让受控主机按计划在后台运行巡检或简报，点击下方模板可一键预填表单';

  @override
  String get autoEmptyReadOnlyDesc => '当前节点暂未配置自动化任务（当前账号为只读权限）';

  @override
  String get autoCreateBlankBtn => '从空白自定义创建';

  @override
  String get autoBadgeEnabled => '已启用';

  @override
  String get autoBadgeDisabled => '未启用';

  @override
  String autoRecentRunStatus(String time, String outcome) {
    return '最近: $time · $outcome';
  }

  @override
  String get autoRunOk => '成功';

  @override
  String get autoRunFail => '失败';

  @override
  String get autoStatusHealthy => '状态: 正常';

  @override
  String get autoStatusStartFailed => '启动失败';

  @override
  String autoWorkspaceChip(String name) {
    return '工作区: $name';
  }

  @override
  String autoGrantsChip(int count) {
    return '权限 ×$count';
  }

  @override
  String get autoNoSessionYet => '暂无会话';

  @override
  String get autoLatestSession => '最近会话';

  @override
  String get autoRunNowBtn => '立即运行';

  @override
  String autoHistoryTab(int count) {
    return '运行历史 ($count)';
  }

  @override
  String get autoLogsTab => '调度日志';

  @override
  String get autoNoHistory => '尚无历史执行记录';

  @override
  String get autoOpenSessionLink => '打开会话 →';

  @override
  String get autoNoLogs => '暂无调度日志';

  @override
  String get autoFormValidationRequired => '请填写任务名称、任务 ID 与执行指令 Prompt';

  @override
  String get autoFormValidationCron => 'Cron 表达式必须包含 5 个字段（分 时 日 月 周）';

  @override
  String autoFormEditTitle(String name) {
    return '编辑自动化：$name';
  }

  @override
  String get autoFormNewTitle => '新建自动化任务';

  @override
  String get autoFormTemplatesTitle => '快捷模板（点击一键预填）';

  @override
  String get autoFormNameLabel => '任务名称 *';

  @override
  String get autoFormIdLabel => '任务 ID (kebab-case) *';

  @override
  String get autoFormIdImmutableHelper => '已有任务 ID 不可修改';

  @override
  String get autoFormIdPatternHelper => '仅限小写字母、数字、- 和 _';

  @override
  String get autoFormDescLabel => '简介说明（可选）';

  @override
  String get autoFormCronHeader => '调度频率 (Cron)';

  @override
  String get autoFormCadenceHourly => '每小时';

  @override
  String get autoFormCadenceDaily => '每天';

  @override
  String get autoFormCadenceWeekly => '每周';

  @override
  String get autoFormCadenceCustom => '自定义 Cron';

  @override
  String get autoFormMinuteLabel => '每小时第几分钟 (0-59)';

  @override
  String get autoFormHoursMultiLabel => '执行小时（可用逗号分隔多个，如 9,21）';

  @override
  String get autoFormWeekdayLabel => '星期';

  @override
  String get autoFormWeekdayMon => '每周一';

  @override
  String get autoFormWeekdayFri => '每周五';

  @override
  String get autoFormWeekdayWorkdays => '工作日 (周一至五)';

  @override
  String get autoFormWeekdaySun => '每周日';

  @override
  String get autoFormHourLabel => '小时 (0-23)';

  @override
  String get autoFormCronExprLabel => '5 段 Cron 表达式';

  @override
  String get autoFormTzLabel => 'IANA 时区';

  @override
  String get autoFormPromptLabel => '执行指令 Prompt *';

  @override
  String get autoFormWsLabel => '关联工作区路径（可选）';

  @override
  String get autoFormPermNotice => '说明：保存编辑时会无损保留原有 agent_permissions 授权规则。';

  @override
  String get portalStatusSendingText => '发送文字中';

  @override
  String portalStatusTextDelivered(String node) {
    return '文字已送达 $node';
  }

  @override
  String get portalStatusTextFailed => '文字发送失败';

  @override
  String portalStatusDropChooseTarget(int count) {
    return '选择目标接收 $count 个文件';
  }

  @override
  String get portalErrFileTooLarge => '超过网关/CF单文件上限(100MB)';

  @override
  String portalErrNodeOffline(int code) {
    return '对端节点超时/离线($code)';
  }

  @override
  String get portalErrTimeout => '网络传输超时';

  @override
  String portalStatusQueued(int count) {
    return '已入队等待 (+$count)';
  }

  @override
  String portalStatusSendingPct(int pct) {
    return '直传中 $pct%';
  }

  @override
  String get portalStatusLocalFilesOnly => '仅支持本地文件';

  @override
  String portalStatusSendingFile(String name) {
    return '发送 $name';
  }

  @override
  String portalStatusDeliveredCount(int count) {
    return '已送达 $count 个文件';
  }

  @override
  String get portalStatusDeliveredDir => '已送达接收目录';

  @override
  String portalStatusPartialFail(int ok, int fail) {
    return '$ok成功 $fail失败';
  }

  @override
  String get portalStatusTransferFailed => '传送失败';

  @override
  String get portalStatusDropHint => '拖入后选节点';

  @override
  String get portalMenuExpandConsole => '展开完整控制台';

  @override
  String get portalMenuOpenInbox => '打开文件接收目录';

  @override
  String get portalMenuViewLogs => '查看传送日志';

  @override
  String get portalMenuExpressOn => '✓ 拖入直接发送至目标节点';

  @override
  String get portalMenuExpressOff => '拖入时先选择目标节点';

  @override
  String get portalMenuAutoCopyText => '收到文字自动写入剪贴板';

  @override
  String get portalMenuTrayOnly => '关闭前端（仅留托盘守护）';

  @override
  String portalTextInputHint(String target) {
    return '输入发往 $target 的文字...';
  }

  @override
  String get portalTargetFallback => '目标节点';

  @override
  String get portalClipboardEmpty => '剪贴板为空';

  @override
  String get portalSendClipboardBtn => '传剪贴板';

  @override
  String get portalLogsTitle => '传送日志';

  @override
  String get portalOpenDirShort => '打开目录';

  @override
  String get portalMarkAllRead => '全部已读';

  @override
  String get portalNoLogs => '暂无传送记录';

  @override
  String get portalLogFailBadge => '失败';

  @override
  String get portalCopiedText => '已复制文字';

  @override
  String get portalLocateBtn => '定位';

  @override
  String get portalUnselectedNode => '未选节点';

  @override
  String get portalSendHere => '传送至此';

  @override
  String get portalOpenInboxBtn => '打开接收目录';

  @override
  String get settingsConnectLocalForDirErr => '请先连接本机节点后再修改目录';

  @override
  String get settingsInboxResetToast => '已恢复默认文件接收目录';

  @override
  String get settingsInboxUpdatedToast => '默认接收目录已更新并即时生效';

  @override
  String settingsInboxUpdateErr(String error) {
    return '更新接收目录失败: $error';
  }

  @override
  String settingsGithubUnreachable(String error) {
    return '暂未连接到 GitHub Releases：$error';
  }

  @override
  String settingsCheckUpdateErr(String error) {
    return '检查版本失败: $error';
  }

  @override
  String get settingsDownloadingWinUpdate => '正在下载 Windows 更新包...';

  @override
  String get settingsDownloadingAppUpdate => '正在下载新版安装包...';

  @override
  String get settingsDownloadAppErr => '下载安装包失败，可尝试使用浏览器下载';

  @override
  String get settingsAutoUpdateStarted => '已启动自动更新，应用将关闭并在替换完成后自动重启';

  @override
  String get settingsAutoUpdateErr => '启动自动更新失败，可点击「浏览器下载」手动覆盖';

  @override
  String get settingsInstallerLaunched => '已拉起系统安装界面，请按提示完成覆盖升级';

  @override
  String get settingsInstallerErr => '拉起安装器失败，可点击「浏览器下载」手动安装';

  @override
  String get settingsUnknownSourcesHint => '请先开启「允许安装未知应用」权限，返回后再次点击「立即安装」';

  @override
  String get settingsBrowserDownloadBtn => '浏览器下载';

  @override
  String settingsUserPermsSaved(String user) {
    return '已保存 $user 的节点权限';
  }

  @override
  String settingsUserKicked(String user, int count) {
    return '已踢下线 $user（撤销 $count 个会话）';
  }

  @override
  String settingsOpFailed(String error) {
    return '操作失败: $error';
  }

  @override
  String get settingsCreateUserTitle => '新建网关用户';

  @override
  String get settingsCreateUserUsername => '用户名（如 guest）';

  @override
  String get settingsCreateUserDisplay => '显示名称（可选）';

  @override
  String get settingsCreateUserPass => '初始密码（至少 8 位）';

  @override
  String get settingsCreateUserRole => '角色';

  @override
  String get settingsRoleMember => 'member（普通用户）';

  @override
  String get settingsRoleAdmin => 'admin（管理员）';

  @override
  String get settingsCreateUserValidation => '请填写用户名且密码至少 8 位';

  @override
  String settingsCreateUserErr(String error) {
    return '创建失败: $error';
  }

  @override
  String get settingsCreateBtn => '创建';

  @override
  String get settingsNodeTooOldCheck =>
      '该节点版本过旧，尚未支持远程更新（请先在该电脑运行一次 update_windows_agent.ps1）';

  @override
  String settingsCheckFailed(String error) {
    return '检查失败: $error';
  }

  @override
  String get settingsNodeUpdateSent => '节点更新指令已发送';

  @override
  String settingsNodeRestartingUpdate(String name) {
    return '$name 正在重启升级...';
  }

  @override
  String get settingsNodeUpdateNotRun => '更新未执行';

  @override
  String get settingsNodeTooOldUpdate => '该节点版本过旧，请先手动更新一次';

  @override
  String settingsNodeUpdateErr(String error) {
    return '更新失败: $error';
  }

  @override
  String get settingsNotifyMinRunErr => '完成提醒阈值需在 0–3600 秒之间';

  @override
  String get settingsNotifyAskDelayErr => '交互选项延迟阈值需在 1–600 秒之间';

  @override
  String get settingsNotifySavedPersisted => '通知配置已保存并热生效';

  @override
  String get settingsNotifySavedMem => '通知配置已在内存生效';

  @override
  String settingsNotifySaveErr(String error) {
    return '保存通知配置失败: $error';
  }

  @override
  String settingsNotifyChannelErr(String error) {
    return '切换通知通道失败: $error';
  }

  @override
  String get settingsTestNotifySent => '测试通知已发送';

  @override
  String get settingsTestNotifyFail => '测试通知发送失败';

  @override
  String settingsTestNotifyErr(String error) {
    return '测试通知失败: $error';
  }

  @override
  String get settingsSummaryDesktopCapsule => '传送门小胶囊 · 接收目录';

  @override
  String get settingsSummaryDesktopTray => '托盘守护 · 接收目录';

  @override
  String settingsSummaryNodePowerArmed(String node, String action) {
    return '$node · 已预约$action';
  }

  @override
  String get settingsSummaryNodePowerFallback => '电源与节点';

  @override
  String get settingsSummaryNotifyChecking => '通知检查中';

  @override
  String get settingsSummaryNotifyOff => '未开启通知';

  @override
  String get settingsSummaryAssistant => 'API 额度 · WebClass · 多邮箱配置';

  @override
  String settingsSummaryAbout(String name, String ver, String updateBadge) {
    return '$name · v$ver$updateBadge';
  }

  @override
  String get settingsHasNewVersionBadge => ' · 有新版本';

  @override
  String get settingsCloseTip => '关闭设置';

  @override
  String get settingsBackCatTip => '返回分类列表';

  @override
  String get settingsBackTip => '返回';

  @override
  String get settingsSplashAnimTitle => '启动开屏动画';

  @override
  String get settingsScaleCompact => '紧凑 85%';

  @override
  String get settingsScaleStandard => '标准 100%';

  @override
  String get settingsScaleComfort => '舒适 115%';

  @override
  String get settingsScaleLarge => '大号 130%';

  @override
  String get settingsWebZoomHint =>
      'Web 端支持 Ctrl + 滚轮、Ctrl + / - 快捷缩放，Ctrl + 0 恢复默认';

  @override
  String get settingsAndroidWidgetTitle => 'Android 桌面小组件';

  @override
  String get settingsWidgetRefreshedToast => '已触发桌面小组件刷新';

  @override
  String get settingsWidgetRefreshBtn => '立即刷新';

  @override
  String get settingsWidgetClockFont => '桌面时钟字体';

  @override
  String settingsWidgetPinnedCount(int count, int max) {
    return '已关注的桌面会话 ($count/$max)';
  }

  @override
  String get settingsWidgetEmpty => '暂未固定会话';

  @override
  String get settingsMoveUpTip => '上移';

  @override
  String get settingsMoveDownTip => '下移';

  @override
  String get settingsUnpinTip => '移除关注';

  @override
  String get settingsBatteryOptTitle => '后台保活 / 忽略电池优化';

  @override
  String get settingsBatteryAllowed => '已放行';

  @override
  String get settingsBatteryGoSet => '去设置';

  @override
  String get settingsCloseWindowAsk => '每次询问';

  @override
  String get settingsCloseWindowTray => '仅留托盘';

  @override
  String get settingsComposerSection => '消息与输入';

  @override
  String get settingsRunningSendPolicy => '运行中发送策略';

  @override
  String get settingsSendShortcutTitle => '发送快捷键';

  @override
  String get settingsShortcutCtrlEnter => 'Ctrl+Enter 发送 / Enter 换行';

  @override
  String get settingsShortcutEnter => 'Enter 发送 / Shift+Enter 换行';

  @override
  String get settingsNodeUpdateSection => '节点版本与远程自更新';

  @override
  String get settingsNoRegisteredNodes => '暂无已注册节点';

  @override
  String get settingsNodeVersionUnknown => '旧版 / 未知';

  @override
  String get settingsCheckingBtn => '检查中...';

  @override
  String get settingsCheckUpdateBtn => '检查更新';

  @override
  String get settingsUpdatingBtn => '更新中...';

  @override
  String get settingsForceUpdateBtn => '强制更新';

  @override
  String get settingsOneClickUpdateBtn => '一键更新';

  @override
  String get settingsUserMgmtSection => '用户与权限管理';

  @override
  String get settingsRefreshUsersTip => '刷新用户列表';

  @override
  String get settingsNewUserBtn => '新建用户';

  @override
  String get settingsNoManageableUsers => '暂无可管理用户';

  @override
  String settingsDefaultNodePrefix(String node) {
    return '默认: $node';
  }

  @override
  String get settingsCollapseBtn => '收起';

  @override
  String get settingsEditPermsBtn => '编辑权限';

  @override
  String get settingsPermRead => '读';

  @override
  String get settingsPermWrite => '写';

  @override
  String get settingsPermDelete => '删';

  @override
  String get settingsDefaultBadge => '默认';

  @override
  String get settingsKickBtn => '强制踢下线';

  @override
  String get settingsSavePermsBtn => '保存权限';

  @override
  String get settingsGatewaySection => '网关连接';

  @override
  String get settingsSaveUrlBtn => '保存地址';

  @override
  String get settingsDirectUrlHint =>
      'http://192.168.1.10:8768 或 Tailscale 直连地址（可选）';

  @override
  String get settingsNotifySection => '任务通知';

  @override
  String get settingsSendingBtn => '发送中...';

  @override
  String get settingsTestBtn => '测试';

  @override
  String settingsNotifyThresholdSummary(int min, int ask) {
    return '完成 ≥ ${min}s / 确认超时 ≥ ${ask}s';
  }

  @override
  String get settingsNotifyMinRunLabel => '完成提醒阈值 (秒)';

  @override
  String get settingsNotifyAskDelayLabel => '选项等待延迟 (秒)';

  @override
  String get settingsSaveNotifyBtn => '保存通知配置';

  @override
  String get settingsRoleAdminLabel => '管理员';

  @override
  String get settingsRoleMemberLabel => '成员';

  @override
  String get settingsCurrentAccountSection => '当前账号';

  @override
  String get settingsAppUpdateSection => '应用版本与更新';

  @override
  String settingsCurrentVersionLabel(String ver) {
    return '当前版本 v$ver';
  }

  @override
  String get settingsUpToDate => '已是最新';

  @override
  String settingsNewVersionFound(String ver, String size) {
    return '发现新版本 v$ver$size';
  }

  @override
  String get settingsUpdateNowRestart => '立即更新并重启';

  @override
  String get settingsDownloadAndUpdate => '下载并更新';

  @override
  String get settingsInstallNow => '立即安装';

  @override
  String get settingsDownloadAndInstall => '下载并安装';

  @override
  String get settingsIgnoreVersion => '忽略此版本';

  @override
  String settingsPowerBusyRunning(int count) {
    return '$count 个运行中会话';
  }

  @override
  String settingsPowerBusyApprovals(int count) {
    return '$count 个待审批';
  }

  @override
  String settingsPowerBusyQueued(int count) {
    return '$count 条排队消息';
  }

  @override
  String settingsPowerConfirmTitle(String action, String node) {
    return '立即$action $node？';
  }

  @override
  String settingsPowerBusyWarning(String details) {
    return '警告：检测到 $details，立即执行将中断任务。';
  }

  @override
  String settingsPowerConfirmRebootDesc(String node) {
    return '确认后将在约 5 秒后重启 $node。';
  }

  @override
  String settingsPowerConfirmShutdownDesc(String node) {
    return '确认后将在约 5 秒后关闭 $node。';
  }

  @override
  String settingsPowerConfirmBtn(String action) {
    return '确认立即$action';
  }

  @override
  String settingsPowerSentToast(String node, String action) {
    return '已向 $node 下发立即$action指令（约 5 秒后执行）';
  }

  @override
  String get settingsPowerActionSleep => '睡眠';

  @override
  String get settingsPowerSection => '节点电源控制';

  @override
  String settingsPowerGatewayUnsupported(String node) {
    return '网关宿主机（$node）不支持远程电源控制';
  }

  @override
  String settingsPowerReadOnly(String node) {
    return '当前账号对 $node 为只读权限';
  }

  @override
  String get settingsPowerNotEnabled => '该节点未开启远程电源控制';

  @override
  String get settingsPowerCancelArm => '取消预约';

  @override
  String get settingsPowerSubmitting => '提交中...';

  @override
  String settingsPowerEnableAfter(String action) {
    return '开启完成后$action';
  }

  @override
  String get settingsPowerImmediateTitle => '立即电源操作';

  @override
  String get settingsPowerImmediateReboot => '立即重启';

  @override
  String get settingsPowerImmediateShutdown => '立即关机';

  @override
  String get settingsPortalSection => '传送门与跨节点文件接收';

  @override
  String get settingsPortalInboxCustom => '已自定义';

  @override
  String get settingsPortalInboxDefault => '默认目录';

  @override
  String get settingsPortalCopiedDir => '已复制接收目录路径';

  @override
  String get settingsPortalNoLocalDir => '未检测到本地目录';

  @override
  String get settingsPortalOpenFolder => '打开文件夹';

  @override
  String get settingsPortalChangeDir => '更改目录';

  @override
  String get settingsPortalLogTitle => '跨节点传送日志';

  @override
  String settingsPortalLogCount(int count) {
    return '共 $count 条记录';
  }

  @override
  String get settingsPortalViewLogsBtn => '查看传送日志';

  @override
  String get settingsPortalConnectForLogs => '请先连接本机节点后再查看日志';

  @override
  String settingsPortalLoadLogsErr(String error) {
    return '加载日志失败: $error';
  }

  @override
  String get settingsPortalClearLogsTip => '清空历史记录';

  @override
  String get settingsPortalClearLogsTitle => '清空传送日志？';

  @override
  String get settingsPortalClearLogsBody => '仅清空历史记录，不会删除已接收的本地文件。';

  @override
  String get settingsPortalFilterAll => '全部';

  @override
  String get settingsPortalFilterReceived => '收到';

  @override
  String get settingsPortalFilterSent => '发出';

  @override
  String get settingsPortalNoLogs => '暂无跨节点传送记录';

  @override
  String get settingsPortalBadgeFail => '✕ 失败';

  @override
  String get settingsPortalBadgeSent => '↑ 发出';

  @override
  String get settingsPortalBadgeRecv => '↓ 收到';

  @override
  String settingsPortalErrReason(String reason) {
    return '原因: $reason';
  }

  @override
  String get settingsPortalCopiedText => '已复制文字内容';

  @override
  String get settingsPortalLocateFile => '定位文件';

  @override
  String get settingsPortalCopyText => '复制文字';

  @override
  String get errUnauthorized => '登录已过期或未授权，请重新登录';

  @override
  String get errForbidden => '当前账号无权执行此操作';

  @override
  String get errNotFound => '目标资源不存在或已被移除';

  @override
  String get errBinaryFile => '二进制文件不支持文本查看';

  @override
  String get errNodeOffline => '目标节点离线或网关暂不可达';

  @override
  String get errTimeout => '请求超时，请检查网络连接后重试';

  @override
  String get errNetwork => '网络连接异常，请检查网关地址与网络';

  @override
  String get errUnknown => '请求失败，请稍后重试';

  @override
  String get accentNameNordAmber => '麦芒柔金';

  @override
  String get accentNameTeal => '霜雪湖蓝';

  @override
  String get accentNameBlue => '雾霾天青';

  @override
  String get settingsPowerNoNode => '请先选择可用节点';

  @override
  String get settingsNodeUpdateNotGit => '当前节点不是 git 仓库部署，暂不支持远程自更新';

  @override
  String settingsNodeUpdatePortableIdle(String version) {
    return 'Windows 一体化便携版 v$version（点击检查更新）';
  }

  @override
  String settingsNodeUpdatePortableUpToDate(String version) {
    return '当前便携版 v$version 已是最新';
  }

  @override
  String settingsNodeUpdatePortableNoAsset(String version) {
    return '发现新版本 v$version，但缺少 Windows 压缩包';
  }

  @override
  String settingsNodeUpdatePortableAvailable(String version) {
    return '发现 Windows 新版本 v$version，可一键远程自更新';
  }

  @override
  String get settingsNodeUpdateDirty => '检测到工作区存在未提交改动，已锁定自动更新以防覆盖本地代码';

  @override
  String get settingsNodeUpdateUpToDate => '当前已是最新版本';

  @override
  String settingsNodeUpdateBehindRunning(int behind, int running) {
    return '发现 $behind 个新提交，但当前有 $running 个会话正在运行';
  }

  @override
  String settingsNodeUpdateBehindReady(int behind) {
    return '发现 $behind 个新提交，可一键更新';
  }

  @override
  String get onboardingEntryLabel => '新手引导';

  @override
  String get onboardingSettingsTitle => '新手使用向导';

  @override
  String get onboardingSettingsSubtitle =>
      '查看虚拟内网组网（Tailscale / ZeroTier 等）、节点接入与核心功能说明';

  @override
  String get onboardingSettingsAction => '打开向导';

  @override
  String get onboardingSkip => '跳过';

  @override
  String get onboardingPrev => '上一步';

  @override
  String get onboardingNext => '下一步';

  @override
  String get onboardingDone => '开始使用';

  @override
  String get onboardingCopiedToast => '命令已复制';

  @override
  String get onboardingCrumbSingle => '单机使用';

  @override
  String get onboardingCrumbMulti => '多机协同';

  @override
  String get onboardingCrumbWin => 'Windows';

  @override
  String get onboardingCrumbLinux => 'Linux';

  @override
  String get onboardingCrumbIde => '桌面 IDE';

  @override
  String get onboardingCrumbCli => 'CLI';

  @override
  String get onboardingS1Title => '选择部署方式';

  @override
  String get onboardingS1Sub => '本应用需要运行 Gateway（网关）服务，但单台电脑无需额外服务器：';

  @override
  String get onboardingS1SingleTitle => '单机使用';

  @override
  String get onboardingS1SingleBadge => '1 台电脑';

  @override
  String get onboardingS1SingleDesc => '同一台电脑同时运行 Gateway 与节点，通过虚拟内网或局域网直连。';

  @override
  String get onboardingS1MultiTitle => '多机协同';

  @override
  String get onboardingS1MultiBadge => '多台电脑';

  @override
  String get onboardingS1MultiDesc => '一台常开电脑跑总网关，其余电脑安装节点端通过 6 位配对码接入。';

  @override
  String get onboardingS2Title => '选择系统与引擎';

  @override
  String get onboardingS2Sub => '选择你要远程控制的电脑环境：';

  @override
  String get onboardingS2OsLabel => '操作系统';

  @override
  String get onboardingS2WinTitle => 'Windows';

  @override
  String get onboardingS2WinBadge => '托盘节点 App';

  @override
  String get onboardingS2WinDesc => '提供独立托盘程序，图形化配对与一键启动。';

  @override
  String get onboardingS2LinuxTitle => 'Linux';

  @override
  String get onboardingS2LinuxBadge => 'CLI + systemd';

  @override
  String get onboardingS2LinuxDesc => '无独立托盘 App，命令行配对并作为后台服务运行。';

  @override
  String get onboardingS2MacNote => '注：暂不支持控制 macOS 宿主机。';

  @override
  String get onboardingS2EngLabel => 'Antigravity 引擎';

  @override
  String get onboardingS2IdeTitle => '桌面 IDE';

  @override
  String get onboardingS2IdeBadge => 'Windows 推荐';

  @override
  String get onboardingS2IdeDesc => '接管桌面版 Antigravity（--engine ide）。';

  @override
  String get onboardingS2CliTitle => 'CLI 命令行';

  @override
  String get onboardingS2CliBadge => 'Linux 推荐';

  @override
  String get onboardingS2CliDesc => '无需桌面环境，后台托管 agy 进程（--engine cli）。';

  @override
  String get onboardingS3Title => '接入步骤';

  @override
  String get onboardingPlanNetTitle => '1. 网络与网关设置';

  @override
  String get onboardingPlanNetDesc =>
      '使用 Tailscale / ZeroTier / EasyTier 等虚拟内网组网（http://<内网IP>:8768），进阶用户也可自建私有中继（Moon / DERP）；如有自有域名，配置反代后可在登录页展开「配置网关地址」填入。（如手机连不上请放行 8768/8765 端口）';

  @override
  String get onboardingPlanGwTitle => '2. 创建账号并启动 Gateway';

  @override
  String get onboardingPlanGwDesc => '先创建首个管理员账号，再在本机启动网关（:8768）：';

  @override
  String get onboardingPlanWinSingleTitle => '3. 启动托盘节点 App 并登录';

  @override
  String onboardingPlanWinSingleDesc(String engine) {
    return '运行 Windows 托盘节点端（$engine），在登录页填入网关地址并完成登录。（若需远程切换官方账号，还需安装 agy CLI）';
  }

  @override
  String get onboardingPlanLinuxSingleTitle => '2. 创建账号并启动网关与节点';

  @override
  String get onboardingPlanLinuxSingleDesc =>
      '先创建管理员账号，再启动网关与节点（建议配合 systemd 常驻）：';

  @override
  String get onboardingPlanLinuxSingleLoginTitle => '3. 登录使用';

  @override
  String get onboardingPlanLinuxSingleLoginDesc => '在登录页填入网关地址即可登录。';

  @override
  String get onboardingPlanCodeTitle => '2. 生成 6 位配对码';

  @override
  String get onboardingPlanCodeDesc => '登录总网关后，在「设置 → 节点与电源」生成 6 位配对码。';

  @override
  String get onboardingPlanWinMultiTitle => '3. Windows 托盘节点配对';

  @override
  String onboardingPlanWinMultiDesc(String engine) {
    return '在目标 Windows 运行托盘节点 App（$engine），填入网关地址与 6 位码即可上线。（若需远程切换官方账号，还需安装 agy CLI）';
  }

  @override
  String get onboardingPlanLinuxPairTitle => '2. Linux 终端配对';

  @override
  String get onboardingPlanLinuxPairDesc => '在设置生成 6 位配对码后，在目标 Linux 执行：';

  @override
  String get onboardingPlanLinuxStartTitle => '3. 启动 Linux 节点';

  @override
  String get onboardingPlanLinuxStartDesc => '启动节点服务（建议 systemd 常驻）：';

  @override
  String get onboardingS4Title => '核心功能速览';

  @override
  String get onboardingS4Sub => '登录后即可使用以下常用入口：';

  @override
  String get onboardingS4ChatTitle => '对话与审批';

  @override
  String get onboardingS4ChatDesc => '支持 / 快捷指令、@ 引用文件、工具执行审批与「回退 / 重做」。';

  @override
  String get onboardingS4WsTitle => '右侧工作区';

  @override
  String get onboardingS4WsDesc => '集成文件预览、Diff 变更评审、远程终端与不打断主对话的「顺便问 (/btw)」。';

  @override
  String get onboardingS4PortalTitle => '传送门（桌面端）';

  @override
  String get onboardingS4PortalDesc => '边缘悬浮胶囊支持跨节点拖拽传文件与快传文字。';

  @override
  String get onboardingS2Prereq =>
      '前置：目标机需已安装并登录 Antigravity（IDE 需保持打开，CLI 需先登录）。';

  @override
  String get onboardingWinCliBtn => '拉起会话检测 / 安装 agy CLI（可选）';

  @override
  String get onboardingWinCliPrompt =>
      '请帮我检测当前 Windows 环境是否已安装 Antigravity CLI（agy / agy.exe）并加入 PATH。如未安装，请引导或自动下载安装并验证 agy --version；如已安装，请汇报当前版本与登录状态。';

  @override
  String get hubNoNodesTitle => '尚未接入任何节点';

  @override
  String get hubNoNodesDesc => '在电脑上启动节点端并通过 6 位配对码接入后，即可开始远程协同。';

  @override
  String get hubNoNodesPairBtn => '去设置配对节点';

  @override
  String get onboardingAccountTitle => '设置网关管理员账号';

  @override
  String get onboardingAccountSub => '仅用于本地生成下一步的建号命令，不会上传或保存；如已有账号可直接下一步。';

  @override
  String get onboardingAccountUserLabel => '管理员用户名';

  @override
  String get onboardingAccountPassLabel => '管理员密码';

  @override
  String get onboardingAccountPassHint => '输入密码，或点右侧生成';

  @override
  String get onboardingAccountGenPass => '随机生成';

  @override
  String get onboardingBootstrapLockedTitle => '初始管理员已创建';

  @override
  String get onboardingBootstrapLockedDesc =>
      '网关已完成初始化，无法再通过新手引导创建管理员账号。如需新增账号，请使用管理员账号登录后前往「设置 → 节点与电源 → 用户管理」。';

  @override
  String get onboardingBootstrapSubmitBtn => '创建初始管理员并登录';

  @override
  String get loginBootstrapBannerBtn => '首次部署？创建初始管理员账号';

  @override
  String get settingsRenameNodeTitle => '修改节点名称';

  @override
  String get settingsRenameNodeLabel => '节点名称';

  @override
  String get settingsRenameNodeEmptyErr => '节点名称不能为空';

  @override
  String settingsRenameNodeErr(String error) {
    return '修改节点名称失败：$error';
  }

  @override
  String get settingsRenameNodeDone => '节点名称已更新';

  @override
  String get settingsEditProfileBtn => '编辑账号';

  @override
  String get settingsEditProfileTitle => '编辑当前账号';

  @override
  String get settingsEditProfileEmptyErr => '用户名不能为空';

  @override
  String settingsEditProfileErr(String error) {
    return '更新账号失败：$error';
  }

  @override
  String get settingsEditProfileDone => '账号信息已更新';

  @override
  String get settingsChangePassBtn => '修改密码';

  @override
  String get settingsChangePassTitle => '修改当前账号密码';

  @override
  String get settingsCurrentPassLabel => '当前密码';

  @override
  String get settingsNewPassLabel => '新密码（至少 8 位）';

  @override
  String get settingsConfirmPassLabel => '确认新密码';

  @override
  String get settingsPassMinLenErr => '密码长度至少需要 8 位';

  @override
  String get settingsPassMismatchErr => '两次输入的新密码不一致';

  @override
  String settingsChangePassErr(String error) {
    return '修改密码失败：$error';
  }

  @override
  String get settingsChangePassDone => '密码已修改，其他设备会话已退出';

  @override
  String get settingsResetPassBtn => '重置密码';

  @override
  String settingsResetPassTitle(String username) {
    return '重置 $username 的密码';
  }

  @override
  String settingsResetPassErr(String error) {
    return '重置密码失败：$error';
  }

  @override
  String settingsResetPassDone(String username) {
    return '已重置 $username 的密码';
  }

  @override
  String get settingsGatewayUpdateTitle => '网关自更新';

  @override
  String get settingsGatewayApplyBtn => '一键更新网关';

  @override
  String get settingsGatewayIdleHint => '点击「检查更新」获取最新 Release 网关更新包';

  @override
  String get settingsGatewayForceTitle => '强制更新网关？';

  @override
  String get settingsGatewayForceDesc =>
      '当前仍有运行中的会话，强制重启网关会短暂断开连接（约 2 秒后自动恢复）。';

  @override
  String settingsGatewayUpdateErr(String error) {
    return '网关更新操作失败：$error';
  }

  @override
  String get settingsGatewayAutoTitle => '闲时自动更新';

  @override
  String get settingsGatewayAutoDesc => '发现新版且所有节点连续 5 分钟无运行中会话时，自动拉取校验并重启生效。';

  @override
  String get settingsGatewayAutoOnToast => '已开启网关闲时自动更新';

  @override
  String get settingsGatewayAutoOffToast => '已关闭网关闲时自动更新';

  @override
  String get sidebarBatchSelect => '批量选择';

  @override
  String sidebarSelectedCount(int count) {
    return '已选 $count 项';
  }

  @override
  String get sidebarSelectAll => '全选';

  @override
  String get sidebarDeselectAll => '取消全选';

  @override
  String get sidebarSelectGroup => '全选本组';

  @override
  String get sidebarDeselectGroup => '取消本组';

  @override
  String get sidebarDone => '完成';

  @override
  String sidebarBatchArchiveBtn(int count) {
    return '归档 ($count)';
  }

  @override
  String sidebarBatchDeleteBtn(int count) {
    return '删除 ($count)';
  }

  @override
  String sidebarBatchDeleteTitle(int count) {
    return '永久删除 $count 个会话？';
  }

  @override
  String get sidebarBatchDeleteDesc => '此操作将从磁盘永久清除所选会话记录与附件，无法通过「已归档」恢复。';

  @override
  String sidebarBatchDeleteMore(int count) {
    return '……等共 $count 个会话';
  }

  @override
  String get hubArchiveFailedFallback => '归档失败';

  @override
  String hubBatchArchivedToast(int count) {
    return '已归档 $count 个会话';
  }

  @override
  String hubBatchRestoredToast(int count) {
    return '已恢复 $count 个会话';
  }

  @override
  String hubBatchDeletedToast(int count) {
    return '已永久删除 $count 个会话';
  }

  @override
  String get settingsInAppNotifySection => '应用内通知';

  @override
  String get settingsInAppTaskBannerTitle => '非焦点任务完成横幅';

  @override
  String get settingsInAppTaskBannerDesc => '查看其他会话时，后台任务完成后在顶部弹出横幅并支持一键跳转';

  @override
  String get settingsPreviewBtn => '预览';

  @override
  String get bannerTaskCompleted => '任务已完成';

  @override
  String get bannerViewBtn => '查看';

  @override
  String get bannerPreviewSampleTitle => '示例：后台代码分析与测试验证已完成';

  @override
  String get hubSplitToHorizontalTip => '切换为左右分屏';

  @override
  String get hubSplitToVerticalTip => '切换为上下分屏';

  @override
  String get hubSwapVerticalSplitTip => '互换上下窗格位置';

  @override
  String get chatMsgForkShort => '分叉';

  @override
  String get chatMsgForkedToast => '已分叉到新会话';

  @override
  String get chatMsgForkedSessionTitle => '分叉会话';

  @override
  String get chatPlanReviewTitle => '计划审阅';

  @override
  String get chatPlanProceed => '继续';

  @override
  String get chatPlanProceeded => '已继续';
}
