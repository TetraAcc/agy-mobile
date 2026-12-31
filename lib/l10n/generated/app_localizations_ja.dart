// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'AGY Remote';

  @override
  String zoomBadge(int percent) {
    return '表示倍率 $percent%';
  }

  @override
  String get langFollowSystem => 'システム設定に従う';

  @override
  String get langZh => '简体中文';

  @override
  String get langJa => '日本語';

  @override
  String get langEn => 'English';

  @override
  String get loginSubtitle => 'リモート協働ワークベンチ';

  @override
  String get loginUsernameLabel => 'ユーザー名';

  @override
  String get loginUsernameHint => 'ユーザー名を入力';

  @override
  String get loginPasswordLabel => 'パスワード';

  @override
  String get loginPasswordHint => 'パスワードを入力';

  @override
  String get loginServerLabel => 'ゲートウェイ URL';

  @override
  String get loginServerHint => 'https://your-gateway.example.com';

  @override
  String get loginServerShow => 'ゲートウェイ URL を設定';

  @override
  String get loginServerHide => 'ゲートウェイ URL を隠す';

  @override
  String get loginButton => 'サインイン';

  @override
  String get loginLoggingIn => 'サインイン中...';

  @override
  String get loginSwitchLanguage => '言語を切り替え';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsCatGeneral => '一般';

  @override
  String get settingsCatDesktop => 'デスクトップとファイル転送';

  @override
  String get settingsCatNode => 'ノードと電源';

  @override
  String get settingsCatNetwork => '接続と通知';

  @override
  String get settingsCatAssistant => 'パーソナルアシスタント';

  @override
  String get settingsCatAccount => 'アカウントとバージョン情報';

  @override
  String get settingsLanguageTitle => '表示言語';

  @override
  String get settingsThemeTitle => '外観モード';

  @override
  String get settingsThemeSystem => 'システム';

  @override
  String get settingsThemeLight => 'ライト';

  @override
  String get settingsThemeDark => 'ダーク';

  @override
  String get settingsAccentTitle => 'アクセントカラー';

  @override
  String get settingsFontModeTitle => 'フォント設定';

  @override
  String get settingsFontModeUnified => '統一';

  @override
  String get settingsFontModeMix => '使い分け';

  @override
  String get settingsFontGlobalLabel => '統一フォント（日本語 / 英語 / 数字）';

  @override
  String get settingsFontPrimaryLabel => 'メインフォント（日本語 / 中国語）';

  @override
  String get settingsFontLatinLabel => 'サブフォント（英語 / 数字）';

  @override
  String get settingsFontScaleLabel => 'UI 文字サイズ';

  @override
  String get settingsRestoreDefault => 'デフォルトに戻す';

  @override
  String get sidebarNewSession => '新しいセッション';

  @override
  String get sidebarReadOnlyNoCreate => '読み取り専用 (作成不可)';

  @override
  String get sidebarAssistant => 'アシスタント';

  @override
  String get sidebarAutomations => 'オートメーション';

  @override
  String get sidebarNodeCapabilities => 'ノードの機能';

  @override
  String get sidebarGroupByProject => 'プロジェクト別';

  @override
  String get sidebarGroupByActivity => '最近';

  @override
  String get sidebarPinned => 'ピン留め済み';

  @override
  String get sidebarRunning => '実行中';

  @override
  String get sidebarToday => '今日';

  @override
  String get sidebarLast7Days => '過去7日間';

  @override
  String get sidebarOlder => 'それ以前';

  @override
  String get sidebarArchived => 'アーカイブ済み';

  @override
  String get sidebarCollapse => 'サイドバーを折りたたむ';

  @override
  String get sidebarExpand => 'サイドバーを展開';

  @override
  String get sidebarSearchHint => 'セッションを検索...';

  @override
  String get sidebarIncludeArchived => 'アーカイブ含む';

  @override
  String get sidebarNewSessionInProject => 'このプロジェクトで新規セッション';

  @override
  String get sidebarSettings => '設定';

  @override
  String get workspaceSplitView => '分割';

  @override
  String get workspacePanel => 'ワークスペース';

  @override
  String get workspaceTabFiles => 'ファイル';

  @override
  String get workspaceTabReview => 'レビュー';

  @override
  String get workspaceTabTerminal => 'ターミナル';

  @override
  String get workspaceTabBtw => 'サイド';

  @override
  String get workspaceToggleExpand => 'ワークスペースを展開';

  @override
  String get workspaceToggleCollapse => 'ワークスペースを折りたたむ';

  @override
  String get btwTitle => 'サイド質問 (/btw)';

  @override
  String get btwEmptyTitle => 'サイド質問 (/btw)';

  @override
  String get btwEmptyDesc =>
      'メイン会話の実行を止めずに、ここやメイン入力欄の /btw から現在のコンテキストを踏まえた簡潔な回答を得られます。';

  @override
  String get btwHint => 'サイド質問を入力...';

  @override
  String get btwReadOnlyHint => '読み取り専用のため送信できません';

  @override
  String get btwNonNativeBanner => 'メイン会話を中断せず独立して実行されます';

  @override
  String get btwClear => 'クリア';

  @override
  String get btwThinkingLabel => '思考プロセス';

  @override
  String get btwThinkingStreaming => '回答を生成中...';

  @override
  String get btwGenerating => '生成中...';

  @override
  String get btwCopyToMain => 'メイン入力欄へ挿入';

  @override
  String get btwCopy => 'コピー';

  @override
  String get btwCopiedToast => '回答をコピーしました';

  @override
  String get btwStopTooltip => '生成を停止';

  @override
  String get btwBranchMenuTooltip => 'サイドスレッドを切り替え';

  @override
  String get btwNoBranches => 'スレッドはまだありません。質問すると新規作成されます';

  @override
  String get btwBranchNativeHint => 'ネイティブスレッド · 全コンテキスト継承';

  @override
  String btwBranchNewCount(int count) {
    return '新規スレッド ($count 件の履歴)';
  }

  @override
  String get btwNewBranchTooltip => '新規スレッド';

  @override
  String get btwDeleteBranchTooltip => '現在のスレッドを削除';

  @override
  String get commonCancel => 'キャンセル';

  @override
  String get commonConfirm => '確定';

  @override
  String get commonSave => '保存';

  @override
  String get commonDelete => '削除';

  @override
  String get commonClose => '閉じる';

  @override
  String get commonRetry => '再試行';

  @override
  String get commonCopy => 'コピー';

  @override
  String get commonRefresh => '更新';

  @override
  String get desktopCloseTitle => 'メインウィンドウを閉じる時';

  @override
  String get desktopCloseBody => 'タスクトレイに常駐し、このホストノードをオンラインに保ちます。動作を選択してください：';

  @override
  String get desktopCloseRemember => '選択を記憶する（設定 → デスクトップとファイル転送 で変更可能）';

  @override
  String get desktopCloseTrayOnly => 'トレイに常駐のみ';

  @override
  String get desktopCloseCapsule => '転送カプセルに折りたたむ';

  @override
  String get settingsAccentLabel => 'アクセントカラー';

  @override
  String get settingsFontSingleLabel => 'UIフォント';

  @override
  String get settingsFontDecreaseTooltip => '文字サイズを小さくする';

  @override
  String get settingsFontIncreaseTooltip => '文字サイズを大きくする';

  @override
  String settingsFontLoadNetworkError(String name) {
    return 'オフラインまたはゲートウェイ未接続のためフォント ($name) を取得できません。代替フォントを使用します';
  }

  @override
  String settingsFontLoadServerUnavailable(String name) {
    return 'サーバーにフォントファイル ($name) がありません。代替フォントを使用します';
  }

  @override
  String settingsFontLoadFailed(String name) {
    return 'フォントの読み込みに失敗しました ($name)。代替フォントを使用します';
  }

  @override
  String get fontNameSystem => 'システムゴシック';

  @override
  String get fontNameWenkai => '倉耳今楷';

  @override
  String get fontNamePixel => 'Fusion Pixel';

  @override
  String get fontNameSerif => '思源宋体';

  @override
  String get fontNameBizUdpGothic => 'BIZ UDPゴシック';

  @override
  String get fontNameShipporiMincho => 'しっぽり明朝';

  @override
  String get fontNameInter => 'Inter';

  @override
  String get fontNameMono => 'JetBrains Mono';

  @override
  String get fontNameLatinSystem => 'システム標準';

  @override
  String get accentNameEmerald => '抹茶グリーン';

  @override
  String get accentNameAmber => 'アプリコット';

  @override
  String get accentNameViolet => 'ラベンダー';

  @override
  String get accentNameSky => 'グレイシャーブルー';

  @override
  String get accentNameRose => 'サクラローズ';

  @override
  String get sidebarSecondaryPaneBadge => '右';

  @override
  String sidebarHistorySearchFailed(String error) {
    return '履歴検索に失敗しました: $error';
  }

  @override
  String get sidebarHistorySearching => '過去の履歴を検索中...';

  @override
  String sidebarHistorySearchedCount(int count) {
    return '$count 件のセッションを検索済み';
  }

  @override
  String get sidebarHistorySearchedPartial => '（一部）';

  @override
  String get sidebarSearchScopeHint => 'ローカル + 履歴本文検索';

  @override
  String sidebarSearchEmpty(String query) {
    return '「$query」を含むセッションや履歴は見つかりませんでした';
  }

  @override
  String sidebarSearchTitleHits(int count) {
    return 'セッションタイトル / プロジェクト ($count)';
  }

  @override
  String sidebarSearchBodyHits(int count) {
    return '会話履歴の一致 ($count)';
  }

  @override
  String get sidebarSearchTagSession => 'セッション';

  @override
  String get sidebarSearchTagUser => 'あなた';

  @override
  String get sidebarSearchTagAi => 'AI';

  @override
  String get sidebarUntitledSession => '無題のセッション';

  @override
  String sidebarRunningSessionsTooltip(int count) {
    return '実行中のセッションが $count 件あります';
  }

  @override
  String sidebarProjectRunningTooltip(int count) {
    return 'プロジェクト内に実行中のセッションが $count 件あります';
  }

  @override
  String get sidebarProjectsTitle => 'プロジェクト一覧';

  @override
  String get sidebarCopyProjectName => 'プロジェクト名をコピー';

  @override
  String get sidebarCopiedProjectName => 'プロジェクト名をコピーしました';

  @override
  String get sidebarSessionsTitle => 'セッション一覧';

  @override
  String get sidebarNoSessions => 'セッションがありません';

  @override
  String get sidebarCollapseSearch => '検索を閉じる';

  @override
  String get sidebarGlobalSearch => '全セッションを検索';

  @override
  String get sidebarOpenWorkspaceTooltip => 'ワークスペースを開く / 新規作成';

  @override
  String get sidebarSearchAllHint => 'タイトル、プロジェクト、過去の履歴を検索...';

  @override
  String get sidebarAccountFallback => 'アカウント';

  @override
  String get sidebarSwitchToLight => 'ライトモードに切り替え';

  @override
  String get sidebarSwitchToDark => 'ダークモードに切り替え';

  @override
  String get sidebarSettingsWithUpdate => '設定（新しいバージョンあり）';

  @override
  String get sidebarRefreshNodesQuota => 'ノードと利用枠を更新';

  @override
  String get sidebarSwitchAccount => 'アカウントを切り替え';

  @override
  String get sidebarRestartIde => 'IDE を再起動';

  @override
  String get sidebarNodeMenuTooltip => 'ノード・アカウント・IDE 設定';

  @override
  String get sidebarNoNodesAvailable => '利用可能なノードがありません';

  @override
  String get sidebarCollapseTokenDetails => 'トークン使用量の詳細を閉じる';

  @override
  String get sidebarCollapseQuotaDetails => 'モデル別利用枠の詳細を閉じる';

  @override
  String get sidebarExpandTokenDetails => 'クリックしてトークン使用量の詳細を表示';

  @override
  String get sidebarExpandQuotaDetails => 'クリックしてモデル別利用枠の詳細を表示';

  @override
  String sidebarTodayTokenOnly(String today) {
    return '今日 $today';
  }

  @override
  String sidebarTodayAndTotalToken(String today, String total) {
    return '今日 $today · 累計 $total';
  }

  @override
  String get sidebarFetchingQuota => '利用枠を取得中...';

  @override
  String get sidebarSyncQuotaHint => 'クリックしてリアルタイム利用枠を同期';

  @override
  String get sidebarTodayTokenTitle => '今日のトークン使用量';

  @override
  String get sidebarTotalTokenTitle => '累計トークン使用量';

  @override
  String get sidebarTokenInput => '入力';

  @override
  String get sidebarTokenCache => 'キャッシュ';

  @override
  String get sidebarTokenOutput => '出力';

  @override
  String sidebarTokenThinking(String count) {
    return '思考出力含む $count';
  }

  @override
  String sidebarTokenTurns(int count) {
    return '$count ターン';
  }

  @override
  String get sidebarQuotaGeminiSeries => 'Gemini シリーズ';

  @override
  String get sidebarQuotaLabel => '利用枠';

  @override
  String get sidebarQuotaWeeklyLabel => '週間枠';

  @override
  String get sidebarQuota5hLabel => '5時間枠';

  @override
  String get sidebarQuotaRefreshed => '更新済み';

  @override
  String sidebarQuotaResetDays(int days, int hours) {
    return '$days日$hours時間後にリセット';
  }

  @override
  String sidebarQuotaResetHours(int hours, int minutes) {
    return '$hours時間$minutes分後にリセット';
  }

  @override
  String sidebarQuotaResetMinutes(int minutes) {
    return '$minutes分後にリセット';
  }

  @override
  String get sidebarPinnedWidgetTooltip => 'ウィジェットに固定済み';

  @override
  String get sidebarJustNowRunning => 'たった今 · 実行中';

  @override
  String get sidebarPin => 'ピン留め';

  @override
  String get sidebarUnpin => 'ピン留め解除';

  @override
  String get sidebarArchive => 'アーカイブ';

  @override
  String get sidebarOpenSplit => '分割表示で開く';

  @override
  String get sidebarRename => '名前を変更';

  @override
  String get sidebarPinWidget => 'ウィジェットに固定';

  @override
  String get sidebarUnpinWidget => 'ウィジェットから解除';

  @override
  String get sidebarCopyTitle => 'タイトルをコピー';

  @override
  String get sidebarCopySessionId => 'セッション ID をコピー';

  @override
  String get sidebarSessionActionsTooltip => 'セッション操作';

  @override
  String get sidebarCopiedTitle => 'セッションタイトルをコピーしました';

  @override
  String get sidebarCopiedSessionId => 'セッション ID をコピーしました';

  @override
  String get sidebarArchiveConfirmTitle => 'セッションをアーカイブしますか？';

  @override
  String sidebarArchiveConfirmBody(String title) {
    return '「$title」をアーカイブしますか？\n一覧から非表示になりますが、「アーカイブ済み」からいつでもアーカイブ解除できます。';
  }

  @override
  String get sidebarArchiveConfirmBtn => 'アーカイブする';

  @override
  String get sidebarDeleteConfirmTitle => 'セッションを完全に削除しますか？';

  @override
  String sidebarDeleteConfirmBody(String title) {
    return '「$title」を完全に削除しますか？\n会話履歴と成果物は完全に消去され、復元できません。一時的に隠す場合は「アーカイブ」をご利用ください。';
  }

  @override
  String get sidebarDeleteConfirmBtn => '完全に削除';

  @override
  String get sidebarRenameEmptyError => 'セッションタイトルを入力してください';

  @override
  String get sidebarRenameTitle => 'セッション名を変更';

  @override
  String get sidebarRenameHint => '新しいセッションタイトルを入力';

  @override
  String get sidebarSaving => '保存中...';

  @override
  String archivedRestoredToast(String title) {
    return '「$title」のアーカイブを解除しました';
  }

  @override
  String get archivedTitle => 'アーカイブ済みセッション';

  @override
  String get archivedRefreshTooltip => 'アーカイブ一覧を更新';

  @override
  String get archivedSearchHint => 'アーカイブ済みのタイトルやプロジェクトを検索...';

  @override
  String get archivedEmpty => 'アーカイブ済みのセッションはありません';

  @override
  String get archivedNoMatch => '一致するアーカイブ済みセッションがありません';

  @override
  String get archivedRestoreBusy => '処理中';

  @override
  String get archivedRestoreBtn => 'アーカイブ解除';

  @override
  String get chatAttachmentFailed => 'アップロード失敗';

  @override
  String get chatAttachmentUploading => 'アップロード中...';

  @override
  String chatAttachmentReadySize(String sizeKb) {
    return '$sizeKb KB · 準備完了';
  }

  @override
  String get chatAttachmentReady => '準備完了';

  @override
  String get chatMentionAll => 'すべて';

  @override
  String get chatMentionFiles => 'ファイル';

  @override
  String get chatMentionSessions => 'セッション';

  @override
  String get chatMentionHint => 'ファイル名またはセッション名を入力してメンション';

  @override
  String chatMentionNoMatch(String query) {
    return '「$query」に一致する項目はありません';
  }

  @override
  String get chatInputConnectNodeHint => '先にホストノードへ接続してください...';

  @override
  String get chatInputReadOnlyHint => '現在のノードは読み取り専用です';

  @override
  String get chatInputRunningQueueHint => '実行中 — 入力内容はキューに追加されます...';

  @override
  String get chatInputRunningSteerHint => '実行中 — 入力内容は今すぐ送信されます...';

  @override
  String get chatInputCtrlEnterHint => 'Agent に指示を送信... (Ctrl+Enter で送信)';

  @override
  String get chatInputEnterHint => '指示を入力（Enter で送信、Shift + Enter で改行）';

  @override
  String get chatInputDefaultHint => 'Agent に指示を送信...';

  @override
  String chatModelPendingSwitch(String model) {
    return '次のメッセージから $model に切り替え';
  }

  @override
  String chatModelCurrentTooltip(String model) {
    return '現在のモデル: $model（クリックで切り替え）';
  }

  @override
  String get chatModelSelectTooltip => 'モデルを選択 / 切り替え';

  @override
  String chatModelSwitchChip(String model) {
    return '次→ $model';
  }

  @override
  String get chatModelSwitchLabel => 'モデル切替';

  @override
  String get chatSendCtrlEnterTooltip => '送信 (Ctrl+Enter)';

  @override
  String get chatSendTooltip => '送信';

  @override
  String get chatQueueTooltip => 'キューに追加';

  @override
  String get chatSteerTooltip => '今すぐ送信';

  @override
  String get chatStopTaskTooltip => '現在のタスクを停止';

  @override
  String chatCodeLinesSuffix(int count) {
    return ' · $count 行';
  }

  @override
  String get chatCodeCopied => 'コピー済み';

  @override
  String get chatCodeCollapse => 'コードを折りたたむ';

  @override
  String chatCodeExpandAll(int count) {
    return 'すべて展開（全 $count 行）';
  }

  @override
  String get chatMenuTitle => 'ツールとコンテキスト';

  @override
  String get chatMenuQuickCommands => 'クイックコマンド';

  @override
  String get chatMenuLocalFile => 'ローカルファイルを添付';

  @override
  String get chatMenuUploadImage => '画像をアップロード';

  @override
  String get chatMenuTakePhoto => '写真を撮る';

  @override
  String get chatMenuWorkspaceFiles => 'ワークスペースファイル';

  @override
  String get chatMenuDiffReview => '変更をレビュー (Diff)';

  @override
  String get chatMenuArtifacts => '成果物 (Artifacts)';

  @override
  String get chatCtxStatusHigh => '自動圧縮が間近';

  @override
  String get chatCtxStatusMid => '使用量に注意';

  @override
  String get chatCtxStatusOk => '余裕あり';

  @override
  String get chatCtxCatMessages => '会話メッセージ';

  @override
  String get chatCtxCatSkills => 'スキル定義';

  @override
  String get chatCtxCatTools => 'ツール定義';

  @override
  String get chatCtxCatSubagents => 'サブエージェント';

  @override
  String get chatCtxCatSystem => 'システムプロンプト';

  @override
  String get chatCtxCatUserRules => 'ユーザールール';

  @override
  String get chatCtxCatPlugins => 'プラグイン';

  @override
  String get chatCtxCatMcp => 'MCP ツール';

  @override
  String chatCtxSummary(String pct, String used, String max) {
    return 'コンテキスト $pct · $used / $max';
  }

  @override
  String get chatCtxTitle => 'コンテキスト容量';

  @override
  String chatCtxLastTurn(String input, String cache, String output) {
    return '前回: 入力$input · キャッシュ$cache · 出力$output';
  }

  @override
  String get chatCtxCompactBtn => '/compact を実行';

  @override
  String get chatLightboxOpenNewTab => '新しいタブで元画像を開く';

  @override
  String get chatLightboxCloseHint => '閉じる（または下にスワイプ）';

  @override
  String get chatThinkingDefault => '思考・実行中...';

  @override
  String chatImageNotLoaded(String filename) {
    return '未読み込み: $filename';
  }

  @override
  String get chatDownloadView => 'ダウンロードして表示';

  @override
  String get chatMsgCopiedRaw => '原文をクリップボードにコピーしました';

  @override
  String get chatMsgCopyUserRaw => 'メッセージ原文をコピー';

  @override
  String get chatMsgCopyAiRaw => 'Markdown 原文をコピー';

  @override
  String get chatMsgReviewChanges => '変更をレビュー';

  @override
  String get chatMsgRewindToHere => 'このメッセージまで戻す';

  @override
  String get chatMsgRegenerate => '回答を再生成';

  @override
  String chatMsgCopyModel(String model) {
    return 'モデル名をコピー ($model)';
  }

  @override
  String chatMsgCopiedModel(String model) {
    return 'モデル名をコピーしました: $model';
  }

  @override
  String get chatMsgSourceUser => 'ユーザー';

  @override
  String get chatMsgSourceAi => 'AI 回答';

  @override
  String get chatMsgRewindShort => '戻す';

  @override
  String get chatMsgTurnEditedBadge => '変更あり';

  @override
  String chatMsgDuration(String duration) {
    return '所要 $duration';
  }

  @override
  String chatMsgModelTooltip(String model) {
    return '使用モデル: $model';
  }

  @override
  String get chatMsgRegenerateShort => '再生成';

  @override
  String get chatMsgCopyMarkdownShort => 'Markdown コピー';

  @override
  String chatMsgImageUploaded(String filename) {
    return '画像をアップロード: $filename';
  }

  @override
  String get chatMsgErrQuotaExhausted => 'モデルの利用枠が上限に達しました';

  @override
  String get chatMsgErrServiceUnavailable => 'モデルサービスが一時的に利用できません';

  @override
  String get chatMsgErrTimeout => 'タイムアウトしました';

  @override
  String get chatMsgErrFailed => '実行エラー';

  @override
  String get chatMsgCopyError => 'エラーをコピー';

  @override
  String chatMsgThinkingSearchHit(String preview) {
    return '思考プロセス（検索一致）· $preview';
  }

  @override
  String chatMsgThinkingPreview(String preview) {
    return '思考プロセス · $preview';
  }

  @override
  String get chatMsgPreview => 'プレビュー';

  @override
  String get chatMsgDownloadFileTooltip => 'ファイルをダウンロード';

  @override
  String get chatMsgDownload => 'ダウンロード';

  @override
  String get chatMsgConfirmOptionsTitle => '選択肢を確認';

  @override
  String get chatMsgSentBadge => '送信済み';

  @override
  String get chatMsgOptionsExtraHint => '補足説明やカスタム指示（任意）...';

  @override
  String get chatMsgSubmitting => '送信中';

  @override
  String get chatMsgSubmitOptions => '送信する';

  @override
  String get chatMsgExecutionProcess => '実行の詳細';

  @override
  String chatMsgStepsCount(int count) {
    return '$count ステップ';
  }

  @override
  String chatMsgToolsCount(int count) {
    return '$count ツール';
  }

  @override
  String get chatModelPickerTitle => 'セッションモデルを切り替え';

  @override
  String get chatModelVariantDefault => '標準';

  @override
  String get chatModelFollowDefault => 'デフォルトモデルを使用';

  @override
  String chatModelPickerSubtitle(String model) {
    return '現在: $model · シリーズをタップして推論強度を選択';
  }

  @override
  String get chatModelCustomBtn => 'カスタム';

  @override
  String get chatModelSearchHint =>
      'モデルを検索（例: neon / claude / orchestrator）...';

  @override
  String chatModelRevertToast(String model) {
    return '切替をキャンセルし $model を維持します';
  }

  @override
  String get chatModelEmptyLoading =>
      'ノードからモデル一覧を取得中です。しばらく待つか「カスタム」から入力してください';

  @override
  String get chatModelEmptyNoMatch => '一致するモデルがありません。「カスタム」からモデル ID を直接入力できます';

  @override
  String get chatModelBadgeCurrent => '現在';

  @override
  String chatModelBadgeCurrentVariant(String variant) {
    return '現在·$variant';
  }

  @override
  String get chatModelBadgePending => '切替予定';

  @override
  String chatModelBadgePendingVariant(String variant) {
    return '次→$variant';
  }

  @override
  String get chatModelModeAuto => '自動';

  @override
  String get chatModelModeAcceptEdits => '編集を自動承認';

  @override
  String get chatModelModePlan => 'プランモード';

  @override
  String get chatModelEffortLow => '低';

  @override
  String get chatModelEffortMedium => '中';

  @override
  String get chatModelEffortHigh => '高';

  @override
  String get chatModelEffortMax => '最高';

  @override
  String get chatModelExecModeTitle => '実行モード';

  @override
  String get chatModelExecModeHint => '次のメッセージから適用';

  @override
  String get chatModelEffortTitle => '思考強度（Orchestrator 含む）';

  @override
  String chatModelEffortCurrent(String effort) {
    return '現在: $effort';
  }

  @override
  String get chatModelCustomDialogTitle => 'カスタムモデル ID を入力';

  @override
  String get chatModelCustomDialogHint =>
      '例: gemini-4-neon-high または claude-sonnet-5-5-medium';

  @override
  String get chatModelCustomApply => '適用';

  @override
  String chatOutboxWaiting(int count) {
    return '再接続待ち ($count)';
  }

  @override
  String get chatOutboxSending => '送信中';

  @override
  String get chatOutboxRetryTooltip => '今すぐ再試行';

  @override
  String get chatOutboxEditTooltip => '内容を編集';

  @override
  String get chatOutboxRemoveTooltip => '削除';

  @override
  String get chatOutboxClear => 'すべて消去';

  @override
  String get chatOutboxEditTitle => 'オフライン送信待ちメッセージを編集';

  @override
  String get chatJumpAttachmentPlaceholder => '[画像 / 添付ファイル]';

  @override
  String get chatJumpCodeBlockPlaceholder => ' [コードブロック] ';

  @override
  String get chatJumpWaiting => '待機または実行中…';

  @override
  String get chatJumpLoadingOlder => '過去の履歴を読み込み中…';

  @override
  String get chatJumpLoadOlder => '過去の履歴を読み込む';

  @override
  String get chatJumpLoadOlderDesc =>
      '直近のターンのみ表示しています。タップまたは上へスワイプで過去の履歴を読み込みます。';

  @override
  String chatJumpLoadedCount(int count) {
    return '$count ターン読み込み済み';
  }

  @override
  String get chatJumpTop => '先頭';

  @override
  String get chatJumpSwipeCancelled => 'ジャンプをキャンセルしました';

  @override
  String get chatQuickCmdTitle => 'クイックコマンド';

  @override
  String get chatQuickCmdAdd => '新規';

  @override
  String get chatQuickCmdGuide => '項目をタップして入力欄に挿入、右側の稲妻ボタンで即送信できます。';

  @override
  String get chatQuickCmdEmpty => 'クイックコマンドがありません。右上の「新規」から作成できます。';

  @override
  String get chatQuickCmdSendNow => '今すぐ送信';

  @override
  String get chatQuickCmdEdit => '編集';

  @override
  String get chatQuickCmdCreateTitle => 'クイックコマンドを作成';

  @override
  String get chatQuickCmdEditTitle => 'クイックコマンドを編集';

  @override
  String get chatQuickCmdShortLabel => '表示名';

  @override
  String get chatQuickCmdShortHint => '例: 全テスト実行';

  @override
  String get chatQuickCmdPromptLabel => 'コマンド本文';

  @override
  String get chatQuickCmdPromptHint => 'Agent へ送信する定型プロンプトを入力';

  @override
  String chatQuoteHeader(int count) {
    return '引用・コメント ($count)';
  }

  @override
  String get chatQuoteClearAll => 'すべてクリア';

  @override
  String chatQuoteNotePrefix(String note) {
    return 'コメント: $note';
  }

  @override
  String get chatQuoteRemoveTooltip => '引用を削除';

  @override
  String get chatQuoteAddedNoteToast => '入力欄にコメントを追加しました';

  @override
  String get chatQuoteAddedToast => '入力欄に引用を追加しました';

  @override
  String get chatQuoteAction => '引用';

  @override
  String get chatQuoteAnnotateAction => 'コメント';

  @override
  String get chatQuoteCopiedToast => '選択範囲をコピーしました';

  @override
  String get chatQuoteDialogTitle => 'コメントを追加';

  @override
  String chatQuoteDialogTitleWithSource(String source) {
    return 'コメントを追加 · $source';
  }

  @override
  String get chatQuoteDialogHint => '修正指示や質問を入力（空欄の場合は引用のみ追加）...';

  @override
  String get chatQuoteDialogConfirm => '引用に追加';

  @override
  String get chatRewindDeleteNew => '新規作成を削除';

  @override
  String get chatRewindRestoreDel => '削除を復元';

  @override
  String get chatRewindRevertMod => '変更を戻す';

  @override
  String get chatRewindTitle => 'ここまで戻す (/rewind)';

  @override
  String chatRewindSubtitleCount(int count) {
    return '以降の $count 件のメッセージが取り消されます';
  }

  @override
  String chatRewindSubtitleStep(int step) {
    return 'ステップ #$step まで戻します';
  }

  @override
  String get chatRewindCheckingFiles => '影響を受けるファイルを確認中...';

  @override
  String chatRewindAffectedFiles(int count) {
    return '影響するファイル変更（$count 件）';
  }

  @override
  String get chatRewindNoFiles => 'このステップ以降に取り消されるファイル変更はありません。';

  @override
  String get chatRewindConvOnlyTitle => '会話のみ戻す（コードは維持）';

  @override
  String get chatRewindConvOnlySub => '安全既定：ファイルには触れず会話履歴のみ巻き戻します';

  @override
  String get chatRewindWithCodeTitle => '会話とファイル変更の両方を戻す';

  @override
  String chatRewindWithCodeSub(int count) {
    return '上記 $count 件のファイルもこのステップ前の状態に戻します';
  }

  @override
  String get chatRewindConfirmConv => '会話のみ戻す';

  @override
  String get chatRewindConfirmBoth => '会話とコードを戻す';

  @override
  String chatQueueHeader(int count) {
    return '送信キュー ($count)';
  }

  @override
  String chatQueuePausedErr(String error) {
    return '一時停止: $error';
  }

  @override
  String get chatQueuePausedAuto => '自動送信を一時停止中';

  @override
  String get chatQueueAutoSend => '現在のターン終了後に自動送信します';

  @override
  String get chatQueueResume => '再開';

  @override
  String get chatQueuePause => '一時停止';

  @override
  String get chatQueueClear => 'クリア';

  @override
  String get chatQueueEditTitle => 'キューのメッセージを編集';

  @override
  String chatStepsProgress(int done, int total) {
    return '進捗 $done/$total';
  }

  @override
  String get chatSlashTitle => 'スラッシュコマンド';

  @override
  String get chatSlashWorkflows => 'ワークフロー';

  @override
  String get chatSlashGrillTitle => '要件のすり合わせ';

  @override
  String get chatSlashGrillDesc => 'コードを書く前に短い質問で仕様と境界条件を揃えます';

  @override
  String get chatSlashLearnTitle => 'ルール・スキルの記録';

  @override
  String get chatSlashLearnDesc => '今回の修正内容や知見を整理し、スキルやルール更新を提案します';

  @override
  String get chatSlashPlanTitle => '実装前に設計を立案';

  @override
  String get chatSlashPlanDesc => 'ソースコードを確認し、段階的な実装計画と検証方法を提示します';

  @override
  String get chatSlashGoalTitle => '自律ループで完遂';

  @override
  String get chatSlashGoalDesc => 'すべての検証条件を満たすまで実装・テスト・修正を継続します';

  @override
  String get chatSlashReviewTitle => '変更のセルフレビュー';

  @override
  String get chatSlashReviewDesc => '未コミットの変更を重要度別に点検し、バグやリスクを洗い出します';

  @override
  String get chatApprovalAllowOnce => '今回のみ許可';

  @override
  String get chatApprovalAllowSession => 'このセッションで許可';

  @override
  String get chatApprovalAllowWorkspace => 'ワークスペースで常に許可';

  @override
  String get chatApprovalAllowProject => 'プロジェクトで許可';

  @override
  String get chatApprovalAllowGlobal => 'グローバルで常に許可';

  @override
  String get chatApprovalAllowSessionShort => 'セッション許可';

  @override
  String get chatApprovalAllowWorkspaceShort => 'ワークスペース';

  @override
  String get chatApprovalAllowProjectShort => 'プロジェクト';

  @override
  String get chatApprovalAllowGlobalShort => '常に許可';

  @override
  String get chatApprovalAllowOnceShort => '許可';

  @override
  String chatApprovalQueueBadge(int total) {
    return 'キュー 1/$total';
  }

  @override
  String get chatApprovalCopyTargetTooltip => '対象内容をコピー';

  @override
  String get chatApprovalCopiedTargetToast => '承認対象をコピーしました';

  @override
  String chatApprovalCwd(String cwd) {
    return '作業ディレクトリ: $cwd';
  }

  @override
  String get chatApprovalEditCmdLabel => 'コマンドを編集して実行';

  @override
  String get chatApprovalHideArgs => '引数を閉じる';

  @override
  String get chatApprovalShowArgs => '引数を表示';

  @override
  String get chatApprovalScopeLabel => '許可範囲：';

  @override
  String chatApprovalPersistPattern(String pattern) {
    return '記憶するルール: $pattern';
  }

  @override
  String get chatApprovalDenyHint => '任意：拒否理由や代替案を Agent に伝える...';

  @override
  String get chatApprovalReadOnlyNotice => '読み取り専用アクセスのため、リモートから承認できません。';

  @override
  String get chatApprovalCancelEditCmd => 'コマンド編集をキャンセル';

  @override
  String get chatApprovalEditCmdTooltip => '編集してから許可';

  @override
  String get chatApprovalHideDenyReason => '理由欄を閉じる';

  @override
  String get chatApprovalAddDenyReason => '拒否理由を追加';

  @override
  String get chatApprovalDenyBtn => '拒否';

  @override
  String get chatPresenceAuthTitle => 'プラグインの再認証が必要です';

  @override
  String chatPresenceAuthDesc(String host) {
    return 'プラグインの認証が失効しました。$host の Antigravity → Plugins Manager で再ログインしてから下のボタンを押してください。';
  }

  @override
  String get chatPresenceBrowserTitle => 'ホスト側のブラウザー操作が必要です';

  @override
  String chatPresenceBrowserDesc(String host) {
    return 'ログイン・決済・人間確認が検出されました。$host のブラウザーで操作を完了してから下のボタンを押してください。';
  }

  @override
  String get chatPresenceHostFallback => '対象のホストマシン';

  @override
  String get chatPresenceHostShort => 'ホスト';

  @override
  String get chatPresenceMcpDefault => 'MCP ツール呼び出し';

  @override
  String get chatPresencePluginAccount => 'プラグインアカウント確認';

  @override
  String get chatPresencePluginMarket => 'マーケットプレイス検索';

  @override
  String get chatPresenceWebSearch => 'Web 検索';

  @override
  String chatPresenceWebSearchQuery(String query) {
    return '検索: $query';
  }

  @override
  String get chatPresenceSubagentStart => 'サブエージェント起動';

  @override
  String chatPresenceSubagentRole(String role) {
    return 'サブエージェント: $role';
  }

  @override
  String get chatPresenceBrowserAction => 'ブラウザー操作';

  @override
  String get chatPresenceGenImage => '画像生成';

  @override
  String get chatPresenceSchedule => '定期実行設定';

  @override
  String get chatPresenceAskUser => '確認待ち';

  @override
  String get chatPresenceUpdateSteps => '進捗を更新';

  @override
  String get chatPresenceUpdateFocus => 'フォーカスを更新';

  @override
  String get chatPresenceEnterPlan => 'プランモードへ移行';

  @override
  String get chatPresenceSubmitPlan => '実行計画を提出';

  @override
  String get chatPresencePluginAuthTag => '要再ログイン';

  @override
  String get chatPresencePluginCardTag => 'プラグイン';

  @override
  String get chatPresenceCopyPluginId => 'プラグイン ID をコピー';

  @override
  String chatPresenceCopiedPluginId(String id) {
    return 'プラグイン ID をコピーしました: $id';
  }

  @override
  String get chatPresenceRemoteOauth => 'リモート OAuth 認証';

  @override
  String get chatPresenceRetriedToast => '再試行を通知しました';

  @override
  String get chatPresenceBtnReloginRetry => '再ログイン完了、再試行';

  @override
  String get chatPresenceBtnInstalledContinue => 'インストール済み、続行';

  @override
  String get chatPresenceContinuedToast => '続行を通知しました';

  @override
  String get chatPresenceBtnHandledContinue => '対応完了、続行';

  @override
  String get chatPresenceHtmlPreview => 'HTML インタラクティブプレビュー';

  @override
  String get chatPresenceOauthDesc =>
      'このプラグインは OAuth 再認証が必要です。下の「リモート OAuth 認証」からブラウザーで認証後、続行してください。';

  @override
  String chatPresenceHostOauthDesc(String host) {
    return 'OAuth 認証はホスト側クライアントで管理されています。$host の Antigravity → Plugins Manager で Sign in し直し、下のボタンで再試行してください。';
  }

  @override
  String chatPresenceInstallDesc(String id, String host) {
    return 'Antigravity プラグイン（ID: $id）です。$host のプラグインマーケットプレイスでインストールまたは有効化してください。';
  }

  @override
  String get wsAssistantTitle => 'パーソナルアシスタント';

  @override
  String get wsAssistantBackToChat => '会話に戻る';

  @override
  String get wsAssistantPluginSettings => 'プラグイン設定';

  @override
  String get wsAssistantRefreshAll => 'すべて更新';

  @override
  String get wsAssistantNoTools => 'ローカルのアシスタントツールが見つかりません';

  @override
  String get wsAssistantWebclassTitle => 'WebClass・直近の予定';

  @override
  String wsAssistantWebclassPending(int count) {
    return '未提出 $count 件';
  }

  @override
  String get wsAssistantScanBtn => '巡回';

  @override
  String get wsAssistantNoTodos => '直近のタスクはありません';

  @override
  String get wsAssistantMailTitle => 'マルチメール';

  @override
  String wsAssistantMailTodoBadge(int count) {
    return 'タスク $count';
  }

  @override
  String get wsAssistantMailDigestDialog => '72時間メールダイジェスト';

  @override
  String get wsAssistantMailViewDigest => '日報を見る';

  @override
  String get wsAssistantMailOrganizeNow => '今すぐ整理';

  @override
  String get wsAssistantQuotaTitle => 'API 利用枠';

  @override
  String wsAssistantQuotaLowBadge(int count) {
    return '残少 $count 件';
  }

  @override
  String get wsAssistantDoneToast => '実行しました';

  @override
  String get wsAssistantFailedToast => '実行に失敗しました';

  @override
  String get wsReviewTitle => '変更をレビュー (Diff)';

  @override
  String wsReviewSessionTab(int count) {
    return 'このセッションの変更 ($count)';
  }

  @override
  String get wsReviewGitTab => 'Git の変更';

  @override
  String wsReviewLoadSessionFailed(String error) {
    return 'セッション変更の読み込みに失敗: $error';
  }

  @override
  String wsReviewScanGitFailed(String error) {
    return 'Git リポジトリのスキャンに失敗: $error';
  }

  @override
  String wsReviewLoadGitFailed(String error) {
    return 'Git Diff の読み込みに失敗: $error';
  }

  @override
  String get wsReviewScopeLabel => '範囲:';

  @override
  String wsReviewScopeStep(int step) {
    return 'ステップ #$step';
  }

  @override
  String get wsReviewScopeTurn => 'このターン';

  @override
  String get wsReviewScopeLatest => '最新の変更';

  @override
  String get wsReviewScopeAll => 'すべて';

  @override
  String get wsReviewRefreshTooltip => '変更履歴を更新';

  @override
  String get wsReviewEmptyScope => 'この範囲にファイル変更はありません';

  @override
  String get wsReviewEmptyScopeHint => '上の「すべて」または「Git の変更」に切り替えて履歴を確認できます';

  @override
  String wsReviewTotalFiles(int count) {
    return '変更ファイル $count 件';
  }

  @override
  String wsReviewEditCount(int count) {
    return '$count 回編集';
  }

  @override
  String wsReviewAllFilesChip(int count) {
    return '全ファイル ($count)';
  }

  @override
  String get wsReviewWordDiff => '単語差分';

  @override
  String get wsReviewLineDiff => '行差分';

  @override
  String get wsReviewNoFileDetail => 'このファイルの詳細な差分はありません';

  @override
  String get wsReviewWrapTooltipOn => '行を折り返す（クリックで横スクロールに切替）';

  @override
  String get wsReviewWrapTooltipOff => '横スクロール（クリックで行の折り返しに切替）';

  @override
  String get wsReviewWrapLabel => '行を折り返す';

  @override
  String get wsReviewScrollLabel => '横スクロール';

  @override
  String wsReviewExpandDiff(int remaining, int total) {
    return '残り $remaining 行を表示（全 $total 行）';
  }

  @override
  String get wsReviewNoGitRepo => 'このノードに Git リポジトリが見つかりません';

  @override
  String get wsReviewNoGitRepoHint =>
      '非 Git プロジェクトは「このセッションの変更」で単語単位の差分を確認できます';

  @override
  String get wsReviewGitUncommitted => '未コミット';

  @override
  String get wsReviewGitHead => '最新コミット';

  @override
  String get wsReviewGitNoCommits => 'このリポジトリにはまだコミットがありません';

  @override
  String get wsReviewGitClean => '作業ツリーはクリーンです';

  @override
  String get wsReviewGitUntrackedOnly => '未追跡ファイルのみあります';

  @override
  String get wsReviewGitHint => '右上で「最新コミット」に切り替えたり、差分テキストを選択して引用・コメントできます';

  @override
  String wsReviewGitSource(String repo) {
    return 'Git Diff · $repo';
  }

  @override
  String wsChangesBarTitle(int count) {
    return '変更をレビュー · $count ファイル';
  }

  @override
  String get wsChangesBarReview => '変更をレビュー';

  @override
  String wsChangesBarReviewCount(int count) {
    return '変更をレビュー ($count)';
  }

  @override
  String wsChangesBarFileCount(int count) {
    return '$count ファイル';
  }

  @override
  String wsViewerBinaryRedirect(String name) {
    return '[$name] はバイナリファイルのためダウンロードに切り替えました';
  }

  @override
  String get wsViewerDownloadNow => 'ダウンロード';

  @override
  String wsViewerSavedToast(String name) {
    return '$name を保存しました';
  }

  @override
  String get wsViewerConflictErr => 'ディスク上のファイルが変更されています。再読み込みしてから編集してください';

  @override
  String wsViewerSaveFailed(String error) {
    return '保存に失敗しました: $error';
  }

  @override
  String get wsViewerHtmlSourceTooltip => 'HTML ソースを表示';

  @override
  String get wsViewerHtmlPreviewTooltip => 'プレビューに切り替え';

  @override
  String get wsViewerRefreshPreviewTooltip => 'プレビューを更新';

  @override
  String get wsViewerMdSourceTooltip => 'ソース表示に切り替え';

  @override
  String get wsViewerMdPreviewTooltip => 'Markdown プレビューに切り替え';

  @override
  String get wsViewerOpenNewWindow => '新しいウィンドウで開く';

  @override
  String get wsViewerQuotePathTooltip => 'パスを入力欄に引用';

  @override
  String get wsViewerEditTooltip => 'ファイルを編集';

  @override
  String get wsViewerEditLabel => '編集';

  @override
  String get wsViewerShowInExplorer => 'エクスプローラーで表示';

  @override
  String get wsViewerCopyAll => '全文をコピー';

  @override
  String get wsViewerCopiedAll => 'クリップボードにコピーしました';

  @override
  String get wsViewerClosePreview => 'プレビューを閉じる';

  @override
  String wsViewerEditingSuffix(String name) {
    return '$name（編集中）';
  }

  @override
  String get wsViewerPdfBanner => 'PDF プレビュー';

  @override
  String get wsViewerOfficeTruncated => 'Office プレビュー（読み取り専用・一部省略。完全版はダウンロード）';

  @override
  String get wsViewerOfficeBanner => 'Office プレビュー（読み取り専用・元の書式はダウンロードで確認）';

  @override
  String wsViewerLinesTruncated(int lines) {
    return '全 $lines 行（先頭 2000 行のみ表示・編集不可）';
  }

  @override
  String wsViewerLinesCount(int lines) {
    return '全 $lines 行';
  }

  @override
  String wsExplorerLoadRootFailed(String error) {
    return 'ワークスペースの読み込みに失敗: $error';
  }

  @override
  String wsExplorerLoadDirFailed(String error) {
    return 'フォルダーの読み込みに失敗: $error';
  }

  @override
  String get wsExplorerOpenPreview => 'プレビューを開く';

  @override
  String get wsExplorerQuotePath => 'パスを会話に引用';

  @override
  String get wsExplorerCopyRelPath => '相対パスをコピー';

  @override
  String get wsExplorerDownloadLocal => 'ダウンロード';

  @override
  String get wsExplorerSendToNode => '他のノードへ送信...';

  @override
  String wsExplorerQuotedToast(String path) {
    return '引用しました: @file:$path';
  }

  @override
  String wsExplorerCopiedPathToast(String path) {
    return 'パスをコピーしました: $path';
  }

  @override
  String get wsExplorerTitle => 'ワークスペースファイル';

  @override
  String get wsExplorerRefreshTree => 'ツリーを更新';

  @override
  String get wsExplorerCollapseAll => 'すべて折りたたむ';

  @override
  String get wsExplorerFilterHint => 'ファイル名で絞り込み...';

  @override
  String get wsExplorerConnectFirst => '先にホストノードへ接続してください';

  @override
  String get wsExplorerNoFilterMatch => '展開中のフォルダーに一致するファイルがありません';

  @override
  String get wsExplorerEmpty => 'ワークスペースは空です';

  @override
  String wsExplorerPreviewing(String path) {
    return 'プレビュー中: $path';
  }

  @override
  String get wsExplorerBackToPreview => 'プレビューに戻る';

  @override
  String get wsExplorerCollapseTree => 'ツリーを閉じる';

  @override
  String get wsExplorerShowTree => 'フォルダーツリー';

  @override
  String wsPickerTitleRoot(String root) {
    return 'ワークスペース: $root';
  }

  @override
  String get wsPickerParentDir => '上の階層へ (..)';

  @override
  String get wsPickerEmptyDir => 'フォルダーは空です';

  @override
  String get wsPickerViewContent => '内容を表示';

  @override
  String get wsPickerPreviewPdf => 'PDF をプレビュー';

  @override
  String get wsPickerPreviewImage => '画像をプレビュー';

  @override
  String get wsPickerPlayMedia => 'メディアを再生';

  @override
  String get wsPickerPreviewDoc => 'ドキュメントをプレビュー';

  @override
  String get wsPickerQuoteToInput => '入力欄に引用';

  @override
  String wsExtLoadFailed(String error) {
    return 'ノードの機能の読み込みに失敗: $error';
  }

  @override
  String wsExtTitle(String node) {
    return 'ノードの機能 · $node';
  }

  @override
  String get wsExtCurrentNodeFallback => '現在のノード';

  @override
  String get wsExtSyncing => '拡張機能を同期中...';

  @override
  String get wsExtEngineIde => 'IDE エンジン · リアルタイム';

  @override
  String get wsExtEngineCli => 'CLI エンジン · ローカルスキャン';

  @override
  String get wsExtReconnectMcp => 'MCP 再接続';

  @override
  String wsExtPluginsTab(int count) {
    return 'プラグイン ($count)';
  }

  @override
  String get wsExtSearchSkillsHint => 'Skill 名または用途を検索...';

  @override
  String get wsExtNoMcp => 'このノードに構成された MCP サーバーはありません';

  @override
  String get wsExtCliNoMcp => 'CLI ノードでは MCP の稼働状態を取得できません';

  @override
  String wsExtToolCount(int count) {
    return '$count ツール';
  }

  @override
  String get wsExtAuthExpired => '認証切れ';

  @override
  String wsExtAuthRefreshedToast(String name) {
    return '$name の認証を完了しました。状態を更新中...';
  }

  @override
  String get wsExtRelogin => '再認証ログイン';

  @override
  String get wsExtNoPlugins => 'このノードにプラグインはありません';

  @override
  String wsExtPluginAuthDoneToast(String name) {
    return '$name のリモート認証を完了しました';
  }

  @override
  String get wsExtReloginShort => '再認証';

  @override
  String get wsExtNoSkills => '利用可能な Skills がありません';

  @override
  String get wsExtNoSkillMatch => '一致する Skill がありません';

  @override
  String get wsExtTagCustom => 'カスタム';

  @override
  String get wsExtTagPlugin => 'プラグイン';

  @override
  String get wsExtTagBuiltin => '組み込み';

  @override
  String wsTransferReadTargetFailed(String error) {
    return '送信先ワークスペースの取得に失敗: $error';
  }

  @override
  String wsTransferFailed(String error) {
    return '転送に失敗しました: $error';
  }

  @override
  String get wsTransferTitle => '他のノードへ LAN 直接転送';

  @override
  String wsTransferSourceLabel(String node) {
    return '送信元ファイル ($node)';
  }

  @override
  String get wsTransferTargetLabel => '送信先オンラインノード';

  @override
  String get wsTransferNoTarget => '書き込み可能な他のオンラインノードがありません';

  @override
  String get wsTransferTargetDirLabel => '保存先フォルダー（ワークスペースルート）';

  @override
  String get wsTransferSubdirHint => 'サブフォルダー（例: inbox / docs。空欄でルート直下）';

  @override
  String get wsTransferOverwrite => '同名のファイルがある場合は上書きする';

  @override
  String get wsTransferSending => '転送中...';

  @override
  String get wsTransferSendNow => '今すぐ送信';

  @override
  String wsOpenFailed(String error) {
    return 'ワークスペースを開けませんでした: $error';
  }

  @override
  String get wsOpenTitle => 'プロジェクトワークスペースを開く / 新規作成';

  @override
  String wsOpenNodeLabel(String node) {
    return 'ノード: $node';
  }

  @override
  String get wsOpenLoadingDir => 'フォルダーを読み込み中...';

  @override
  String get wsOpenHideDotDirs => '. 始まりのフォルダーを隠す';

  @override
  String get wsOpenShowDotDirs => '隠しフォルダーを表示（例: .gemini）';

  @override
  String get wsOpenFilterHint => '現在のフォルダー内を絞り込み...';

  @override
  String get wsOpenNoSubdirs => 'サブフォルダーがありません';

  @override
  String get wsOpenNoMatchSubdirs => '一致するフォルダーがありません';

  @override
  String get wsOpenAddedBadge => '追加済み';

  @override
  String get wsOpenSelectDir => '選択';

  @override
  String get wsOpenNewFolderHint => '新規フォルダー名（現在の階層に作成されます）';

  @override
  String get wsOpenNameRequired => 'プロジェクト名を入力してください';

  @override
  String get wsOpenCreateAndOpen => '作成して開く';

  @override
  String get wsOpenCollapseCreate => '閉じる';

  @override
  String get wsOpenNewFolderBtn => '新規フォルダー';

  @override
  String get wsOpenCurrentDirBtn => 'このフォルダーを開く';

  @override
  String get wsOauthLinkGenFailed => '認証リンクを生成できませんでした';

  @override
  String wsOauthLinkFetchFailed(String error) {
    return '認証リンクの取得に失敗: $error';
  }

  @override
  String get wsOauthFinishFailed => '認証の完了に失敗しました';

  @override
  String wsOauthSubmitFailed(String error) {
    return '送信に失敗しました: $error';
  }

  @override
  String wsOauthTitle(String title) {
    return 'リモート OAuth 認証 · $title';
  }

  @override
  String get wsOauthLoadingLink => 'ノードから公式認証リンクを取得中...';

  @override
  String get wsOauthStep1 => 'ステップ 1：ブラウザーでログインと認証（2段階認証含む）を完了';

  @override
  String get wsOauthOpenBrowser => 'ブラウザーで認証を開く';

  @override
  String get wsOauthCopyLink => 'リンクをコピー';

  @override
  String get wsOauthStep2Localhost =>
      'ステップ 2：認証後 127.0.0.1 に遷移（接続エラーは正常）したら、アドレスバーの URL 全体をコピーして下に貼り付けてください：';

  @override
  String get wsOauthStep2Code =>
      'ステップ 2：認証後に表示されたコードまたはコールバック URL を下に貼り付けてください：';

  @override
  String get wsOauthPasteHint => 'コールバック URL またはコードを貼り付け...';

  @override
  String get wsOauthFallbackTerminal => 'ターミナルで手動ログインに切り替え';

  @override
  String get wsOauthFinishBtn => '認証を完了';

  @override
  String get wsArtifactsFeedbackSent => '修正リクエストを送信しました';

  @override
  String get wsArtifactsApprovedSent => '承認と続行を送信しました';

  @override
  String get wsArtifactsTitle => 'セッション成果物 (Artifacts)';

  @override
  String wsArtifactsLoadFailed(String error) {
    return '読み込みに失敗: $error';
  }

  @override
  String get wsArtifactsEmpty => 'このセッションで生成された成果物はまだありません';

  @override
  String get wsArtifactsTagPreview => 'プレビュー';

  @override
  String get wsArtifactsTagPlan => '設計計画';

  @override
  String get wsArtifactsTagWalkthrough => '完了報告';

  @override
  String get wsArtifactsTagTask => 'タスクリスト';

  @override
  String get wsArtifactsTagImage => '画像';

  @override
  String get wsArtifactsTagDoc => '成果物';

  @override
  String get wsArtifactsTagAttachment => '添付';

  @override
  String get wsArtifactsFeedbackBtn => '修正を依頼';

  @override
  String get wsArtifactsApproveBtn => '承認して続行';

  @override
  String wsArtifactsAnnotateTitle(String name) {
    return '$name にコメント';
  }

  @override
  String get wsArtifactsAnnotateHint => 'Agent に修正してほしい内容を入力...';

  @override
  String get wsArtifactsSend => '送信';

  @override
  String wsTermSwitchedNode(String node) {
    return '--- ノードを $node に切り替えました ---';
  }

  @override
  String wsTermConnError(String error) {
    return 'ターミナル接続エラー: $error';
  }

  @override
  String get wsTermNoPerm => 'リモートターミナルの権限がありません（管理者・書き込み権限が必要）';

  @override
  String get wsTermMaxSessions => 'このノードのターミナルセッション数が上限に達しています';

  @override
  String get wsTermNodeUnreachable => '対象ノードに到達できません。Node Agent の起動を確認してください';

  @override
  String wsTermConnectFailed(String error) {
    return 'ターミナル接続に失敗: $error';
  }

  @override
  String get wsTermSessionExpired => 'ログインセッションが切れました。再ログインしてください';

  @override
  String wsTermExited(String code) {
    return '[ターミナルプロセスが終了しました (exit code: $code)]';
  }

  @override
  String get wsTermRunError => 'ターミナル実行エラー';

  @override
  String get wsTermOauthCallbackTitle => '公式 OAuth コールバック URL を転送';

  @override
  String get wsTermOauthCallbackDesc =>
      'ブラウザーで Google ログイン後、localhost への遷移で表示エラーになります。アドレスバーの URL 全体（http://localhost:...）をコピーして下に貼り付けてください：';

  @override
  String get wsTermOauthCallbackSubmit => '転送して認証完了';

  @override
  String get wsTermOauthForwarded => 'コールバックを転送しました';

  @override
  String get wsTermOauthForwardFailed => 'コールバックの転送に失敗しました';

  @override
  String get wsTermRestartedIde => 'IDE を再起動しました';

  @override
  String get wsTermRestartFailed => '再起動に失敗しました';

  @override
  String get wsTermOauthBarLabel => '公式アカウント：';

  @override
  String get wsTermOauthOpenLink => 'ログインリンクを開く';

  @override
  String get wsTermOauthStep2 => '2. コールバック転送';

  @override
  String get wsTermOauthRestarting => 'IDE を再起動中...';

  @override
  String get wsTermOauthStep3Restart => '3. IDE 再起動＆更新';

  @override
  String get wsTermOauthStep3Refresh => '3. 利用枠を更新';

  @override
  String get wsTermCopiedSel => '選択テキストをコピーしました';

  @override
  String get wsTermNoOutput => 'コピーできる出力がありません';

  @override
  String get wsTermSelectTitle => 'ターミナル出力の選択とコピー';

  @override
  String get wsTermCopiedAll => 'すべての出力をコピーしました';

  @override
  String get wsTermCopyAll => 'すべてコピー';

  @override
  String get wsTermLinksDetected => 'リンクを検出しました（タップで開く / コピー）';

  @override
  String get wsTermCopiedLink => 'リンクをコピーしました';

  @override
  String get wsTermLongPressHint => '下のテキストを長押しして範囲選択・コピーできます：';

  @override
  String get wsTermHeaderAdmin => ' (管理者)';

  @override
  String wsTermHeaderTitle(String node) {
    return '$node · リモートターミナル';
  }

  @override
  String get wsTermSwitchNormalTip => '一般ユーザー権限へ戻す';

  @override
  String get wsTermSwitchAdminTip => '管理者権限ターミナルへ切り替え';

  @override
  String get wsTermModeAdmin => '管理者';

  @override
  String get wsTermModeNormal => '一般';

  @override
  String get wsTermAttachAgyTip => '現在のセッションの agy CLI へ接続（/rewind 実行可）';

  @override
  String get wsTermAttachAgy => 'セッションに接続';

  @override
  String get wsTermCopySelTip => '選択コピー / テキスト選択';

  @override
  String get wsTermPasteTip => '貼り付け';

  @override
  String get wsTermClearTip => '画面クリア';

  @override
  String get wsTermReconnectTip => '再接続';

  @override
  String get wsTermMinimizeTip => 'ターミナルを格納（バックグラウンドで継続）';

  @override
  String get wsTermKillTip => 'ターミナルを終了';

  @override
  String get wsTermCloseTip => 'ターミナルを閉じる';

  @override
  String get wsTermAdminBanner =>
      '管理者 PowerShell で実行中です（UAC 確認なし）。完了後は一般モードへ戻してください';

  @override
  String get wsTermBackToNormal => '一般へ戻す';

  @override
  String get wsTermFullKeyboard => 'フルキー';

  @override
  String get wsTermQuickBar => 'ショートカット';

  @override
  String get wsToolReloadTip => '再読み込み';

  @override
  String get wsToolExecCmd => '実行コマンド';

  @override
  String get wsToolCopiedCmd => 'コマンドをコピーしました';

  @override
  String wsToolSourceLabel(String name) {
    return 'ツール · $name';
  }

  @override
  String get wsToolArgs => '呼び出し引数';

  @override
  String get wsToolOutputTruncated => 'ツール出力（一部省略）';

  @override
  String get wsToolOutput => 'ツール出力';

  @override
  String get wsToolCopiedOutput => 'ツール出力をコピーしました';

  @override
  String get wsToolNoOutput => 'このステップの出力はありません';

  @override
  String get wsEmbedDesc => '下のボタンから外部アプリで開くか、ファイルをダウンロードしてください。';

  @override
  String get wsEmbedHtmlDesc => 'モバイル版ではソースを表示します。システムブラウザーで開くと完全な画面を確認できます。';

  @override
  String get wsEmbedHtmlTitle => 'インタラクティブ HTML をブラウザーで開く';

  @override
  String get wsEmbedPdfTitle => 'PDF をシステムビューアーで開く';

  @override
  String get wsEmbedOpenBrowser => 'ブラウザーで開く';

  @override
  String get wsEmbedOpenPdf => 'PDF を開く';

  @override
  String get wsEmbedViewSource => 'ソースを表示';

  @override
  String get wsEmbedDownloadFile => 'ダウンロード';

  @override
  String wsBrowserPreparingDl(String name) {
    return 'ダウンロードを準備中: $name...';
  }

  @override
  String wsBrowserDlFailed(String error) {
    return 'ダウンロードに失敗: $error';
  }

  @override
  String wsBrowserDlStarted(String name) {
    return 'ダウンロードを開始しました: $name';
  }

  @override
  String get wsBrowserNoPdfLink => 'PDF プレビューリンクを生成できません（ワークスペース未選択）';

  @override
  String wsBrowserPdfOpenedWeb(String name) {
    return '新しいタブで PDF を開きました: $name';
  }

  @override
  String wsBrowserPdfOpening(String name) {
    return 'PDF プレビューを開いています: $name...';
  }

  @override
  String wsBrowserPdfOpenedExt(String name) {
    return '外部アプリで PDF を開きました: $name';
  }

  @override
  String get wsBrowserNoImageLink => '画像プレビューリンクを生成できません';

  @override
  String get wsBrowserOpenGallery => 'ギャラリーで開く';

  @override
  String get wsBrowserImageFailed => '画像の読み込みに失敗しました';

  @override
  String get wsBrowserDirectDownload => 'ファイルをダウンロード';

  @override
  String get hubNewProject => '新しいプロジェクトを始める';

  @override
  String get hubNewLearning => '新しい学習を始める';

  @override
  String get hubNewExplore => '新しい探索を始める';

  @override
  String get hubNewIdeation => 'アイデアを練る';

  @override
  String get hubNewExperiment => '実験を始める';

  @override
  String get hubNewBuild => 'ビルドを始める';

  @override
  String get hubNewTuning => 'チューニングを始める';

  @override
  String get hubNewChat => '新しい会話を始める';

  @override
  String hubRunSkillDesc(String name) {
    return '$name スキルを実行';
  }

  @override
  String get hubAddedNoteToast => 'コメントを入力欄に追加しました';

  @override
  String get hubAddedQuoteToast => '入力欄に引用を追加しました';

  @override
  String hubOlderSearchNoMatch(String query) {
    return '過去の履歴に「$query」を含むメッセージはありません';
  }

  @override
  String hubOlderSearchFailed(String error) {
    return '過去の履歴検索に失敗しました: $error';
  }

  @override
  String hubSessionFallback(String id) {
    return 'セッション $id';
  }

  @override
  String get hubDropFolderUnsupported =>
      'フォルダーは直接ドロップできません。zip 等に圧縮してから送信してください';

  @override
  String hubUploadBlocked(String name) {
    return 'ファイルが大きすぎるか、読み取り専用ノードです: $name';
  }

  @override
  String hubStreamingToScratch(String name) {
    return '$name をワークスペース scratch へストリーミング転送中...';
  }

  @override
  String hubDeliveredToScratch(String node, String name) {
    return '$node/scratch/$name へ送信しました';
  }

  @override
  String hubTransferFailed(String error) {
    return '転送に失敗しました: $error';
  }

  @override
  String hubAttachReady(String name) {
    return '📎 添付準備完了: $name';
  }

  @override
  String hubAttachAddedCount(int count) {
    return '📎 $count 件の添付を追加しました';
  }

  @override
  String hubAttachPartialFail(int ok, int fail) {
    return '📎 $ok 件を追加、$fail 件のアップロードに失敗しました';
  }

  @override
  String get hubAttachFailed => '添付ファイルのアップロードに失敗しました';

  @override
  String get hubSharedTextFilled => '共有されたテキストを入力欄に挿入しました';

  @override
  String get hubSharedFileReadOnly => '読み取り専用のため共有ファイルをアップロードできません';

  @override
  String get hubPhotoReadFailed => '撮影した写真を読み取れませんでした';

  @override
  String get hubQueuedToast => 'キューに追加しました';

  @override
  String get hubStopSentToast => 'Agent に停止シグナルを送信しました';

  @override
  String get hubAutomationTask => '自動化タスク';

  @override
  String get hubArchivedToast => 'セッションをアーカイブしました';

  @override
  String get hubUndo => '元に戻す';

  @override
  String get hubUndoneArchiveToast => 'アーカイブを取り消しました';

  @override
  String hubArchivedNamedToast(String title) {
    return '「$title」をアーカイブしました';
  }

  @override
  String hubRestoredNamedToast(String title) {
    return '「$title」のアーカイブを解除しました';
  }

  @override
  String get hubDeletedPermToast => 'セッションを完全に削除しました';

  @override
  String get hubNoNodeSelected => 'ホストノードが選択されていません';

  @override
  String get hubSelectTargetNode => '先に送信先ノードを選択してください';

  @override
  String hubWidgetPinLimit(int max) {
    return 'ウィジェットには最大 $max 件まで固定できます（設定で変更可能）';
  }

  @override
  String get hubWidgetPinnedToast => 'ウィジェットに固定しました';

  @override
  String get hubWidgetUnpinnedToast => 'ウィジェットから解除しました';

  @override
  String get hubPinnedSessionsTitle => '固定済みセッション';

  @override
  String get hubDefaultScratchDir => '既定ディレクトリ (scratch)';

  @override
  String get hubModeFast => '高速モード';

  @override
  String get hubModeAuto => '自動モード';

  @override
  String get hubSelectWorkspaceTip => 'プロジェクト / ワークスペースを選択';

  @override
  String get hubOpenNewWorkspaceMenu => 'ワークスペースを開く / 新規作成...';

  @override
  String get hubSelectExecModeTip => '実行モードを選択';

  @override
  String get hubModeAutoMenu => '自動モード (Auto)';

  @override
  String get hubModePlanMenu => 'プランモード (Plan)';

  @override
  String get hubModeFastMenu => '高速モード (Fast)';

  @override
  String get hubTurnChangesSubtitle => 'このターンの変更';

  @override
  String get hubHistorySessionTag => 'セッション';

  @override
  String get hubModelRestoredDefault => 'デフォルトモデルに戻しました';

  @override
  String get hubModelRestoredCurrent => '現在のセッションモデルを維持します';

  @override
  String hubModelSelected(String label) {
    return 'モデル $label を選択しました';
  }

  @override
  String hubReadFailed(String msg) {
    return '読み込み失敗: $msg';
  }

  @override
  String hubReadException(String err) {
    return '読み込みエラー: $err';
  }

  @override
  String hubDocPreviewFailed(String msg) {
    return 'プレビュー失敗: $msg';
  }

  @override
  String hubDocPreviewException(String err) {
    return 'プレビューエラー: $err';
  }

  @override
  String get hubTerminalReadOnly => '読み取り専用のためリモートターミナルを開けません';

  @override
  String get hubOpenExternal => '外部で開く';

  @override
  String get hubDownloadImage => '画像をダウンロード';

  @override
  String get hubImagePreviewFailed => '画像プレビューの読み込みに失敗しました';

  @override
  String get hubSwitchToDownload => 'ダウンロードへ切り替え';

  @override
  String get hubNoBrowseRoots => 'このノードに閲覧可能なワークスペースルートが設定されていません';

  @override
  String get hubSelectSessionFirst => '先にセッションを選択してください';

  @override
  String hubCacheSyncingBanner(String time) {
    return '最新の会話を同期中（ローカルキャッシュを表示中$time）';
  }

  @override
  String hubCacheOfflineBanner(String time) {
    return 'オフライン読み取り専用キャッシュ（最終同期$time）';
  }

  @override
  String get hubReconnectBtn => '再接続';

  @override
  String get hubUnknownSize => 'サイズ不明';

  @override
  String hubDownloadedCacheToast(String size) {
    return 'ローカルキャッシュにダウンロードしました ($size)';
  }

  @override
  String get hubForwardShare => '共有';

  @override
  String hubShareTitle(String name) {
    return '$name を共有';
  }

  @override
  String get hubShareFailed => '共有メニューを開けませんでした';

  @override
  String get hubOpenDirect => '開く';

  @override
  String get hubNoAppForFile => 'このファイルを開けるアプリが見つかりません。共有をお試しください';

  @override
  String get hubDownloadFailed => 'ダウンロードに失敗しました';

  @override
  String get hubSystemDownloaderToast => 'バックグラウンドでダウンロード中です（通知欄を確認）';

  @override
  String get hubSecureDownloadToast => 'ダウンロードを開始しました';

  @override
  String hubGatewaySavedToast(String url) {
    return 'ゲートウェイアドレスを保存しました: $url（次回再接続時に適用）';
  }

  @override
  String get hubLogoutTitle => 'ログアウト';

  @override
  String get hubLogoutConfirm => '現在のアカウントからログアウトしますか？';

  @override
  String get hubLogoutBtn => 'ログアウト';

  @override
  String get hubSwitchComputerTip => '接続先ノードを切り替え';

  @override
  String get hubStatusOffline => 'オフライン';

  @override
  String get hubStatusOnline => 'オンライン';

  @override
  String get hubStatusNotStarted => '待機中';

  @override
  String hubRefreshQuotaFailed(String err) {
    return '利用枠の更新に失敗しました: $err';
  }

  @override
  String get hubSecondaryPaneBadge => '右';

  @override
  String get hubSecondaryPaneLeftBadge => '左';

  @override
  String get hubRestartIdeTitle => 'Antigravity デスクトップを再起動しますか？';

  @override
  String hubRestartIdeBody(String node) {
    return 'ゲートウェイ経由で【$node】の Antigravity.exe を再起動して再接続します（会話履歴は保持されます）。';
  }

  @override
  String get hubRestartNowBtn => '今すぐ再起動';

  @override
  String hubRestartingIdeToast(String node) {
    return '$node の Antigravity を再起動中...';
  }

  @override
  String hubOfficialSwitchTitle(String node) {
    return '$node · Google アカウント切り替え';
  }

  @override
  String get hubOfficialSwitchLoading => 'agy をログアウトし Google ログインリンクを取得中...';

  @override
  String get hubOfficialSwitchCompletingRestart =>
      'ログインを完了しデスクトップ IDE を再起動中...';

  @override
  String get hubOfficialSwitchCompletingRefresh => 'ログインを完了し利用枠を更新中...';

  @override
  String get hubOfficialSwitchDone => 'アカウントを切り替えました。利用枠を更新します';

  @override
  String get hubWinUnpinTip => '最前面固定を解除';

  @override
  String get hubWinPinTip => '常に最前面に表示';

  @override
  String get hubWinCapsuleTip => '転送カプセルに折りたたむ (Ctrl+Shift+M)';

  @override
  String get hubWinMinimizeTip => '最小化';

  @override
  String get hubWinRestoreTip => '元に戻す';

  @override
  String get hubWinMaximizeTip => '最大化';

  @override
  String get hubWinCloseTip => '閉じる';

  @override
  String get hubConnecting => '接続中...';

  @override
  String get hubDisconnected => '未接続';

  @override
  String get hubSearchInChatTip => '会話内を検索';

  @override
  String get hubCloseSplitTip => '分割表示を閉じる';

  @override
  String get hubSwapSplitTip => '左右のペインを入れ替え';

  @override
  String get hubOpenSplitTip => '分割表示を開く（2つのセッションを並べて操作）';

  @override
  String get hubExpandWorkspaceTip => 'ワークスペースを開く（ファイル / レビュー / ターミナル）';

  @override
  String get hubTerminalTabTip => 'リモートターミナル (PTY)';

  @override
  String get hubCollapseRightKeepTermTip => '右ペインを閉じる（ターミナルはバックグラウンドで継続）';

  @override
  String get hubSessionFallbackTitle => 'セッション';

  @override
  String get hubBackTwiceExit => 'もう一度戻るとアプリを終了します';

  @override
  String get hubStreamConnecting => 'ストリーム接続中...';

  @override
  String get hubQuickSwitchNodeTip => 'ホストノードを切り替え';

  @override
  String get hubCollapseTermTip => 'ターミナルを格納（バックグラウンドで継続）';

  @override
  String get hubExpandRunningTermTip => 'ターミナルを展開（実行中）';

  @override
  String get hubExpandClosedTermTip => 'ターミナルを展開（切断済み）';

  @override
  String get hubSearchInChatHint => '現在のセッション内を検索...';

  @override
  String get hubSearchingOlder => '検索中...';

  @override
  String get hubSearchOlder => '過去の履歴を検索';

  @override
  String get hubSearchPrevTip => '前の一致（古い方）';

  @override
  String get hubSearchNextTip => '次の一致（新しい方）';

  @override
  String get hubSearchCloseTip => '検索を閉じる';

  @override
  String get hubRestoringSession => 'ノードに接続し最近の会話を復元中...';

  @override
  String hubChatSearchEmpty(String query) {
    return '「$query」に一致するメッセージは見つかりませんでした';
  }

  @override
  String get hubNoConfiguredNodes => '利用可能なホストノードが設定されていません';

  @override
  String get hubEmptyPromptHint => '指示を入力してリモート協調を開始';

  @override
  String get hubLoadingText => '読み込み中...';

  @override
  String get hubLoadMoreMessages => '過去のメッセージを読み込む';

  @override
  String get hubRewoundChatOnly => '会話を巻き戻しました（コードは維持）';

  @override
  String get hubRewoundWithCode => '会話とファイル変更を巻き戻しました';

  @override
  String get hubRetryNoUserMsg => '再生成できるユーザー質問が見つかりません';

  @override
  String get hubCreatingAndSending => '新しいセッションを作成して送信中...';

  @override
  String get hubScrollNewMsgTip => '新着メッセージがあります。最下部へ移動';

  @override
  String get hubScrollBottomTip => '最下部へ移動';

  @override
  String get hubCompactSentToast => '/compact を送信しました';

  @override
  String get hubResizeRightTip => 'ドラッグで幅を調整、ダブルクリックで初期幅に戻す';

  @override
  String get hubRightResetToast => 'ワークスペース幅をリセットしました';

  @override
  String get hubBtwStoppedMsg => 'サイド質問を停止しました';

  @override
  String get hubSelectNodeFirst => '先にノードを選択してください';

  @override
  String get hubBtwEmptyResponse => 'サイド質問の応答がありませんでした';

  @override
  String hubBtwFailed(String error) {
    return 'サイド質問に失敗: $error';
  }

  @override
  String get hubTermReleaseTip => 'ターミナルセッションを終了して解放';

  @override
  String get hubOpenWorkspaceReadOnly => '読み取り専用のためワークスペースを作成・変更できません';

  @override
  String hubProjectCreatedToast(String name) {
    return 'プロジェクトを作成して開きました: $name';
  }

  @override
  String hubProjectOpenedToast(String name) {
    return 'プロジェクトを開きました: $name';
  }

  @override
  String get hubReadingFile => 'ファイルを読み込み中...';

  @override
  String hubTransferSentToast(String file, String node, String path) {
    return '送信完了: $file → $node ($path)';
  }

  @override
  String get hubResizeTermTip => 'ドラッグで高さを調整、ダブルクリックで半画面/全画面';

  @override
  String get hubRegenerateTitle => '回答を再生成';

  @override
  String hubRegenerateBody(int step) {
    return 'ユーザー質問（ステップ #$step）まで戻して再送信します。';
  }

  @override
  String get hubRegenerateRevertCode => 'このターンのファイル変更も元に戻す';

  @override
  String get hubRegenerateConfirm => '再生成する';

  @override
  String get hubPowerTargetFallback => '現在のノード';

  @override
  String hubPowerRunning(String target, String action) {
    return '$target は $action を実行中...';
  }

  @override
  String hubPowerCountdown(String target, int sec, String action) {
    return '$target はアイドル状態です。$sec秒後に$actionします';
  }

  @override
  String hubPowerDebounce(String target, int sec, String action) {
    return '$target アイドル確認中（$sec秒後に$actionカウントダウン）';
  }

  @override
  String hubPowerAfterTurn(String target, String action) {
    return '予約済み：$target の現在のターン完了後に$action';
  }

  @override
  String hubPowerPartRunning(int count) {
    return '$count 件実行中';
  }

  @override
  String hubPowerPartApprovals(int count) {
    return '$count 件承認待ち';
  }

  @override
  String hubPowerPartQueued(int count) {
    return '$count 件待機中';
  }

  @override
  String hubPowerScheduled(String target, String action, String detail) {
    return '予約済み：$target の全タスク完了後に$action$detail';
  }

  @override
  String get hubPowerActionReboot => '再起動';

  @override
  String get hubPowerActionSleep => 'スリープ';

  @override
  String get hubPowerActionShutdown => 'シャットダウン';

  @override
  String dlDownloadedBytes(String bytes) {
    return '$bytes ダウンロード済み...';
  }

  @override
  String get dlConnecting => '安全なダウンロード接続を確立中...';

  @override
  String get dlFetchingPreview => 'プレビューを取得中...';

  @override
  String get dlDownloadingFile => 'ファイルをダウンロード中...';

  @override
  String get splitResizeTip => 'ドラッグで分割比率を調整、ダブルクリックで 50:50 に戻す';

  @override
  String get splitResetToast => '分割比率を 50:50 に戻しました';

  @override
  String get pairingConfigWriteErr =>
      '%APPDATA%\\TetraSync\\agent_config.json の書き込みに失敗しました';

  @override
  String pairingSelfDoneToast(String name) {
    return 'ローカルノード $name をペアリングして起動しました';
  }

  @override
  String pairingSelfFailedToast(String error) {
    return 'ローカルペアリングに失敗しました: $error';
  }

  @override
  String pairingCodeGenFailed(String error) {
    return 'ペアリングコードの生成に失敗しました: $error';
  }

  @override
  String get pairingHostTitle => 'ローカルホストノード統合管理';

  @override
  String pairingStatusOnline(String ver) {
    return 'オンライン $ver';
  }

  @override
  String get pairingStatusStopped => 'ペアリング済み（停止中）';

  @override
  String get pairingStatusUnpaired => '未ペアリング';

  @override
  String get pairingRefreshTip => 'ローカル状態を更新';

  @override
  String get pairingNodeIdLabel => 'ノード ID';

  @override
  String get pairingDisplayNameLabel => '表示名';

  @override
  String get pairingIpLabel => 'Tailscale / LAN IP';

  @override
  String get pairingPortLabel => 'ポート';

  @override
  String get pairingSelfBtnBusy => 'ペアリング・起動中...';

  @override
  String get pairingSelfBtn => 'ローカルノードをペアリング＆起動';

  @override
  String get pairingTrayStartedToast => 'タスクトレイを起動しました';

  @override
  String get pairingTrayNotFoundToast => 'トレイプログラムが見つかりません';

  @override
  String get pairingLaunchTrayBtn => 'トレイ起動';

  @override
  String get pairingAutoStartTitle => 'OS 起動時にタスクトレイに常駐';

  @override
  String get pairingAutoStartErr => '自動起動レジストリの変更に失敗しました';

  @override
  String get pairingGenCodeTitle => 'ペアリングコードを生成';

  @override
  String get pairingGenerating => '生成中...';

  @override
  String get pairingGenerateBtn => '生成';

  @override
  String get pairingRegenerateBtn => '再生成';

  @override
  String get pairingCodeValid5Min => '5分間有効';

  @override
  String get pairingCopiedCmdToast => 'ペアリングコマンドをコピーしました';

  @override
  String get pairingCopyCmdBtn => 'コマンドをコピー';

  @override
  String get pluginSavedToast => '保存しました';

  @override
  String get pluginSaveFailedToast => '保存に失敗しました';

  @override
  String pluginSaveErrToast(String error) {
    return '保存に失敗しました: $error';
  }

  @override
  String get pluginNoQuotaTool => 'ローカルの agy-quota ツールまたは設定が見つかりません';

  @override
  String pluginConfigPathLabel(String path) {
    return '設定ファイル：$path';
  }

  @override
  String get pluginSaveThresholdBtn => 'しきい値を保存';

  @override
  String pluginAlertThresholdLabel(String unit) {
    return '警告しきい値 ($unit)';
  }

  @override
  String pluginPasteKeyHint(String label) {
    return '新しい $label API Key を貼り付け...';
  }

  @override
  String get pluginAddKeyBtn => 'Key を追加';

  @override
  String get pluginNoWebclassConfig => 'WebClass 設定ファイルが見つかりません';

  @override
  String get pluginWcAccountSection => 'アカウントと入口';

  @override
  String get pluginWcUserLabel => 'WebClass アカウント';

  @override
  String get pluginWcPassLabel => 'WebClass パスワード';

  @override
  String get pluginWcPassSetHint => '設定済み（入力すると上書き）';

  @override
  String get pluginWcPassUnsetHint => '未設定';

  @override
  String get pluginWcUrlLabel => 'WebClass 入口 URL';

  @override
  String get pluginWcScheduleSection => '定期巡回とクラウドアーカイブ';

  @override
  String get pluginWcDailyTimeLabel => '毎日の巡回時刻';

  @override
  String get pluginWcTzLabel => 'タイムゾーン';

  @override
  String get pluginWcEnableSchedule => '定期巡回を有効にする';

  @override
  String get pluginWcRcloneRemote => 'rclone リモート';

  @override
  String get pluginWcRootId => 'アーカイブルート ID';

  @override
  String get pluginWcStateId => '共有状態ファイル ID';

  @override
  String get pluginWcReportId => '共有レポート ID';

  @override
  String get pluginWcSaveBtn => 'WebClass 設定を保存';

  @override
  String get pluginNoMailConfig => 'マルチメール設定ファイルが見つかりません';

  @override
  String get pluginMailAccountSection => 'メールアカウント設定';

  @override
  String get pluginMailTokenReady => 'Token 準備完了';

  @override
  String get pluginMailTokenMissing => 'Token 未設定';

  @override
  String get pluginMailAddressHint => 'メールアドレス';

  @override
  String get pluginMailPolicySection => '整理ポリシーとスキャン範囲';

  @override
  String get pluginMailDryRun => 'ドライラン（読み取り専用）';

  @override
  String get pluginMailAllowTrash => 'アーカイブ時のゴミ箱移動を許可';

  @override
  String get pluginMailEnableDigest => '日報通知を有効にする';

  @override
  String get pluginMailEnableBackup => '自動バックアップを有効にする';

  @override
  String get pluginMailDailyTime => '毎日実行時刻';

  @override
  String get pluginMailBackupRemote => 'バックアップ先';

  @override
  String get pluginMailLookbackDays => '初回遡及日数';

  @override
  String get pluginMailOverlapHours => '重複スキャン(h)';

  @override
  String get pluginMailPriorityHours => '重点日報範囲(h)';

  @override
  String get pluginMailSaveBtn => 'マルチメール設定を保存';

  @override
  String pluginLoadFailed(String error) {
    return 'プラグイン設定の読み込みに失敗しました：$error';
  }

  @override
  String get pluginReloadTip => '設定を再読み込み';

  @override
  String get autoTplDigestName => '毎日のメール・予定モーニングダイジェスト';

  @override
  String get autoTplDigestDesc => '直近24時間の重要メールと本日の予定・タスクを要約';

  @override
  String get autoTplDigestTime => '毎日 08:00';

  @override
  String get autoTplGitName => '未コミット変更とテスト定期点検';

  @override
  String get autoTplGitDesc => 'ワークスペースの git status、静的解析、テスト状態を確認';

  @override
  String get autoTplGitTime => '毎日 22:00';

  @override
  String get autoTplQuotaName => '常駐サービスと API 利用枠点検';

  @override
  String get autoTplQuotaDesc => '主要バックグラウンドサービスの稼働と API 残高を確認';

  @override
  String get autoTplQuotaTime => '毎日 09:00';

  @override
  String get autoTplWeeklyName => '週間 Git 変更サマリー';

  @override
  String get autoTplWeeklyDesc => '今週の各リポジトリのコミット履歴とマイルストーンを集約';

  @override
  String get autoTplWeeklyTime => '毎週日曜 20:00';

  @override
  String autoToggledToast(String name, String state) {
    return '「$name」を$stateにしました（config.json に同期）';
  }

  @override
  String get autoStateEnabled => '有効';

  @override
  String get autoStateDisabled => '無効';

  @override
  String autoToggleFailed(String error) {
    return '状態の切り替えに失敗: $error';
  }

  @override
  String get autoRunOnceFailed => '単発実行の開始に失敗しました';

  @override
  String autoRunOnceStarted(String node) {
    return '$node で単発実行を開始しました';
  }

  @override
  String get autoOpenSessionBtn => 'セッションを開く';

  @override
  String autoTriggerFailed(String error) {
    return '実行の開始に失敗: $error';
  }

  @override
  String autoLoadLogFailed(String error) {
    return 'スケジュールログの読み込みに失敗: $error';
  }

  @override
  String get autoDeleteTitle => '自動化タスクを削除しますか？';

  @override
  String autoDeleteBody(String name, String id) {
    return '「$name」($id) を削除しますか？\nsidecar.json と config.json の設定が削除されます（過去の会話履歴は残ります）。';
  }

  @override
  String get autoDeleteConfirmBtn => '削除する';

  @override
  String autoDeletedToast(String name) {
    return '「$name」を削除しました';
  }

  @override
  String autoDeleteFailed(String error) {
    return '削除に失敗: $error';
  }

  @override
  String autoCreatedToast(String name) {
    return '自動化「$name」を作成しました';
  }

  @override
  String autoUpdatedToast(String name) {
    return '「$name」を更新しました（既存の権限設定を保持）';
  }

  @override
  String get autoCreateVerb => '作成';

  @override
  String get autoUpdateVerb => '更新';

  @override
  String autoActionFailed(String verb, String error) {
    return '$verbに失敗: $error';
  }

  @override
  String get autoUnknownTime => '不明な時刻';

  @override
  String get autoBackToChatTip => '会話に戻る';

  @override
  String get autoTitle => '自動化';

  @override
  String get autoRefreshTip => '自動化一覧を更新';

  @override
  String get autoNewBtn => '新規自動化';

  @override
  String get autoEmptyTitle => '定期実行タスクをスケジュール';

  @override
  String get autoEmptyWriteDesc =>
      'バックグラウンドで巡回やダイジェストを定期実行します。下のテンプレートから入力できます';

  @override
  String get autoEmptyReadOnlyDesc => 'このノードに自動化タスクはありません（読み取り専用）';

  @override
  String get autoCreateBlankBtn => '空白から新規作成';

  @override
  String get autoBadgeEnabled => '有効';

  @override
  String get autoBadgeDisabled => '無効';

  @override
  String autoRecentRunStatus(String time, String outcome) {
    return '直近: $time · $outcome';
  }

  @override
  String get autoRunOk => '成功';

  @override
  String get autoRunFail => '失敗';

  @override
  String get autoStatusHealthy => '状態: 正常';

  @override
  String get autoStatusStartFailed => '起動失敗';

  @override
  String autoWorkspaceChip(String name) {
    return 'ワークスペース: $name';
  }

  @override
  String autoGrantsChip(int count) {
    return '権限 ×$count';
  }

  @override
  String get autoNoSessionYet => 'セッションなし';

  @override
  String get autoLatestSession => '最新セッション';

  @override
  String get autoRunNowBtn => '今すぐ実行';

  @override
  String autoHistoryTab(int count) {
    return '実行履歴 ($count)';
  }

  @override
  String get autoLogsTab => 'スケジュールログ';

  @override
  String get autoNoHistory => '実行履歴はまだありません';

  @override
  String get autoOpenSessionLink => 'セッションを開く →';

  @override
  String get autoNoLogs => 'スケジュールログはありません';

  @override
  String get autoFormValidationRequired => 'タスク名、ID、プロンプトを入力してください';

  @override
  String get autoFormValidationCron => 'Cron 式は5つのフィールド（分 時 日 月 曜日）が必要です';

  @override
  String autoFormEditTitle(String name) {
    return '自動化を編集：$name';
  }

  @override
  String get autoFormNewTitle => '新規自動化タスク';

  @override
  String get autoFormTemplatesTitle => 'クイックテンプレート（タップで入力）';

  @override
  String get autoFormNameLabel => 'タスク名 *';

  @override
  String get autoFormIdLabel => 'タスク ID (kebab-case) *';

  @override
  String get autoFormIdImmutableHelper => '既存のタスク ID は変更できません';

  @override
  String get autoFormIdPatternHelper => '小文字英数字、- と _ のみ';

  @override
  String get autoFormDescLabel => '説明（任意）';

  @override
  String get autoFormCronHeader => '実行スケジュール (Cron)';

  @override
  String get autoFormCadenceHourly => '毎時';

  @override
  String get autoFormCadenceDaily => '毎日';

  @override
  String get autoFormCadenceWeekly => '毎週';

  @override
  String get autoFormCadenceCustom => 'カスタム Cron';

  @override
  String get autoFormMinuteLabel => '毎時の分 (0-59)';

  @override
  String get autoFormHoursMultiLabel => '実行時刻（カンマ区切り可 例: 9,21）';

  @override
  String get autoFormWeekdayLabel => '曜日';

  @override
  String get autoFormWeekdayMon => '毎週月曜';

  @override
  String get autoFormWeekdayFri => '毎週金曜';

  @override
  String get autoFormWeekdayWorkdays => '平日 (月〜金)';

  @override
  String get autoFormWeekdaySun => '毎週日曜';

  @override
  String get autoFormHourLabel => '時 (0-23)';

  @override
  String get autoFormCronExprLabel => '5フィールド Cron 式';

  @override
  String get autoFormTzLabel => 'IANA タイムゾーン';

  @override
  String get autoFormPromptLabel => '実行プロンプト *';

  @override
  String get autoFormWsLabel => '関連ワークスペースパス（任意）';

  @override
  String get autoFormPermNotice =>
      '注：保存時も既存の agent_permissions 権限ルールはそのまま保持されます。';

  @override
  String get portalStatusSendingText => 'テキスト送信中';

  @override
  String portalStatusTextDelivered(String node) {
    return '$node にテキストを送信しました';
  }

  @override
  String get portalStatusTextFailed => 'テキスト送信失敗';

  @override
  String portalStatusDropChooseTarget(int count) {
    return '$count 件のファイルの送信先を選択';
  }

  @override
  String get portalErrFileTooLarge => 'ゲートウェイ/CF 上限 (100MB) 超過';

  @override
  String portalErrNodeOffline(int code) {
    return '相手ノードがタイムアウト/オフライン ($code)';
  }

  @override
  String get portalErrTimeout => '転送がタイムアウトしました';

  @override
  String portalStatusQueued(int count) {
    return '待機中 (+$count)';
  }

  @override
  String portalStatusSendingPct(int pct) {
    return '転送中 $pct%';
  }

  @override
  String get portalStatusLocalFilesOnly => 'ローカルファイルのみ対応';

  @override
  String portalStatusSendingFile(String name) {
    return '$name を送信中';
  }

  @override
  String portalStatusDeliveredCount(int count) {
    return '$count 件のファイルを送信しました';
  }

  @override
  String get portalStatusDeliveredDir => '受信フォルダーへ送信しました';

  @override
  String portalStatusPartialFail(int ok, int fail) {
    return '$ok 成功 / $fail 失敗';
  }

  @override
  String get portalStatusTransferFailed => '転送失敗';

  @override
  String get portalStatusDropHint => 'ドロップしてノードを選択';

  @override
  String get portalMenuExpandConsole => 'メインコンソールを開く';

  @override
  String get portalMenuOpenInbox => '受信フォルダーを開く';

  @override
  String get portalMenuViewLogs => '転送ログを見る';

  @override
  String get portalMenuExpressOn => '✓ ドロップで選択中ノードへ即送信';

  @override
  String get portalMenuExpressOff => 'ドロップ時に送信先ノードを選択';

  @override
  String get portalMenuAutoCopyText => '受信テキストを自動でクリップボードへ';

  @override
  String get portalMenuTrayOnly => 'UI を閉じる（トレイに常駐のみ）';

  @override
  String portalTextInputHint(String target) {
    return '$target へ送信するテキストを入力...';
  }

  @override
  String get portalTargetFallback => '対象ノード';

  @override
  String get portalClipboardEmpty => 'クリップボードが空です';

  @override
  String get portalSendClipboardBtn => 'クリップボード';

  @override
  String get portalLogsTitle => '転送ログ';

  @override
  String get portalOpenDirShort => 'フォルダーを開く';

  @override
  String get portalMarkAllRead => 'すべて既読';

  @override
  String get portalNoLogs => '転送履歴はありません';

  @override
  String get portalLogFailBadge => '失敗';

  @override
  String get portalCopiedText => 'テキストをコピーしました';

  @override
  String get portalLocateBtn => '表示';

  @override
  String get portalUnselectedNode => 'ノード未選択';

  @override
  String get portalSendHere => 'ここへ送信';

  @override
  String get portalOpenInboxBtn => '受信フォルダーを開く';

  @override
  String get settingsConnectLocalForDirErr => 'フォルダーを変更する前にローカルノードへ接続してください';

  @override
  String get settingsInboxResetToast => 'デフォルトの受信フォルダーに戻しました';

  @override
  String get settingsInboxUpdatedToast => 'デフォルトの受信フォルダーを更新しました';

  @override
  String settingsInboxUpdateErr(String error) {
    return '受信フォルダーの更新に失敗: $error';
  }

  @override
  String settingsGithubUnreachable(String error) {
    return 'GitHub Releases に接続できません：$error';
  }

  @override
  String settingsCheckUpdateErr(String error) {
    return 'バージョン確認に失敗: $error';
  }

  @override
  String get settingsDownloadingWinUpdate => 'Windows 更新パッケージをダウンロード中...';

  @override
  String get settingsDownloadingAppUpdate => '更新パッケージをダウンロード中...';

  @override
  String get settingsDownloadAppErr => 'ダウンロードに失敗しました。ブラウザーからの取得をお試しください';

  @override
  String get settingsAutoUpdateStarted => '自動更新を開始しました。完了後に自動再起動します';

  @override
  String get settingsAutoUpdateErr => '自動更新の開始に失敗しました。ブラウザーから手動更新してください';

  @override
  String get settingsInstallerLaunched => 'インストーラーを起動しました。案内に従って更新してください';

  @override
  String get settingsInstallerErr => 'インストーラーの起動に失敗しました';

  @override
  String get settingsUnknownSourcesHint => '「提供元不明のアプリのインストール」を許可してから再度お試しください';

  @override
  String get settingsBrowserDownloadBtn => 'ブラウザーで開く';

  @override
  String settingsUserPermsSaved(String user) {
    return '$user のノード権限を保存しました';
  }

  @override
  String settingsUserKicked(String user, int count) {
    return '$user を強制ログアウトしました（$count セッション解除）';
  }

  @override
  String settingsOpFailed(String error) {
    return '操作に失敗: $error';
  }

  @override
  String get settingsCreateUserTitle => 'ゲートウェイユーザーを新規作成';

  @override
  String get settingsCreateUserUsername => 'ユーザー名（例: guest）';

  @override
  String get settingsCreateUserDisplay => '表示名（任意）';

  @override
  String get settingsCreateUserPass => '初期パスワード（8文字以上）';

  @override
  String get settingsCreateUserRole => 'ロール';

  @override
  String get settingsRoleMember => 'member（一般ユーザー）';

  @override
  String get settingsRoleAdmin => 'admin（管理者）';

  @override
  String get settingsCreateUserValidation => 'ユーザー名と8文字以上のパスワードを入力してください';

  @override
  String settingsCreateUserErr(String error) {
    return '作成に失敗: $error';
  }

  @override
  String get settingsCreateBtn => '作成';

  @override
  String get settingsNodeTooOldCheck =>
      'ノードのバージョンが古くリモート更新非対応です（update_windows_agent.ps1 を一度実行してください）';

  @override
  String settingsCheckFailed(String error) {
    return '確認に失敗: $error';
  }

  @override
  String get settingsNodeUpdateSent => 'ノード更新コマンドを送信しました';

  @override
  String settingsNodeRestartingUpdate(String name) {
    return '$name が再起動して更新中...';
  }

  @override
  String get settingsNodeUpdateNotRun => '更新は実行されませんでした';

  @override
  String get settingsNodeTooOldUpdate => 'ノードが古いため一度手動で更新してください';

  @override
  String settingsNodeUpdateErr(String error) {
    return '更新に失敗: $error';
  }

  @override
  String get settingsNotifyMinRunErr => '完了通知しきい値は 0〜3600 秒で指定してください';

  @override
  String get settingsNotifyAskDelayErr => '確認待機遅延は 1〜600 秒で指定してください';

  @override
  String get settingsNotifySavedPersisted => '通知設定を保存・反映しました';

  @override
  String get settingsNotifySavedMem => '通知設定をメモリに反映しました';

  @override
  String settingsNotifySaveErr(String error) {
    return '通知設定の保存に失敗: $error';
  }

  @override
  String settingsNotifyChannelErr(String error) {
    return '通知チャンネルの切り替えに失敗: $error';
  }

  @override
  String get settingsTestNotifySent => 'テスト通知を送信しました';

  @override
  String get settingsTestNotifyFail => 'テスト通知の送信に失敗しました';

  @override
  String settingsTestNotifyErr(String error) {
    return 'テスト通知エラー: $error';
  }

  @override
  String get settingsSummaryDesktopCapsule => '転送カプセル · 受信フォルダー';

  @override
  String get settingsSummaryDesktopTray => 'トレイに常駐 · 受信フォルダー';

  @override
  String settingsSummaryNodePowerArmed(String node, String action) {
    return '$node · 予約済み（$action）';
  }

  @override
  String get settingsSummaryNodePowerFallback => 'ノードと電源';

  @override
  String get settingsSummaryNotifyChecking => '通知を確認中';

  @override
  String get settingsSummaryNotifyOff => '通知オフ';

  @override
  String get settingsSummaryAssistant => 'API 利用枠 · WebClass · マルチメール';

  @override
  String settingsSummaryAbout(String name, String ver, String updateBadge) {
    return '$name · v$ver$updateBadge';
  }

  @override
  String get settingsHasNewVersionBadge => ' · 新バージョンあり';

  @override
  String get settingsCloseTip => '設定を閉じる';

  @override
  String get settingsBackCatTip => 'カテゴリ一覧に戻る';

  @override
  String get settingsBackTip => '戻る';

  @override
  String get settingsSplashAnimTitle => '起動アニメーション';

  @override
  String get settingsScaleCompact => 'コンパクト 85%';

  @override
  String get settingsScaleStandard => '標準 100%';

  @override
  String get settingsScaleComfort => '快適 115%';

  @override
  String get settingsScaleLarge => '大 130%';

  @override
  String get settingsWebZoomHint =>
      'Web 版は Ctrl+ホイール、Ctrl+ / - で拡大縮小、Ctrl+0 でリセットできます';

  @override
  String get settingsAndroidWidgetTitle => 'Android ホームウィジェット';

  @override
  String get settingsWidgetRefreshedToast => 'ウィジェットを更新しました';

  @override
  String get settingsWidgetRefreshBtn => '今すぐ更新';

  @override
  String get settingsWidgetClockFont => 'ウィジェット時計フォント';

  @override
  String settingsWidgetPinnedCount(int count, int max) {
    return '固定中のセッション ($count/$max)';
  }

  @override
  String get settingsWidgetEmpty => '固定中のセッションはありません';

  @override
  String get settingsMoveUpTip => '上へ';

  @override
  String get settingsMoveDownTip => '下へ';

  @override
  String get settingsUnpinTip => '固定解除';

  @override
  String get settingsBatteryOptTitle => 'バックグラウンド維持 / バッテリー最適化を無視';

  @override
  String get settingsBatteryAllowed => '許可済み';

  @override
  String get settingsBatteryGoSet => '設定へ';

  @override
  String get settingsCloseWindowAsk => '毎回確認';

  @override
  String get settingsCloseWindowTray => 'トレイに常駐のみ';

  @override
  String get settingsComposerSection => 'メッセージと入力';

  @override
  String get settingsRunningSendPolicy => '実行中の送信動作';

  @override
  String get settingsSendShortcutTitle => '送信ショートカット';

  @override
  String get settingsShortcutCtrlEnter => 'Ctrl+Enter で送信 / Enter で改行';

  @override
  String get settingsShortcutEnter => 'Enter で送信 / Shift+Enter で改行';

  @override
  String get settingsNodeUpdateSection => 'ノードバージョンとリモート更新';

  @override
  String get settingsNoRegisteredNodes => '登録済みノードがありません';

  @override
  String get settingsNodeVersionUnknown => '旧版 / 不明';

  @override
  String get settingsCheckingBtn => '確認中...';

  @override
  String get settingsCheckUpdateBtn => '更新を確認';

  @override
  String get settingsUpdatingBtn => '更新中...';

  @override
  String get settingsForceUpdateBtn => '強制更新';

  @override
  String get settingsOneClickUpdateBtn => '更新する';

  @override
  String get settingsUserMgmtSection => 'ユーザーと権限管理';

  @override
  String get settingsRefreshUsersTip => 'ユーザー一覧を更新';

  @override
  String get settingsNewUserBtn => '新規ユーザー';

  @override
  String get settingsNoManageableUsers => '管理可能なユーザーがいません';

  @override
  String settingsDefaultNodePrefix(String node) {
    return '既定: $node';
  }

  @override
  String get settingsCollapseBtn => '閉じる';

  @override
  String get settingsEditPermsBtn => '権限を編集';

  @override
  String get settingsPermRead => '読';

  @override
  String get settingsPermWrite => '書';

  @override
  String get settingsPermDelete => '削';

  @override
  String get settingsDefaultBadge => '既定';

  @override
  String get settingsKickBtn => '強制ログアウト';

  @override
  String get settingsSavePermsBtn => '権限を保存';

  @override
  String get settingsGatewaySection => 'ゲートウェイ接続';

  @override
  String get settingsSaveUrlBtn => 'アドレスを保存';

  @override
  String get settingsDirectUrlHint =>
      'http://192.168.1.10:8768 または Tailscale 直接アドレス（任意）';

  @override
  String get settingsNotifySection => 'タスク通知';

  @override
  String get settingsSendingBtn => '送信中...';

  @override
  String get settingsTestBtn => 'テスト';

  @override
  String settingsNotifyThresholdSummary(int min, int ask) {
    return '完了 ≥ ${min}s / 確認待機 ≥ ${ask}s';
  }

  @override
  String get settingsNotifyMinRunLabel => '完了通知しきい値 (秒)';

  @override
  String get settingsNotifyAskDelayLabel => '確認待機遅延 (秒)';

  @override
  String get settingsSaveNotifyBtn => '通知設定を保存';

  @override
  String get settingsRoleAdminLabel => '管理者';

  @override
  String get settingsRoleMemberLabel => 'メンバー';

  @override
  String get settingsCurrentAccountSection => '現在のアカウント';

  @override
  String get settingsAppUpdateSection => 'アプリバージョンと更新';

  @override
  String settingsCurrentVersionLabel(String ver) {
    return '現在のバージョン v$ver';
  }

  @override
  String get settingsUpToDate => '最新です';

  @override
  String settingsNewVersionFound(String ver, String size) {
    return '新バージョン v$ver$size が見つかりました';
  }

  @override
  String get settingsUpdateNowRestart => '今すぐ更新して再起動';

  @override
  String get settingsDownloadAndUpdate => 'ダウンロードして更新';

  @override
  String get settingsInstallNow => '今すぐインストール';

  @override
  String get settingsDownloadAndInstall => 'ダウンロードしてインストール';

  @override
  String get settingsIgnoreVersion => 'このバージョンを無視';

  @override
  String settingsPowerBusyRunning(int count) {
    return '実行中 $count 件';
  }

  @override
  String settingsPowerBusyApprovals(int count) {
    return '承認待ち $count 件';
  }

  @override
  String settingsPowerBusyQueued(int count) {
    return '待機中 $count 件';
  }

  @override
  String settingsPowerConfirmTitle(String action, String node) {
    return '$node を今すぐ$actionしますか？';
  }

  @override
  String settingsPowerBusyWarning(String details) {
    return '警告：$details があります。即時実行するとタスクが中断されます。';
  }

  @override
  String settingsPowerConfirmRebootDesc(String node) {
    return '確定すると約5秒後に $node を再起動します。';
  }

  @override
  String settingsPowerConfirmShutdownDesc(String node) {
    return '確定すると約5秒後に $node をシャットダウンします。';
  }

  @override
  String settingsPowerConfirmBtn(String action) {
    return '$actionを確定';
  }

  @override
  String settingsPowerSentToast(String node, String action) {
    return '$node に即時$actionコマンドを送信しました（約5秒後に実行）';
  }

  @override
  String get settingsPowerActionSleep => 'スリープ';

  @override
  String get settingsPowerSection => 'ノードの電源制御';

  @override
  String settingsPowerGatewayUnsupported(String node) {
    return 'ゲートウェイホスト（$node）はリモート電源制御に非対応です';
  }

  @override
  String settingsPowerReadOnly(String node) {
    return '$node に対して読み取り専用アクセスです';
  }

  @override
  String get settingsPowerNotEnabled => 'このノードではリモート電源制御が有効になっていません';

  @override
  String get settingsPowerCancelArm => '予約を解除';

  @override
  String get settingsPowerSubmitting => '送信中...';

  @override
  String settingsPowerEnableAfter(String action) {
    return '完了後に$action';
  }

  @override
  String get settingsPowerImmediateTitle => '即時電源操作';

  @override
  String get settingsPowerImmediateReboot => '今すぐ再起動';

  @override
  String get settingsPowerImmediateShutdown => '今すぐシャットダウン';

  @override
  String get settingsPortalSection => '転送カプセルと受信フォルダー';

  @override
  String get settingsPortalInboxCustom => 'カスタム';

  @override
  String get settingsPortalInboxDefault => '既定フォルダー';

  @override
  String get settingsPortalCopiedDir => '受信フォルダーのパスをコピーしました';

  @override
  String get settingsPortalNoLocalDir => 'ローカルフォルダーが見つかりません';

  @override
  String get settingsPortalOpenFolder => 'フォルダーを開く';

  @override
  String get settingsPortalChangeDir => 'フォルダーを変更';

  @override
  String get settingsPortalLogTitle => 'ノード間転送ログ';

  @override
  String settingsPortalLogCount(int count) {
    return '全 $count 件';
  }

  @override
  String get settingsPortalViewLogsBtn => '転送ログを見る';

  @override
  String get settingsPortalConnectForLogs => 'ログを見る前にローカルノードへ接続してください';

  @override
  String settingsPortalLoadLogsErr(String error) {
    return 'ログの読み込みに失敗: $error';
  }

  @override
  String get settingsPortalClearLogsTip => '履歴を消去';

  @override
  String get settingsPortalClearLogsTitle => '転送ログを消去しますか？';

  @override
  String get settingsPortalClearLogsBody => '履歴のみ消去され、受信済みのファイルは削除されません。';

  @override
  String get settingsPortalFilterAll => 'すべて';

  @override
  String get settingsPortalFilterReceived => '受信';

  @override
  String get settingsPortalFilterSent => '送信';

  @override
  String get settingsPortalNoLogs => '転送履歴はまだありません';

  @override
  String get settingsPortalBadgeFail => '✕ 失敗';

  @override
  String get settingsPortalBadgeSent => '↑ 送信';

  @override
  String get settingsPortalBadgeRecv => '↓ 受信';

  @override
  String settingsPortalErrReason(String reason) {
    return '理由: $reason';
  }

  @override
  String get settingsPortalCopiedText => 'テキストをコピーしました';

  @override
  String get settingsPortalLocateFile => 'ファイルを表示';

  @override
  String get settingsPortalCopyText => 'テキストをコピー';

  @override
  String get errUnauthorized => 'ログインセッションが切れたか権限がありません。再ログインしてください。';

  @override
  String get errForbidden => 'この操作を実行する権限がありません。';

  @override
  String get errNotFound => '対象のリソースが見つからないか削除されました。';

  @override
  String get errBinaryFile => 'バイナリファイルはテキスト表示に対応していません。';

  @override
  String get errNodeOffline => '対象ノードがオフラインまたはゲートウェイに到達できません。';

  @override
  String get errTimeout => 'リクエストがタイムアウトしました。接続を確認して再試行してください。';

  @override
  String get errNetwork => 'ネットワーク接続に失敗しました。ゲートウェイアドレスをご確認ください。';

  @override
  String get errUnknown => 'リクエストに失敗しました。しばらくしてから再試行してください。';

  @override
  String get accentNameNordAmber => 'ノードゴールド';

  @override
  String get accentNameTeal => 'フロストティール';

  @override
  String get accentNameBlue => 'ミスティスカイ';

  @override
  String get settingsPowerNoNode => '先に利用可能なノードを選択してください';

  @override
  String get settingsNodeUpdateNotGit =>
      'このノードは Git デプロイではないため、リモート自己更新に対応していません';

  @override
  String settingsNodeUpdatePortableIdle(String version) {
    return 'Windows ポータブル版 v$version（クリックして更新を確認）';
  }

  @override
  String settingsNodeUpdatePortableUpToDate(String version) {
    return 'ポータブル版 v$version は最新です';
  }

  @override
  String settingsNodeUpdatePortableNoAsset(String version) {
    return '新バージョン v$version が見つかりましたが、Windows アーカイブがありません';
  }

  @override
  String settingsNodeUpdatePortableAvailable(String version) {
    return 'Windows 新バージョン v$version が利用可能です（ワンクリック更新可）';
  }

  @override
  String get settingsNodeUpdateDirty => '未コミットの変更が検出されたため、上書き防止のため自動更新をロックしました';

  @override
  String get settingsNodeUpdateUpToDate => '最新バージョンです';

  @override
  String settingsNodeUpdateBehindRunning(int behind, int running) {
    return '$behind 件の新しいコミットがあります（$running 件のセッションが実行中）';
  }

  @override
  String settingsNodeUpdateBehindReady(int behind) {
    return '$behind 件の新しいコミットがあります（ワンクリック更新可）';
  }

  @override
  String get onboardingEntryLabel => 'ガイド';

  @override
  String get onboardingSettingsTitle => 'セットアップガイド';

  @override
  String get onboardingSettingsSubtitle =>
      '仮想LAN（Tailscale / ZeroTier）・ノード連携・基本操作を再確認します';

  @override
  String get onboardingSettingsAction => 'ガイドを開く';

  @override
  String get onboardingSkip => 'スキップ';

  @override
  String get onboardingPrev => '戻る';

  @override
  String get onboardingNext => '次へ';

  @override
  String get onboardingDone => 'はじめる';

  @override
  String get onboardingCopiedToast => 'コマンドをコピーしました';

  @override
  String get onboardingCrumbSingle => '1台構成';

  @override
  String get onboardingCrumbMulti => '複数台';

  @override
  String get onboardingCrumbWin => 'Windows';

  @override
  String get onboardingCrumbLinux => 'Linux';

  @override
  String get onboardingCrumbIde => 'デスクトップIDE';

  @override
  String get onboardingCrumbCli => 'CLI';

  @override
  String get onboardingS1Title => '構成を選択';

  @override
  String get onboardingS1Sub => 'Gateway サービスが必要ですが、1台のみなら専用サーバーは不要です：';

  @override
  String get onboardingS1SingleTitle => '1台のみ使用';

  @override
  String get onboardingS1SingleBadge => '1台構成';

  @override
  String get onboardingS1SingleDesc =>
      '同じPCで Gateway とノードを起動し、仮想LAN または同一LAN経由で接続します。';

  @override
  String get onboardingS1MultiTitle => '複数台を管理';

  @override
  String get onboardingS1MultiBadge => '複数台構成';

  @override
  String get onboardingS1MultiDesc => '常時稼働PCで Gateway を動かし、他のPCを 6桁コードで連携します。';

  @override
  String get onboardingS2Title => 'OS とエンジンを選択';

  @override
  String get onboardingS2Sub => '操作対象PCの環境を選択してください：';

  @override
  String get onboardingS2OsLabel => 'OS';

  @override
  String get onboardingS2WinTitle => 'Windows';

  @override
  String get onboardingS2WinBadge => 'トレイアプリ';

  @override
  String get onboardingS2WinDesc => 'GUI トレイノードアプリで簡単にペアリングできます。';

  @override
  String get onboardingS2LinuxTitle => 'Linux';

  @override
  String get onboardingS2LinuxBadge => 'CLI + systemd';

  @override
  String get onboardingS2LinuxDesc => 'トレイアプリはなく、CLI で連携し常駐サービスとして動かします。';

  @override
  String get onboardingS2MacNote => '注：macOS ホストノードは現在未対応です。';

  @override
  String get onboardingS2EngLabel => 'Antigravity エンジン';

  @override
  String get onboardingS2IdeTitle => 'デスクトップ IDE';

  @override
  String get onboardingS2IdeBadge => 'Windows 推奨';

  @override
  String get onboardingS2IdeDesc => '起動中の IDE を操作します（--engine ide）。';

  @override
  String get onboardingS2CliTitle => 'CLI';

  @override
  String get onboardingS2CliBadge => 'Linux 推奨';

  @override
  String get onboardingS2CliDesc => 'GUI 不要で agy プロセスを制御します（--engine cli）。';

  @override
  String get onboardingS3Title => 'セットアップ手順';

  @override
  String get onboardingPlanNetTitle => '1. ネットワークとゲートウェイ設定';

  @override
  String get onboardingPlanNetDesc =>
      'Tailscale / ZeroTier / EasyTier 等の仮想LANで接続します（http://<IP>:8768、自前リレー Moon / DERP も可）。独自ドメインがある場合は、リバースプロキシ設定後にログイン画面の「ゲートウェイアドレスを設定」へ入力してください。（接続できない場合は 8768/8765 ポートのファイアウォール許可を確認）';

  @override
  String get onboardingPlanGwTitle => '2. 管理者作成と Gateway 起動';

  @override
  String get onboardingPlanGwDesc => '先に管理者ユーザーを作成し、ポート 8768 で起動します：';

  @override
  String get onboardingPlanWinSingleTitle => '3. トレイアプリ起動＆ログイン';

  @override
  String onboardingPlanWinSingleDesc(String engine) {
    return 'Windows トレイノード（$engine）を起動し、ゲートウェイアドレスを入力して接続します。（アカウント切替を使う場合は agy CLI も必要）';
  }

  @override
  String get onboardingPlanLinuxSingleTitle => '2. 管理者作成と Gateway・ノード起動';

  @override
  String get onboardingPlanLinuxSingleDesc =>
      '管理者を作成してから端末で実行します（systemd 常駐推奨）：';

  @override
  String get onboardingPlanLinuxSingleLoginTitle => '3. ログイン';

  @override
  String get onboardingPlanLinuxSingleLoginDesc => 'ゲートウェイアドレスを入力して接続します。';

  @override
  String get onboardingPlanCodeTitle => '2. 6桁コード発行';

  @override
  String get onboardingPlanCodeDesc => 'Gateway にログインし、「設定 → ノードと電源」から発行します。';

  @override
  String get onboardingPlanWinMultiTitle => '3. トレイアプリ連携';

  @override
  String onboardingPlanWinMultiDesc(String engine) {
    return '対象 Windows でトレイノード（$engine）を起動し、URL と 6桁コードを入力します。（アカウント切替を使う場合は agy CLI も必要）';
  }

  @override
  String get onboardingPlanLinuxPairTitle => '2. CLI ペアリング';

  @override
  String get onboardingPlanLinuxPairDesc => 'アプリで 6桁コードを発行し、Linux 端末で実行：';

  @override
  String get onboardingPlanLinuxStartTitle => '3. Linux ノード起動';

  @override
  String get onboardingPlanLinuxStartDesc => 'バックグラウンドで起動します：';

  @override
  String get onboardingS4Title => '基本機能ガイド';

  @override
  String get onboardingS4Sub => 'ログイン後に利用できる主な機能：';

  @override
  String get onboardingS4ChatTitle => '対話と承認';

  @override
  String get onboardingS4ChatDesc => '/ コマンド、@ 参照、実行承認、「ここまで戻す / 再生成」に対応。';

  @override
  String get onboardingS4WsTitle => '右ワークスペース';

  @override
  String get onboardingS4WsDesc => 'ファイル・差分レビュー・ターミナル・/btw サイド質問を統合。';

  @override
  String get onboardingS4PortalTitle => '転送カプセル（デスクトップ）';

  @override
  String get onboardingS4PortalDesc => 'ドラッグ＆ドロップでノード間へファイルや文字を即送信できます。';

  @override
  String get onboardingS2Prereq =>
      '前提：対象PCで Antigravity を導入・ログイン済みであること（IDE は起動したまま、CLI は事前ログインが必要）。';

  @override
  String get onboardingWinCliBtn => 'セッションを開いて agy CLI を確認・導入（任意）';

  @override
  String get onboardingWinCliPrompt =>
      'この Windows 環境に Antigravity CLI（agy / agy.exe）がインストールされ PATH に通っているか確認してください。未導入の場合は導入を手助けまたは自動インストールし agy --version を確認、導入済みの場合はバージョンとログイン状態を報告してください。';

  @override
  String get hubNoNodesTitle => '接続済みのホストノードがありません';

  @override
  String get hubNoNodesDesc => 'PC でノードエージェントを起動し、6桁のペアリングコードで連携してください。';

  @override
  String get hubNoNodesPairBtn => '設定でノードを連携';

  @override
  String get onboardingAccountTitle => 'ゲートウェイ管理者アカウント設定';

  @override
  String get onboardingAccountSub =>
      '次の手順のコマンド生成にのみ使用します（送信・保存はされません）。作成済みの場合はそのまま「次へ」を押してください。';

  @override
  String get onboardingAccountUserLabel => '管理者ユーザー名';

  @override
  String get onboardingAccountPassLabel => '管理者パスワード';

  @override
  String get onboardingAccountPassHint => 'パスワードを入力または生成';

  @override
  String get onboardingAccountGenPass => '自動生成';

  @override
  String get onboardingBootstrapLockedTitle => '初期管理者は作成済みです';

  @override
  String get onboardingBootstrapLockedDesc =>
      'ゲートウェイは初期化済みのため、セットアップガイドからの管理者作成は無効です。アカウント追加は管理者でログイン後、「設定 → ノードと電源 → ユーザー管理」で行ってください。';

  @override
  String get onboardingBootstrapSubmitBtn => '初期管理者を作成してログイン';

  @override
  String get loginBootstrapBannerBtn => '初回セットアップ：初期管理者アカウントを作成';

  @override
  String get settingsRenameNodeTitle => 'ノード名を変更';

  @override
  String get settingsRenameNodeLabel => 'ノード名';

  @override
  String get settingsRenameNodeEmptyErr => 'ノード名を入力してください';

  @override
  String settingsRenameNodeErr(String error) {
    return 'ノード名の変更に失敗しました：$error';
  }

  @override
  String get settingsRenameNodeDone => 'ノード名を更新しました';

  @override
  String get settingsEditProfileBtn => 'アカウント編集';

  @override
  String get settingsEditProfileTitle => 'アカウント情報を編集';

  @override
  String get settingsEditProfileEmptyErr => 'ユーザー名を入力してください';

  @override
  String settingsEditProfileErr(String error) {
    return 'アカウント更新に失敗しました：$error';
  }

  @override
  String get settingsEditProfileDone => 'アカウント情報を更新しました';

  @override
  String get settingsChangePassBtn => 'パスワード変更';

  @override
  String get settingsChangePassTitle => 'パスワードを変更';

  @override
  String get settingsCurrentPassLabel => '現在のパスワード';

  @override
  String get settingsNewPassLabel => '新しいパスワード（8文字以上）';

  @override
  String get settingsConfirmPassLabel => '新しいパスワード（確認）';

  @override
  String get settingsPassMinLenErr => 'パスワードは8文字以上にしてください';

  @override
  String get settingsPassMismatchErr => '新しいパスワードが一致しません';

  @override
  String settingsChangePassErr(String error) {
    return 'パスワード変更に失敗しました：$error';
  }

  @override
  String get settingsChangePassDone => 'パスワードを更新しました（他のセッションは無効化）';

  @override
  String get settingsResetPassBtn => 'パスワード再設定';

  @override
  String settingsResetPassTitle(String username) {
    return '$username のパスワードを再設定';
  }

  @override
  String settingsResetPassErr(String error) {
    return 'パスワード再設定に失敗しました：$error';
  }

  @override
  String settingsResetPassDone(String username) {
    return '$username のパスワードを再設定しました';
  }

  @override
  String get settingsGatewayUpdateTitle => 'ゲートウェイ自動更新';

  @override
  String get settingsGatewayApplyBtn => 'ゲートウェイを更新';

  @override
  String get settingsGatewayIdleHint => '「更新を確認」から最新の Release パッケージを取得します';

  @override
  String get settingsGatewayForceTitle => 'ゲートウェイを強制更新しますか？';

  @override
  String get settingsGatewayForceDesc => '実行中のセッションがあります。再起動すると数秒間接続が切れます。';

  @override
  String settingsGatewayUpdateErr(String error) {
    return 'ゲートウェイ更新に失敗しました：$error';
  }

  @override
  String get settingsGatewayAutoTitle => 'アイドル時に自動更新';

  @override
  String get settingsGatewayAutoDesc =>
      '新バージョン公開後、全ノードで 5 分間実行中セッションがない場合に自動更新・再起動します。';

  @override
  String get settingsGatewayAutoOnToast => 'アイドル時自動更新を有効にしました';

  @override
  String get settingsGatewayAutoOffToast => 'アイドル時自動更新を無効にしました';

  @override
  String get sidebarBatchSelect => '複数選択';

  @override
  String sidebarSelectedCount(int count) {
    return '$count 件選択';
  }

  @override
  String get sidebarSelectAll => 'すべて選択';

  @override
  String get sidebarDeselectAll => '選択解除';

  @override
  String get sidebarSelectGroup => 'グループ選択';

  @override
  String get sidebarDeselectGroup => 'グループ解除';

  @override
  String get sidebarDone => '完了';

  @override
  String sidebarBatchArchiveBtn(int count) {
    return 'アーカイブ ($count)';
  }

  @override
  String sidebarBatchDeleteBtn(int count) {
    return '削除 ($count)';
  }

  @override
  String sidebarBatchDeleteTitle(int count) {
    return '$count 件のセッションを完全に削除しますか？';
  }

  @override
  String get sidebarBatchDeleteDesc =>
      '選択したセッションと添付ファイルがディスクから完全に削除され、復元できません。';

  @override
  String sidebarBatchDeleteMore(int count) {
    return '…ほか $count 件';
  }

  @override
  String get hubArchiveFailedFallback => 'アーカイブに失敗しました';

  @override
  String hubBatchArchivedToast(int count) {
    return '$count 件のセッションをアーカイブしました';
  }

  @override
  String hubBatchRestoredToast(int count) {
    return '$count 件のセッションを復元しました';
  }

  @override
  String hubBatchDeletedToast(int count) {
    return '$count 件のセッションを完全に削除しました';
  }

  @override
  String get settingsInAppNotifySection => 'アプリ内通知';

  @override
  String get settingsInAppTaskBannerTitle => 'バックグラウンド完了バナー';

  @override
  String get settingsInAppTaskBannerDesc =>
      '他のセッション閲覧中に別タスクが完了すると上部バナーで通知し、ワンタップで切替できます';

  @override
  String get settingsPreviewBtn => 'プレビュー';

  @override
  String get bannerTaskCompleted => 'タスク完了';

  @override
  String get bannerViewBtn => '表示';

  @override
  String get bannerPreviewSampleTitle => 'サンプル：バックグラウンド解析とテストが完了';

  @override
  String get hubSplitToHorizontalTip => '左右分割に切替';

  @override
  String get hubSplitToVerticalTip => '上下分割に切替';

  @override
  String get hubSwapVerticalSplitTip => '上下のペインを入れ替え';

  @override
  String get chatMsgForkShort => 'フォーク';

  @override
  String get chatMsgForkedToast => '新しいセッションにフォークしました';

  @override
  String get chatMsgForkedSessionTitle => 'フォークしたセッション';

  @override
  String get chatPlanReviewTitle => 'プラン確認';

  @override
  String get chatPlanProceed => '続行';

  @override
  String get chatPlanProceeded => '続行済み';
}
