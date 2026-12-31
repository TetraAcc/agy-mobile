import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
    Locale('zh')
  ];

  /// No description provided for @appTitle.
  ///
  /// In zh, this message translates to:
  /// **'AGY Remote'**
  String get appTitle;

  /// No description provided for @zoomBadge.
  ///
  /// In zh, this message translates to:
  /// **'字号 {percent}%'**
  String zoomBadge(int percent);

  /// No description provided for @langFollowSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get langFollowSystem;

  /// No description provided for @langZh.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get langZh;

  /// No description provided for @langJa.
  ///
  /// In zh, this message translates to:
  /// **'日本語'**
  String get langJa;

  /// No description provided for @langEn.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get langEn;

  /// No description provided for @loginSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'远程协同工作台'**
  String get loginSubtitle;

  /// No description provided for @loginUsernameLabel.
  ///
  /// In zh, this message translates to:
  /// **'账号'**
  String get loginUsernameLabel;

  /// No description provided for @loginUsernameHint.
  ///
  /// In zh, this message translates to:
  /// **'输入用户名'**
  String get loginUsernameHint;

  /// No description provided for @loginPasswordLabel.
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get loginPasswordLabel;

  /// No description provided for @loginPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'输入密码'**
  String get loginPasswordHint;

  /// No description provided for @loginServerLabel.
  ///
  /// In zh, this message translates to:
  /// **'网关地址'**
  String get loginServerLabel;

  /// No description provided for @loginServerHint.
  ///
  /// In zh, this message translates to:
  /// **'https://your-gateway.example.com'**
  String get loginServerHint;

  /// No description provided for @loginServerShow.
  ///
  /// In zh, this message translates to:
  /// **'配置网关地址'**
  String get loginServerShow;

  /// No description provided for @loginServerHide.
  ///
  /// In zh, this message translates to:
  /// **'收起网关地址'**
  String get loginServerHide;

  /// No description provided for @loginButton.
  ///
  /// In zh, this message translates to:
  /// **'立即登录'**
  String get loginButton;

  /// No description provided for @loginLoggingIn.
  ///
  /// In zh, this message translates to:
  /// **'正在登录...'**
  String get loginLoggingIn;

  /// No description provided for @loginSwitchLanguage.
  ///
  /// In zh, this message translates to:
  /// **'切换语言'**
  String get loginSwitchLanguage;

  /// No description provided for @settingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settingsTitle;

  /// No description provided for @settingsCatGeneral.
  ///
  /// In zh, this message translates to:
  /// **'通用'**
  String get settingsCatGeneral;

  /// No description provided for @settingsCatDesktop.
  ///
  /// In zh, this message translates to:
  /// **'桌面与传送门'**
  String get settingsCatDesktop;

  /// No description provided for @settingsCatNode.
  ///
  /// In zh, this message translates to:
  /// **'节点与电源'**
  String get settingsCatNode;

  /// No description provided for @settingsCatNetwork.
  ///
  /// In zh, this message translates to:
  /// **'连接与通知'**
  String get settingsCatNetwork;

  /// No description provided for @settingsCatAssistant.
  ///
  /// In zh, this message translates to:
  /// **'个人助理'**
  String get settingsCatAssistant;

  /// No description provided for @settingsCatAccount.
  ///
  /// In zh, this message translates to:
  /// **'账号与关于'**
  String get settingsCatAccount;

  /// No description provided for @settingsLanguageTitle.
  ///
  /// In zh, this message translates to:
  /// **'界面语言'**
  String get settingsLanguageTitle;

  /// No description provided for @settingsThemeTitle.
  ///
  /// In zh, this message translates to:
  /// **'主题外观'**
  String get settingsThemeTitle;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In zh, this message translates to:
  /// **'日间'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In zh, this message translates to:
  /// **'夜间'**
  String get settingsThemeDark;

  /// No description provided for @settingsAccentTitle.
  ///
  /// In zh, this message translates to:
  /// **'主题色'**
  String get settingsAccentTitle;

  /// No description provided for @settingsFontModeTitle.
  ///
  /// In zh, this message translates to:
  /// **'字体模式'**
  String get settingsFontModeTitle;

  /// No description provided for @settingsFontModeUnified.
  ///
  /// In zh, this message translates to:
  /// **'全局统一'**
  String get settingsFontModeUnified;

  /// No description provided for @settingsFontModeMix.
  ///
  /// In zh, this message translates to:
  /// **'组合混排'**
  String get settingsFontModeMix;

  /// No description provided for @settingsFontGlobalLabel.
  ///
  /// In zh, this message translates to:
  /// **'全局字体（中 / 日 / 英 / 数字）'**
  String get settingsFontGlobalLabel;

  /// No description provided for @settingsFontPrimaryLabel.
  ///
  /// In zh, this message translates to:
  /// **'主语言字体（中文 / 日文）'**
  String get settingsFontPrimaryLabel;

  /// No description provided for @settingsFontLatinLabel.
  ///
  /// In zh, this message translates to:
  /// **'次语言字体（英文 / 数字）'**
  String get settingsFontLatinLabel;

  /// No description provided for @settingsFontScaleLabel.
  ///
  /// In zh, this message translates to:
  /// **'界面字号'**
  String get settingsFontScaleLabel;

  /// No description provided for @settingsRestoreDefault.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get settingsRestoreDefault;

  /// No description provided for @sidebarNewSession.
  ///
  /// In zh, this message translates to:
  /// **'新建会话'**
  String get sidebarNewSession;

  /// No description provided for @sidebarReadOnlyNoCreate.
  ///
  /// In zh, this message translates to:
  /// **'只读权限 (不可新建)'**
  String get sidebarReadOnlyNoCreate;

  /// No description provided for @sidebarAssistant.
  ///
  /// In zh, this message translates to:
  /// **'个人助理'**
  String get sidebarAssistant;

  /// No description provided for @sidebarAutomations.
  ///
  /// In zh, this message translates to:
  /// **'自动化'**
  String get sidebarAutomations;

  /// No description provided for @sidebarNodeCapabilities.
  ///
  /// In zh, this message translates to:
  /// **'节点能力'**
  String get sidebarNodeCapabilities;

  /// No description provided for @sidebarGroupByProject.
  ///
  /// In zh, this message translates to:
  /// **'按项目'**
  String get sidebarGroupByProject;

  /// No description provided for @sidebarGroupByActivity.
  ///
  /// In zh, this message translates to:
  /// **'按活跃'**
  String get sidebarGroupByActivity;

  /// No description provided for @sidebarPinned.
  ///
  /// In zh, this message translates to:
  /// **'已置顶'**
  String get sidebarPinned;

  /// No description provided for @sidebarRunning.
  ///
  /// In zh, this message translates to:
  /// **'运行中'**
  String get sidebarRunning;

  /// No description provided for @sidebarToday.
  ///
  /// In zh, this message translates to:
  /// **'今日活跃'**
  String get sidebarToday;

  /// No description provided for @sidebarLast7Days.
  ///
  /// In zh, this message translates to:
  /// **'近 7 天'**
  String get sidebarLast7Days;

  /// No description provided for @sidebarOlder.
  ///
  /// In zh, this message translates to:
  /// **'更早'**
  String get sidebarOlder;

  /// No description provided for @sidebarArchived.
  ///
  /// In zh, this message translates to:
  /// **'已归档'**
  String get sidebarArchived;

  /// No description provided for @sidebarCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起侧边栏'**
  String get sidebarCollapse;

  /// No description provided for @sidebarExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开侧边栏'**
  String get sidebarExpand;

  /// No description provided for @sidebarSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索会话...'**
  String get sidebarSearchHint;

  /// No description provided for @sidebarIncludeArchived.
  ///
  /// In zh, this message translates to:
  /// **'含已归档'**
  String get sidebarIncludeArchived;

  /// No description provided for @sidebarNewSessionInProject.
  ///
  /// In zh, this message translates to:
  /// **'在此项目内新建会话'**
  String get sidebarNewSessionInProject;

  /// No description provided for @sidebarSettings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get sidebarSettings;

  /// No description provided for @workspaceSplitView.
  ///
  /// In zh, this message translates to:
  /// **'分屏'**
  String get workspaceSplitView;

  /// No description provided for @workspacePanel.
  ///
  /// In zh, this message translates to:
  /// **'工作区'**
  String get workspacePanel;

  /// No description provided for @workspaceTabFiles.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get workspaceTabFiles;

  /// No description provided for @workspaceTabReview.
  ///
  /// In zh, this message translates to:
  /// **'评审'**
  String get workspaceTabReview;

  /// No description provided for @workspaceTabTerminal.
  ///
  /// In zh, this message translates to:
  /// **'终端'**
  String get workspaceTabTerminal;

  /// No description provided for @workspaceTabBtw.
  ///
  /// In zh, this message translates to:
  /// **'顺便问'**
  String get workspaceTabBtw;

  /// No description provided for @workspaceToggleExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开右侧工作区'**
  String get workspaceToggleExpand;

  /// No description provided for @workspaceToggleCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起右侧工作区'**
  String get workspaceToggleCollapse;

  /// No description provided for @btwTitle.
  ///
  /// In zh, this message translates to:
  /// **'顺便问 (/btw)'**
  String get btwTitle;

  /// No description provided for @btwEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'顺便问一句 (/btw)'**
  String get btwEmptyTitle;

  /// No description provided for @btwEmptyDesc.
  ///
  /// In zh, this message translates to:
  /// **'主对话正在跑任务或不想打断当前上下文时，可在此或主输入框输入 /btw 问题，快速获得基于当前背景的简明回答。'**
  String get btwEmptyDesc;

  /// No description provided for @btwHint.
  ///
  /// In zh, this message translates to:
  /// **'顺便问一句...'**
  String get btwHint;

  /// No description provided for @btwReadOnlyHint.
  ///
  /// In zh, this message translates to:
  /// **'只读权限，无法提问'**
  String get btwReadOnlyHint;

  /// No description provided for @btwNonNativeBanner.
  ///
  /// In zh, this message translates to:
  /// **'旁路提问独立执行，不打断主对话且不写入主历史'**
  String get btwNonNativeBanner;

  /// No description provided for @btwClear.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get btwClear;

  /// No description provided for @btwThinkingLabel.
  ///
  /// In zh, this message translates to:
  /// **'思考过程'**
  String get btwThinkingLabel;

  /// No description provided for @btwThinkingStreaming.
  ///
  /// In zh, this message translates to:
  /// **'正在思考旁路回答...'**
  String get btwThinkingStreaming;

  /// No description provided for @btwGenerating.
  ///
  /// In zh, this message translates to:
  /// **'正在生成...'**
  String get btwGenerating;

  /// No description provided for @btwCopyToMain.
  ///
  /// In zh, this message translates to:
  /// **'填入主输入框'**
  String get btwCopyToMain;

  /// No description provided for @btwCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get btwCopy;

  /// No description provided for @btwCopiedToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制旁路回答'**
  String get btwCopiedToast;

  /// No description provided for @btwStopTooltip.
  ///
  /// In zh, this message translates to:
  /// **'停止生成'**
  String get btwStopTooltip;

  /// No description provided for @btwBranchMenuTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换旁路分支对话'**
  String get btwBranchMenuTooltip;

  /// No description provided for @btwNoBranches.
  ///
  /// In zh, this message translates to:
  /// **'暂无历史分支，发送问题即新建'**
  String get btwNoBranches;

  /// No description provided for @btwBranchNativeHint.
  ///
  /// In zh, this message translates to:
  /// **'原生分支 · 继承完整上下文'**
  String get btwBranchNativeHint;

  /// No description provided for @btwBranchNewCount.
  ///
  /// In zh, this message translates to:
  /// **'新旁路分支 ({count} 条历史)'**
  String btwBranchNewCount(int count);

  /// No description provided for @btwNewBranchTooltip.
  ///
  /// In zh, this message translates to:
  /// **'新建旁路分支'**
  String get btwNewBranchTooltip;

  /// No description provided for @btwDeleteBranchTooltip.
  ///
  /// In zh, this message translates to:
  /// **'删除当前分支'**
  String get btwDeleteBranchTooltip;

  /// No description provided for @commonCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get commonCancel;

  /// No description provided for @commonConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get commonConfirm;

  /// No description provided for @commonSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get commonSave;

  /// No description provided for @commonDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get commonDelete;

  /// No description provided for @commonClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get commonClose;

  /// No description provided for @commonRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get commonRetry;

  /// No description provided for @commonCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get commonCopy;

  /// No description provided for @commonRefresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get commonRefresh;

  /// No description provided for @desktopCloseTitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭主窗口时'**
  String get desktopCloseTitle;

  /// No description provided for @desktopCloseBody.
  ///
  /// In zh, this message translates to:
  /// **'托盘守护将继续在后台保持本机节点在线。你可以选择：'**
  String get desktopCloseBody;

  /// No description provided for @desktopCloseRemember.
  ///
  /// In zh, this message translates to:
  /// **'记住我的选择（可在 设置 → 桌面与传送门 中修改）'**
  String get desktopCloseRemember;

  /// No description provided for @desktopCloseTrayOnly.
  ///
  /// In zh, this message translates to:
  /// **'销毁前端仅留托盘'**
  String get desktopCloseTrayOnly;

  /// No description provided for @desktopCloseCapsule.
  ///
  /// In zh, this message translates to:
  /// **'收起为传送门小胶囊'**
  String get desktopCloseCapsule;

  /// No description provided for @settingsAccentLabel.
  ///
  /// In zh, this message translates to:
  /// **'护眼强调色'**
  String get settingsAccentLabel;

  /// No description provided for @settingsFontSingleLabel.
  ///
  /// In zh, this message translates to:
  /// **'界面字体'**
  String get settingsFontSingleLabel;

  /// No description provided for @settingsFontDecreaseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'减小字号'**
  String get settingsFontDecreaseTooltip;

  /// No description provided for @settingsFontIncreaseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'增大字号'**
  String get settingsFontIncreaseTooltip;

  /// No description provided for @settingsFontLoadNetworkError.
  ///
  /// In zh, this message translates to:
  /// **'当前无网络或无法连接网关，无法下载字体 ({name})，已暂用系统相近字体'**
  String settingsFontLoadNetworkError(String name);

  /// No description provided for @settingsFontLoadServerUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'服务端暂未提供该字体文件 ({name})，已切换为系统相近字体'**
  String settingsFontLoadServerUnavailable(String name);

  /// No description provided for @settingsFontLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'字体加载失败，已切换为系统相近字体 ({name})'**
  String settingsFontLoadFailed(String name);

  /// No description provided for @fontNameSystem.
  ///
  /// In zh, this message translates to:
  /// **'系统黑体'**
  String get fontNameSystem;

  /// No description provided for @fontNameWenkai.
  ///
  /// In zh, this message translates to:
  /// **'仓耳今楷'**
  String get fontNameWenkai;

  /// No description provided for @fontNamePixel.
  ///
  /// In zh, this message translates to:
  /// **'缝合像素'**
  String get fontNamePixel;

  /// No description provided for @fontNameSerif.
  ///
  /// In zh, this message translates to:
  /// **'人文宋体'**
  String get fontNameSerif;

  /// No description provided for @fontNameBizUdpGothic.
  ///
  /// In zh, this message translates to:
  /// **'BIZ UDP 黑体'**
  String get fontNameBizUdpGothic;

  /// No description provided for @fontNameShipporiMincho.
  ///
  /// In zh, this message translates to:
  /// **'日文明朝体'**
  String get fontNameShipporiMincho;

  /// No description provided for @fontNameInter.
  ///
  /// In zh, this message translates to:
  /// **'Inter 现代'**
  String get fontNameInter;

  /// No description provided for @fontNameMono.
  ///
  /// In zh, this message translates to:
  /// **'JetBrains Mono'**
  String get fontNameMono;

  /// No description provided for @fontNameLatinSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get fontNameLatinSystem;

  /// No description provided for @accentNameEmerald.
  ///
  /// In zh, this message translates to:
  /// **'抹茶柔绿'**
  String get accentNameEmerald;

  /// No description provided for @accentNameAmber.
  ///
  /// In zh, this message translates to:
  /// **'蜜桃暖杏'**
  String get accentNameAmber;

  /// No description provided for @accentNameViolet.
  ///
  /// In zh, this message translates to:
  /// **'藕荷柔紫'**
  String get accentNameViolet;

  /// No description provided for @accentNameSky.
  ///
  /// In zh, this message translates to:
  /// **'冰川浅蓝'**
  String get accentNameSky;

  /// No description provided for @accentNameRose.
  ///
  /// In zh, this message translates to:
  /// **'樱花绯红'**
  String get accentNameRose;

  /// No description provided for @sidebarSecondaryPaneBadge.
  ///
  /// In zh, this message translates to:
  /// **'右'**
  String get sidebarSecondaryPaneBadge;

  /// No description provided for @sidebarHistorySearchFailed.
  ///
  /// In zh, this message translates to:
  /// **'历史检索失败：{error}'**
  String sidebarHistorySearchFailed(String error);

  /// No description provided for @sidebarHistorySearching.
  ///
  /// In zh, this message translates to:
  /// **'正在检索历史正文...'**
  String get sidebarHistorySearching;

  /// No description provided for @sidebarHistorySearchedCount.
  ///
  /// In zh, this message translates to:
  /// **'已搜 {count} 个会话'**
  String sidebarHistorySearchedCount(int count);

  /// No description provided for @sidebarHistorySearchedPartial.
  ///
  /// In zh, this message translates to:
  /// **'（部分）'**
  String get sidebarHistorySearchedPartial;

  /// No description provided for @sidebarSearchScopeHint.
  ///
  /// In zh, this message translates to:
  /// **'本地 + 历史正文搜索'**
  String get sidebarSearchScopeHint;

  /// No description provided for @sidebarSearchEmpty.
  ///
  /// In zh, this message translates to:
  /// **'未找到包含「{query}」的会话或历史消息'**
  String sidebarSearchEmpty(String query);

  /// No description provided for @sidebarSearchTitleHits.
  ///
  /// In zh, this message translates to:
  /// **'会话标题 / 工程 ({count})'**
  String sidebarSearchTitleHits(int count);

  /// No description provided for @sidebarSearchBodyHits.
  ///
  /// In zh, this message translates to:
  /// **'历史对话正文命中 ({count})'**
  String sidebarSearchBodyHits(int count);

  /// No description provided for @sidebarSearchTagSession.
  ///
  /// In zh, this message translates to:
  /// **'会话'**
  String get sidebarSearchTagSession;

  /// No description provided for @sidebarSearchTagUser.
  ///
  /// In zh, this message translates to:
  /// **'你'**
  String get sidebarSearchTagUser;

  /// No description provided for @sidebarSearchTagAi.
  ///
  /// In zh, this message translates to:
  /// **'AI'**
  String get sidebarSearchTagAi;

  /// No description provided for @sidebarUntitledSession.
  ///
  /// In zh, this message translates to:
  /// **'未命名会话'**
  String get sidebarUntitledSession;

  /// No description provided for @sidebarRunningSessionsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'当前有 {count} 个运行中会话'**
  String sidebarRunningSessionsTooltip(int count);

  /// No description provided for @sidebarProjectRunningTooltip.
  ///
  /// In zh, this message translates to:
  /// **'项目内有 {count} 个运行中会话'**
  String sidebarProjectRunningTooltip(int count);

  /// No description provided for @sidebarProjectsTitle.
  ///
  /// In zh, this message translates to:
  /// **'项目列表'**
  String get sidebarProjectsTitle;

  /// No description provided for @sidebarCopyProjectName.
  ///
  /// In zh, this message translates to:
  /// **'复制项目名称'**
  String get sidebarCopyProjectName;

  /// No description provided for @sidebarCopiedProjectName.
  ///
  /// In zh, this message translates to:
  /// **'已复制项目名称'**
  String get sidebarCopiedProjectName;

  /// No description provided for @sidebarSessionsTitle.
  ///
  /// In zh, this message translates to:
  /// **'会话列表'**
  String get sidebarSessionsTitle;

  /// No description provided for @sidebarNoSessions.
  ///
  /// In zh, this message translates to:
  /// **'暂无会话'**
  String get sidebarNoSessions;

  /// No description provided for @sidebarCollapseSearch.
  ///
  /// In zh, this message translates to:
  /// **'收起会话搜索'**
  String get sidebarCollapseSearch;

  /// No description provided for @sidebarGlobalSearch.
  ///
  /// In zh, this message translates to:
  /// **'全局搜索会话与工程'**
  String get sidebarGlobalSearch;

  /// No description provided for @sidebarOpenWorkspaceTooltip.
  ///
  /// In zh, this message translates to:
  /// **'打开或新建项目工作区'**
  String get sidebarOpenWorkspaceTooltip;

  /// No description provided for @sidebarSearchAllHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索会话标题、工程或历史对话...'**
  String get sidebarSearchAllHint;

  /// No description provided for @sidebarAccountFallback.
  ///
  /// In zh, this message translates to:
  /// **'账号'**
  String get sidebarAccountFallback;

  /// No description provided for @sidebarSwitchToLight.
  ///
  /// In zh, this message translates to:
  /// **'切换为日间模式'**
  String get sidebarSwitchToLight;

  /// No description provided for @sidebarSwitchToDark.
  ///
  /// In zh, this message translates to:
  /// **'切换为夜间模式'**
  String get sidebarSwitchToDark;

  /// No description provided for @sidebarSettingsWithUpdate.
  ///
  /// In zh, this message translates to:
  /// **'设置（有新版本可用）'**
  String get sidebarSettingsWithUpdate;

  /// No description provided for @sidebarRefreshNodesQuota.
  ///
  /// In zh, this message translates to:
  /// **'刷新节点与配额'**
  String get sidebarRefreshNodesQuota;

  /// No description provided for @sidebarSwitchAccount.
  ///
  /// In zh, this message translates to:
  /// **'切换账号'**
  String get sidebarSwitchAccount;

  /// No description provided for @sidebarRestartIde.
  ///
  /// In zh, this message translates to:
  /// **'重启 IDE'**
  String get sidebarRestartIde;

  /// No description provided for @sidebarNodeMenuTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换节点、账号与 IDE 选项'**
  String get sidebarNodeMenuTooltip;

  /// No description provided for @sidebarNoNodesAvailable.
  ///
  /// In zh, this message translates to:
  /// **'暂无可用节点'**
  String get sidebarNoNodesAvailable;

  /// No description provided for @sidebarCollapseTokenDetails.
  ///
  /// In zh, this message translates to:
  /// **'收起 Token 用量详情'**
  String get sidebarCollapseTokenDetails;

  /// No description provided for @sidebarCollapseQuotaDetails.
  ///
  /// In zh, this message translates to:
  /// **'收起多模型详细配额'**
  String get sidebarCollapseQuotaDetails;

  /// No description provided for @sidebarExpandTokenDetails.
  ///
  /// In zh, this message translates to:
  /// **'点击展开 Token 用量详情'**
  String get sidebarExpandTokenDetails;

  /// No description provided for @sidebarExpandQuotaDetails.
  ///
  /// In zh, this message translates to:
  /// **'点击展开多模型详细配额'**
  String get sidebarExpandQuotaDetails;

  /// No description provided for @sidebarTodayTokenOnly.
  ///
  /// In zh, this message translates to:
  /// **'今日 {today}'**
  String sidebarTodayTokenOnly(String today);

  /// No description provided for @sidebarTodayAndTotalToken.
  ///
  /// In zh, this message translates to:
  /// **'今日 {today} · 累计 {total}'**
  String sidebarTodayAndTotalToken(String today, String total);

  /// No description provided for @sidebarFetchingQuota.
  ///
  /// In zh, this message translates to:
  /// **'正在拉取配额...'**
  String get sidebarFetchingQuota;

  /// No description provided for @sidebarSyncQuotaHint.
  ///
  /// In zh, this message translates to:
  /// **'点击同步官方实时配额'**
  String get sidebarSyncQuotaHint;

  /// No description provided for @sidebarTodayTokenTitle.
  ///
  /// In zh, this message translates to:
  /// **'今日 Token 用量'**
  String get sidebarTodayTokenTitle;

  /// No description provided for @sidebarTotalTokenTitle.
  ///
  /// In zh, this message translates to:
  /// **'累计总用量'**
  String get sidebarTotalTokenTitle;

  /// No description provided for @sidebarTokenInput.
  ///
  /// In zh, this message translates to:
  /// **'输入'**
  String get sidebarTokenInput;

  /// No description provided for @sidebarTokenCache.
  ///
  /// In zh, this message translates to:
  /// **'缓存'**
  String get sidebarTokenCache;

  /// No description provided for @sidebarTokenOutput.
  ///
  /// In zh, this message translates to:
  /// **'输出'**
  String get sidebarTokenOutput;

  /// No description provided for @sidebarTokenThinking.
  ///
  /// In zh, this message translates to:
  /// **'含思考输出 {count}'**
  String sidebarTokenThinking(String count);

  /// No description provided for @sidebarTokenTurns.
  ///
  /// In zh, this message translates to:
  /// **'{count} 轮对话'**
  String sidebarTokenTurns(int count);

  /// No description provided for @sidebarQuotaGeminiSeries.
  ///
  /// In zh, this message translates to:
  /// **'Gemini 系列'**
  String get sidebarQuotaGeminiSeries;

  /// No description provided for @sidebarQuotaLabel.
  ///
  /// In zh, this message translates to:
  /// **'额度'**
  String get sidebarQuotaLabel;

  /// No description provided for @sidebarQuotaWeeklyLabel.
  ///
  /// In zh, this message translates to:
  /// **'周额度'**
  String get sidebarQuotaWeeklyLabel;

  /// No description provided for @sidebarQuota5hLabel.
  ///
  /// In zh, this message translates to:
  /// **'5小时滑动'**
  String get sidebarQuota5hLabel;

  /// No description provided for @sidebarQuotaRefreshed.
  ///
  /// In zh, this message translates to:
  /// **'已刷新'**
  String get sidebarQuotaRefreshed;

  /// No description provided for @sidebarQuotaResetDays.
  ///
  /// In zh, this message translates to:
  /// **'{days}天{hours}时重置'**
  String sidebarQuotaResetDays(int days, int hours);

  /// No description provided for @sidebarQuotaResetHours.
  ///
  /// In zh, this message translates to:
  /// **'{hours}时{minutes}分重置'**
  String sidebarQuotaResetHours(int hours, int minutes);

  /// No description provided for @sidebarQuotaResetMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes}分重置'**
  String sidebarQuotaResetMinutes(int minutes);

  /// No description provided for @sidebarPinnedWidgetTooltip.
  ///
  /// In zh, this message translates to:
  /// **'已关注到桌面小组件'**
  String get sidebarPinnedWidgetTooltip;

  /// No description provided for @sidebarJustNowRunning.
  ///
  /// In zh, this message translates to:
  /// **'刚刚 · 运行中'**
  String get sidebarJustNowRunning;

  /// No description provided for @sidebarPin.
  ///
  /// In zh, this message translates to:
  /// **'置顶'**
  String get sidebarPin;

  /// No description provided for @sidebarUnpin.
  ///
  /// In zh, this message translates to:
  /// **'取消置顶'**
  String get sidebarUnpin;

  /// No description provided for @sidebarArchive.
  ///
  /// In zh, this message translates to:
  /// **'归档'**
  String get sidebarArchive;

  /// No description provided for @sidebarOpenSplit.
  ///
  /// In zh, this message translates to:
  /// **'在右侧分屏打开'**
  String get sidebarOpenSplit;

  /// No description provided for @sidebarRename.
  ///
  /// In zh, this message translates to:
  /// **'重命名'**
  String get sidebarRename;

  /// No description provided for @sidebarPinWidget.
  ///
  /// In zh, this message translates to:
  /// **'固定到桌面小组件'**
  String get sidebarPinWidget;

  /// No description provided for @sidebarUnpinWidget.
  ///
  /// In zh, this message translates to:
  /// **'取消桌面关注'**
  String get sidebarUnpinWidget;

  /// No description provided for @sidebarCopyTitle.
  ///
  /// In zh, this message translates to:
  /// **'复制标题'**
  String get sidebarCopyTitle;

  /// No description provided for @sidebarCopySessionId.
  ///
  /// In zh, this message translates to:
  /// **'复制会话 ID'**
  String get sidebarCopySessionId;

  /// No description provided for @sidebarSessionActionsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'会话操作'**
  String get sidebarSessionActionsTooltip;

  /// No description provided for @sidebarCopiedTitle.
  ///
  /// In zh, this message translates to:
  /// **'已复制会话标题'**
  String get sidebarCopiedTitle;

  /// No description provided for @sidebarCopiedSessionId.
  ///
  /// In zh, this message translates to:
  /// **'已复制会话 ID'**
  String get sidebarCopiedSessionId;

  /// No description provided for @sidebarArchiveConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'归档会话？'**
  String get sidebarArchiveConfirmTitle;

  /// No description provided for @sidebarArchiveConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'确定要归档「{title}」吗？\n归档后将从会话列表隐藏，可随时在「已归档」中召回。'**
  String sidebarArchiveConfirmBody(String title);

  /// No description provided for @sidebarArchiveConfirmBtn.
  ///
  /// In zh, this message translates to:
  /// **'确认归档'**
  String get sidebarArchiveConfirmBtn;

  /// No description provided for @sidebarDeleteConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'永久删除会话？'**
  String get sidebarDeleteConfirmTitle;

  /// No description provided for @sidebarDeleteConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'确定要彻底删除「{title}」吗？\n该操作会永久移除此会话的对话记录与产物且不可恢复。若只想暂时隐藏，请改用「归档」。'**
  String sidebarDeleteConfirmBody(String title);

  /// No description provided for @sidebarDeleteConfirmBtn.
  ///
  /// In zh, this message translates to:
  /// **'永久删除'**
  String get sidebarDeleteConfirmBtn;

  /// No description provided for @sidebarRenameEmptyError.
  ///
  /// In zh, this message translates to:
  /// **'会话标题不能为空'**
  String get sidebarRenameEmptyError;

  /// No description provided for @sidebarRenameTitle.
  ///
  /// In zh, this message translates to:
  /// **'重命名会话'**
  String get sidebarRenameTitle;

  /// No description provided for @sidebarRenameHint.
  ///
  /// In zh, this message translates to:
  /// **'输入新的会话标题'**
  String get sidebarRenameHint;

  /// No description provided for @sidebarSaving.
  ///
  /// In zh, this message translates to:
  /// **'保存中...'**
  String get sidebarSaving;

  /// No description provided for @archivedRestoredToast.
  ///
  /// In zh, this message translates to:
  /// **'已召回「{title}」'**
  String archivedRestoredToast(String title);

  /// No description provided for @archivedTitle.
  ///
  /// In zh, this message translates to:
  /// **'已归档会话'**
  String get archivedTitle;

  /// No description provided for @archivedRefreshTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新已归档列表'**
  String get archivedRefreshTooltip;

  /// No description provided for @archivedSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索已归档会话标题或项目...'**
  String get archivedSearchHint;

  /// No description provided for @archivedEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无已归档会话'**
  String get archivedEmpty;

  /// No description provided for @archivedNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配的已归档会话'**
  String get archivedNoMatch;

  /// No description provided for @archivedRestoreBusy.
  ///
  /// In zh, this message translates to:
  /// **'处理中'**
  String get archivedRestoreBusy;

  /// No description provided for @archivedRestoreBtn.
  ///
  /// In zh, this message translates to:
  /// **'召回'**
  String get archivedRestoreBtn;

  /// No description provided for @chatAttachmentFailed.
  ///
  /// In zh, this message translates to:
  /// **'上传失败'**
  String get chatAttachmentFailed;

  /// No description provided for @chatAttachmentUploading.
  ///
  /// In zh, this message translates to:
  /// **'正在上传...'**
  String get chatAttachmentUploading;

  /// No description provided for @chatAttachmentReadySize.
  ///
  /// In zh, this message translates to:
  /// **'{sizeKb} KB · 就绪'**
  String chatAttachmentReadySize(String sizeKb);

  /// No description provided for @chatAttachmentReady.
  ///
  /// In zh, this message translates to:
  /// **'已就绪'**
  String get chatAttachmentReady;

  /// No description provided for @chatMentionAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get chatMentionAll;

  /// No description provided for @chatMentionFiles.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get chatMentionFiles;

  /// No description provided for @chatMentionSessions.
  ///
  /// In zh, this message translates to:
  /// **'会话'**
  String get chatMentionSessions;

  /// No description provided for @chatMentionHint.
  ///
  /// In zh, this message translates to:
  /// **'输入文件名或会话标题关键字进行提及'**
  String get chatMentionHint;

  /// No description provided for @chatMentionNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'未匹配到「{query}」'**
  String chatMentionNoMatch(String query);

  /// No description provided for @chatInputConnectNodeHint.
  ///
  /// In zh, this message translates to:
  /// **'请先连接到节点...'**
  String get chatInputConnectNodeHint;

  /// No description provided for @chatInputReadOnlyHint.
  ///
  /// In zh, this message translates to:
  /// **'当前节点为只读权限'**
  String get chatInputReadOnlyHint;

  /// No description provided for @chatInputRunningQueueHint.
  ///
  /// In zh, this message translates to:
  /// **'执行中，输入后将排队入列...'**
  String get chatInputRunningQueueHint;

  /// No description provided for @chatInputRunningSteerHint.
  ///
  /// In zh, this message translates to:
  /// **'执行中，输入后将立即发送...'**
  String get chatInputRunningSteerHint;

  /// No description provided for @chatInputCtrlEnterHint.
  ///
  /// In zh, this message translates to:
  /// **'向 Agent 发送指令... (Ctrl+Enter 发送)'**
  String get chatInputCtrlEnterHint;

  /// No description provided for @chatInputEnterHint.
  ///
  /// In zh, this message translates to:
  /// **'输入指令，回车发送，Shift + Enter 换行'**
  String get chatInputEnterHint;

  /// No description provided for @chatInputDefaultHint.
  ///
  /// In zh, this message translates to:
  /// **'向 Agent 发送指令...'**
  String get chatInputDefaultHint;

  /// No description provided for @chatModelPendingSwitch.
  ///
  /// In zh, this message translates to:
  /// **'下一条消息将切换为 {model}'**
  String chatModelPendingSwitch(String model);

  /// No description provided for @chatModelCurrentTooltip.
  ///
  /// In zh, this message translates to:
  /// **'当前模型：{model}（点击切换）'**
  String chatModelCurrentTooltip(String model);

  /// No description provided for @chatModelSelectTooltip.
  ///
  /// In zh, this message translates to:
  /// **'选择或切换会话模型'**
  String get chatModelSelectTooltip;

  /// No description provided for @chatModelSwitchChip.
  ///
  /// In zh, this message translates to:
  /// **'切换→ {model}'**
  String chatModelSwitchChip(String model);

  /// No description provided for @chatModelSwitchLabel.
  ///
  /// In zh, this message translates to:
  /// **'切换模型'**
  String get chatModelSwitchLabel;

  /// No description provided for @chatSendCtrlEnterTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送 (Ctrl+Enter)'**
  String get chatSendCtrlEnterTooltip;

  /// No description provided for @chatSendTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get chatSendTooltip;

  /// No description provided for @chatQueueTooltip.
  ///
  /// In zh, this message translates to:
  /// **'排队入列'**
  String get chatQueueTooltip;

  /// No description provided for @chatSteerTooltip.
  ///
  /// In zh, this message translates to:
  /// **'立即发送'**
  String get chatSteerTooltip;

  /// No description provided for @chatStopTaskTooltip.
  ///
  /// In zh, this message translates to:
  /// **'停止当前任务'**
  String get chatStopTaskTooltip;

  /// No description provided for @chatCodeLinesSuffix.
  ///
  /// In zh, this message translates to:
  /// **' · {count} 行'**
  String chatCodeLinesSuffix(int count);

  /// No description provided for @chatCodeCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制'**
  String get chatCodeCopied;

  /// No description provided for @chatCodeCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起长代码'**
  String get chatCodeCollapse;

  /// No description provided for @chatCodeExpandAll.
  ///
  /// In zh, this message translates to:
  /// **'展开全部（共 {count} 行）'**
  String chatCodeExpandAll(int count);

  /// No description provided for @chatMenuTitle.
  ///
  /// In zh, this message translates to:
  /// **'工具与上下文'**
  String get chatMenuTitle;

  /// No description provided for @chatMenuQuickCommands.
  ///
  /// In zh, this message translates to:
  /// **'快捷指令'**
  String get chatMenuQuickCommands;

  /// No description provided for @chatMenuLocalFile.
  ///
  /// In zh, this message translates to:
  /// **'添加本地文件'**
  String get chatMenuLocalFile;

  /// No description provided for @chatMenuUploadImage.
  ///
  /// In zh, this message translates to:
  /// **'上传图片'**
  String get chatMenuUploadImage;

  /// No description provided for @chatMenuTakePhoto.
  ///
  /// In zh, this message translates to:
  /// **'拍照上传'**
  String get chatMenuTakePhoto;

  /// No description provided for @chatMenuWorkspaceFiles.
  ///
  /// In zh, this message translates to:
  /// **'工作区文件'**
  String get chatMenuWorkspaceFiles;

  /// No description provided for @chatMenuDiffReview.
  ///
  /// In zh, this message translates to:
  /// **'变更评审 (Diff)'**
  String get chatMenuDiffReview;

  /// No description provided for @chatMenuArtifacts.
  ///
  /// In zh, this message translates to:
  /// **'会话文档 (Artifacts)'**
  String get chatMenuArtifacts;

  /// No description provided for @chatCtxStatusHigh.
  ///
  /// In zh, this message translates to:
  /// **'即将自动压缩'**
  String get chatCtxStatusHigh;

  /// No description provided for @chatCtxStatusMid.
  ///
  /// In zh, this message translates to:
  /// **'建议关注'**
  String get chatCtxStatusMid;

  /// No description provided for @chatCtxStatusOk.
  ///
  /// In zh, this message translates to:
  /// **'空间充裕'**
  String get chatCtxStatusOk;

  /// No description provided for @chatCtxCatMessages.
  ///
  /// In zh, this message translates to:
  /// **'对话消息'**
  String get chatCtxCatMessages;

  /// No description provided for @chatCtxCatSkills.
  ///
  /// In zh, this message translates to:
  /// **'技能定义'**
  String get chatCtxCatSkills;

  /// No description provided for @chatCtxCatTools.
  ///
  /// In zh, this message translates to:
  /// **'工具定义'**
  String get chatCtxCatTools;

  /// No description provided for @chatCtxCatSubagents.
  ///
  /// In zh, this message translates to:
  /// **'子代理'**
  String get chatCtxCatSubagents;

  /// No description provided for @chatCtxCatSystem.
  ///
  /// In zh, this message translates to:
  /// **'系统提示词'**
  String get chatCtxCatSystem;

  /// No description provided for @chatCtxCatUserRules.
  ///
  /// In zh, this message translates to:
  /// **'用户规则'**
  String get chatCtxCatUserRules;

  /// No description provided for @chatCtxCatPlugins.
  ///
  /// In zh, this message translates to:
  /// **'插件'**
  String get chatCtxCatPlugins;

  /// No description provided for @chatCtxCatMcp.
  ///
  /// In zh, this message translates to:
  /// **'MCP 工具'**
  String get chatCtxCatMcp;

  /// No description provided for @chatCtxSummary.
  ///
  /// In zh, this message translates to:
  /// **'上下文 {pct} · {used} / {max}'**
  String chatCtxSummary(String pct, String used, String max);

  /// No description provided for @chatCtxTitle.
  ///
  /// In zh, this message translates to:
  /// **'上下文容量'**
  String get chatCtxTitle;

  /// No description provided for @chatCtxLastTurn.
  ///
  /// In zh, this message translates to:
  /// **'上轮: 输{input} · 缓{cache} · 出{output}'**
  String chatCtxLastTurn(String input, String cache, String output);

  /// No description provided for @chatCtxCompactBtn.
  ///
  /// In zh, this message translates to:
  /// **'执行 /compact'**
  String get chatCtxCompactBtn;

  /// No description provided for @chatLightboxOpenNewTab.
  ///
  /// In zh, this message translates to:
  /// **'在新标签页打开原图'**
  String get chatLightboxOpenNewTab;

  /// No description provided for @chatLightboxCloseHint.
  ///
  /// In zh, this message translates to:
  /// **'关闭（或向下拖动图片）'**
  String get chatLightboxCloseHint;

  /// No description provided for @chatThinkingDefault.
  ///
  /// In zh, this message translates to:
  /// **'正在思考并执行...'**
  String get chatThinkingDefault;

  /// No description provided for @chatImageNotLoaded.
  ///
  /// In zh, this message translates to:
  /// **'未直接加载: {filename}'**
  String chatImageNotLoaded(String filename);

  /// No description provided for @chatDownloadView.
  ///
  /// In zh, this message translates to:
  /// **'下载查看'**
  String get chatDownloadView;

  /// No description provided for @chatMsgCopiedRaw.
  ///
  /// In zh, this message translates to:
  /// **'已复制原文到剪贴板'**
  String get chatMsgCopiedRaw;

  /// No description provided for @chatMsgCopyUserRaw.
  ///
  /// In zh, this message translates to:
  /// **'复制消息原文'**
  String get chatMsgCopyUserRaw;

  /// No description provided for @chatMsgCopyAiRaw.
  ///
  /// In zh, this message translates to:
  /// **'复制 Markdown 原文'**
  String get chatMsgCopyAiRaw;

  /// No description provided for @chatMsgReviewChanges.
  ///
  /// In zh, this message translates to:
  /// **'审查本轮代码变更'**
  String get chatMsgReviewChanges;

  /// No description provided for @chatMsgRewindToHere.
  ///
  /// In zh, this message translates to:
  /// **'回退到此步'**
  String get chatMsgRewindToHere;

  /// No description provided for @chatMsgRegenerate.
  ///
  /// In zh, this message translates to:
  /// **'重做此轮回复'**
  String get chatMsgRegenerate;

  /// No description provided for @chatMsgCopyModel.
  ///
  /// In zh, this message translates to:
  /// **'复制模型名 ({model})'**
  String chatMsgCopyModel(String model);

  /// No description provided for @chatMsgCopiedModel.
  ///
  /// In zh, this message translates to:
  /// **'已复制模型名: {model}'**
  String chatMsgCopiedModel(String model);

  /// No description provided for @chatMsgSourceUser.
  ///
  /// In zh, this message translates to:
  /// **'用户消息'**
  String get chatMsgSourceUser;

  /// No description provided for @chatMsgSourceAi.
  ///
  /// In zh, this message translates to:
  /// **'AI 回复'**
  String get chatMsgSourceAi;

  /// No description provided for @chatMsgRewindShort.
  ///
  /// In zh, this message translates to:
  /// **'回退'**
  String get chatMsgRewindShort;

  /// No description provided for @chatMsgTurnEditedBadge.
  ///
  /// In zh, this message translates to:
  /// **'本轮修改'**
  String get chatMsgTurnEditedBadge;

  /// No description provided for @chatMsgDuration.
  ///
  /// In zh, this message translates to:
  /// **'耗时 {duration}'**
  String chatMsgDuration(String duration);

  /// No description provided for @chatMsgModelTooltip.
  ///
  /// In zh, this message translates to:
  /// **'使用模型: {model}'**
  String chatMsgModelTooltip(String model);

  /// No description provided for @chatMsgRegenerateShort.
  ///
  /// In zh, this message translates to:
  /// **'重做'**
  String get chatMsgRegenerateShort;

  /// No description provided for @chatMsgCopyMarkdownShort.
  ///
  /// In zh, this message translates to:
  /// **'复制 Markdown'**
  String get chatMsgCopyMarkdownShort;

  /// No description provided for @chatMsgImageUploaded.
  ///
  /// In zh, this message translates to:
  /// **'图片已上传: {filename}'**
  String chatMsgImageUploaded(String filename);

  /// No description provided for @chatMsgErrQuotaExhausted.
  ///
  /// In zh, this message translates to:
  /// **'模型额度已用尽'**
  String get chatMsgErrQuotaExhausted;

  /// No description provided for @chatMsgErrServiceUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'模型服务暂不可用'**
  String get chatMsgErrServiceUnavailable;

  /// No description provided for @chatMsgErrTimeout.
  ///
  /// In zh, this message translates to:
  /// **'请求超时'**
  String get chatMsgErrTimeout;

  /// No description provided for @chatMsgErrFailed.
  ///
  /// In zh, this message translates to:
  /// **'执行出错'**
  String get chatMsgErrFailed;

  /// No description provided for @chatMsgCopyError.
  ///
  /// In zh, this message translates to:
  /// **'复制错误'**
  String get chatMsgCopyError;

  /// No description provided for @chatMsgThinkingSearchHit.
  ///
  /// In zh, this message translates to:
  /// **'思考过程（命中搜索）· {preview}'**
  String chatMsgThinkingSearchHit(String preview);

  /// No description provided for @chatMsgThinkingPreview.
  ///
  /// In zh, this message translates to:
  /// **'思考过程 · {preview}'**
  String chatMsgThinkingPreview(String preview);

  /// No description provided for @chatMsgPreview.
  ///
  /// In zh, this message translates to:
  /// **'预览'**
  String get chatMsgPreview;

  /// No description provided for @chatMsgDownloadFileTooltip.
  ///
  /// In zh, this message translates to:
  /// **'下载文件'**
  String get chatMsgDownloadFileTooltip;

  /// No description provided for @chatMsgDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get chatMsgDownload;

  /// No description provided for @chatMsgConfirmOptionsTitle.
  ///
  /// In zh, this message translates to:
  /// **'请确认选项'**
  String get chatMsgConfirmOptionsTitle;

  /// No description provided for @chatMsgSentBadge.
  ///
  /// In zh, this message translates to:
  /// **'已发送'**
  String get chatMsgSentBadge;

  /// No description provided for @chatMsgOptionsExtraHint.
  ///
  /// In zh, this message translates to:
  /// **'可选补充说明或自定义方案...'**
  String get chatMsgOptionsExtraHint;

  /// No description provided for @chatMsgSubmitting.
  ///
  /// In zh, this message translates to:
  /// **'提交中'**
  String get chatMsgSubmitting;

  /// No description provided for @chatMsgSubmitOptions.
  ///
  /// In zh, this message translates to:
  /// **'提交选择'**
  String get chatMsgSubmitOptions;

  /// No description provided for @chatMsgExecutionProcess.
  ///
  /// In zh, this message translates to:
  /// **'执行过程'**
  String get chatMsgExecutionProcess;

  /// No description provided for @chatMsgStepsCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 步'**
  String chatMsgStepsCount(int count);

  /// No description provided for @chatMsgToolsCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个工具'**
  String chatMsgToolsCount(int count);

  /// No description provided for @chatModelPickerTitle.
  ///
  /// In zh, this message translates to:
  /// **'切换当前会话模型'**
  String get chatModelPickerTitle;

  /// No description provided for @chatModelVariantDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get chatModelVariantDefault;

  /// No description provided for @chatModelFollowDefault.
  ///
  /// In zh, this message translates to:
  /// **'跟随默认模型'**
  String get chatModelFollowDefault;

  /// No description provided for @chatModelPickerSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'当前：{model} · 点击系列选思考强度'**
  String chatModelPickerSubtitle(String model);

  /// No description provided for @chatModelCustomBtn.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get chatModelCustomBtn;

  /// No description provided for @chatModelSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索模型（如 neon / claude / orchestrator）...'**
  String get chatModelSearchHint;

  /// No description provided for @chatModelRevertToast.
  ///
  /// In zh, this message translates to:
  /// **'取消待切换，恢复沿用 {model}'**
  String chatModelRevertToast(String model);

  /// No description provided for @chatModelEmptyLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在加载当前节点可用模型，请稍后重试或点击右上角「自定义」输入模型 ID'**
  String get chatModelEmptyLoading;

  /// No description provided for @chatModelEmptyNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配的模型，可点击右上角「自定义」直接输入模型 ID'**
  String get chatModelEmptyNoMatch;

  /// No description provided for @chatModelBadgeCurrent.
  ///
  /// In zh, this message translates to:
  /// **'当前'**
  String get chatModelBadgeCurrent;

  /// No description provided for @chatModelBadgeCurrentVariant.
  ///
  /// In zh, this message translates to:
  /// **'当前·{variant}'**
  String chatModelBadgeCurrentVariant(String variant);

  /// No description provided for @chatModelBadgePending.
  ///
  /// In zh, this message translates to:
  /// **'待切换'**
  String get chatModelBadgePending;

  /// No description provided for @chatModelBadgePendingVariant.
  ///
  /// In zh, this message translates to:
  /// **'切→{variant}'**
  String chatModelBadgePendingVariant(String variant);

  /// No description provided for @chatModelModeAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get chatModelModeAuto;

  /// No description provided for @chatModelModeAcceptEdits.
  ///
  /// In zh, this message translates to:
  /// **'接受编辑'**
  String get chatModelModeAcceptEdits;

  /// No description provided for @chatModelModePlan.
  ///
  /// In zh, this message translates to:
  /// **'规划模式'**
  String get chatModelModePlan;

  /// No description provided for @chatModelEffortLow.
  ///
  /// In zh, this message translates to:
  /// **'低'**
  String get chatModelEffortLow;

  /// No description provided for @chatModelEffortMedium.
  ///
  /// In zh, this message translates to:
  /// **'中'**
  String get chatModelEffortMedium;

  /// No description provided for @chatModelEffortHigh.
  ///
  /// In zh, this message translates to:
  /// **'高'**
  String get chatModelEffortHigh;

  /// No description provided for @chatModelEffortMax.
  ///
  /// In zh, this message translates to:
  /// **'最高'**
  String get chatModelEffortMax;

  /// No description provided for @chatModelExecModeTitle.
  ///
  /// In zh, this message translates to:
  /// **'执行模式'**
  String get chatModelExecModeTitle;

  /// No description provided for @chatModelExecModeHint.
  ///
  /// In zh, this message translates to:
  /// **'对下条消息生效'**
  String get chatModelExecModeHint;

  /// No description provided for @chatModelEffortTitle.
  ///
  /// In zh, this message translates to:
  /// **'思考强度（含 Orchestrator）'**
  String get chatModelEffortTitle;

  /// No description provided for @chatModelEffortCurrent.
  ///
  /// In zh, this message translates to:
  /// **'当前：{effort}'**
  String chatModelEffortCurrent(String effort);

  /// No description provided for @chatModelCustomDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'输入自定义模型 ID'**
  String get chatModelCustomDialogTitle;

  /// No description provided for @chatModelCustomDialogHint.
  ///
  /// In zh, this message translates to:
  /// **'如 gemini-4-neon-high 或 claude-sonnet-5-5-medium'**
  String get chatModelCustomDialogHint;

  /// No description provided for @chatModelCustomApply.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get chatModelCustomApply;

  /// No description provided for @chatOutboxWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待重连 ({count})'**
  String chatOutboxWaiting(int count);

  /// No description provided for @chatOutboxSending.
  ///
  /// In zh, this message translates to:
  /// **'发送中'**
  String get chatOutboxSending;

  /// No description provided for @chatOutboxRetryTooltip.
  ///
  /// In zh, this message translates to:
  /// **'立即重试'**
  String get chatOutboxRetryTooltip;

  /// No description provided for @chatOutboxEditTooltip.
  ///
  /// In zh, this message translates to:
  /// **'编辑内容'**
  String get chatOutboxEditTooltip;

  /// No description provided for @chatOutboxRemoveTooltip.
  ///
  /// In zh, this message translates to:
  /// **'撤回删除'**
  String get chatOutboxRemoveTooltip;

  /// No description provided for @chatOutboxClear.
  ///
  /// In zh, this message translates to:
  /// **'清空暂存'**
  String get chatOutboxClear;

  /// No description provided for @chatOutboxEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑离线暂存指令'**
  String get chatOutboxEditTitle;

  /// No description provided for @chatJumpAttachmentPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'[图片 / 附件]'**
  String get chatJumpAttachmentPlaceholder;

  /// No description provided for @chatJumpCodeBlockPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **' [代码块] '**
  String get chatJumpCodeBlockPlaceholder;

  /// No description provided for @chatJumpWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待或执行中…'**
  String get chatJumpWaiting;

  /// No description provided for @chatJumpLoadingOlder.
  ///
  /// In zh, this message translates to:
  /// **'正在加载更早历史消息…'**
  String get chatJumpLoadingOlder;

  /// No description provided for @chatJumpLoadOlder.
  ///
  /// In zh, this message translates to:
  /// **'加载更早历史消息'**
  String get chatJumpLoadOlder;

  /// No description provided for @chatJumpLoadOlderDesc.
  ///
  /// In zh, this message translates to:
  /// **'当前仅显示最近加载的对话轮次，点击或松手向上拉取更早记录。'**
  String get chatJumpLoadOlderDesc;

  /// No description provided for @chatJumpLoadedCount.
  ///
  /// In zh, this message translates to:
  /// **'共已加载 {count} 轮'**
  String chatJumpLoadedCount(int count);

  /// No description provided for @chatJumpTop.
  ///
  /// In zh, this message translates to:
  /// **'顶部'**
  String get chatJumpTop;

  /// No description provided for @chatJumpSwipeCancelled.
  ///
  /// In zh, this message translates to:
  /// **'左滑已取消跳转'**
  String get chatJumpSwipeCancelled;

  /// No description provided for @chatQuickCmdTitle.
  ///
  /// In zh, this message translates to:
  /// **'快捷指令'**
  String get chatQuickCmdTitle;

  /// No description provided for @chatQuickCmdAdd.
  ///
  /// In zh, this message translates to:
  /// **'新增'**
  String get chatQuickCmdAdd;

  /// No description provided for @chatQuickCmdGuide.
  ///
  /// In zh, this message translates to:
  /// **'点按指令条目可填入输入框微调；点击右侧闪电发送按钮可直接送出。'**
  String get chatQuickCmdGuide;

  /// No description provided for @chatQuickCmdEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无快捷指令，点击右上角「新增」创建。'**
  String get chatQuickCmdEmpty;

  /// No description provided for @chatQuickCmdSendNow.
  ///
  /// In zh, this message translates to:
  /// **'直接发送'**
  String get chatQuickCmdSendNow;

  /// No description provided for @chatQuickCmdEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get chatQuickCmdEdit;

  /// No description provided for @chatQuickCmdCreateTitle.
  ///
  /// In zh, this message translates to:
  /// **'新增快捷指令'**
  String get chatQuickCmdCreateTitle;

  /// No description provided for @chatQuickCmdEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑快捷指令'**
  String get chatQuickCmdEditTitle;

  /// No description provided for @chatQuickCmdShortLabel.
  ///
  /// In zh, this message translates to:
  /// **'简称'**
  String get chatQuickCmdShortLabel;

  /// No description provided for @chatQuickCmdShortHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：跑全量测试'**
  String get chatQuickCmdShortHint;

  /// No description provided for @chatQuickCmdPromptLabel.
  ///
  /// In zh, this message translates to:
  /// **'完整指令内容'**
  String get chatQuickCmdPromptLabel;

  /// No description provided for @chatQuickCmdPromptHint.
  ///
  /// In zh, this message translates to:
  /// **'输入要填入或发送给 Agent 的常用指令'**
  String get chatQuickCmdPromptHint;

  /// No description provided for @chatQuoteHeader.
  ///
  /// In zh, this message translates to:
  /// **'已引用 / 标注 ({count})'**
  String chatQuoteHeader(int count);

  /// No description provided for @chatQuoteClearAll.
  ///
  /// In zh, this message translates to:
  /// **'清空全部'**
  String get chatQuoteClearAll;

  /// No description provided for @chatQuoteNotePrefix.
  ///
  /// In zh, this message translates to:
  /// **'批注：{note}'**
  String chatQuoteNotePrefix(String note);

  /// No description provided for @chatQuoteRemoveTooltip.
  ///
  /// In zh, this message translates to:
  /// **'移除引用'**
  String get chatQuoteRemoveTooltip;

  /// No description provided for @chatQuoteAddedNoteToast.
  ///
  /// In zh, this message translates to:
  /// **'已添加标注到输入框'**
  String get chatQuoteAddedNoteToast;

  /// No description provided for @chatQuoteAddedToast.
  ///
  /// In zh, this message translates to:
  /// **'已引用到输入框'**
  String get chatQuoteAddedToast;

  /// No description provided for @chatQuoteAction.
  ///
  /// In zh, this message translates to:
  /// **'引用'**
  String get chatQuoteAction;

  /// No description provided for @chatQuoteAnnotateAction.
  ///
  /// In zh, this message translates to:
  /// **'标注'**
  String get chatQuoteAnnotateAction;

  /// No description provided for @chatQuoteCopiedToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制选中内容'**
  String get chatQuoteCopiedToast;

  /// No description provided for @chatQuoteDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'添加标注'**
  String get chatQuoteDialogTitle;

  /// No description provided for @chatQuoteDialogTitleWithSource.
  ///
  /// In zh, this message translates to:
  /// **'添加标注 · {source}'**
  String chatQuoteDialogTitleWithSource(String source);

  /// No description provided for @chatQuoteDialogHint.
  ///
  /// In zh, this message translates to:
  /// **'写下针对这段内容的修改意见或追问（留空则按纯引用加入）...'**
  String get chatQuoteDialogHint;

  /// No description provided for @chatQuoteDialogConfirm.
  ///
  /// In zh, this message translates to:
  /// **'加入引用栏'**
  String get chatQuoteDialogConfirm;

  /// No description provided for @chatRewindDeleteNew.
  ///
  /// In zh, this message translates to:
  /// **'删除新建'**
  String get chatRewindDeleteNew;

  /// No description provided for @chatRewindRestoreDel.
  ///
  /// In zh, this message translates to:
  /// **'恢复删除'**
  String get chatRewindRestoreDel;

  /// No description provided for @chatRewindRevertMod.
  ///
  /// In zh, this message translates to:
  /// **'还原修改'**
  String get chatRewindRevertMod;

  /// No description provided for @chatRewindTitle.
  ///
  /// In zh, this message translates to:
  /// **'回退到此处（/rewind）'**
  String get chatRewindTitle;

  /// No description provided for @chatRewindSubtitleCount.
  ///
  /// In zh, this message translates to:
  /// **'将撤回此步骤之后的 {count} 条消息'**
  String chatRewindSubtitleCount(int count);

  /// No description provided for @chatRewindSubtitleStep.
  ///
  /// In zh, this message translates to:
  /// **'将回退到步骤 #{step}'**
  String chatRewindSubtitleStep(int step);

  /// No description provided for @chatRewindCheckingFiles.
  ///
  /// In zh, this message translates to:
  /// **'正在检查受影响的代码文件...'**
  String get chatRewindCheckingFiles;

  /// No description provided for @chatRewindAffectedFiles.
  ///
  /// In zh, this message translates to:
  /// **'涉及的代码修改（{count} 个文件）'**
  String chatRewindAffectedFiles(int count);

  /// No description provided for @chatRewindNoFiles.
  ///
  /// In zh, this message translates to:
  /// **'此步骤之后没有需要撤回的工作区代码修改。'**
  String get chatRewindNoFiles;

  /// No description provided for @chatRewindConvOnlyTitle.
  ///
  /// In zh, this message translates to:
  /// **'仅回退对话（保留当前代码）'**
  String get chatRewindConvOnlyTitle;

  /// No description provided for @chatRewindConvOnlySub.
  ///
  /// In zh, this message translates to:
  /// **'安全默认：只截断对话历史，不动工作区文件'**
  String get chatRewindConvOnlySub;

  /// No description provided for @chatRewindWithCodeTitle.
  ///
  /// In zh, this message translates to:
  /// **'回退对话并撤回代码修改'**
  String get chatRewindWithCodeTitle;

  /// No description provided for @chatRewindWithCodeSub.
  ///
  /// In zh, this message translates to:
  /// **'同步将上述 {count} 个文件还原到此步骤前的状态'**
  String chatRewindWithCodeSub(int count);

  /// No description provided for @chatRewindConfirmConv.
  ///
  /// In zh, this message translates to:
  /// **'确认回退对话'**
  String get chatRewindConfirmConv;

  /// No description provided for @chatRewindConfirmBoth.
  ///
  /// In zh, this message translates to:
  /// **'回退并撤回代码'**
  String get chatRewindConfirmBoth;

  /// No description provided for @chatQueueHeader.
  ///
  /// In zh, this message translates to:
  /// **'待发队列 ({count})'**
  String chatQueueHeader(int count);

  /// No description provided for @chatQueuePausedErr.
  ///
  /// In zh, this message translates to:
  /// **'已暂停：{error}'**
  String chatQueuePausedErr(String error);

  /// No description provided for @chatQueuePausedAuto.
  ///
  /// In zh, this message translates to:
  /// **'已暂停自动发送'**
  String get chatQueuePausedAuto;

  /// No description provided for @chatQueueAutoSend.
  ///
  /// In zh, this message translates to:
  /// **'当前回合结束后自动发送'**
  String get chatQueueAutoSend;

  /// No description provided for @chatQueueResume.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get chatQueueResume;

  /// No description provided for @chatQueuePause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get chatQueuePause;

  /// No description provided for @chatQueueClear.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get chatQueueClear;

  /// No description provided for @chatQueueEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑队列消息'**
  String get chatQueueEditTitle;

  /// No description provided for @chatStepsProgress.
  ///
  /// In zh, this message translates to:
  /// **'任务进度 {done}/{total}'**
  String chatStepsProgress(int done, int total);

  /// No description provided for @chatSlashTitle.
  ///
  /// In zh, this message translates to:
  /// **'斜杠指令'**
  String get chatSlashTitle;

  /// No description provided for @chatSlashWorkflows.
  ///
  /// In zh, this message translates to:
  /// **'工作流'**
  String get chatSlashWorkflows;

  /// No description provided for @chatSlashGrillTitle.
  ///
  /// In zh, this message translates to:
  /// **'访谈对齐需求'**
  String get chatSlashGrillTitle;

  /// No description provided for @chatSlashGrillDesc.
  ///
  /// In zh, this message translates to:
  /// **'先不写代码，用多轮简短提问把边界与方案全部对齐'**
  String get chatSlashGrillDesc;

  /// No description provided for @chatSlashLearnTitle.
  ///
  /// In zh, this message translates to:
  /// **'沉淀规则/技能'**
  String get chatSlashLearnTitle;

  /// No description provided for @chatSlashLearnDesc.
  ///
  /// In zh, this message translates to:
  /// **'复盘本轮纠偏与经验，先出修改提案待确认后再落盘'**
  String get chatSlashLearnDesc;

  /// No description provided for @chatSlashPlanTitle.
  ///
  /// In zh, this message translates to:
  /// **'先规划再改码'**
  String get chatSlashPlanTitle;

  /// No description provided for @chatSlashPlanDesc.
  ///
  /// In zh, this message translates to:
  /// **'先读源码与现状，输出分步方案和验收标准'**
  String get chatSlashPlanDesc;

  /// No description provided for @chatSlashGoalTitle.
  ///
  /// In zh, this message translates to:
  /// **'自主闭环推进'**
  String get chatSlashGoalTitle;

  /// No description provided for @chatSlashGoalDesc.
  ///
  /// In zh, this message translates to:
  /// **'持续执行、自测修复，直到全部验收条件通过'**
  String get chatSlashGoalDesc;

  /// No description provided for @chatSlashReviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'代码自查评审'**
  String get chatSlashReviewTitle;

  /// No description provided for @chatSlashReviewDesc.
  ///
  /// In zh, this message translates to:
  /// **'审查当前改动，按严重程度列出逻辑与边界风险'**
  String get chatSlashReviewDesc;

  /// No description provided for @chatApprovalAllowOnce.
  ///
  /// In zh, this message translates to:
  /// **'仅允许此次'**
  String get chatApprovalAllowOnce;

  /// No description provided for @chatApprovalAllowSession.
  ///
  /// In zh, this message translates to:
  /// **'本会话允许'**
  String get chatApprovalAllowSession;

  /// No description provided for @chatApprovalAllowWorkspace.
  ///
  /// In zh, this message translates to:
  /// **'工作区始终允许'**
  String get chatApprovalAllowWorkspace;

  /// No description provided for @chatApprovalAllowProject.
  ///
  /// In zh, this message translates to:
  /// **'本项目允许'**
  String get chatApprovalAllowProject;

  /// No description provided for @chatApprovalAllowGlobal.
  ///
  /// In zh, this message translates to:
  /// **'全局始终允许'**
  String get chatApprovalAllowGlobal;

  /// No description provided for @chatApprovalAllowSessionShort.
  ///
  /// In zh, this message translates to:
  /// **'本会话允许'**
  String get chatApprovalAllowSessionShort;

  /// No description provided for @chatApprovalAllowWorkspaceShort.
  ///
  /// In zh, this message translates to:
  /// **'工作区允许'**
  String get chatApprovalAllowWorkspaceShort;

  /// No description provided for @chatApprovalAllowProjectShort.
  ///
  /// In zh, this message translates to:
  /// **'项目允许'**
  String get chatApprovalAllowProjectShort;

  /// No description provided for @chatApprovalAllowGlobalShort.
  ///
  /// In zh, this message translates to:
  /// **'全局允许'**
  String get chatApprovalAllowGlobalShort;

  /// No description provided for @chatApprovalAllowOnceShort.
  ///
  /// In zh, this message translates to:
  /// **'允许此次'**
  String get chatApprovalAllowOnceShort;

  /// No description provided for @chatApprovalQueueBadge.
  ///
  /// In zh, this message translates to:
  /// **'队列 1/{total}'**
  String chatApprovalQueueBadge(int total);

  /// No description provided for @chatApprovalCopyTargetTooltip.
  ///
  /// In zh, this message translates to:
  /// **'复制目标内容'**
  String get chatApprovalCopyTargetTooltip;

  /// No description provided for @chatApprovalCopiedTargetToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制审批目标内容'**
  String get chatApprovalCopiedTargetToast;

  /// No description provided for @chatApprovalCwd.
  ///
  /// In zh, this message translates to:
  /// **'工作目录: {cwd}'**
  String chatApprovalCwd(String cwd);

  /// No description provided for @chatApprovalEditCmdLabel.
  ///
  /// In zh, this message translates to:
  /// **'编辑后执行命令'**
  String get chatApprovalEditCmdLabel;

  /// No description provided for @chatApprovalHideArgs.
  ///
  /// In zh, this message translates to:
  /// **'收起参数明细'**
  String get chatApprovalHideArgs;

  /// No description provided for @chatApprovalShowArgs.
  ///
  /// In zh, this message translates to:
  /// **'查看工具参数'**
  String get chatApprovalShowArgs;

  /// No description provided for @chatApprovalScopeLabel.
  ///
  /// In zh, this message translates to:
  /// **'授权范围：'**
  String get chatApprovalScopeLabel;

  /// No description provided for @chatApprovalPersistPattern.
  ///
  /// In zh, this message translates to:
  /// **'将记住规则：{pattern}'**
  String chatApprovalPersistPattern(String pattern);

  /// No description provided for @chatApprovalDenyHint.
  ///
  /// In zh, this message translates to:
  /// **'可选：告诉 Agent 拒绝原因或替代方案...'**
  String get chatApprovalDenyHint;

  /// No description provided for @chatApprovalReadOnlyNotice.
  ///
  /// In zh, this message translates to:
  /// **'当前账号为只读权限，无权远程审批此操作。'**
  String get chatApprovalReadOnlyNotice;

  /// No description provided for @chatApprovalCancelEditCmd.
  ///
  /// In zh, this message translates to:
  /// **'取消编辑命令'**
  String get chatApprovalCancelEditCmd;

  /// No description provided for @chatApprovalEditCmdTooltip.
  ///
  /// In zh, this message translates to:
  /// **'编辑命令后再允许'**
  String get chatApprovalEditCmdTooltip;

  /// No description provided for @chatApprovalHideDenyReason.
  ///
  /// In zh, this message translates to:
  /// **'隐藏拒绝附言'**
  String get chatApprovalHideDenyReason;

  /// No description provided for @chatApprovalAddDenyReason.
  ///
  /// In zh, this message translates to:
  /// **'添加拒绝附言'**
  String get chatApprovalAddDenyReason;

  /// No description provided for @chatApprovalDenyBtn.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get chatApprovalDenyBtn;

  /// No description provided for @chatPresenceAuthTitle.
  ///
  /// In zh, this message translates to:
  /// **'插件账号需要重新授权'**
  String get chatPresenceAuthTitle;

  /// No description provided for @chatPresenceAuthDesc.
  ///
  /// In zh, this message translates to:
  /// **'检测到插件鉴权失效。请在{host}的 Antigravity → Plugins Manager 中重新登录对应账号，完成后点击下方按钮让 Agent 继续。'**
  String chatPresenceAuthDesc(String host);

  /// No description provided for @chatPresenceBrowserTitle.
  ///
  /// In zh, this message translates to:
  /// **'需要宿主机浏览器人工接管'**
  String get chatPresenceBrowserTitle;

  /// No description provided for @chatPresenceBrowserDesc.
  ///
  /// In zh, this message translates to:
  /// **'当前网页流程遇到登录、支付或人机验证，无法自动绕过。请在{host}的浏览器窗口完成操作后点击下方按钮继续。'**
  String chatPresenceBrowserDesc(String host);

  /// No description provided for @chatPresenceHostFallback.
  ///
  /// In zh, this message translates to:
  /// **'对应宿主机'**
  String get chatPresenceHostFallback;

  /// No description provided for @chatPresenceHostShort.
  ///
  /// In zh, this message translates to:
  /// **'宿主机'**
  String get chatPresenceHostShort;

  /// No description provided for @chatPresenceMcpDefault.
  ///
  /// In zh, this message translates to:
  /// **'MCP 工具调用'**
  String get chatPresenceMcpDefault;

  /// No description provided for @chatPresencePluginAccount.
  ///
  /// In zh, this message translates to:
  /// **'检查插件账号'**
  String get chatPresencePluginAccount;

  /// No description provided for @chatPresencePluginMarket.
  ///
  /// In zh, this message translates to:
  /// **'搜索插件市场'**
  String get chatPresencePluginMarket;

  /// No description provided for @chatPresenceWebSearch.
  ///
  /// In zh, this message translates to:
  /// **'网页搜索'**
  String get chatPresenceWebSearch;

  /// No description provided for @chatPresenceWebSearchQuery.
  ///
  /// In zh, this message translates to:
  /// **'搜索: {query}'**
  String chatPresenceWebSearchQuery(String query);

  /// No description provided for @chatPresenceSubagentStart.
  ///
  /// In zh, this message translates to:
  /// **'启动子代理'**
  String get chatPresenceSubagentStart;

  /// No description provided for @chatPresenceSubagentRole.
  ///
  /// In zh, this message translates to:
  /// **'子代理: {role}'**
  String chatPresenceSubagentRole(String role);

  /// No description provided for @chatPresenceBrowserAction.
  ///
  /// In zh, this message translates to:
  /// **'浏览器操作'**
  String get chatPresenceBrowserAction;

  /// No description provided for @chatPresenceGenImage.
  ///
  /// In zh, this message translates to:
  /// **'生成图片'**
  String get chatPresenceGenImage;

  /// No description provided for @chatPresenceSchedule.
  ///
  /// In zh, this message translates to:
  /// **'定时任务'**
  String get chatPresenceSchedule;

  /// No description provided for @chatPresenceAskUser.
  ///
  /// In zh, this message translates to:
  /// **'交互确认'**
  String get chatPresenceAskUser;

  /// No description provided for @chatPresenceUpdateSteps.
  ///
  /// In zh, this message translates to:
  /// **'更新进度'**
  String get chatPresenceUpdateSteps;

  /// No description provided for @chatPresenceUpdateFocus.
  ///
  /// In zh, this message translates to:
  /// **'更新焦点'**
  String get chatPresenceUpdateFocus;

  /// No description provided for @chatPresenceEnterPlan.
  ///
  /// In zh, this message translates to:
  /// **'进入规划模式'**
  String get chatPresenceEnterPlan;

  /// No description provided for @chatPresenceSubmitPlan.
  ///
  /// In zh, this message translates to:
  /// **'提交执行计划'**
  String get chatPresenceSubmitPlan;

  /// No description provided for @chatPresencePluginAuthTag.
  ///
  /// In zh, this message translates to:
  /// **'需重新登录'**
  String get chatPresencePluginAuthTag;

  /// No description provided for @chatPresencePluginCardTag.
  ///
  /// In zh, this message translates to:
  /// **'插件卡片'**
  String get chatPresencePluginCardTag;

  /// No description provided for @chatPresenceCopyPluginId.
  ///
  /// In zh, this message translates to:
  /// **'复制插件 ID'**
  String get chatPresenceCopyPluginId;

  /// No description provided for @chatPresenceCopiedPluginId.
  ///
  /// In zh, this message translates to:
  /// **'已复制插件 ID: {id}'**
  String chatPresenceCopiedPluginId(String id);

  /// No description provided for @chatPresenceRemoteOauth.
  ///
  /// In zh, this message translates to:
  /// **'远程登录授权'**
  String get chatPresenceRemoteOauth;

  /// No description provided for @chatPresenceRetriedToast.
  ///
  /// In zh, this message translates to:
  /// **'已通知重试'**
  String get chatPresenceRetriedToast;

  /// No description provided for @chatPresenceBtnReloginRetry.
  ///
  /// In zh, this message translates to:
  /// **'我已登录，重试'**
  String get chatPresenceBtnReloginRetry;

  /// No description provided for @chatPresenceBtnInstalledContinue.
  ///
  /// In zh, this message translates to:
  /// **'已安装，继续'**
  String get chatPresenceBtnInstalledContinue;

  /// No description provided for @chatPresenceContinuedToast.
  ///
  /// In zh, this message translates to:
  /// **'已通知继续执行'**
  String get chatPresenceContinuedToast;

  /// No description provided for @chatPresenceBtnHandledContinue.
  ///
  /// In zh, this message translates to:
  /// **'我已处理，继续'**
  String get chatPresenceBtnHandledContinue;

  /// No description provided for @chatPresenceHtmlPreview.
  ///
  /// In zh, this message translates to:
  /// **'HTML 交互预览'**
  String get chatPresenceHtmlPreview;

  /// No description provided for @chatPresenceOauthDesc.
  ///
  /// In zh, this message translates to:
  /// **'该插件需要重新完成 OAuth 登录。可直接点下方「远程登录授权」在手机/浏览器完成授权，完成后再通知 Agent 继续。'**
  String get chatPresenceOauthDesc;

  /// No description provided for @chatPresenceHostOauthDesc.
  ///
  /// In zh, this message translates to:
  /// **'OAuth 授权由宿主机客户端托管，远程端暂无法直接登录。请在{host}的 Antigravity → Plugins Manager 中重新点击 Sign in，完成后可点下方按钮重试。'**
  String chatPresenceHostOauthDesc(String host);

  /// No description provided for @chatPresenceInstallDesc.
  ///
  /// In zh, this message translates to:
  /// **'该卡片对应 Antigravity 插件（ID: {id}）。请在{host}的 Antigravity 插件市场中安装或启用。'**
  String chatPresenceInstallDesc(String id, String host);

  /// No description provided for @wsAssistantTitle.
  ///
  /// In zh, this message translates to:
  /// **'个人助理'**
  String get wsAssistantTitle;

  /// No description provided for @wsAssistantBackToChat.
  ///
  /// In zh, this message translates to:
  /// **'返回对话'**
  String get wsAssistantBackToChat;

  /// No description provided for @wsAssistantPluginSettings.
  ///
  /// In zh, this message translates to:
  /// **'插件设置'**
  String get wsAssistantPluginSettings;

  /// No description provided for @wsAssistantRefreshAll.
  ///
  /// In zh, this message translates to:
  /// **'刷新全部'**
  String get wsAssistantRefreshAll;

  /// No description provided for @wsAssistantNoTools.
  ///
  /// In zh, this message translates to:
  /// **'未检测到本地助理工具'**
  String get wsAssistantNoTools;

  /// No description provided for @wsAssistantWebclassTitle.
  ///
  /// In zh, this message translates to:
  /// **'WebClass 与近期日程'**
  String get wsAssistantWebclassTitle;

  /// No description provided for @wsAssistantWebclassPending.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项未交'**
  String wsAssistantWebclassPending(int count);

  /// No description provided for @wsAssistantScanBtn.
  ///
  /// In zh, this message translates to:
  /// **'巡检'**
  String get wsAssistantScanBtn;

  /// No description provided for @wsAssistantNoTodos.
  ///
  /// In zh, this message translates to:
  /// **'近期无待办日程'**
  String get wsAssistantNoTodos;

  /// No description provided for @wsAssistantMailTitle.
  ///
  /// In zh, this message translates to:
  /// **'多邮箱'**
  String get wsAssistantMailTitle;

  /// No description provided for @wsAssistantMailTodoBadge.
  ///
  /// In zh, this message translates to:
  /// **'待办 {count}'**
  String wsAssistantMailTodoBadge(int count);

  /// No description provided for @wsAssistantMailDigestDialog.
  ///
  /// In zh, this message translates to:
  /// **'72 小时邮箱日报'**
  String get wsAssistantMailDigestDialog;

  /// No description provided for @wsAssistantMailViewDigest.
  ///
  /// In zh, this message translates to:
  /// **'查看日报'**
  String get wsAssistantMailViewDigest;

  /// No description provided for @wsAssistantMailOrganizeNow.
  ///
  /// In zh, this message translates to:
  /// **'立即整理'**
  String get wsAssistantMailOrganizeNow;

  /// No description provided for @wsAssistantQuotaTitle.
  ///
  /// In zh, this message translates to:
  /// **'API 额度'**
  String get wsAssistantQuotaTitle;

  /// No description provided for @wsAssistantQuotaLowBadge.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项低额'**
  String wsAssistantQuotaLowBadge(int count);

  /// No description provided for @wsAssistantDoneToast.
  ///
  /// In zh, this message translates to:
  /// **'已执行'**
  String get wsAssistantDoneToast;

  /// No description provided for @wsAssistantFailedToast.
  ///
  /// In zh, this message translates to:
  /// **'执行失败'**
  String get wsAssistantFailedToast;

  /// No description provided for @wsReviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'变更评审 (Diff)'**
  String get wsReviewTitle;

  /// No description provided for @wsReviewSessionTab.
  ///
  /// In zh, this message translates to:
  /// **'本会话修改 ({count})'**
  String wsReviewSessionTab(int count);

  /// No description provided for @wsReviewGitTab.
  ///
  /// In zh, this message translates to:
  /// **'工程 Git 变更'**
  String get wsReviewGitTab;

  /// No description provided for @wsReviewLoadSessionFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载本会话修改失败: {error}'**
  String wsReviewLoadSessionFailed(String error);

  /// No description provided for @wsReviewScanGitFailed.
  ///
  /// In zh, this message translates to:
  /// **'扫描 Git 仓库失败: {error}'**
  String wsReviewScanGitFailed(String error);

  /// No description provided for @wsReviewLoadGitFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载 Git Diff 失败: {error}'**
  String wsReviewLoadGitFailed(String error);

  /// No description provided for @wsReviewScopeLabel.
  ///
  /// In zh, this message translates to:
  /// **'范围:'**
  String get wsReviewScopeLabel;

  /// No description provided for @wsReviewScopeStep.
  ///
  /// In zh, this message translates to:
  /// **'单步 #{step}'**
  String wsReviewScopeStep(int step);

  /// No description provided for @wsReviewScopeTurn.
  ///
  /// In zh, this message translates to:
  /// **'本轮修改'**
  String get wsReviewScopeTurn;

  /// No description provided for @wsReviewScopeLatest.
  ///
  /// In zh, this message translates to:
  /// **'最新修改'**
  String get wsReviewScopeLatest;

  /// No description provided for @wsReviewScopeAll.
  ///
  /// In zh, this message translates to:
  /// **'全部修改'**
  String get wsReviewScopeAll;

  /// No description provided for @wsReviewRefreshTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新修改记录'**
  String get wsReviewRefreshTooltip;

  /// No description provided for @wsReviewEmptyScope.
  ///
  /// In zh, this message translates to:
  /// **'当前范围暂无文件修改记录'**
  String get wsReviewEmptyScope;

  /// No description provided for @wsReviewEmptyScopeHint.
  ///
  /// In zh, this message translates to:
  /// **'可切换上方「全部修改」或「Git 变更」查看完整历史'**
  String get wsReviewEmptyScopeHint;

  /// No description provided for @wsReviewTotalFiles.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 个修改文件'**
  String wsReviewTotalFiles(int count);

  /// No description provided for @wsReviewEditCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 次修改'**
  String wsReviewEditCount(int count);

  /// No description provided for @wsReviewAllFilesChip.
  ///
  /// In zh, this message translates to:
  /// **'全部文件 ({count})'**
  String wsReviewAllFilesChip(int count);

  /// No description provided for @wsReviewWordDiff.
  ///
  /// In zh, this message translates to:
  /// **'句词对比'**
  String get wsReviewWordDiff;

  /// No description provided for @wsReviewLineDiff.
  ///
  /// In zh, this message translates to:
  /// **'行级 Diff'**
  String get wsReviewLineDiff;

  /// No description provided for @wsReviewNoFileDetail.
  ///
  /// In zh, this message translates to:
  /// **'暂无该文件的具体改动详情'**
  String get wsReviewNoFileDetail;

  /// No description provided for @wsReviewWrapTooltipOn.
  ///
  /// In zh, this message translates to:
  /// **'当前自动换行（点击切换单行横滚）'**
  String get wsReviewWrapTooltipOn;

  /// No description provided for @wsReviewWrapTooltipOff.
  ///
  /// In zh, this message translates to:
  /// **'当前单行横滚（点击切换自动换行）'**
  String get wsReviewWrapTooltipOff;

  /// No description provided for @wsReviewWrapLabel.
  ///
  /// In zh, this message translates to:
  /// **'自动换行'**
  String get wsReviewWrapLabel;

  /// No description provided for @wsReviewScrollLabel.
  ///
  /// In zh, this message translates to:
  /// **'单行横滚'**
  String get wsReviewScrollLabel;

  /// No description provided for @wsReviewExpandDiff.
  ///
  /// In zh, this message translates to:
  /// **'展开剩余 {remaining} 行（共 {total} 行）'**
  String wsReviewExpandDiff(int remaining, int total);

  /// No description provided for @wsReviewNoGitRepo.
  ///
  /// In zh, this message translates to:
  /// **'当前节点未扫描到 Git 仓库'**
  String get wsReviewNoGitRepo;

  /// No description provided for @wsReviewNoGitRepoHint.
  ///
  /// In zh, this message translates to:
  /// **'普通文稿/小说项目可直接在「本会话修改」查看逐句 Diff'**
  String get wsReviewNoGitRepoHint;

  /// No description provided for @wsReviewGitUncommitted.
  ///
  /// In zh, this message translates to:
  /// **'未提交'**
  String get wsReviewGitUncommitted;

  /// No description provided for @wsReviewGitHead.
  ///
  /// In zh, this message translates to:
  /// **'最近提交'**
  String get wsReviewGitHead;

  /// No description provided for @wsReviewGitNoCommits.
  ///
  /// In zh, this message translates to:
  /// **'该 Git 仓库尚无任何提交记录'**
  String get wsReviewGitNoCommits;

  /// No description provided for @wsReviewGitClean.
  ///
  /// In zh, this message translates to:
  /// **'工作区干净 (Clean)'**
  String get wsReviewGitClean;

  /// No description provided for @wsReviewGitUntrackedOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前仅有未跟踪文件'**
  String get wsReviewGitUntrackedOnly;

  /// No description provided for @wsReviewGitHint.
  ///
  /// In zh, this message translates to:
  /// **'可切换右上角「最近提交」查看上次 commit，划选任意 Diff 文字即可引用或标注'**
  String get wsReviewGitHint;

  /// No description provided for @wsReviewGitSource.
  ///
  /// In zh, this message translates to:
  /// **'Git Diff · {repo}'**
  String wsReviewGitSource(String repo);

  /// No description provided for @wsChangesBarTitle.
  ///
  /// In zh, this message translates to:
  /// **'审查变更 · {count} 个文件'**
  String wsChangesBarTitle(int count);

  /// No description provided for @wsChangesBarReview.
  ///
  /// In zh, this message translates to:
  /// **'审查变更'**
  String get wsChangesBarReview;

  /// No description provided for @wsChangesBarReviewCount.
  ///
  /// In zh, this message translates to:
  /// **'审查变更 ({count})'**
  String wsChangesBarReviewCount(int count);

  /// No description provided for @wsChangesBarFileCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个文件'**
  String wsChangesBarFileCount(int count);

  /// No description provided for @wsViewerBinaryRedirect.
  ///
  /// In zh, this message translates to:
  /// **'文件 [{name}] 为二进制文件，已转为下载通道'**
  String wsViewerBinaryRedirect(String name);

  /// No description provided for @wsViewerDownloadNow.
  ///
  /// In zh, this message translates to:
  /// **'立即下载'**
  String get wsViewerDownloadNow;

  /// No description provided for @wsViewerSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已保存 {name}'**
  String wsViewerSavedToast(String name);

  /// No description provided for @wsViewerConflictErr.
  ///
  /// In zh, this message translates to:
  /// **'文件在磁盘上已被修改，请重新加载后再编辑'**
  String get wsViewerConflictErr;

  /// No description provided for @wsViewerSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'保存失败: {error}'**
  String wsViewerSaveFailed(String error);

  /// No description provided for @wsViewerHtmlSourceTooltip.
  ///
  /// In zh, this message translates to:
  /// **'查看 HTML 源码'**
  String get wsViewerHtmlSourceTooltip;

  /// No description provided for @wsViewerHtmlPreviewTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换交互预览'**
  String get wsViewerHtmlPreviewTooltip;

  /// No description provided for @wsViewerRefreshPreviewTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新预览'**
  String get wsViewerRefreshPreviewTooltip;

  /// No description provided for @wsViewerMdSourceTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换源码视图'**
  String get wsViewerMdSourceTooltip;

  /// No description provided for @wsViewerMdPreviewTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切换 Markdown 预览'**
  String get wsViewerMdPreviewTooltip;

  /// No description provided for @wsViewerOpenNewWindow.
  ///
  /// In zh, this message translates to:
  /// **'在新窗口打开'**
  String get wsViewerOpenNewWindow;

  /// No description provided for @wsViewerQuotePathTooltip.
  ///
  /// In zh, this message translates to:
  /// **'引用路径到输入框'**
  String get wsViewerQuotePathTooltip;

  /// No description provided for @wsViewerEditTooltip.
  ///
  /// In zh, this message translates to:
  /// **'编辑文件'**
  String get wsViewerEditTooltip;

  /// No description provided for @wsViewerEditLabel.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get wsViewerEditLabel;

  /// No description provided for @wsViewerShowInExplorer.
  ///
  /// In zh, this message translates to:
  /// **'在文件夹中显示'**
  String get wsViewerShowInExplorer;

  /// No description provided for @wsViewerCopyAll.
  ///
  /// In zh, this message translates to:
  /// **'复制全文'**
  String get wsViewerCopyAll;

  /// No description provided for @wsViewerCopiedAll.
  ///
  /// In zh, this message translates to:
  /// **'已复制到剪贴板'**
  String get wsViewerCopiedAll;

  /// No description provided for @wsViewerClosePreview.
  ///
  /// In zh, this message translates to:
  /// **'关闭预览'**
  String get wsViewerClosePreview;

  /// No description provided for @wsViewerEditingSuffix.
  ///
  /// In zh, this message translates to:
  /// **'{name}（编辑中）'**
  String wsViewerEditingSuffix(String name);

  /// No description provided for @wsViewerPdfBanner.
  ///
  /// In zh, this message translates to:
  /// **'PDF 内嵌预览'**
  String get wsViewerPdfBanner;

  /// No description provided for @wsViewerOfficeTruncated.
  ///
  /// In zh, this message translates to:
  /// **'Office 文档预览（只读 · 内容已截断，完整版请下载）'**
  String get wsViewerOfficeTruncated;

  /// No description provided for @wsViewerOfficeBanner.
  ///
  /// In zh, this message translates to:
  /// **'Office 文档内容预览（只读 · 如需原版排版请下载）'**
  String get wsViewerOfficeBanner;

  /// No description provided for @wsViewerLinesTruncated.
  ///
  /// In zh, this message translates to:
  /// **'共 {lines} 行 (已显示前 2000 行，暂不可编辑)'**
  String wsViewerLinesTruncated(int lines);

  /// No description provided for @wsViewerLinesCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {lines} 行'**
  String wsViewerLinesCount(int lines);

  /// No description provided for @wsExplorerLoadRootFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载工作区根目录失败: {error}'**
  String wsExplorerLoadRootFailed(String error);

  /// No description provided for @wsExplorerLoadDirFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载目录失败: {error}'**
  String wsExplorerLoadDirFailed(String error);

  /// No description provided for @wsExplorerOpenPreview.
  ///
  /// In zh, this message translates to:
  /// **'打开预览'**
  String get wsExplorerOpenPreview;

  /// No description provided for @wsExplorerQuotePath.
  ///
  /// In zh, this message translates to:
  /// **'引用路径到对话'**
  String get wsExplorerQuotePath;

  /// No description provided for @wsExplorerCopyRelPath.
  ///
  /// In zh, this message translates to:
  /// **'复制相对路径'**
  String get wsExplorerCopyRelPath;

  /// No description provided for @wsExplorerDownloadLocal.
  ///
  /// In zh, this message translates to:
  /// **'下载到本地'**
  String get wsExplorerDownloadLocal;

  /// No description provided for @wsExplorerSendToNode.
  ///
  /// In zh, this message translates to:
  /// **'发送到其他节点...'**
  String get wsExplorerSendToNode;

  /// No description provided for @wsExplorerQuotedToast.
  ///
  /// In zh, this message translates to:
  /// **'已引用 @file:{path}'**
  String wsExplorerQuotedToast(String path);

  /// No description provided for @wsExplorerCopiedPathToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制路径：{path}'**
  String wsExplorerCopiedPathToast(String path);

  /// No description provided for @wsExplorerTitle.
  ///
  /// In zh, this message translates to:
  /// **'工作区文件'**
  String get wsExplorerTitle;

  /// No description provided for @wsExplorerRefreshTree.
  ///
  /// In zh, this message translates to:
  /// **'刷新目录树'**
  String get wsExplorerRefreshTree;

  /// No description provided for @wsExplorerCollapseAll.
  ///
  /// In zh, this message translates to:
  /// **'折叠全部文件夹'**
  String get wsExplorerCollapseAll;

  /// No description provided for @wsExplorerFilterHint.
  ///
  /// In zh, this message translates to:
  /// **'过滤文件名...'**
  String get wsExplorerFilterHint;

  /// No description provided for @wsExplorerConnectFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先连接节点'**
  String get wsExplorerConnectFirst;

  /// No description provided for @wsExplorerNoFilterMatch.
  ///
  /// In zh, this message translates to:
  /// **'未匹配到已展开目录中的文件'**
  String get wsExplorerNoFilterMatch;

  /// No description provided for @wsExplorerEmpty.
  ///
  /// In zh, this message translates to:
  /// **'当前工作区为空'**
  String get wsExplorerEmpty;

  /// No description provided for @wsExplorerPreviewing.
  ///
  /// In zh, this message translates to:
  /// **'正在预览：{path}'**
  String wsExplorerPreviewing(String path);

  /// No description provided for @wsExplorerBackToPreview.
  ///
  /// In zh, this message translates to:
  /// **'回到预览'**
  String get wsExplorerBackToPreview;

  /// No description provided for @wsExplorerCollapseTree.
  ///
  /// In zh, this message translates to:
  /// **'收起目录树'**
  String get wsExplorerCollapseTree;

  /// No description provided for @wsExplorerShowTree.
  ///
  /// In zh, this message translates to:
  /// **'目录树'**
  String get wsExplorerShowTree;

  /// No description provided for @wsPickerTitleRoot.
  ///
  /// In zh, this message translates to:
  /// **'工作区: {root}'**
  String wsPickerTitleRoot(String root);

  /// No description provided for @wsPickerParentDir.
  ///
  /// In zh, this message translates to:
  /// **'返回上一层目录 (..)'**
  String get wsPickerParentDir;

  /// No description provided for @wsPickerEmptyDir.
  ///
  /// In zh, this message translates to:
  /// **'当前目录为空'**
  String get wsPickerEmptyDir;

  /// No description provided for @wsPickerViewContent.
  ///
  /// In zh, this message translates to:
  /// **'查看内容'**
  String get wsPickerViewContent;

  /// No description provided for @wsPickerPreviewPdf.
  ///
  /// In zh, this message translates to:
  /// **'在线预览 PDF'**
  String get wsPickerPreviewPdf;

  /// No description provided for @wsPickerPreviewImage.
  ///
  /// In zh, this message translates to:
  /// **'预览图片'**
  String get wsPickerPreviewImage;

  /// No description provided for @wsPickerPlayMedia.
  ///
  /// In zh, this message translates to:
  /// **'播放音视频'**
  String get wsPickerPlayMedia;

  /// No description provided for @wsPickerPreviewDoc.
  ///
  /// In zh, this message translates to:
  /// **'预览文档内容'**
  String get wsPickerPreviewDoc;

  /// No description provided for @wsPickerQuoteToInput.
  ///
  /// In zh, this message translates to:
  /// **'引用到输入框'**
  String get wsPickerQuoteToInput;

  /// No description provided for @wsExtLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载节点能力失败: {error}'**
  String wsExtLoadFailed(String error);

  /// No description provided for @wsExtTitle.
  ///
  /// In zh, this message translates to:
  /// **'节点能力 · {node}'**
  String wsExtTitle(String node);

  /// No description provided for @wsExtCurrentNodeFallback.
  ///
  /// In zh, this message translates to:
  /// **'当前节点'**
  String get wsExtCurrentNodeFallback;

  /// No description provided for @wsExtSyncing.
  ///
  /// In zh, this message translates to:
  /// **'正在同步本机扩展...'**
  String get wsExtSyncing;

  /// No description provided for @wsExtEngineIde.
  ///
  /// In zh, this message translates to:
  /// **'IDE 引擎 · 实时状态'**
  String get wsExtEngineIde;

  /// No description provided for @wsExtEngineCli.
  ///
  /// In zh, this message translates to:
  /// **'CLI 引擎 · 本地目录扫描'**
  String get wsExtEngineCli;

  /// No description provided for @wsExtReconnectMcp.
  ///
  /// In zh, this message translates to:
  /// **'重连 MCP'**
  String get wsExtReconnectMcp;

  /// No description provided for @wsExtPluginsTab.
  ///
  /// In zh, this message translates to:
  /// **'插件 ({count})'**
  String wsExtPluginsTab(int count);

  /// No description provided for @wsExtSearchSkillsHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索 Skill 名称或用途...'**
  String get wsExtSearchSkillsHint;

  /// No description provided for @wsExtNoMcp.
  ///
  /// In zh, this message translates to:
  /// **'当前节点暂无已配置的 MCP 服务'**
  String get wsExtNoMcp;

  /// No description provided for @wsExtCliNoMcp.
  ///
  /// In zh, this message translates to:
  /// **'CLI 节点暂不支持读取 MCP 运行状态'**
  String get wsExtCliNoMcp;

  /// No description provided for @wsExtToolCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 工具'**
  String wsExtToolCount(int count);

  /// No description provided for @wsExtAuthExpired.
  ///
  /// In zh, this message translates to:
  /// **'掉授权'**
  String get wsExtAuthExpired;

  /// No description provided for @wsExtAuthRefreshedToast.
  ///
  /// In zh, this message translates to:
  /// **'已完成 {name} 授权，正在刷新状态...'**
  String wsExtAuthRefreshedToast(String name);

  /// No description provided for @wsExtRelogin.
  ///
  /// In zh, this message translates to:
  /// **'重新授权登录'**
  String get wsExtRelogin;

  /// No description provided for @wsExtNoPlugins.
  ///
  /// In zh, this message translates to:
  /// **'当前节点暂无已安装的插件'**
  String get wsExtNoPlugins;

  /// No description provided for @wsExtPluginAuthDoneToast.
  ///
  /// In zh, this message translates to:
  /// **'已完成 {name} 远程授权'**
  String wsExtPluginAuthDoneToast(String name);

  /// No description provided for @wsExtReloginShort.
  ///
  /// In zh, this message translates to:
  /// **'重登'**
  String get wsExtReloginShort;

  /// No description provided for @wsExtNoSkills.
  ///
  /// In zh, this message translates to:
  /// **'当前节点暂无可用 Skills'**
  String get wsExtNoSkills;

  /// No description provided for @wsExtNoSkillMatch.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配的 Skill'**
  String get wsExtNoSkillMatch;

  /// No description provided for @wsExtTagCustom.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get wsExtTagCustom;

  /// No description provided for @wsExtTagPlugin.
  ///
  /// In zh, this message translates to:
  /// **'插件'**
  String get wsExtTagPlugin;

  /// No description provided for @wsExtTagBuiltin.
  ///
  /// In zh, this message translates to:
  /// **'内置'**
  String get wsExtTagBuiltin;

  /// No description provided for @wsTransferReadTargetFailed.
  ///
  /// In zh, this message translates to:
  /// **'读取目标工作区失败: {error}'**
  String wsTransferReadTargetFailed(String error);

  /// No description provided for @wsTransferFailed.
  ///
  /// In zh, this message translates to:
  /// **'互传失败: {error}'**
  String wsTransferFailed(String error);

  /// No description provided for @wsTransferTitle.
  ///
  /// In zh, this message translates to:
  /// **'内网直传到其他节点'**
  String get wsTransferTitle;

  /// No description provided for @wsTransferSourceLabel.
  ///
  /// In zh, this message translates to:
  /// **'源文件（{node}）'**
  String wsTransferSourceLabel(String node);

  /// No description provided for @wsTransferTargetLabel.
  ///
  /// In zh, this message translates to:
  /// **'目标在线节点'**
  String get wsTransferTargetLabel;

  /// No description provided for @wsTransferNoTarget.
  ///
  /// In zh, this message translates to:
  /// **'当前没有其他在线且有写权限的目标节点'**
  String get wsTransferNoTarget;

  /// No description provided for @wsTransferTargetDirLabel.
  ///
  /// In zh, this message translates to:
  /// **'目标保存目录（工作区根目录）'**
  String get wsTransferTargetDirLabel;

  /// No description provided for @wsTransferSubdirHint.
  ///
  /// In zh, this message translates to:
  /// **'可选子目录（如 inbox 或 docs，留空直存根目录）'**
  String get wsTransferSubdirHint;

  /// No description provided for @wsTransferOverwrite.
  ///
  /// In zh, this message translates to:
  /// **'若目标已存在同名文件则直接覆盖'**
  String get wsTransferOverwrite;

  /// No description provided for @wsTransferSending.
  ///
  /// In zh, this message translates to:
  /// **'传输中...'**
  String get wsTransferSending;

  /// No description provided for @wsTransferSendNow.
  ///
  /// In zh, this message translates to:
  /// **'立即发送'**
  String get wsTransferSendNow;

  /// No description provided for @wsOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'打开工作区失败: {error}'**
  String wsOpenFailed(String error);

  /// No description provided for @wsOpenTitle.
  ///
  /// In zh, this message translates to:
  /// **'打开 / 新建项目工作区'**
  String get wsOpenTitle;

  /// No description provided for @wsOpenNodeLabel.
  ///
  /// In zh, this message translates to:
  /// **'节点：{node}'**
  String wsOpenNodeLabel(String node);

  /// No description provided for @wsOpenLoadingDir.
  ///
  /// In zh, this message translates to:
  /// **'正在加载目录...'**
  String get wsOpenLoadingDir;

  /// No description provided for @wsOpenHideDotDirs.
  ///
  /// In zh, this message translates to:
  /// **'隐藏 . 开头文件夹'**
  String get wsOpenHideDotDirs;

  /// No description provided for @wsOpenShowDotDirs.
  ///
  /// In zh, this message translates to:
  /// **'显示隐藏文件夹（如 .gemini）'**
  String get wsOpenShowDotDirs;

  /// No description provided for @wsOpenFilterHint.
  ///
  /// In zh, this message translates to:
  /// **'过滤当前目录下的文件夹...'**
  String get wsOpenFilterHint;

  /// No description provided for @wsOpenNoSubdirs.
  ///
  /// In zh, this message translates to:
  /// **'当前目录下没有子文件夹'**
  String get wsOpenNoSubdirs;

  /// No description provided for @wsOpenNoMatchSubdirs.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的文件夹'**
  String get wsOpenNoMatchSubdirs;

  /// No description provided for @wsOpenAddedBadge.
  ///
  /// In zh, this message translates to:
  /// **'已添加'**
  String get wsOpenAddedBadge;

  /// No description provided for @wsOpenSelectDir.
  ///
  /// In zh, this message translates to:
  /// **'选此目录'**
  String get wsOpenSelectDir;

  /// No description provided for @wsOpenNewFolderHint.
  ///
  /// In zh, this message translates to:
  /// **'输入新项目文件夹名称（将在当前目录下创建）'**
  String get wsOpenNewFolderHint;

  /// No description provided for @wsOpenNameRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入新项目名称'**
  String get wsOpenNameRequired;

  /// No description provided for @wsOpenCreateAndOpen.
  ///
  /// In zh, this message translates to:
  /// **'创建并打开'**
  String get wsOpenCreateAndOpen;

  /// No description provided for @wsOpenCollapseCreate.
  ///
  /// In zh, this message translates to:
  /// **'收起新建'**
  String get wsOpenCollapseCreate;

  /// No description provided for @wsOpenNewFolderBtn.
  ///
  /// In zh, this message translates to:
  /// **'新建文件夹'**
  String get wsOpenNewFolderBtn;

  /// No description provided for @wsOpenCurrentDirBtn.
  ///
  /// In zh, this message translates to:
  /// **'打开当前目录'**
  String get wsOpenCurrentDirBtn;

  /// No description provided for @wsOauthLinkGenFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法生成授权链接'**
  String get wsOauthLinkGenFailed;

  /// No description provided for @wsOauthLinkFetchFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取授权链接失败: {error}'**
  String wsOauthLinkFetchFailed(String error);

  /// No description provided for @wsOauthFinishFailed.
  ///
  /// In zh, this message translates to:
  /// **'完成授权失败'**
  String get wsOauthFinishFailed;

  /// No description provided for @wsOauthSubmitFailed.
  ///
  /// In zh, this message translates to:
  /// **'提交失败: {error}'**
  String wsOauthSubmitFailed(String error);

  /// No description provided for @wsOauthTitle.
  ///
  /// In zh, this message translates to:
  /// **'远程授权登录 · {title}'**
  String wsOauthTitle(String title);

  /// No description provided for @wsOauthLoadingLink.
  ///
  /// In zh, this message translates to:
  /// **'正在从节点获取官方授权链接...'**
  String get wsOauthLoadingLink;

  /// No description provided for @wsOauthStep1.
  ///
  /// In zh, this message translates to:
  /// **'第 1 步：在浏览器中完成账号登录与授权（含二次验证）'**
  String get wsOauthStep1;

  /// No description provided for @wsOauthOpenBrowser.
  ///
  /// In zh, this message translates to:
  /// **'打开浏览器授权'**
  String get wsOauthOpenBrowser;

  /// No description provided for @wsOauthCopyLink.
  ///
  /// In zh, this message translates to:
  /// **'复制链接'**
  String get wsOauthCopyLink;

  /// No description provided for @wsOauthStep2Localhost.
  ///
  /// In zh, this message translates to:
  /// **'第 2 步：授权后浏览器跳转到 127.0.0.1（显示无法访问属正常），直接复制地址栏完整链接粘贴到下方：'**
  String get wsOauthStep2Localhost;

  /// No description provided for @wsOauthStep2Code.
  ///
  /// In zh, this message translates to:
  /// **'第 2 步：授权完成后，复制页面上的授权码或回调链接粘贴到下方：'**
  String get wsOauthStep2Code;

  /// No description provided for @wsOauthPasteHint.
  ///
  /// In zh, this message translates to:
  /// **'粘贴回调 URL 或授权码...'**
  String get wsOauthPasteHint;

  /// No description provided for @wsOauthFallbackTerminal.
  ///
  /// In zh, this message translates to:
  /// **'改用手动终端切号'**
  String get wsOauthFallbackTerminal;

  /// No description provided for @wsOauthFinishBtn.
  ///
  /// In zh, this message translates to:
  /// **'完成授权'**
  String get wsOauthFinishBtn;

  /// No description provided for @wsArtifactsFeedbackSent.
  ///
  /// In zh, this message translates to:
  /// **'已发送文档修改意见'**
  String get wsArtifactsFeedbackSent;

  /// No description provided for @wsArtifactsApprovedSent.
  ///
  /// In zh, this message translates to:
  /// **'已发送批准执行指令'**
  String get wsArtifactsApprovedSent;

  /// No description provided for @wsArtifactsTitle.
  ///
  /// In zh, this message translates to:
  /// **'会话文档与产物 (Artifacts)'**
  String get wsArtifactsTitle;

  /// No description provided for @wsArtifactsLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载失败: {error}'**
  String wsArtifactsLoadFailed(String error);

  /// No description provided for @wsArtifactsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'当前会话暂无生成的方案、脚本或图片产物'**
  String get wsArtifactsEmpty;

  /// No description provided for @wsArtifactsTagPreview.
  ///
  /// In zh, this message translates to:
  /// **'交互预览'**
  String get wsArtifactsTagPreview;

  /// No description provided for @wsArtifactsTagPlan.
  ///
  /// In zh, this message translates to:
  /// **'方案文档'**
  String get wsArtifactsTagPlan;

  /// No description provided for @wsArtifactsTagWalkthrough.
  ///
  /// In zh, this message translates to:
  /// **'验收总结'**
  String get wsArtifactsTagWalkthrough;

  /// No description provided for @wsArtifactsTagTask.
  ///
  /// In zh, this message translates to:
  /// **'任务清单'**
  String get wsArtifactsTagTask;

  /// No description provided for @wsArtifactsTagImage.
  ///
  /// In zh, this message translates to:
  /// **'配图'**
  String get wsArtifactsTagImage;

  /// No description provided for @wsArtifactsTagDoc.
  ///
  /// In zh, this message translates to:
  /// **'交付文档'**
  String get wsArtifactsTagDoc;

  /// No description provided for @wsArtifactsTagAttachment.
  ///
  /// In zh, this message translates to:
  /// **'附件'**
  String get wsArtifactsTagAttachment;

  /// No description provided for @wsArtifactsFeedbackBtn.
  ///
  /// In zh, this message translates to:
  /// **'修改意见'**
  String get wsArtifactsFeedbackBtn;

  /// No description provided for @wsArtifactsApproveBtn.
  ///
  /// In zh, this message translates to:
  /// **'批准执行'**
  String get wsArtifactsApproveBtn;

  /// No description provided for @wsArtifactsAnnotateTitle.
  ///
  /// In zh, this message translates to:
  /// **'批注 {name}'**
  String wsArtifactsAnnotateTitle(String name);

  /// No description provided for @wsArtifactsAnnotateHint.
  ///
  /// In zh, this message translates to:
  /// **'输入希望 Agent 调整的地方...'**
  String get wsArtifactsAnnotateHint;

  /// No description provided for @wsArtifactsSend.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get wsArtifactsSend;

  /// No description provided for @wsTermSwitchedNode.
  ///
  /// In zh, this message translates to:
  /// **'--- 已切换节点至 {node} ---'**
  String wsTermSwitchedNode(String node);

  /// No description provided for @wsTermConnError.
  ///
  /// In zh, this message translates to:
  /// **'终端连接异常: {error}'**
  String wsTermConnError(String error);

  /// No description provided for @wsTermNoPerm.
  ///
  /// In zh, this message translates to:
  /// **'无权限访问远程终端（需管理员及写权限）'**
  String get wsTermNoPerm;

  /// No description provided for @wsTermMaxSessions.
  ///
  /// In zh, this message translates to:
  /// **'当前节点终端会话数已达上限'**
  String get wsTermMaxSessions;

  /// No description provided for @wsTermNodeUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'目标节点不可达，请确认 Node Agent 在线'**
  String get wsTermNodeUnreachable;

  /// No description provided for @wsTermConnectFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法连接终端: {error}'**
  String wsTermConnectFailed(String error);

  /// No description provided for @wsTermSessionExpired.
  ///
  /// In zh, this message translates to:
  /// **'登录态已过期，请重新登录'**
  String get wsTermSessionExpired;

  /// No description provided for @wsTermExited.
  ///
  /// In zh, this message translates to:
  /// **'[终端进程已退出，exit code: {code}]'**
  String wsTermExited(String code);

  /// No description provided for @wsTermRunError.
  ///
  /// In zh, this message translates to:
  /// **'终端运行出错'**
  String get wsTermRunError;

  /// No description provided for @wsTermOauthCallbackTitle.
  ///
  /// In zh, this message translates to:
  /// **'转发官方 OAuth 回调链接'**
  String get wsTermOauthCallbackTitle;

  /// No description provided for @wsTermOauthCallbackDesc.
  ///
  /// In zh, this message translates to:
  /// **'在手机/平板浏览器完成 Google 登录后，页面跳转到 localhost 会提示无法访问。复制地址栏里的完整链接（http://localhost:...）粘贴到下方即可完成本机回调：'**
  String get wsTermOauthCallbackDesc;

  /// No description provided for @wsTermOauthCallbackSubmit.
  ///
  /// In zh, this message translates to:
  /// **'转发完成登录'**
  String get wsTermOauthCallbackSubmit;

  /// No description provided for @wsTermOauthForwarded.
  ///
  /// In zh, this message translates to:
  /// **'回调已转发'**
  String get wsTermOauthForwarded;

  /// No description provided for @wsTermOauthForwardFailed.
  ///
  /// In zh, this message translates to:
  /// **'回调转发失败'**
  String get wsTermOauthForwardFailed;

  /// No description provided for @wsTermRestartedIde.
  ///
  /// In zh, this message translates to:
  /// **'已重启桌面端'**
  String get wsTermRestartedIde;

  /// No description provided for @wsTermRestartFailed.
  ///
  /// In zh, this message translates to:
  /// **'重启失败'**
  String get wsTermRestartFailed;

  /// No description provided for @wsTermOauthBarLabel.
  ///
  /// In zh, this message translates to:
  /// **'官方切号：'**
  String get wsTermOauthBarLabel;

  /// No description provided for @wsTermOauthOpenLink.
  ///
  /// In zh, this message translates to:
  /// **'打开登录链接'**
  String get wsTermOauthOpenLink;

  /// No description provided for @wsTermOauthStep2.
  ///
  /// In zh, this message translates to:
  /// **'2. 转发回调'**
  String get wsTermOauthStep2;

  /// No description provided for @wsTermOauthRestarting.
  ///
  /// In zh, this message translates to:
  /// **'正在重启 IDE...'**
  String get wsTermOauthRestarting;

  /// No description provided for @wsTermOauthStep3Restart.
  ///
  /// In zh, this message translates to:
  /// **'3. 重启 IDE 并刷新'**
  String get wsTermOauthStep3Restart;

  /// No description provided for @wsTermOauthStep3Refresh.
  ///
  /// In zh, this message translates to:
  /// **'3. 刷新配额'**
  String get wsTermOauthStep3Refresh;

  /// No description provided for @wsTermCopiedSel.
  ///
  /// In zh, this message translates to:
  /// **'已复制终端选中内容'**
  String get wsTermCopiedSel;

  /// No description provided for @wsTermNoOutput.
  ///
  /// In zh, this message translates to:
  /// **'当前终端暂无可复制的输出'**
  String get wsTermNoOutput;

  /// No description provided for @wsTermSelectTitle.
  ///
  /// In zh, this message translates to:
  /// **'终端文本选择与复制'**
  String get wsTermSelectTitle;

  /// No description provided for @wsTermCopiedAll.
  ///
  /// In zh, this message translates to:
  /// **'已复制终端全部输出'**
  String get wsTermCopiedAll;

  /// No description provided for @wsTermCopyAll.
  ///
  /// In zh, this message translates to:
  /// **'复制全部'**
  String get wsTermCopyAll;

  /// No description provided for @wsTermLinksDetected.
  ///
  /// In zh, this message translates to:
  /// **'检测到链接（点击直接打开或复制）'**
  String get wsTermLinksDetected;

  /// No description provided for @wsTermCopiedLink.
  ///
  /// In zh, this message translates to:
  /// **'已复制链接'**
  String get wsTermCopiedLink;

  /// No description provided for @wsTermLongPressHint.
  ///
  /// In zh, this message translates to:
  /// **'长按下方任意文本即可原生拖选并局部复制：'**
  String get wsTermLongPressHint;

  /// No description provided for @wsTermHeaderAdmin.
  ///
  /// In zh, this message translates to:
  /// **' (管理员)'**
  String get wsTermHeaderAdmin;

  /// No description provided for @wsTermHeaderTitle.
  ///
  /// In zh, this message translates to:
  /// **'{node} · 远程终端'**
  String wsTermHeaderTitle(String node);

  /// No description provided for @wsTermSwitchNormalTip.
  ///
  /// In zh, this message translates to:
  /// **'切回普通权限终端'**
  String get wsTermSwitchNormalTip;

  /// No description provided for @wsTermSwitchAdminTip.
  ///
  /// In zh, this message translates to:
  /// **'切换为管理员权限终端'**
  String get wsTermSwitchAdminTip;

  /// No description provided for @wsTermModeAdmin.
  ///
  /// In zh, this message translates to:
  /// **'管理员'**
  String get wsTermModeAdmin;

  /// No description provided for @wsTermModeNormal.
  ///
  /// In zh, this message translates to:
  /// **'普通'**
  String get wsTermModeNormal;

  /// No description provided for @wsTermAttachAgyTip.
  ///
  /// In zh, this message translates to:
  /// **'在终端打开当前会话的 agy 交互界面（可执行 /rewind）'**
  String get wsTermAttachAgyTip;

  /// No description provided for @wsTermAttachAgy.
  ///
  /// In zh, this message translates to:
  /// **'接入当前会话'**
  String get wsTermAttachAgy;

  /// No description provided for @wsTermCopySelTip.
  ///
  /// In zh, this message translates to:
  /// **'复制选中 / 选择终端文本'**
  String get wsTermCopySelTip;

  /// No description provided for @wsTermPasteTip.
  ///
  /// In zh, this message translates to:
  /// **'粘贴剪贴板'**
  String get wsTermPasteTip;

  /// No description provided for @wsTermClearTip.
  ///
  /// In zh, this message translates to:
  /// **'清屏'**
  String get wsTermClearTip;

  /// No description provided for @wsTermReconnectTip.
  ///
  /// In zh, this message translates to:
  /// **'重新连接终端'**
  String get wsTermReconnectTip;

  /// No description provided for @wsTermMinimizeTip.
  ///
  /// In zh, this message translates to:
  /// **'收起终端（后台保持运行）'**
  String get wsTermMinimizeTip;

  /// No description provided for @wsTermKillTip.
  ///
  /// In zh, this message translates to:
  /// **'结束终端会话'**
  String get wsTermKillTip;

  /// No description provided for @wsTermCloseTip.
  ///
  /// In zh, this message translates to:
  /// **'关闭终端'**
  String get wsTermCloseTip;

  /// No description provided for @wsTermAdminBanner.
  ///
  /// In zh, this message translates to:
  /// **'当前为管理员 PowerShell（无 UAC 拦截），用完请切回普通模式'**
  String get wsTermAdminBanner;

  /// No description provided for @wsTermBackToNormal.
  ///
  /// In zh, this message translates to:
  /// **'切回普通'**
  String get wsTermBackToNormal;

  /// No description provided for @wsTermFullKeyboard.
  ///
  /// In zh, this message translates to:
  /// **'全键盘'**
  String get wsTermFullKeyboard;

  /// No description provided for @wsTermQuickBar.
  ///
  /// In zh, this message translates to:
  /// **'快捷栏'**
  String get wsTermQuickBar;

  /// No description provided for @wsToolReloadTip.
  ///
  /// In zh, this message translates to:
  /// **'重新加载'**
  String get wsToolReloadTip;

  /// No description provided for @wsToolExecCmd.
  ///
  /// In zh, this message translates to:
  /// **'执行命令'**
  String get wsToolExecCmd;

  /// No description provided for @wsToolCopiedCmd.
  ///
  /// In zh, this message translates to:
  /// **'已复制命令'**
  String get wsToolCopiedCmd;

  /// No description provided for @wsToolSourceLabel.
  ///
  /// In zh, this message translates to:
  /// **'工具 · {name}'**
  String wsToolSourceLabel(String name);

  /// No description provided for @wsToolArgs.
  ///
  /// In zh, this message translates to:
  /// **'调用参数'**
  String get wsToolArgs;

  /// No description provided for @wsToolOutputTruncated.
  ///
  /// In zh, this message translates to:
  /// **'工具输出（已截断）'**
  String get wsToolOutputTruncated;

  /// No description provided for @wsToolOutput.
  ///
  /// In zh, this message translates to:
  /// **'工具输出'**
  String get wsToolOutput;

  /// No description provided for @wsToolCopiedOutput.
  ///
  /// In zh, this message translates to:
  /// **'已复制工具输出'**
  String get wsToolCopiedOutput;

  /// No description provided for @wsToolNoOutput.
  ///
  /// In zh, this message translates to:
  /// **'该步骤暂无可展示的工具输出'**
  String get wsToolNoOutput;

  /// No description provided for @wsEmbedDesc.
  ///
  /// In zh, this message translates to:
  /// **'点击下方按钮调用外部应用查看，或下载原文件到本地。'**
  String get wsEmbedDesc;

  /// No description provided for @wsEmbedHtmlDesc.
  ///
  /// In zh, this message translates to:
  /// **'当前移动端原生容器直接展示源码，也可一键拉起系统浏览器渲染完整交互页面。'**
  String get wsEmbedHtmlDesc;

  /// No description provided for @wsEmbedHtmlTitle.
  ///
  /// In zh, this message translates to:
  /// **'交互式 HTML 预览可在浏览器中打开'**
  String get wsEmbedHtmlTitle;

  /// No description provided for @wsEmbedPdfTitle.
  ///
  /// In zh, this message translates to:
  /// **'PDF 文档请使用系统查看器打开'**
  String get wsEmbedPdfTitle;

  /// No description provided for @wsEmbedOpenBrowser.
  ///
  /// In zh, this message translates to:
  /// **'在浏览器中打开'**
  String get wsEmbedOpenBrowser;

  /// No description provided for @wsEmbedOpenPdf.
  ///
  /// In zh, this message translates to:
  /// **'打开 PDF'**
  String get wsEmbedOpenPdf;

  /// No description provided for @wsEmbedViewSource.
  ///
  /// In zh, this message translates to:
  /// **'查看源码'**
  String get wsEmbedViewSource;

  /// No description provided for @wsEmbedDownloadFile.
  ///
  /// In zh, this message translates to:
  /// **'下载文件'**
  String get wsEmbedDownloadFile;

  /// No description provided for @wsBrowserPreparingDl.
  ///
  /// In zh, this message translates to:
  /// **'正在准备下载: {name}...'**
  String wsBrowserPreparingDl(String name);

  /// No description provided for @wsBrowserDlFailed.
  ///
  /// In zh, this message translates to:
  /// **'下载失败: {error}'**
  String wsBrowserDlFailed(String error);

  /// No description provided for @wsBrowserDlStarted.
  ///
  /// In zh, this message translates to:
  /// **'已发起下载: {name}'**
  String wsBrowserDlStarted(String name);

  /// No description provided for @wsBrowserNoPdfLink.
  ///
  /// In zh, this message translates to:
  /// **'无法生成 PDF 预览链接（未选中有效工作区）'**
  String get wsBrowserNoPdfLink;

  /// No description provided for @wsBrowserPdfOpenedWeb.
  ///
  /// In zh, this message translates to:
  /// **'已在新标签页打开 PDF 预览: {name}（若被拦截请允许弹窗或点右侧下载）'**
  String wsBrowserPdfOpenedWeb(String name);

  /// No description provided for @wsBrowserPdfOpening.
  ///
  /// In zh, this message translates to:
  /// **'正在打开 PDF 预览: {name}...'**
  String wsBrowserPdfOpening(String name);

  /// No description provided for @wsBrowserPdfOpenedExt.
  ///
  /// In zh, this message translates to:
  /// **'已调用外部应用打开 PDF: {name}'**
  String wsBrowserPdfOpenedExt(String name);

  /// No description provided for @wsBrowserNoImageLink.
  ///
  /// In zh, this message translates to:
  /// **'无法生成图片预览链接'**
  String get wsBrowserNoImageLink;

  /// No description provided for @wsBrowserOpenGallery.
  ///
  /// In zh, this message translates to:
  /// **'用系统相册打开'**
  String get wsBrowserOpenGallery;

  /// No description provided for @wsBrowserImageFailed.
  ///
  /// In zh, this message translates to:
  /// **'图片加载失败'**
  String get wsBrowserImageFailed;

  /// No description provided for @wsBrowserDirectDownload.
  ///
  /// In zh, this message translates to:
  /// **'直接下载文件'**
  String get wsBrowserDirectDownload;

  /// No description provided for @hubNewProject.
  ///
  /// In zh, this message translates to:
  /// **'开始新项目'**
  String get hubNewProject;

  /// No description provided for @hubNewLearning.
  ///
  /// In zh, this message translates to:
  /// **'开始新学习'**
  String get hubNewLearning;

  /// No description provided for @hubNewExplore.
  ///
  /// In zh, this message translates to:
  /// **'开始新探索'**
  String get hubNewExplore;

  /// No description provided for @hubNewIdeation.
  ///
  /// In zh, this message translates to:
  /// **'开始新构思'**
  String get hubNewIdeation;

  /// No description provided for @hubNewExperiment.
  ///
  /// In zh, this message translates to:
  /// **'开始新实验'**
  String get hubNewExperiment;

  /// No description provided for @hubNewBuild.
  ///
  /// In zh, this message translates to:
  /// **'开始新构建'**
  String get hubNewBuild;

  /// No description provided for @hubNewTuning.
  ///
  /// In zh, this message translates to:
  /// **'开始新调优'**
  String get hubNewTuning;

  /// No description provided for @hubNewChat.
  ///
  /// In zh, this message translates to:
  /// **'开始新对话'**
  String get hubNewChat;

  /// No description provided for @hubRunSkillDesc.
  ///
  /// In zh, this message translates to:
  /// **'运行 {name} 技能'**
  String hubRunSkillDesc(String name);

  /// No description provided for @hubAddedNoteToast.
  ///
  /// In zh, this message translates to:
  /// **'已加入待发标注'**
  String get hubAddedNoteToast;

  /// No description provided for @hubAddedQuoteToast.
  ///
  /// In zh, this message translates to:
  /// **'已引用到输入框上方'**
  String get hubAddedQuoteToast;

  /// No description provided for @hubOlderSearchNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'更早历史中未找到包含「{query}」的消息'**
  String hubOlderSearchNoMatch(String query);

  /// No description provided for @hubOlderSearchFailed.
  ///
  /// In zh, this message translates to:
  /// **'检索更早历史失败: {error}'**
  String hubOlderSearchFailed(String error);

  /// No description provided for @hubSessionFallback.
  ///
  /// In zh, this message translates to:
  /// **'会话 {id}'**
  String hubSessionFallback(String id);

  /// No description provided for @hubDropFolderUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'暂不支持直接拖入文件夹，请先压缩后传送'**
  String get hubDropFolderUnsupported;

  /// No description provided for @hubUploadBlocked.
  ///
  /// In zh, this message translates to:
  /// **'文件较大或当前节点只读，无法上传：{name}'**
  String hubUploadBlocked(String name);

  /// No description provided for @hubStreamingToScratch.
  ///
  /// In zh, this message translates to:
  /// **'正在流式传送 {name} 至工作区 scratch...'**
  String hubStreamingToScratch(String name);

  /// No description provided for @hubDeliveredToScratch.
  ///
  /// In zh, this message translates to:
  /// **'已送达 {node}/scratch/{name}'**
  String hubDeliveredToScratch(String node, String name);

  /// No description provided for @hubTransferFailed.
  ///
  /// In zh, this message translates to:
  /// **'传送失败: {error}'**
  String hubTransferFailed(String error);

  /// No description provided for @hubAttachReady.
  ///
  /// In zh, this message translates to:
  /// **'📎 附件已就绪: {name}'**
  String hubAttachReady(String name);

  /// No description provided for @hubAttachAddedCount.
  ///
  /// In zh, this message translates to:
  /// **'📎 已添加 {count} 个附件'**
  String hubAttachAddedCount(int count);

  /// No description provided for @hubAttachPartialFail.
  ///
  /// In zh, this message translates to:
  /// **'📎 已添加 {ok} 个附件，{fail} 个上传失败'**
  String hubAttachPartialFail(int ok, int fail);

  /// No description provided for @hubAttachFailed.
  ///
  /// In zh, this message translates to:
  /// **'附件上传失败'**
  String get hubAttachFailed;

  /// No description provided for @hubSharedTextFilled.
  ///
  /// In zh, this message translates to:
  /// **'已填入来自其他应用的分享内容'**
  String get hubSharedTextFilled;

  /// No description provided for @hubSharedFileReadOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前节点为只读权限，无法上传分享的文件'**
  String get hubSharedFileReadOnly;

  /// No description provided for @hubPhotoReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'未能读取拍摄的照片'**
  String get hubPhotoReadFailed;

  /// No description provided for @hubQueuedToast.
  ///
  /// In zh, this message translates to:
  /// **'已加入待发队列'**
  String get hubQueuedToast;

  /// No description provided for @hubStopSentToast.
  ///
  /// In zh, this message translates to:
  /// **'已向 Agent 发送停止指令'**
  String get hubStopSentToast;

  /// No description provided for @hubAutomationTask.
  ///
  /// In zh, this message translates to:
  /// **'自动化任务'**
  String get hubAutomationTask;

  /// No description provided for @hubArchivedToast.
  ///
  /// In zh, this message translates to:
  /// **'已归档会话'**
  String get hubArchivedToast;

  /// No description provided for @hubUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get hubUndo;

  /// No description provided for @hubUndoneArchiveToast.
  ///
  /// In zh, this message translates to:
  /// **'已撤销归档'**
  String get hubUndoneArchiveToast;

  /// No description provided for @hubArchivedNamedToast.
  ///
  /// In zh, this message translates to:
  /// **'已归档「{title}」'**
  String hubArchivedNamedToast(String title);

  /// No description provided for @hubRestoredNamedToast.
  ///
  /// In zh, this message translates to:
  /// **'已恢复「{title}」'**
  String hubRestoredNamedToast(String title);

  /// No description provided for @hubDeletedPermToast.
  ///
  /// In zh, this message translates to:
  /// **'已永久删除会话'**
  String get hubDeletedPermToast;

  /// No description provided for @hubNoNodeSelected.
  ///
  /// In zh, this message translates to:
  /// **'尚未选择控制节点'**
  String get hubNoNodeSelected;

  /// No description provided for @hubSelectTargetNode.
  ///
  /// In zh, this message translates to:
  /// **'请先选择目标节点'**
  String get hubSelectTargetNode;

  /// No description provided for @hubWidgetPinLimit.
  ///
  /// In zh, this message translates to:
  /// **'桌面最多关注 {max} 个会话，可在设置中调整'**
  String hubWidgetPinLimit(int max);

  /// No description provided for @hubWidgetPinnedToast.
  ///
  /// In zh, this message translates to:
  /// **'已固定到桌面小组件'**
  String get hubWidgetPinnedToast;

  /// No description provided for @hubWidgetUnpinnedToast.
  ///
  /// In zh, this message translates to:
  /// **'已取消桌面关注'**
  String get hubWidgetUnpinnedToast;

  /// No description provided for @hubPinnedSessionsTitle.
  ///
  /// In zh, this message translates to:
  /// **'已关注会话'**
  String get hubPinnedSessionsTitle;

  /// No description provided for @hubDefaultScratchDir.
  ///
  /// In zh, this message translates to:
  /// **'默认目录 (scratch)'**
  String get hubDefaultScratchDir;

  /// No description provided for @hubModeFast.
  ///
  /// In zh, this message translates to:
  /// **'快速模式'**
  String get hubModeFast;

  /// No description provided for @hubModeAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动模式'**
  String get hubModeAuto;

  /// No description provided for @hubSelectWorkspaceTip.
  ///
  /// In zh, this message translates to:
  /// **'选择目标项目/工作区'**
  String get hubSelectWorkspaceTip;

  /// No description provided for @hubOpenNewWorkspaceMenu.
  ///
  /// In zh, this message translates to:
  /// **'打开 / 新建项目工作区...'**
  String get hubOpenNewWorkspaceMenu;

  /// No description provided for @hubSelectExecModeTip.
  ///
  /// In zh, this message translates to:
  /// **'选择执行模式'**
  String get hubSelectExecModeTip;

  /// No description provided for @hubModeAutoMenu.
  ///
  /// In zh, this message translates to:
  /// **'自动模式 (Auto)'**
  String get hubModeAutoMenu;

  /// No description provided for @hubModePlanMenu.
  ///
  /// In zh, this message translates to:
  /// **'规划模式 (Plan)'**
  String get hubModePlanMenu;

  /// No description provided for @hubModeFastMenu.
  ///
  /// In zh, this message translates to:
  /// **'快速模式 (Fast)'**
  String get hubModeFastMenu;

  /// No description provided for @hubTurnChangesSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'本轮变更'**
  String get hubTurnChangesSubtitle;

  /// No description provided for @hubHistorySessionTag.
  ///
  /// In zh, this message translates to:
  /// **'历史会话'**
  String get hubHistorySessionTag;

  /// No description provided for @hubModelRestoredDefault.
  ///
  /// In zh, this message translates to:
  /// **'已恢复默认模型'**
  String get hubModelRestoredDefault;

  /// No description provided for @hubModelRestoredCurrent.
  ///
  /// In zh, this message translates to:
  /// **'已恢复沿用当前会话模型'**
  String get hubModelRestoredCurrent;

  /// No description provided for @hubModelSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选择模型 {label}'**
  String hubModelSelected(String label);

  /// No description provided for @hubReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'读取失败: {msg}'**
  String hubReadFailed(String msg);

  /// No description provided for @hubReadException.
  ///
  /// In zh, this message translates to:
  /// **'读取异常: {err}'**
  String hubReadException(String err);

  /// No description provided for @hubDocPreviewFailed.
  ///
  /// In zh, this message translates to:
  /// **'文档预览失败: {msg}'**
  String hubDocPreviewFailed(String msg);

  /// No description provided for @hubDocPreviewException.
  ///
  /// In zh, this message translates to:
  /// **'文档预览异常: {err}'**
  String hubDocPreviewException(String err);

  /// No description provided for @hubTerminalReadOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前节点为只读权限，无法打开远程终端'**
  String get hubTerminalReadOnly;

  /// No description provided for @hubOpenExternal.
  ///
  /// In zh, this message translates to:
  /// **'外部打开'**
  String get hubOpenExternal;

  /// No description provided for @hubDownloadImage.
  ///
  /// In zh, this message translates to:
  /// **'下载图片'**
  String get hubDownloadImage;

  /// No description provided for @hubImagePreviewFailed.
  ///
  /// In zh, this message translates to:
  /// **'图片预览加载失败'**
  String get hubImagePreviewFailed;

  /// No description provided for @hubSwitchToDownload.
  ///
  /// In zh, this message translates to:
  /// **'转为下载'**
  String get hubSwitchToDownload;

  /// No description provided for @hubNoBrowseRoots.
  ///
  /// In zh, this message translates to:
  /// **'当前节点没有配置可浏览的文件根目录'**
  String get hubNoBrowseRoots;

  /// No description provided for @hubSelectSessionFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先选择一个会话'**
  String get hubSelectSessionFirst;

  /// No description provided for @hubCacheSyncingBanner.
  ///
  /// In zh, this message translates to:
  /// **'正在同步最新对话（当前显示本地缓存{time}）'**
  String hubCacheSyncingBanner(String time);

  /// No description provided for @hubCacheOfflineBanner.
  ///
  /// In zh, this message translates to:
  /// **'离线只读缓存（电脑断联时可浏览最近对话{time}）'**
  String hubCacheOfflineBanner(String time);

  /// No description provided for @hubReconnectBtn.
  ///
  /// In zh, this message translates to:
  /// **'重连'**
  String get hubReconnectBtn;

  /// No description provided for @hubUnknownSize.
  ///
  /// In zh, this message translates to:
  /// **'未知大小'**
  String get hubUnknownSize;

  /// No description provided for @hubDownloadedCacheToast.
  ///
  /// In zh, this message translates to:
  /// **'已下载到本地缓存 ({size})'**
  String hubDownloadedCacheToast(String size);

  /// No description provided for @hubForwardShare.
  ///
  /// In zh, this message translates to:
  /// **'转发 / 分享'**
  String get hubForwardShare;

  /// No description provided for @hubShareTitle.
  ///
  /// In zh, this message translates to:
  /// **'分享 {name}'**
  String hubShareTitle(String name);

  /// No description provided for @hubShareFailed.
  ///
  /// In zh, this message translates to:
  /// **'未能唤起系统分享面板'**
  String get hubShareFailed;

  /// No description provided for @hubOpenDirect.
  ///
  /// In zh, this message translates to:
  /// **'直接打开'**
  String get hubOpenDirect;

  /// No description provided for @hubNoAppForFile.
  ///
  /// In zh, this message translates to:
  /// **'未找到可打开此类型文件的应用，可尝试转发给其他应用'**
  String get hubNoAppForFile;

  /// No description provided for @hubDownloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'下载失败'**
  String get hubDownloadFailed;

  /// No description provided for @hubSystemDownloaderToast.
  ///
  /// In zh, this message translates to:
  /// **'已交由系统下载器后台下载，进度请见通知栏'**
  String get hubSystemDownloaderToast;

  /// No description provided for @hubSecureDownloadToast.
  ///
  /// In zh, this message translates to:
  /// **'已发起安全下载'**
  String get hubSecureDownloadToast;

  /// No description provided for @hubGatewaySavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已保存网关地址: {url}（下次重连生效）'**
  String hubGatewaySavedToast(String url);

  /// No description provided for @hubLogoutTitle.
  ///
  /// In zh, this message translates to:
  /// **'退出登录'**
  String get hubLogoutTitle;

  /// No description provided for @hubLogoutConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定要退出当前账号吗？'**
  String get hubLogoutConfirm;

  /// No description provided for @hubLogoutBtn.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get hubLogoutBtn;

  /// No description provided for @hubSwitchComputerTip.
  ///
  /// In zh, this message translates to:
  /// **'切换目标电脑'**
  String get hubSwitchComputerTip;

  /// No description provided for @hubStatusOffline.
  ///
  /// In zh, this message translates to:
  /// **'离线'**
  String get hubStatusOffline;

  /// No description provided for @hubStatusOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线'**
  String get hubStatusOnline;

  /// No description provided for @hubStatusNotStarted.
  ///
  /// In zh, this message translates to:
  /// **'未启动'**
  String get hubStatusNotStarted;

  /// No description provided for @hubRefreshQuotaFailed.
  ///
  /// In zh, this message translates to:
  /// **'刷新配额失败: {err}'**
  String hubRefreshQuotaFailed(String err);

  /// No description provided for @hubSecondaryPaneBadge.
  ///
  /// In zh, this message translates to:
  /// **'右'**
  String get hubSecondaryPaneBadge;

  /// No description provided for @hubSecondaryPaneLeftBadge.
  ///
  /// In zh, this message translates to:
  /// **'左'**
  String get hubSecondaryPaneLeftBadge;

  /// No description provided for @hubRestartIdeTitle.
  ///
  /// In zh, this message translates to:
  /// **'重启 Antigravity 桌面端？'**
  String get hubRestartIdeTitle;

  /// No description provided for @hubRestartIdeBody.
  ///
  /// In zh, this message translates to:
  /// **'将通过网关重启【{node}】的 Antigravity.exe 进程并等待重新连接（当前会话历史不会丢失）。'**
  String hubRestartIdeBody(String node);

  /// No description provided for @hubRestartNowBtn.
  ///
  /// In zh, this message translates to:
  /// **'立即重启'**
  String get hubRestartNowBtn;

  /// No description provided for @hubRestartingIdeToast.
  ///
  /// In zh, this message translates to:
  /// **'正在重启 {node} 的 Antigravity 桌面端...'**
  String hubRestartingIdeToast(String node);

  /// No description provided for @hubOfficialSwitchTitle.
  ///
  /// In zh, this message translates to:
  /// **'{node} · 官方账号切换'**
  String hubOfficialSwitchTitle(String node);

  /// No description provided for @hubOfficialSwitchLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在后台驱动 agy 登出并拉取官方 Google 登录链接...'**
  String get hubOfficialSwitchLoading;

  /// No description provided for @hubOfficialSwitchCompletingRestart.
  ///
  /// In zh, this message translates to:
  /// **'正在完成官方登录并自动重启桌面端 IDE...'**
  String get hubOfficialSwitchCompletingRestart;

  /// No description provided for @hubOfficialSwitchCompletingRefresh.
  ///
  /// In zh, this message translates to:
  /// **'正在完成官方登录并刷新配额...'**
  String get hubOfficialSwitchCompletingRefresh;

  /// No description provided for @hubOfficialSwitchDone.
  ///
  /// In zh, this message translates to:
  /// **'官方账号切换完成，正在刷新配额'**
  String get hubOfficialSwitchDone;

  /// No description provided for @hubWinUnpinTip.
  ///
  /// In zh, this message translates to:
  /// **'取消窗口置顶'**
  String get hubWinUnpinTip;

  /// No description provided for @hubWinPinTip.
  ///
  /// In zh, this message translates to:
  /// **'窗口置顶'**
  String get hubWinPinTip;

  /// No description provided for @hubWinCapsuleTip.
  ///
  /// In zh, this message translates to:
  /// **'收起为传送门小胶囊 (Ctrl+Shift+M)'**
  String get hubWinCapsuleTip;

  /// No description provided for @hubWinMinimizeTip.
  ///
  /// In zh, this message translates to:
  /// **'最小化'**
  String get hubWinMinimizeTip;

  /// No description provided for @hubWinRestoreTip.
  ///
  /// In zh, this message translates to:
  /// **'还原窗口'**
  String get hubWinRestoreTip;

  /// No description provided for @hubWinMaximizeTip.
  ///
  /// In zh, this message translates to:
  /// **'最大化'**
  String get hubWinMaximizeTip;

  /// No description provided for @hubWinCloseTip.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口'**
  String get hubWinCloseTip;

  /// No description provided for @hubConnecting.
  ///
  /// In zh, this message translates to:
  /// **'连接中...'**
  String get hubConnecting;

  /// No description provided for @hubDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'未连接'**
  String get hubDisconnected;

  /// No description provided for @hubSearchInChatTip.
  ///
  /// In zh, this message translates to:
  /// **'搜索对话内容'**
  String get hubSearchInChatTip;

  /// No description provided for @hubCloseSplitTip.
  ///
  /// In zh, this message translates to:
  /// **'关闭分屏'**
  String get hubCloseSplitTip;

  /// No description provided for @hubSwapSplitTip.
  ///
  /// In zh, this message translates to:
  /// **'互换左右窗格位置'**
  String get hubSwapSplitTip;

  /// No description provided for @hubOpenSplitTip.
  ///
  /// In zh, this message translates to:
  /// **'开启双栏分屏（跨节点 / 跨会话独立并行）'**
  String get hubOpenSplitTip;

  /// No description provided for @hubExpandWorkspaceTip.
  ///
  /// In zh, this message translates to:
  /// **'展开右侧工作区（文件与预览 / 评审 / 远程终端）'**
  String get hubExpandWorkspaceTip;

  /// No description provided for @hubTerminalTabTip.
  ///
  /// In zh, this message translates to:
  /// **'远程终端 (PTY)'**
  String get hubTerminalTabTip;

  /// No description provided for @hubCollapseRightKeepTermTip.
  ///
  /// In zh, this message translates to:
  /// **'收起右侧栏（终端后台保持运行）'**
  String get hubCollapseRightKeepTermTip;

  /// No description provided for @hubSessionFallbackTitle.
  ///
  /// In zh, this message translates to:
  /// **'会话'**
  String get hubSessionFallbackTitle;

  /// No description provided for @hubBackTwiceExit.
  ///
  /// In zh, this message translates to:
  /// **'再按一次返回键退出应用'**
  String get hubBackTwiceExit;

  /// No description provided for @hubStreamConnecting.
  ///
  /// In zh, this message translates to:
  /// **'事件流连接中...'**
  String get hubStreamConnecting;

  /// No description provided for @hubQuickSwitchNodeTip.
  ///
  /// In zh, this message translates to:
  /// **'快速切换控制节点'**
  String get hubQuickSwitchNodeTip;

  /// No description provided for @hubCollapseTermTip.
  ///
  /// In zh, this message translates to:
  /// **'收起终端（后台保持运行）'**
  String get hubCollapseTermTip;

  /// No description provided for @hubExpandRunningTermTip.
  ///
  /// In zh, this message translates to:
  /// **'展开后台终端（运行中）'**
  String get hubExpandRunningTermTip;

  /// No description provided for @hubExpandClosedTermTip.
  ///
  /// In zh, this message translates to:
  /// **'展开后台终端（已断开）'**
  String get hubExpandClosedTermTip;

  /// No description provided for @hubSearchInChatHint.
  ///
  /// In zh, this message translates to:
  /// **'在当前会话内搜索...'**
  String get hubSearchInChatHint;

  /// No description provided for @hubSearchingOlder.
  ///
  /// In zh, this message translates to:
  /// **'检索中...'**
  String get hubSearchingOlder;

  /// No description provided for @hubSearchOlder.
  ///
  /// In zh, this message translates to:
  /// **'搜更早历史'**
  String get hubSearchOlder;

  /// No description provided for @hubSearchPrevTip.
  ///
  /// In zh, this message translates to:
  /// **'上一条匹配（更早）'**
  String get hubSearchPrevTip;

  /// No description provided for @hubSearchNextTip.
  ///
  /// In zh, this message translates to:
  /// **'下一条匹配（更新）'**
  String get hubSearchNextTip;

  /// No description provided for @hubSearchCloseTip.
  ///
  /// In zh, this message translates to:
  /// **'关闭搜索'**
  String get hubSearchCloseTip;

  /// No description provided for @hubRestoringSession.
  ///
  /// In zh, this message translates to:
  /// **'正在连接节点并恢复最近对话...'**
  String get hubRestoringSession;

  /// No description provided for @hubChatSearchEmpty.
  ///
  /// In zh, this message translates to:
  /// **'未找到包含「{query}」的消息'**
  String hubChatSearchEmpty(String query);

  /// No description provided for @hubNoConfiguredNodes.
  ///
  /// In zh, this message translates to:
  /// **'尚未配置可用控制节点'**
  String get hubNoConfiguredNodes;

  /// No description provided for @hubEmptyPromptHint.
  ///
  /// In zh, this message translates to:
  /// **'输入指令，开始远程协作'**
  String get hubEmptyPromptHint;

  /// No description provided for @hubLoadingText.
  ///
  /// In zh, this message translates to:
  /// **'加载中...'**
  String get hubLoadingText;

  /// No description provided for @hubLoadMoreMessages.
  ///
  /// In zh, this message translates to:
  /// **'加载更早消息'**
  String get hubLoadMoreMessages;

  /// No description provided for @hubRewoundChatOnly.
  ///
  /// In zh, this message translates to:
  /// **'已回退对话（保留当前代码）'**
  String get hubRewoundChatOnly;

  /// No description provided for @hubRewoundWithCode.
  ///
  /// In zh, this message translates to:
  /// **'已回退对话并撤回代码修改'**
  String get hubRewoundWithCode;

  /// No description provided for @hubRetryNoUserMsg.
  ///
  /// In zh, this message translates to:
  /// **'未找到可重做的上一条用户提问'**
  String get hubRetryNoUserMsg;

  /// No description provided for @hubCreatingAndSending.
  ///
  /// In zh, this message translates to:
  /// **'正在创建新对话并发送指令...'**
  String get hubCreatingAndSending;

  /// No description provided for @hubScrollNewMsgTip.
  ///
  /// In zh, this message translates to:
  /// **'有新消息，点击回到底部'**
  String get hubScrollNewMsgTip;

  /// No description provided for @hubScrollBottomTip.
  ///
  /// In zh, this message translates to:
  /// **'回到底部'**
  String get hubScrollBottomTip;

  /// No description provided for @hubCompactSentToast.
  ///
  /// In zh, this message translates to:
  /// **'已发送 /compact 压缩指令'**
  String get hubCompactSentToast;

  /// No description provided for @hubResizeRightTip.
  ///
  /// In zh, this message translates to:
  /// **'拖动调节右侧面板宽度，双击复位默认宽度'**
  String get hubResizeRightTip;

  /// No description provided for @hubRightResetToast.
  ///
  /// In zh, this message translates to:
  /// **'右侧面板已复位默认宽度'**
  String get hubRightResetToast;

  /// No description provided for @hubBtwStoppedMsg.
  ///
  /// In zh, this message translates to:
  /// **'已停止本次旁路提问'**
  String get hubBtwStoppedMsg;

  /// No description provided for @hubSelectNodeFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先选择节点'**
  String get hubSelectNodeFirst;

  /// No description provided for @hubBtwEmptyResponse.
  ///
  /// In zh, this message translates to:
  /// **'旁路提问未返回有效结果'**
  String get hubBtwEmptyResponse;

  /// No description provided for @hubBtwFailed.
  ///
  /// In zh, this message translates to:
  /// **'旁路提问失败: {error}'**
  String hubBtwFailed(String error);

  /// No description provided for @hubTermReleaseTip.
  ///
  /// In zh, this message translates to:
  /// **'结束终端会话并释放'**
  String get hubTermReleaseTip;

  /// No description provided for @hubOpenWorkspaceReadOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前节点为只读权限，无法打开或新建项目工作区'**
  String get hubOpenWorkspaceReadOnly;

  /// No description provided for @hubProjectCreatedToast.
  ///
  /// In zh, this message translates to:
  /// **'已创建并打开项目：{name}'**
  String hubProjectCreatedToast(String name);

  /// No description provided for @hubProjectOpenedToast.
  ///
  /// In zh, this message translates to:
  /// **'已打开项目工作区：{name}'**
  String hubProjectOpenedToast(String name);

  /// No description provided for @hubReadingFile.
  ///
  /// In zh, this message translates to:
  /// **'正在读取文件内容...'**
  String get hubReadingFile;

  /// No description provided for @hubTransferSentToast.
  ///
  /// In zh, this message translates to:
  /// **'已发送 {file} → {node} ({path})'**
  String hubTransferSentToast(String file, String node, String path);

  /// No description provided for @hubResizeTermTip.
  ///
  /// In zh, this message translates to:
  /// **'上下拖动调节终端高度，双击切换半屏/全屏'**
  String get hubResizeTermTip;

  /// No description provided for @hubRegenerateTitle.
  ///
  /// In zh, this message translates to:
  /// **'重做此轮回复'**
  String get hubRegenerateTitle;

  /// No description provided for @hubRegenerateBody.
  ///
  /// In zh, this message translates to:
  /// **'将回退至用户提问（第 #{step} 步）并重新发送指令生成回复。'**
  String hubRegenerateBody(int step);

  /// No description provided for @hubRegenerateRevertCode.
  ///
  /// In zh, this message translates to:
  /// **'同时撤回本轮代码修改'**
  String get hubRegenerateRevertCode;

  /// No description provided for @hubRegenerateConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认重做'**
  String get hubRegenerateConfirm;

  /// No description provided for @hubPowerTargetFallback.
  ///
  /// In zh, this message translates to:
  /// **'当前节点'**
  String get hubPowerTargetFallback;

  /// No description provided for @hubPowerRunning.
  ///
  /// In zh, this message translates to:
  /// **'{target} 正在执行{action}...'**
  String hubPowerRunning(String target, String action);

  /// No description provided for @hubPowerCountdown.
  ///
  /// In zh, this message translates to:
  /// **'{target} 已空闲，将在 {sec}s 后自动{action}'**
  String hubPowerCountdown(String target, int sec, String action);

  /// No description provided for @hubPowerDebounce.
  ///
  /// In zh, this message translates to:
  /// **'{target} 任务已清空，防抖确认中 ({sec}s 后进入{action}倒计时)'**
  String hubPowerDebounce(String target, int sec, String action);

  /// No description provided for @hubPowerAfterTurn.
  ///
  /// In zh, this message translates to:
  /// **'已预约：{target} 在下轮任务全部完成后自动{action}'**
  String hubPowerAfterTurn(String target, String action);

  /// No description provided for @hubPowerPartRunning.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个运行中'**
  String hubPowerPartRunning(int count);

  /// No description provided for @hubPowerPartApprovals.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个待审批'**
  String hubPowerPartApprovals(int count);

  /// No description provided for @hubPowerPartQueued.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条排队'**
  String hubPowerPartQueued(int count);

  /// No description provided for @hubPowerScheduled.
  ///
  /// In zh, this message translates to:
  /// **'已预约：{target} 全部任务完成后自动{action}{detail}'**
  String hubPowerScheduled(String target, String action, String detail);

  /// No description provided for @hubPowerActionReboot.
  ///
  /// In zh, this message translates to:
  /// **'重启'**
  String get hubPowerActionReboot;

  /// No description provided for @hubPowerActionSleep.
  ///
  /// In zh, this message translates to:
  /// **'睡眠'**
  String get hubPowerActionSleep;

  /// No description provided for @hubPowerActionShutdown.
  ///
  /// In zh, this message translates to:
  /// **'关机'**
  String get hubPowerActionShutdown;

  /// No description provided for @dlDownloadedBytes.
  ///
  /// In zh, this message translates to:
  /// **'已下载 {bytes}...'**
  String dlDownloadedBytes(String bytes);

  /// No description provided for @dlConnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在建立安全下载连接...'**
  String get dlConnecting;

  /// No description provided for @dlFetchingPreview.
  ///
  /// In zh, this message translates to:
  /// **'正在获取文件预览...'**
  String get dlFetchingPreview;

  /// No description provided for @dlDownloadingFile.
  ///
  /// In zh, this message translates to:
  /// **'正在下载文件...'**
  String get dlDownloadingFile;

  /// No description provided for @splitResizeTip.
  ///
  /// In zh, this message translates to:
  /// **'拖动调节分屏比例，双击恢复 50:50 等分'**
  String get splitResizeTip;

  /// No description provided for @splitResetToast.
  ///
  /// In zh, this message translates to:
  /// **'分屏比例已复位 50:50'**
  String get splitResetToast;

  /// No description provided for @pairingConfigWriteErr.
  ///
  /// In zh, this message translates to:
  /// **'写入本机 %APPDATA%\\TetraSync\\agent_config.json 失败'**
  String get pairingConfigWriteErr;

  /// No description provided for @pairingSelfDoneToast.
  ///
  /// In zh, this message translates to:
  /// **'本机节点 {name} 已完成一键配对并拉起'**
  String pairingSelfDoneToast(String name);

  /// No description provided for @pairingSelfFailedToast.
  ///
  /// In zh, this message translates to:
  /// **'本机配对失败: {error}'**
  String pairingSelfFailedToast(String error);

  /// No description provided for @pairingCodeGenFailed.
  ///
  /// In zh, this message translates to:
  /// **'生成配对码失败: {error}'**
  String pairingCodeGenFailed(String error);

  /// No description provided for @pairingHostTitle.
  ///
  /// In zh, this message translates to:
  /// **'本机节点一体化托管'**
  String get pairingHostTitle;

  /// No description provided for @pairingStatusOnline.
  ///
  /// In zh, this message translates to:
  /// **'本机在线 {ver}'**
  String pairingStatusOnline(String ver);

  /// No description provided for @pairingStatusStopped.
  ///
  /// In zh, this message translates to:
  /// **'已配对(未运行)'**
  String get pairingStatusStopped;

  /// No description provided for @pairingStatusUnpaired.
  ///
  /// In zh, this message translates to:
  /// **'未配对'**
  String get pairingStatusUnpaired;

  /// No description provided for @pairingRefreshTip.
  ///
  /// In zh, this message translates to:
  /// **'刷新本机探测'**
  String get pairingRefreshTip;

  /// No description provided for @pairingNodeIdLabel.
  ///
  /// In zh, this message translates to:
  /// **'节点 ID'**
  String get pairingNodeIdLabel;

  /// No description provided for @pairingDisplayNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'显示名称'**
  String get pairingDisplayNameLabel;

  /// No description provided for @pairingIpLabel.
  ///
  /// In zh, this message translates to:
  /// **'Tailscale / 内网 IP'**
  String get pairingIpLabel;

  /// No description provided for @pairingPortLabel.
  ///
  /// In zh, this message translates to:
  /// **'端口'**
  String get pairingPortLabel;

  /// No description provided for @pairingSelfBtnBusy.
  ///
  /// In zh, this message translates to:
  /// **'配对并启动中...'**
  String get pairingSelfBtnBusy;

  /// No description provided for @pairingSelfBtn.
  ///
  /// In zh, this message translates to:
  /// **'一键配对并启动本机节点'**
  String get pairingSelfBtn;

  /// No description provided for @pairingTrayStartedToast.
  ///
  /// In zh, this message translates to:
  /// **'已拉起托盘守护'**
  String get pairingTrayStartedToast;

  /// No description provided for @pairingTrayNotFoundToast.
  ///
  /// In zh, this message translates to:
  /// **'未找到守护程序'**
  String get pairingTrayNotFoundToast;

  /// No description provided for @pairingLaunchTrayBtn.
  ///
  /// In zh, this message translates to:
  /// **'拉起托盘'**
  String get pairingLaunchTrayBtn;

  /// No description provided for @pairingAutoStartTitle.
  ///
  /// In zh, this message translates to:
  /// **'开机自动启动托盘守护'**
  String get pairingAutoStartTitle;

  /// No description provided for @pairingAutoStartErr.
  ///
  /// In zh, this message translates to:
  /// **'修改自启注册表失败'**
  String get pairingAutoStartErr;

  /// No description provided for @pairingGenCodeTitle.
  ///
  /// In zh, this message translates to:
  /// **'生成配对码'**
  String get pairingGenCodeTitle;

  /// No description provided for @pairingGenerating.
  ///
  /// In zh, this message translates to:
  /// **'生成中...'**
  String get pairingGenerating;

  /// No description provided for @pairingGenerateBtn.
  ///
  /// In zh, this message translates to:
  /// **'生成'**
  String get pairingGenerateBtn;

  /// No description provided for @pairingRegenerateBtn.
  ///
  /// In zh, this message translates to:
  /// **'重新生成'**
  String get pairingRegenerateBtn;

  /// No description provided for @pairingCodeValid5Min.
  ///
  /// In zh, this message translates to:
  /// **'5 分钟有效'**
  String get pairingCodeValid5Min;

  /// No description provided for @pairingCopiedCmdToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制配对命令'**
  String get pairingCopiedCmdToast;

  /// No description provided for @pairingCopyCmdBtn.
  ///
  /// In zh, this message translates to:
  /// **'复制命令'**
  String get pairingCopyCmdBtn;

  /// No description provided for @pluginSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get pluginSavedToast;

  /// No description provided for @pluginSaveFailedToast.
  ///
  /// In zh, this message translates to:
  /// **'保存失败'**
  String get pluginSaveFailedToast;

  /// No description provided for @pluginSaveErrToast.
  ///
  /// In zh, this message translates to:
  /// **'保存失败: {error}'**
  String pluginSaveErrToast(String error);

  /// No description provided for @pluginNoQuotaTool.
  ///
  /// In zh, this message translates to:
  /// **'未检测到本地 agy-quota 工具或配置'**
  String get pluginNoQuotaTool;

  /// No description provided for @pluginConfigPathLabel.
  ///
  /// In zh, this message translates to:
  /// **'配置文件：{path}'**
  String pluginConfigPathLabel(String path);

  /// No description provided for @pluginSaveThresholdBtn.
  ///
  /// In zh, this message translates to:
  /// **'保存阈值'**
  String get pluginSaveThresholdBtn;

  /// No description provided for @pluginAlertThresholdLabel.
  ///
  /// In zh, this message translates to:
  /// **'预警阈值({unit})'**
  String pluginAlertThresholdLabel(String unit);

  /// No description provided for @pluginPasteKeyHint.
  ///
  /// In zh, this message translates to:
  /// **'粘贴新的 {label} API Key...'**
  String pluginPasteKeyHint(String label);

  /// No description provided for @pluginAddKeyBtn.
  ///
  /// In zh, this message translates to:
  /// **'添加 Key'**
  String get pluginAddKeyBtn;

  /// No description provided for @pluginNoWebclassConfig.
  ///
  /// In zh, this message translates to:
  /// **'未检测到 WebClass 配置文件'**
  String get pluginNoWebclassConfig;

  /// No description provided for @pluginWcAccountSection.
  ///
  /// In zh, this message translates to:
  /// **'账号与入口'**
  String get pluginWcAccountSection;

  /// No description provided for @pluginWcUserLabel.
  ///
  /// In zh, this message translates to:
  /// **'WebClass 账号'**
  String get pluginWcUserLabel;

  /// No description provided for @pluginWcPassLabel.
  ///
  /// In zh, this message translates to:
  /// **'WebClass 密码'**
  String get pluginWcPassLabel;

  /// No description provided for @pluginWcPassSetHint.
  ///
  /// In zh, this message translates to:
  /// **'已配置，输入新密码可覆盖'**
  String get pluginWcPassSetHint;

  /// No description provided for @pluginWcPassUnsetHint.
  ///
  /// In zh, this message translates to:
  /// **'尚未设置密码'**
  String get pluginWcPassUnsetHint;

  /// No description provided for @pluginWcUrlLabel.
  ///
  /// In zh, this message translates to:
  /// **'WebClass 入口 URL'**
  String get pluginWcUrlLabel;

  /// No description provided for @pluginWcScheduleSection.
  ///
  /// In zh, this message translates to:
  /// **'定时巡检与云端归档'**
  String get pluginWcScheduleSection;

  /// No description provided for @pluginWcDailyTimeLabel.
  ///
  /// In zh, this message translates to:
  /// **'每日巡检时间'**
  String get pluginWcDailyTimeLabel;

  /// No description provided for @pluginWcTzLabel.
  ///
  /// In zh, this message translates to:
  /// **'时区'**
  String get pluginWcTzLabel;

  /// No description provided for @pluginWcEnableSchedule.
  ///
  /// In zh, this message translates to:
  /// **'启用定时巡检'**
  String get pluginWcEnableSchedule;

  /// No description provided for @pluginWcRcloneRemote.
  ///
  /// In zh, this message translates to:
  /// **'rclone 远端'**
  String get pluginWcRcloneRemote;

  /// No description provided for @pluginWcRootId.
  ///
  /// In zh, this message translates to:
  /// **'归档根目录 ID'**
  String get pluginWcRootId;

  /// No description provided for @pluginWcStateId.
  ///
  /// In zh, this message translates to:
  /// **'共享状态文件 ID'**
  String get pluginWcStateId;

  /// No description provided for @pluginWcReportId.
  ///
  /// In zh, this message translates to:
  /// **'共享总表 ID'**
  String get pluginWcReportId;

  /// No description provided for @pluginWcSaveBtn.
  ///
  /// In zh, this message translates to:
  /// **'保存 WebClass 配置'**
  String get pluginWcSaveBtn;

  /// No description provided for @pluginNoMailConfig.
  ///
  /// In zh, this message translates to:
  /// **'未检测到多邮箱配置文件'**
  String get pluginNoMailConfig;

  /// No description provided for @pluginMailAccountSection.
  ///
  /// In zh, this message translates to:
  /// **'邮箱账号配置'**
  String get pluginMailAccountSection;

  /// No description provided for @pluginMailTokenReady.
  ///
  /// In zh, this message translates to:
  /// **'Token 就绪'**
  String get pluginMailTokenReady;

  /// No description provided for @pluginMailTokenMissing.
  ///
  /// In zh, this message translates to:
  /// **'缺少 Token'**
  String get pluginMailTokenMissing;

  /// No description provided for @pluginMailAddressHint.
  ///
  /// In zh, this message translates to:
  /// **'邮箱地址'**
  String get pluginMailAddressHint;

  /// No description provided for @pluginMailPolicySection.
  ///
  /// In zh, this message translates to:
  /// **'整理策略与扫描窗口'**
  String get pluginMailPolicySection;

  /// No description provided for @pluginMailDryRun.
  ///
  /// In zh, this message translates to:
  /// **'只读试跑模式（不移动邮件）'**
  String get pluginMailDryRun;

  /// No description provided for @pluginMailAllowTrash.
  ///
  /// In zh, this message translates to:
  /// **'允许归档移入废纸篓'**
  String get pluginMailAllowTrash;

  /// No description provided for @pluginMailEnableDigest.
  ///
  /// In zh, this message translates to:
  /// **'启用日报推送'**
  String get pluginMailEnableDigest;

  /// No description provided for @pluginMailEnableBackup.
  ///
  /// In zh, this message translates to:
  /// **'启用自动备份'**
  String get pluginMailEnableBackup;

  /// No description provided for @pluginMailDailyTime.
  ///
  /// In zh, this message translates to:
  /// **'每日时间'**
  String get pluginMailDailyTime;

  /// No description provided for @pluginMailBackupRemote.
  ///
  /// In zh, this message translates to:
  /// **'备份远端'**
  String get pluginMailBackupRemote;

  /// No description provided for @pluginMailLookbackDays.
  ///
  /// In zh, this message translates to:
  /// **'首次回溯(天)'**
  String get pluginMailLookbackDays;

  /// No description provided for @pluginMailOverlapHours.
  ///
  /// In zh, this message translates to:
  /// **'增量重叠(h)'**
  String get pluginMailOverlapHours;

  /// No description provided for @pluginMailPriorityHours.
  ///
  /// In zh, this message translates to:
  /// **'重点日报(h)'**
  String get pluginMailPriorityHours;

  /// No description provided for @pluginMailSaveBtn.
  ///
  /// In zh, this message translates to:
  /// **'保存多邮箱配置'**
  String get pluginMailSaveBtn;

  /// No description provided for @pluginLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载插件配置失败：{error}'**
  String pluginLoadFailed(String error);

  /// No description provided for @pluginReloadTip.
  ///
  /// In zh, this message translates to:
  /// **'重新加载配置'**
  String get pluginReloadTip;

  /// No description provided for @autoTplDigestName.
  ///
  /// In zh, this message translates to:
  /// **'每日邮件与日程早报'**
  String get autoTplDigestName;

  /// No description provided for @autoTplDigestDesc.
  ///
  /// In zh, this message translates to:
  /// **'汇总最近 24 小时重要新邮件与当日日程待办'**
  String get autoTplDigestDesc;

  /// No description provided for @autoTplDigestTime.
  ///
  /// In zh, this message translates to:
  /// **'每天 08:00'**
  String get autoTplDigestTime;

  /// No description provided for @autoTplGitName.
  ///
  /// In zh, this message translates to:
  /// **'工程未提交与测试巡检'**
  String get autoTplGitName;

  /// No description provided for @autoTplGitDesc.
  ///
  /// In zh, this message translates to:
  /// **'检查工作区 Git 改动、静态分析与近期测试状态'**
  String get autoTplGitDesc;

  /// No description provided for @autoTplGitTime.
  ///
  /// In zh, this message translates to:
  /// **'每天 22:00'**
  String get autoTplGitTime;

  /// No description provided for @autoTplQuotaName.
  ///
  /// In zh, this message translates to:
  /// **'常驻服务与 API 额度巡检'**
  String get autoTplQuotaName;

  /// No description provided for @autoTplQuotaDesc.
  ///
  /// In zh, this message translates to:
  /// **'核查关键后台服务活性与 API 剩余配额预警'**
  String get autoTplQuotaDesc;

  /// No description provided for @autoTplQuotaTime.
  ///
  /// In zh, this message translates to:
  /// **'每天 09:00'**
  String get autoTplQuotaTime;

  /// No description provided for @autoTplWeeklyName.
  ///
  /// In zh, this message translates to:
  /// **'本周 Git 变更周报整理'**
  String get autoTplWeeklyName;

  /// No description provided for @autoTplWeeklyDesc.
  ///
  /// In zh, this message translates to:
  /// **'按仓库汇总本周提交记录与阶段里程碑摘要'**
  String get autoTplWeeklyDesc;

  /// No description provided for @autoTplWeeklyTime.
  ///
  /// In zh, this message translates to:
  /// **'每周日 20:00'**
  String get autoTplWeeklyTime;

  /// No description provided for @autoToggledToast.
  ///
  /// In zh, this message translates to:
  /// **'已将「{name}」{state}（同步写入桌面端 config.json）'**
  String autoToggledToast(String name, String state);

  /// No description provided for @autoStateEnabled.
  ///
  /// In zh, this message translates to:
  /// **'启用'**
  String get autoStateEnabled;

  /// No description provided for @autoStateDisabled.
  ///
  /// In zh, this message translates to:
  /// **'停用'**
  String get autoStateDisabled;

  /// No description provided for @autoToggleFailed.
  ///
  /// In zh, this message translates to:
  /// **'切换状态失败: {error}'**
  String autoToggleFailed(String error);

  /// No description provided for @autoRunOnceFailed.
  ///
  /// In zh, this message translates to:
  /// **'触发单次运行失败'**
  String get autoRunOnceFailed;

  /// No description provided for @autoRunOnceStarted.
  ///
  /// In zh, this message translates to:
  /// **'已在 {node} 发起单次运行'**
  String autoRunOnceStarted(String node);

  /// No description provided for @autoOpenSessionBtn.
  ///
  /// In zh, this message translates to:
  /// **'打开会话'**
  String get autoOpenSessionBtn;

  /// No description provided for @autoTriggerFailed.
  ///
  /// In zh, this message translates to:
  /// **'触发运行失败: {error}'**
  String autoTriggerFailed(String error);

  /// No description provided for @autoLoadLogFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载调度日志失败: {error}'**
  String autoLoadLogFailed(String error);

  /// No description provided for @autoDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除自动化任务？'**
  String get autoDeleteTitle;

  /// No description provided for @autoDeleteBody.
  ///
  /// In zh, this message translates to:
  /// **'确定要删除「{name}」({id}) 吗？\n将移除 sidecar.json 并在 config.json 中清理其配置（历史对话仍保留）。'**
  String autoDeleteBody(String name, String id);

  /// No description provided for @autoDeleteConfirmBtn.
  ///
  /// In zh, this message translates to:
  /// **'确认删除'**
  String get autoDeleteConfirmBtn;

  /// No description provided for @autoDeletedToast.
  ///
  /// In zh, this message translates to:
  /// **'已删除「{name}」'**
  String autoDeletedToast(String name);

  /// No description provided for @autoDeleteFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除失败: {error}'**
  String autoDeleteFailed(String error);

  /// No description provided for @autoCreatedToast.
  ///
  /// In zh, this message translates to:
  /// **'已创建自动化「{name}」'**
  String autoCreatedToast(String name);

  /// No description provided for @autoUpdatedToast.
  ///
  /// In zh, this message translates to:
  /// **'已更新「{name}」（保留既有权限授权）'**
  String autoUpdatedToast(String name);

  /// No description provided for @autoCreateVerb.
  ///
  /// In zh, this message translates to:
  /// **'创建'**
  String get autoCreateVerb;

  /// No description provided for @autoUpdateVerb.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get autoUpdateVerb;

  /// No description provided for @autoActionFailed.
  ///
  /// In zh, this message translates to:
  /// **'{verb}失败: {error}'**
  String autoActionFailed(String verb, String error);

  /// No description provided for @autoUnknownTime.
  ///
  /// In zh, this message translates to:
  /// **'未知时间'**
  String get autoUnknownTime;

  /// No description provided for @autoBackToChatTip.
  ///
  /// In zh, this message translates to:
  /// **'返回会话'**
  String get autoBackToChatTip;

  /// No description provided for @autoTitle.
  ///
  /// In zh, this message translates to:
  /// **'Automations 自动化'**
  String get autoTitle;

  /// No description provided for @autoRefreshTip.
  ///
  /// In zh, this message translates to:
  /// **'刷新自动化列表'**
  String get autoRefreshTip;

  /// No description provided for @autoNewBtn.
  ///
  /// In zh, this message translates to:
  /// **'新建自动化'**
  String get autoNewBtn;

  /// No description provided for @autoEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'安排定时自动化任务'**
  String get autoEmptyTitle;

  /// No description provided for @autoEmptyWriteDesc.
  ///
  /// In zh, this message translates to:
  /// **'让受控主机按计划在后台运行巡检或简报，点击下方模板可一键预填表单'**
  String get autoEmptyWriteDesc;

  /// No description provided for @autoEmptyReadOnlyDesc.
  ///
  /// In zh, this message translates to:
  /// **'当前节点暂未配置自动化任务（当前账号为只读权限）'**
  String get autoEmptyReadOnlyDesc;

  /// No description provided for @autoCreateBlankBtn.
  ///
  /// In zh, this message translates to:
  /// **'从空白自定义创建'**
  String get autoCreateBlankBtn;

  /// No description provided for @autoBadgeEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已启用'**
  String get autoBadgeEnabled;

  /// No description provided for @autoBadgeDisabled.
  ///
  /// In zh, this message translates to:
  /// **'未启用'**
  String get autoBadgeDisabled;

  /// No description provided for @autoRecentRunStatus.
  ///
  /// In zh, this message translates to:
  /// **'最近: {time} · {outcome}'**
  String autoRecentRunStatus(String time, String outcome);

  /// No description provided for @autoRunOk.
  ///
  /// In zh, this message translates to:
  /// **'成功'**
  String get autoRunOk;

  /// No description provided for @autoRunFail.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get autoRunFail;

  /// No description provided for @autoStatusHealthy.
  ///
  /// In zh, this message translates to:
  /// **'状态: 正常'**
  String get autoStatusHealthy;

  /// No description provided for @autoStatusStartFailed.
  ///
  /// In zh, this message translates to:
  /// **'启动失败'**
  String get autoStatusStartFailed;

  /// No description provided for @autoWorkspaceChip.
  ///
  /// In zh, this message translates to:
  /// **'工作区: {name}'**
  String autoWorkspaceChip(String name);

  /// No description provided for @autoGrantsChip.
  ///
  /// In zh, this message translates to:
  /// **'权限 ×{count}'**
  String autoGrantsChip(int count);

  /// No description provided for @autoNoSessionYet.
  ///
  /// In zh, this message translates to:
  /// **'暂无会话'**
  String get autoNoSessionYet;

  /// No description provided for @autoLatestSession.
  ///
  /// In zh, this message translates to:
  /// **'最近会话'**
  String get autoLatestSession;

  /// No description provided for @autoRunNowBtn.
  ///
  /// In zh, this message translates to:
  /// **'立即运行'**
  String get autoRunNowBtn;

  /// No description provided for @autoHistoryTab.
  ///
  /// In zh, this message translates to:
  /// **'运行历史 ({count})'**
  String autoHistoryTab(int count);

  /// No description provided for @autoLogsTab.
  ///
  /// In zh, this message translates to:
  /// **'调度日志'**
  String get autoLogsTab;

  /// No description provided for @autoNoHistory.
  ///
  /// In zh, this message translates to:
  /// **'尚无历史执行记录'**
  String get autoNoHistory;

  /// No description provided for @autoOpenSessionLink.
  ///
  /// In zh, this message translates to:
  /// **'打开会话 →'**
  String get autoOpenSessionLink;

  /// No description provided for @autoNoLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂无调度日志'**
  String get autoNoLogs;

  /// No description provided for @autoFormValidationRequired.
  ///
  /// In zh, this message translates to:
  /// **'请填写任务名称、任务 ID 与执行指令 Prompt'**
  String get autoFormValidationRequired;

  /// No description provided for @autoFormValidationCron.
  ///
  /// In zh, this message translates to:
  /// **'Cron 表达式必须包含 5 个字段（分 时 日 月 周）'**
  String get autoFormValidationCron;

  /// No description provided for @autoFormEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑自动化：{name}'**
  String autoFormEditTitle(String name);

  /// No description provided for @autoFormNewTitle.
  ///
  /// In zh, this message translates to:
  /// **'新建自动化任务'**
  String get autoFormNewTitle;

  /// No description provided for @autoFormTemplatesTitle.
  ///
  /// In zh, this message translates to:
  /// **'快捷模板（点击一键预填）'**
  String get autoFormTemplatesTitle;

  /// No description provided for @autoFormNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'任务名称 *'**
  String get autoFormNameLabel;

  /// No description provided for @autoFormIdLabel.
  ///
  /// In zh, this message translates to:
  /// **'任务 ID (kebab-case) *'**
  String get autoFormIdLabel;

  /// No description provided for @autoFormIdImmutableHelper.
  ///
  /// In zh, this message translates to:
  /// **'已有任务 ID 不可修改'**
  String get autoFormIdImmutableHelper;

  /// No description provided for @autoFormIdPatternHelper.
  ///
  /// In zh, this message translates to:
  /// **'仅限小写字母、数字、- 和 _'**
  String get autoFormIdPatternHelper;

  /// No description provided for @autoFormDescLabel.
  ///
  /// In zh, this message translates to:
  /// **'简介说明（可选）'**
  String get autoFormDescLabel;

  /// No description provided for @autoFormCronHeader.
  ///
  /// In zh, this message translates to:
  /// **'调度频率 (Cron)'**
  String get autoFormCronHeader;

  /// No description provided for @autoFormCadenceHourly.
  ///
  /// In zh, this message translates to:
  /// **'每小时'**
  String get autoFormCadenceHourly;

  /// No description provided for @autoFormCadenceDaily.
  ///
  /// In zh, this message translates to:
  /// **'每天'**
  String get autoFormCadenceDaily;

  /// No description provided for @autoFormCadenceWeekly.
  ///
  /// In zh, this message translates to:
  /// **'每周'**
  String get autoFormCadenceWeekly;

  /// No description provided for @autoFormCadenceCustom.
  ///
  /// In zh, this message translates to:
  /// **'自定义 Cron'**
  String get autoFormCadenceCustom;

  /// No description provided for @autoFormMinuteLabel.
  ///
  /// In zh, this message translates to:
  /// **'每小时第几分钟 (0-59)'**
  String get autoFormMinuteLabel;

  /// No description provided for @autoFormHoursMultiLabel.
  ///
  /// In zh, this message translates to:
  /// **'执行小时（可用逗号分隔多个，如 9,21）'**
  String get autoFormHoursMultiLabel;

  /// No description provided for @autoFormWeekdayLabel.
  ///
  /// In zh, this message translates to:
  /// **'星期'**
  String get autoFormWeekdayLabel;

  /// No description provided for @autoFormWeekdayMon.
  ///
  /// In zh, this message translates to:
  /// **'每周一'**
  String get autoFormWeekdayMon;

  /// No description provided for @autoFormWeekdayFri.
  ///
  /// In zh, this message translates to:
  /// **'每周五'**
  String get autoFormWeekdayFri;

  /// No description provided for @autoFormWeekdayWorkdays.
  ///
  /// In zh, this message translates to:
  /// **'工作日 (周一至五)'**
  String get autoFormWeekdayWorkdays;

  /// No description provided for @autoFormWeekdaySun.
  ///
  /// In zh, this message translates to:
  /// **'每周日'**
  String get autoFormWeekdaySun;

  /// No description provided for @autoFormHourLabel.
  ///
  /// In zh, this message translates to:
  /// **'小时 (0-23)'**
  String get autoFormHourLabel;

  /// No description provided for @autoFormCronExprLabel.
  ///
  /// In zh, this message translates to:
  /// **'5 段 Cron 表达式'**
  String get autoFormCronExprLabel;

  /// No description provided for @autoFormTzLabel.
  ///
  /// In zh, this message translates to:
  /// **'IANA 时区'**
  String get autoFormTzLabel;

  /// No description provided for @autoFormPromptLabel.
  ///
  /// In zh, this message translates to:
  /// **'执行指令 Prompt *'**
  String get autoFormPromptLabel;

  /// No description provided for @autoFormWsLabel.
  ///
  /// In zh, this message translates to:
  /// **'关联工作区路径（可选）'**
  String get autoFormWsLabel;

  /// No description provided for @autoFormPermNotice.
  ///
  /// In zh, this message translates to:
  /// **'说明：保存编辑时会无损保留原有 agent_permissions 授权规则。'**
  String get autoFormPermNotice;

  /// No description provided for @portalStatusSendingText.
  ///
  /// In zh, this message translates to:
  /// **'发送文字中'**
  String get portalStatusSendingText;

  /// No description provided for @portalStatusTextDelivered.
  ///
  /// In zh, this message translates to:
  /// **'文字已送达 {node}'**
  String portalStatusTextDelivered(String node);

  /// No description provided for @portalStatusTextFailed.
  ///
  /// In zh, this message translates to:
  /// **'文字发送失败'**
  String get portalStatusTextFailed;

  /// No description provided for @portalStatusDropChooseTarget.
  ///
  /// In zh, this message translates to:
  /// **'选择目标接收 {count} 个文件'**
  String portalStatusDropChooseTarget(int count);

  /// No description provided for @portalErrFileTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'超过网关/CF单文件上限(100MB)'**
  String get portalErrFileTooLarge;

  /// No description provided for @portalErrNodeOffline.
  ///
  /// In zh, this message translates to:
  /// **'对端节点超时/离线({code})'**
  String portalErrNodeOffline(int code);

  /// No description provided for @portalErrTimeout.
  ///
  /// In zh, this message translates to:
  /// **'网络传输超时'**
  String get portalErrTimeout;

  /// No description provided for @portalStatusQueued.
  ///
  /// In zh, this message translates to:
  /// **'已入队等待 (+{count})'**
  String portalStatusQueued(int count);

  /// No description provided for @portalStatusSendingPct.
  ///
  /// In zh, this message translates to:
  /// **'直传中 {pct}%'**
  String portalStatusSendingPct(int pct);

  /// No description provided for @portalStatusLocalFilesOnly.
  ///
  /// In zh, this message translates to:
  /// **'仅支持本地文件'**
  String get portalStatusLocalFilesOnly;

  /// No description provided for @portalStatusSendingFile.
  ///
  /// In zh, this message translates to:
  /// **'发送 {name}'**
  String portalStatusSendingFile(String name);

  /// No description provided for @portalStatusDeliveredCount.
  ///
  /// In zh, this message translates to:
  /// **'已送达 {count} 个文件'**
  String portalStatusDeliveredCount(int count);

  /// No description provided for @portalStatusDeliveredDir.
  ///
  /// In zh, this message translates to:
  /// **'已送达接收目录'**
  String get portalStatusDeliveredDir;

  /// No description provided for @portalStatusPartialFail.
  ///
  /// In zh, this message translates to:
  /// **'{ok}成功 {fail}失败'**
  String portalStatusPartialFail(int ok, int fail);

  /// No description provided for @portalStatusTransferFailed.
  ///
  /// In zh, this message translates to:
  /// **'传送失败'**
  String get portalStatusTransferFailed;

  /// No description provided for @portalStatusDropHint.
  ///
  /// In zh, this message translates to:
  /// **'拖入后选节点'**
  String get portalStatusDropHint;

  /// No description provided for @portalMenuExpandConsole.
  ///
  /// In zh, this message translates to:
  /// **'展开完整控制台'**
  String get portalMenuExpandConsole;

  /// No description provided for @portalMenuOpenInbox.
  ///
  /// In zh, this message translates to:
  /// **'打开文件接收目录'**
  String get portalMenuOpenInbox;

  /// No description provided for @portalMenuViewLogs.
  ///
  /// In zh, this message translates to:
  /// **'查看传送日志'**
  String get portalMenuViewLogs;

  /// No description provided for @portalMenuExpressOn.
  ///
  /// In zh, this message translates to:
  /// **'✓ 拖入直接发送至目标节点'**
  String get portalMenuExpressOn;

  /// No description provided for @portalMenuExpressOff.
  ///
  /// In zh, this message translates to:
  /// **'拖入时先选择目标节点'**
  String get portalMenuExpressOff;

  /// No description provided for @portalMenuAutoCopyText.
  ///
  /// In zh, this message translates to:
  /// **'收到文字自动写入剪贴板'**
  String get portalMenuAutoCopyText;

  /// No description provided for @portalMenuTrayOnly.
  ///
  /// In zh, this message translates to:
  /// **'关闭前端（仅留托盘守护）'**
  String get portalMenuTrayOnly;

  /// No description provided for @portalTextInputHint.
  ///
  /// In zh, this message translates to:
  /// **'输入发往 {target} 的文字...'**
  String portalTextInputHint(String target);

  /// No description provided for @portalTargetFallback.
  ///
  /// In zh, this message translates to:
  /// **'目标节点'**
  String get portalTargetFallback;

  /// No description provided for @portalClipboardEmpty.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板为空'**
  String get portalClipboardEmpty;

  /// No description provided for @portalSendClipboardBtn.
  ///
  /// In zh, this message translates to:
  /// **'传剪贴板'**
  String get portalSendClipboardBtn;

  /// No description provided for @portalLogsTitle.
  ///
  /// In zh, this message translates to:
  /// **'传送日志'**
  String get portalLogsTitle;

  /// No description provided for @portalOpenDirShort.
  ///
  /// In zh, this message translates to:
  /// **'打开目录'**
  String get portalOpenDirShort;

  /// No description provided for @portalMarkAllRead.
  ///
  /// In zh, this message translates to:
  /// **'全部已读'**
  String get portalMarkAllRead;

  /// No description provided for @portalNoLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂无传送记录'**
  String get portalNoLogs;

  /// No description provided for @portalLogFailBadge.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get portalLogFailBadge;

  /// No description provided for @portalCopiedText.
  ///
  /// In zh, this message translates to:
  /// **'已复制文字'**
  String get portalCopiedText;

  /// No description provided for @portalLocateBtn.
  ///
  /// In zh, this message translates to:
  /// **'定位'**
  String get portalLocateBtn;

  /// No description provided for @portalUnselectedNode.
  ///
  /// In zh, this message translates to:
  /// **'未选节点'**
  String get portalUnselectedNode;

  /// No description provided for @portalSendHere.
  ///
  /// In zh, this message translates to:
  /// **'传送至此'**
  String get portalSendHere;

  /// No description provided for @portalOpenInboxBtn.
  ///
  /// In zh, this message translates to:
  /// **'打开接收目录'**
  String get portalOpenInboxBtn;

  /// No description provided for @settingsConnectLocalForDirErr.
  ///
  /// In zh, this message translates to:
  /// **'请先连接本机节点后再修改目录'**
  String get settingsConnectLocalForDirErr;

  /// No description provided for @settingsInboxResetToast.
  ///
  /// In zh, this message translates to:
  /// **'已恢复默认文件接收目录'**
  String get settingsInboxResetToast;

  /// No description provided for @settingsInboxUpdatedToast.
  ///
  /// In zh, this message translates to:
  /// **'默认接收目录已更新并即时生效'**
  String get settingsInboxUpdatedToast;

  /// No description provided for @settingsInboxUpdateErr.
  ///
  /// In zh, this message translates to:
  /// **'更新接收目录失败: {error}'**
  String settingsInboxUpdateErr(String error);

  /// No description provided for @settingsGithubUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'暂未连接到 GitHub Releases：{error}'**
  String settingsGithubUnreachable(String error);

  /// No description provided for @settingsCheckUpdateErr.
  ///
  /// In zh, this message translates to:
  /// **'检查版本失败: {error}'**
  String settingsCheckUpdateErr(String error);

  /// No description provided for @settingsDownloadingWinUpdate.
  ///
  /// In zh, this message translates to:
  /// **'正在下载 Windows 更新包...'**
  String get settingsDownloadingWinUpdate;

  /// No description provided for @settingsDownloadingAppUpdate.
  ///
  /// In zh, this message translates to:
  /// **'正在下载新版安装包...'**
  String get settingsDownloadingAppUpdate;

  /// No description provided for @settingsDownloadAppErr.
  ///
  /// In zh, this message translates to:
  /// **'下载安装包失败，可尝试使用浏览器下载'**
  String get settingsDownloadAppErr;

  /// No description provided for @settingsAutoUpdateStarted.
  ///
  /// In zh, this message translates to:
  /// **'已启动自动更新，应用将关闭并在替换完成后自动重启'**
  String get settingsAutoUpdateStarted;

  /// No description provided for @settingsAutoUpdateErr.
  ///
  /// In zh, this message translates to:
  /// **'启动自动更新失败，可点击「浏览器下载」手动覆盖'**
  String get settingsAutoUpdateErr;

  /// No description provided for @settingsInstallerLaunched.
  ///
  /// In zh, this message translates to:
  /// **'已拉起系统安装界面，请按提示完成覆盖升级'**
  String get settingsInstallerLaunched;

  /// No description provided for @settingsInstallerErr.
  ///
  /// In zh, this message translates to:
  /// **'拉起安装器失败，可点击「浏览器下载」手动安装'**
  String get settingsInstallerErr;

  /// No description provided for @settingsUnknownSourcesHint.
  ///
  /// In zh, this message translates to:
  /// **'请先开启「允许安装未知应用」权限，返回后再次点击「立即安装」'**
  String get settingsUnknownSourcesHint;

  /// No description provided for @settingsBrowserDownloadBtn.
  ///
  /// In zh, this message translates to:
  /// **'浏览器下载'**
  String get settingsBrowserDownloadBtn;

  /// No description provided for @settingsUserPermsSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存 {user} 的节点权限'**
  String settingsUserPermsSaved(String user);

  /// No description provided for @settingsUserKicked.
  ///
  /// In zh, this message translates to:
  /// **'已踢下线 {user}（撤销 {count} 个会话）'**
  String settingsUserKicked(String user, int count);

  /// No description provided for @settingsOpFailed.
  ///
  /// In zh, this message translates to:
  /// **'操作失败: {error}'**
  String settingsOpFailed(String error);

  /// No description provided for @settingsCreateUserTitle.
  ///
  /// In zh, this message translates to:
  /// **'新建网关用户'**
  String get settingsCreateUserTitle;

  /// No description provided for @settingsCreateUserUsername.
  ///
  /// In zh, this message translates to:
  /// **'用户名（如 guest）'**
  String get settingsCreateUserUsername;

  /// No description provided for @settingsCreateUserDisplay.
  ///
  /// In zh, this message translates to:
  /// **'显示名称（可选）'**
  String get settingsCreateUserDisplay;

  /// No description provided for @settingsCreateUserPass.
  ///
  /// In zh, this message translates to:
  /// **'初始密码（至少 8 位）'**
  String get settingsCreateUserPass;

  /// No description provided for @settingsCreateUserRole.
  ///
  /// In zh, this message translates to:
  /// **'角色'**
  String get settingsCreateUserRole;

  /// No description provided for @settingsRoleMember.
  ///
  /// In zh, this message translates to:
  /// **'member（普通用户）'**
  String get settingsRoleMember;

  /// No description provided for @settingsRoleAdmin.
  ///
  /// In zh, this message translates to:
  /// **'admin（管理员）'**
  String get settingsRoleAdmin;

  /// No description provided for @settingsCreateUserValidation.
  ///
  /// In zh, this message translates to:
  /// **'请填写用户名且密码至少 8 位'**
  String get settingsCreateUserValidation;

  /// No description provided for @settingsCreateUserErr.
  ///
  /// In zh, this message translates to:
  /// **'创建失败: {error}'**
  String settingsCreateUserErr(String error);

  /// No description provided for @settingsCreateBtn.
  ///
  /// In zh, this message translates to:
  /// **'创建'**
  String get settingsCreateBtn;

  /// No description provided for @settingsNodeTooOldCheck.
  ///
  /// In zh, this message translates to:
  /// **'该节点版本过旧，尚未支持远程更新（请先在该电脑运行一次 update_windows_agent.ps1）'**
  String get settingsNodeTooOldCheck;

  /// No description provided for @settingsCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'检查失败: {error}'**
  String settingsCheckFailed(String error);

  /// No description provided for @settingsNodeUpdateSent.
  ///
  /// In zh, this message translates to:
  /// **'节点更新指令已发送'**
  String get settingsNodeUpdateSent;

  /// No description provided for @settingsNodeRestartingUpdate.
  ///
  /// In zh, this message translates to:
  /// **'{name} 正在重启升级...'**
  String settingsNodeRestartingUpdate(String name);

  /// No description provided for @settingsNodeUpdateNotRun.
  ///
  /// In zh, this message translates to:
  /// **'更新未执行'**
  String get settingsNodeUpdateNotRun;

  /// No description provided for @settingsNodeTooOldUpdate.
  ///
  /// In zh, this message translates to:
  /// **'该节点版本过旧，请先手动更新一次'**
  String get settingsNodeTooOldUpdate;

  /// No description provided for @settingsNodeUpdateErr.
  ///
  /// In zh, this message translates to:
  /// **'更新失败: {error}'**
  String settingsNodeUpdateErr(String error);

  /// No description provided for @settingsNotifyMinRunErr.
  ///
  /// In zh, this message translates to:
  /// **'完成提醒阈值需在 0–3600 秒之间'**
  String get settingsNotifyMinRunErr;

  /// No description provided for @settingsNotifyAskDelayErr.
  ///
  /// In zh, this message translates to:
  /// **'交互选项延迟阈值需在 1–600 秒之间'**
  String get settingsNotifyAskDelayErr;

  /// No description provided for @settingsNotifySavedPersisted.
  ///
  /// In zh, this message translates to:
  /// **'通知配置已保存并热生效'**
  String get settingsNotifySavedPersisted;

  /// No description provided for @settingsNotifySavedMem.
  ///
  /// In zh, this message translates to:
  /// **'通知配置已在内存生效'**
  String get settingsNotifySavedMem;

  /// No description provided for @settingsNotifySaveErr.
  ///
  /// In zh, this message translates to:
  /// **'保存通知配置失败: {error}'**
  String settingsNotifySaveErr(String error);

  /// No description provided for @settingsNotifyChannelErr.
  ///
  /// In zh, this message translates to:
  /// **'切换通知通道失败: {error}'**
  String settingsNotifyChannelErr(String error);

  /// No description provided for @settingsTestNotifySent.
  ///
  /// In zh, this message translates to:
  /// **'测试通知已发送'**
  String get settingsTestNotifySent;

  /// No description provided for @settingsTestNotifyFail.
  ///
  /// In zh, this message translates to:
  /// **'测试通知发送失败'**
  String get settingsTestNotifyFail;

  /// No description provided for @settingsTestNotifyErr.
  ///
  /// In zh, this message translates to:
  /// **'测试通知失败: {error}'**
  String settingsTestNotifyErr(String error);

  /// No description provided for @settingsSummaryDesktopCapsule.
  ///
  /// In zh, this message translates to:
  /// **'传送门小胶囊 · 接收目录'**
  String get settingsSummaryDesktopCapsule;

  /// No description provided for @settingsSummaryDesktopTray.
  ///
  /// In zh, this message translates to:
  /// **'托盘守护 · 接收目录'**
  String get settingsSummaryDesktopTray;

  /// No description provided for @settingsSummaryNodePowerArmed.
  ///
  /// In zh, this message translates to:
  /// **'{node} · 已预约{action}'**
  String settingsSummaryNodePowerArmed(String node, String action);

  /// No description provided for @settingsSummaryNodePowerFallback.
  ///
  /// In zh, this message translates to:
  /// **'电源与节点'**
  String get settingsSummaryNodePowerFallback;

  /// No description provided for @settingsSummaryNotifyChecking.
  ///
  /// In zh, this message translates to:
  /// **'通知检查中'**
  String get settingsSummaryNotifyChecking;

  /// No description provided for @settingsSummaryNotifyOff.
  ///
  /// In zh, this message translates to:
  /// **'未开启通知'**
  String get settingsSummaryNotifyOff;

  /// No description provided for @settingsSummaryAssistant.
  ///
  /// In zh, this message translates to:
  /// **'API 额度 · WebClass · 多邮箱配置'**
  String get settingsSummaryAssistant;

  /// No description provided for @settingsSummaryAbout.
  ///
  /// In zh, this message translates to:
  /// **'{name} · v{ver}{updateBadge}'**
  String settingsSummaryAbout(String name, String ver, String updateBadge);

  /// No description provided for @settingsHasNewVersionBadge.
  ///
  /// In zh, this message translates to:
  /// **' · 有新版本'**
  String get settingsHasNewVersionBadge;

  /// No description provided for @settingsCloseTip.
  ///
  /// In zh, this message translates to:
  /// **'关闭设置'**
  String get settingsCloseTip;

  /// No description provided for @settingsBackCatTip.
  ///
  /// In zh, this message translates to:
  /// **'返回分类列表'**
  String get settingsBackCatTip;

  /// No description provided for @settingsBackTip.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get settingsBackTip;

  /// No description provided for @settingsSplashAnimTitle.
  ///
  /// In zh, this message translates to:
  /// **'启动开屏动画'**
  String get settingsSplashAnimTitle;

  /// No description provided for @settingsScaleCompact.
  ///
  /// In zh, this message translates to:
  /// **'紧凑 85%'**
  String get settingsScaleCompact;

  /// No description provided for @settingsScaleStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准 100%'**
  String get settingsScaleStandard;

  /// No description provided for @settingsScaleComfort.
  ///
  /// In zh, this message translates to:
  /// **'舒适 115%'**
  String get settingsScaleComfort;

  /// No description provided for @settingsScaleLarge.
  ///
  /// In zh, this message translates to:
  /// **'大号 130%'**
  String get settingsScaleLarge;

  /// No description provided for @settingsWebZoomHint.
  ///
  /// In zh, this message translates to:
  /// **'Web 端支持 Ctrl + 滚轮、Ctrl + / - 快捷缩放，Ctrl + 0 恢复默认'**
  String get settingsWebZoomHint;

  /// No description provided for @settingsAndroidWidgetTitle.
  ///
  /// In zh, this message translates to:
  /// **'Android 桌面小组件'**
  String get settingsAndroidWidgetTitle;

  /// No description provided for @settingsWidgetRefreshedToast.
  ///
  /// In zh, this message translates to:
  /// **'已触发桌面小组件刷新'**
  String get settingsWidgetRefreshedToast;

  /// No description provided for @settingsWidgetRefreshBtn.
  ///
  /// In zh, this message translates to:
  /// **'立即刷新'**
  String get settingsWidgetRefreshBtn;

  /// No description provided for @settingsWidgetClockFont.
  ///
  /// In zh, this message translates to:
  /// **'桌面时钟字体'**
  String get settingsWidgetClockFont;

  /// No description provided for @settingsWidgetPinnedCount.
  ///
  /// In zh, this message translates to:
  /// **'已关注的桌面会话 ({count}/{max})'**
  String settingsWidgetPinnedCount(int count, int max);

  /// No description provided for @settingsWidgetEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂未固定会话'**
  String get settingsWidgetEmpty;

  /// No description provided for @settingsMoveUpTip.
  ///
  /// In zh, this message translates to:
  /// **'上移'**
  String get settingsMoveUpTip;

  /// No description provided for @settingsMoveDownTip.
  ///
  /// In zh, this message translates to:
  /// **'下移'**
  String get settingsMoveDownTip;

  /// No description provided for @settingsUnpinTip.
  ///
  /// In zh, this message translates to:
  /// **'移除关注'**
  String get settingsUnpinTip;

  /// No description provided for @settingsBatteryOptTitle.
  ///
  /// In zh, this message translates to:
  /// **'后台保活 / 忽略电池优化'**
  String get settingsBatteryOptTitle;

  /// No description provided for @settingsBatteryAllowed.
  ///
  /// In zh, this message translates to:
  /// **'已放行'**
  String get settingsBatteryAllowed;

  /// No description provided for @settingsBatteryGoSet.
  ///
  /// In zh, this message translates to:
  /// **'去设置'**
  String get settingsBatteryGoSet;

  /// No description provided for @settingsCloseWindowAsk.
  ///
  /// In zh, this message translates to:
  /// **'每次询问'**
  String get settingsCloseWindowAsk;

  /// No description provided for @settingsCloseWindowTray.
  ///
  /// In zh, this message translates to:
  /// **'仅留托盘'**
  String get settingsCloseWindowTray;

  /// No description provided for @settingsComposerSection.
  ///
  /// In zh, this message translates to:
  /// **'消息与输入'**
  String get settingsComposerSection;

  /// No description provided for @settingsRunningSendPolicy.
  ///
  /// In zh, this message translates to:
  /// **'运行中发送策略'**
  String get settingsRunningSendPolicy;

  /// No description provided for @settingsSendShortcutTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送快捷键'**
  String get settingsSendShortcutTitle;

  /// No description provided for @settingsShortcutCtrlEnter.
  ///
  /// In zh, this message translates to:
  /// **'Ctrl+Enter 发送 / Enter 换行'**
  String get settingsShortcutCtrlEnter;

  /// No description provided for @settingsShortcutEnter.
  ///
  /// In zh, this message translates to:
  /// **'Enter 发送 / Shift+Enter 换行'**
  String get settingsShortcutEnter;

  /// No description provided for @settingsNodeUpdateSection.
  ///
  /// In zh, this message translates to:
  /// **'节点版本与远程自更新'**
  String get settingsNodeUpdateSection;

  /// No description provided for @settingsNoRegisteredNodes.
  ///
  /// In zh, this message translates to:
  /// **'暂无已注册节点'**
  String get settingsNoRegisteredNodes;

  /// No description provided for @settingsNodeVersionUnknown.
  ///
  /// In zh, this message translates to:
  /// **'旧版 / 未知'**
  String get settingsNodeVersionUnknown;

  /// No description provided for @settingsCheckingBtn.
  ///
  /// In zh, this message translates to:
  /// **'检查中...'**
  String get settingsCheckingBtn;

  /// No description provided for @settingsCheckUpdateBtn.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get settingsCheckUpdateBtn;

  /// No description provided for @settingsUpdatingBtn.
  ///
  /// In zh, this message translates to:
  /// **'更新中...'**
  String get settingsUpdatingBtn;

  /// No description provided for @settingsForceUpdateBtn.
  ///
  /// In zh, this message translates to:
  /// **'强制更新'**
  String get settingsForceUpdateBtn;

  /// No description provided for @settingsOneClickUpdateBtn.
  ///
  /// In zh, this message translates to:
  /// **'一键更新'**
  String get settingsOneClickUpdateBtn;

  /// No description provided for @settingsUserMgmtSection.
  ///
  /// In zh, this message translates to:
  /// **'用户与权限管理'**
  String get settingsUserMgmtSection;

  /// No description provided for @settingsRefreshUsersTip.
  ///
  /// In zh, this message translates to:
  /// **'刷新用户列表'**
  String get settingsRefreshUsersTip;

  /// No description provided for @settingsNewUserBtn.
  ///
  /// In zh, this message translates to:
  /// **'新建用户'**
  String get settingsNewUserBtn;

  /// No description provided for @settingsNoManageableUsers.
  ///
  /// In zh, this message translates to:
  /// **'暂无可管理用户'**
  String get settingsNoManageableUsers;

  /// No description provided for @settingsDefaultNodePrefix.
  ///
  /// In zh, this message translates to:
  /// **'默认: {node}'**
  String settingsDefaultNodePrefix(String node);

  /// No description provided for @settingsCollapseBtn.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get settingsCollapseBtn;

  /// No description provided for @settingsEditPermsBtn.
  ///
  /// In zh, this message translates to:
  /// **'编辑权限'**
  String get settingsEditPermsBtn;

  /// No description provided for @settingsPermRead.
  ///
  /// In zh, this message translates to:
  /// **'读'**
  String get settingsPermRead;

  /// No description provided for @settingsPermWrite.
  ///
  /// In zh, this message translates to:
  /// **'写'**
  String get settingsPermWrite;

  /// No description provided for @settingsPermDelete.
  ///
  /// In zh, this message translates to:
  /// **'删'**
  String get settingsPermDelete;

  /// No description provided for @settingsDefaultBadge.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get settingsDefaultBadge;

  /// No description provided for @settingsKickBtn.
  ///
  /// In zh, this message translates to:
  /// **'强制踢下线'**
  String get settingsKickBtn;

  /// No description provided for @settingsSavePermsBtn.
  ///
  /// In zh, this message translates to:
  /// **'保存权限'**
  String get settingsSavePermsBtn;

  /// No description provided for @settingsGatewaySection.
  ///
  /// In zh, this message translates to:
  /// **'网关连接'**
  String get settingsGatewaySection;

  /// No description provided for @settingsSaveUrlBtn.
  ///
  /// In zh, this message translates to:
  /// **'保存地址'**
  String get settingsSaveUrlBtn;

  /// No description provided for @settingsDirectUrlHint.
  ///
  /// In zh, this message translates to:
  /// **'http://192.168.1.10:8768 或 Tailscale 直连地址（可选）'**
  String get settingsDirectUrlHint;

  /// No description provided for @settingsNotifySection.
  ///
  /// In zh, this message translates to:
  /// **'任务通知'**
  String get settingsNotifySection;

  /// No description provided for @settingsSendingBtn.
  ///
  /// In zh, this message translates to:
  /// **'发送中...'**
  String get settingsSendingBtn;

  /// No description provided for @settingsTestBtn.
  ///
  /// In zh, this message translates to:
  /// **'测试'**
  String get settingsTestBtn;

  /// No description provided for @settingsNotifyThresholdSummary.
  ///
  /// In zh, this message translates to:
  /// **'完成 ≥ {min}s / 确认超时 ≥ {ask}s'**
  String settingsNotifyThresholdSummary(int min, int ask);

  /// No description provided for @settingsNotifyMinRunLabel.
  ///
  /// In zh, this message translates to:
  /// **'完成提醒阈值 (秒)'**
  String get settingsNotifyMinRunLabel;

  /// No description provided for @settingsNotifyAskDelayLabel.
  ///
  /// In zh, this message translates to:
  /// **'选项等待延迟 (秒)'**
  String get settingsNotifyAskDelayLabel;

  /// No description provided for @settingsSaveNotifyBtn.
  ///
  /// In zh, this message translates to:
  /// **'保存通知配置'**
  String get settingsSaveNotifyBtn;

  /// No description provided for @settingsRoleAdminLabel.
  ///
  /// In zh, this message translates to:
  /// **'管理员'**
  String get settingsRoleAdminLabel;

  /// No description provided for @settingsRoleMemberLabel.
  ///
  /// In zh, this message translates to:
  /// **'成员'**
  String get settingsRoleMemberLabel;

  /// No description provided for @settingsCurrentAccountSection.
  ///
  /// In zh, this message translates to:
  /// **'当前账号'**
  String get settingsCurrentAccountSection;

  /// No description provided for @settingsAppUpdateSection.
  ///
  /// In zh, this message translates to:
  /// **'应用版本与更新'**
  String get settingsAppUpdateSection;

  /// No description provided for @settingsCurrentVersionLabel.
  ///
  /// In zh, this message translates to:
  /// **'当前版本 v{ver}'**
  String settingsCurrentVersionLabel(String ver);

  /// No description provided for @settingsUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'已是最新'**
  String get settingsUpToDate;

  /// No description provided for @settingsNewVersionFound.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{ver}{size}'**
  String settingsNewVersionFound(String ver, String size);

  /// No description provided for @settingsUpdateNowRestart.
  ///
  /// In zh, this message translates to:
  /// **'立即更新并重启'**
  String get settingsUpdateNowRestart;

  /// No description provided for @settingsDownloadAndUpdate.
  ///
  /// In zh, this message translates to:
  /// **'下载并更新'**
  String get settingsDownloadAndUpdate;

  /// No description provided for @settingsInstallNow.
  ///
  /// In zh, this message translates to:
  /// **'立即安装'**
  String get settingsInstallNow;

  /// No description provided for @settingsDownloadAndInstall.
  ///
  /// In zh, this message translates to:
  /// **'下载并安装'**
  String get settingsDownloadAndInstall;

  /// No description provided for @settingsIgnoreVersion.
  ///
  /// In zh, this message translates to:
  /// **'忽略此版本'**
  String get settingsIgnoreVersion;

  /// No description provided for @settingsPowerBusyRunning.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个运行中会话'**
  String settingsPowerBusyRunning(int count);

  /// No description provided for @settingsPowerBusyApprovals.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个待审批'**
  String settingsPowerBusyApprovals(int count);

  /// No description provided for @settingsPowerBusyQueued.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条排队消息'**
  String settingsPowerBusyQueued(int count);

  /// No description provided for @settingsPowerConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'立即{action} {node}？'**
  String settingsPowerConfirmTitle(String action, String node);

  /// No description provided for @settingsPowerBusyWarning.
  ///
  /// In zh, this message translates to:
  /// **'警告：检测到 {details}，立即执行将中断任务。'**
  String settingsPowerBusyWarning(String details);

  /// No description provided for @settingsPowerConfirmRebootDesc.
  ///
  /// In zh, this message translates to:
  /// **'确认后将在约 5 秒后重启 {node}。'**
  String settingsPowerConfirmRebootDesc(String node);

  /// No description provided for @settingsPowerConfirmShutdownDesc.
  ///
  /// In zh, this message translates to:
  /// **'确认后将在约 5 秒后关闭 {node}。'**
  String settingsPowerConfirmShutdownDesc(String node);

  /// No description provided for @settingsPowerConfirmBtn.
  ///
  /// In zh, this message translates to:
  /// **'确认立即{action}'**
  String settingsPowerConfirmBtn(String action);

  /// No description provided for @settingsPowerSentToast.
  ///
  /// In zh, this message translates to:
  /// **'已向 {node} 下发立即{action}指令（约 5 秒后执行）'**
  String settingsPowerSentToast(String node, String action);

  /// No description provided for @settingsPowerActionSleep.
  ///
  /// In zh, this message translates to:
  /// **'睡眠'**
  String get settingsPowerActionSleep;

  /// No description provided for @settingsPowerSection.
  ///
  /// In zh, this message translates to:
  /// **'节点电源控制'**
  String get settingsPowerSection;

  /// No description provided for @settingsPowerGatewayUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'网关宿主机（{node}）不支持远程电源控制'**
  String settingsPowerGatewayUnsupported(String node);

  /// No description provided for @settingsPowerReadOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前账号对 {node} 为只读权限'**
  String settingsPowerReadOnly(String node);

  /// No description provided for @settingsPowerNotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'该节点未开启远程电源控制'**
  String get settingsPowerNotEnabled;

  /// No description provided for @settingsPowerCancelArm.
  ///
  /// In zh, this message translates to:
  /// **'取消预约'**
  String get settingsPowerCancelArm;

  /// No description provided for @settingsPowerSubmitting.
  ///
  /// In zh, this message translates to:
  /// **'提交中...'**
  String get settingsPowerSubmitting;

  /// No description provided for @settingsPowerEnableAfter.
  ///
  /// In zh, this message translates to:
  /// **'开启完成后{action}'**
  String settingsPowerEnableAfter(String action);

  /// No description provided for @settingsPowerImmediateTitle.
  ///
  /// In zh, this message translates to:
  /// **'立即电源操作'**
  String get settingsPowerImmediateTitle;

  /// No description provided for @settingsPowerImmediateReboot.
  ///
  /// In zh, this message translates to:
  /// **'立即重启'**
  String get settingsPowerImmediateReboot;

  /// No description provided for @settingsPowerImmediateShutdown.
  ///
  /// In zh, this message translates to:
  /// **'立即关机'**
  String get settingsPowerImmediateShutdown;

  /// No description provided for @settingsPortalSection.
  ///
  /// In zh, this message translates to:
  /// **'传送门与跨节点文件接收'**
  String get settingsPortalSection;

  /// No description provided for @settingsPortalInboxCustom.
  ///
  /// In zh, this message translates to:
  /// **'已自定义'**
  String get settingsPortalInboxCustom;

  /// No description provided for @settingsPortalInboxDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认目录'**
  String get settingsPortalInboxDefault;

  /// No description provided for @settingsPortalCopiedDir.
  ///
  /// In zh, this message translates to:
  /// **'已复制接收目录路径'**
  String get settingsPortalCopiedDir;

  /// No description provided for @settingsPortalNoLocalDir.
  ///
  /// In zh, this message translates to:
  /// **'未检测到本地目录'**
  String get settingsPortalNoLocalDir;

  /// No description provided for @settingsPortalOpenFolder.
  ///
  /// In zh, this message translates to:
  /// **'打开文件夹'**
  String get settingsPortalOpenFolder;

  /// No description provided for @settingsPortalChangeDir.
  ///
  /// In zh, this message translates to:
  /// **'更改目录'**
  String get settingsPortalChangeDir;

  /// No description provided for @settingsPortalLogTitle.
  ///
  /// In zh, this message translates to:
  /// **'跨节点传送日志'**
  String get settingsPortalLogTitle;

  /// No description provided for @settingsPortalLogCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 条记录'**
  String settingsPortalLogCount(int count);

  /// No description provided for @settingsPortalViewLogsBtn.
  ///
  /// In zh, this message translates to:
  /// **'查看传送日志'**
  String get settingsPortalViewLogsBtn;

  /// No description provided for @settingsPortalConnectForLogs.
  ///
  /// In zh, this message translates to:
  /// **'请先连接本机节点后再查看日志'**
  String get settingsPortalConnectForLogs;

  /// No description provided for @settingsPortalLoadLogsErr.
  ///
  /// In zh, this message translates to:
  /// **'加载日志失败: {error}'**
  String settingsPortalLoadLogsErr(String error);

  /// No description provided for @settingsPortalClearLogsTip.
  ///
  /// In zh, this message translates to:
  /// **'清空历史记录'**
  String get settingsPortalClearLogsTip;

  /// No description provided for @settingsPortalClearLogsTitle.
  ///
  /// In zh, this message translates to:
  /// **'清空传送日志？'**
  String get settingsPortalClearLogsTitle;

  /// No description provided for @settingsPortalClearLogsBody.
  ///
  /// In zh, this message translates to:
  /// **'仅清空历史记录，不会删除已接收的本地文件。'**
  String get settingsPortalClearLogsBody;

  /// No description provided for @settingsPortalFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get settingsPortalFilterAll;

  /// No description provided for @settingsPortalFilterReceived.
  ///
  /// In zh, this message translates to:
  /// **'收到'**
  String get settingsPortalFilterReceived;

  /// No description provided for @settingsPortalFilterSent.
  ///
  /// In zh, this message translates to:
  /// **'发出'**
  String get settingsPortalFilterSent;

  /// No description provided for @settingsPortalNoLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂无跨节点传送记录'**
  String get settingsPortalNoLogs;

  /// No description provided for @settingsPortalBadgeFail.
  ///
  /// In zh, this message translates to:
  /// **'✕ 失败'**
  String get settingsPortalBadgeFail;

  /// No description provided for @settingsPortalBadgeSent.
  ///
  /// In zh, this message translates to:
  /// **'↑ 发出'**
  String get settingsPortalBadgeSent;

  /// No description provided for @settingsPortalBadgeRecv.
  ///
  /// In zh, this message translates to:
  /// **'↓ 收到'**
  String get settingsPortalBadgeRecv;

  /// No description provided for @settingsPortalErrReason.
  ///
  /// In zh, this message translates to:
  /// **'原因: {reason}'**
  String settingsPortalErrReason(String reason);

  /// No description provided for @settingsPortalCopiedText.
  ///
  /// In zh, this message translates to:
  /// **'已复制文字内容'**
  String get settingsPortalCopiedText;

  /// No description provided for @settingsPortalLocateFile.
  ///
  /// In zh, this message translates to:
  /// **'定位文件'**
  String get settingsPortalLocateFile;

  /// No description provided for @settingsPortalCopyText.
  ///
  /// In zh, this message translates to:
  /// **'复制文字'**
  String get settingsPortalCopyText;

  /// No description provided for @errUnauthorized.
  ///
  /// In zh, this message translates to:
  /// **'登录已过期或未授权，请重新登录'**
  String get errUnauthorized;

  /// No description provided for @errForbidden.
  ///
  /// In zh, this message translates to:
  /// **'当前账号无权执行此操作'**
  String get errForbidden;

  /// No description provided for @errNotFound.
  ///
  /// In zh, this message translates to:
  /// **'目标资源不存在或已被移除'**
  String get errNotFound;

  /// No description provided for @errBinaryFile.
  ///
  /// In zh, this message translates to:
  /// **'二进制文件不支持文本查看'**
  String get errBinaryFile;

  /// No description provided for @errNodeOffline.
  ///
  /// In zh, this message translates to:
  /// **'目标节点离线或网关暂不可达'**
  String get errNodeOffline;

  /// No description provided for @errTimeout.
  ///
  /// In zh, this message translates to:
  /// **'请求超时，请检查网络连接后重试'**
  String get errTimeout;

  /// No description provided for @errNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络连接异常，请检查网关地址与网络'**
  String get errNetwork;

  /// No description provided for @errUnknown.
  ///
  /// In zh, this message translates to:
  /// **'请求失败，请稍后重试'**
  String get errUnknown;

  /// No description provided for @accentNameNordAmber.
  ///
  /// In zh, this message translates to:
  /// **'麦芒柔金'**
  String get accentNameNordAmber;

  /// No description provided for @accentNameTeal.
  ///
  /// In zh, this message translates to:
  /// **'霜雪湖蓝'**
  String get accentNameTeal;

  /// No description provided for @accentNameBlue.
  ///
  /// In zh, this message translates to:
  /// **'雾霾天青'**
  String get accentNameBlue;

  /// No description provided for @settingsPowerNoNode.
  ///
  /// In zh, this message translates to:
  /// **'请先选择可用节点'**
  String get settingsPowerNoNode;

  /// No description provided for @settingsNodeUpdateNotGit.
  ///
  /// In zh, this message translates to:
  /// **'当前节点不是 git 仓库部署，暂不支持远程自更新'**
  String get settingsNodeUpdateNotGit;

  /// No description provided for @settingsNodeUpdatePortableIdle.
  ///
  /// In zh, this message translates to:
  /// **'Windows 一体化便携版 v{version}（点击检查更新）'**
  String settingsNodeUpdatePortableIdle(String version);

  /// No description provided for @settingsNodeUpdatePortableUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'当前便携版 v{version} 已是最新'**
  String settingsNodeUpdatePortableUpToDate(String version);

  /// No description provided for @settingsNodeUpdatePortableNoAsset.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 v{version}，但缺少 Windows 压缩包'**
  String settingsNodeUpdatePortableNoAsset(String version);

  /// No description provided for @settingsNodeUpdatePortableAvailable.
  ///
  /// In zh, this message translates to:
  /// **'发现 Windows 新版本 v{version}，可一键远程自更新'**
  String settingsNodeUpdatePortableAvailable(String version);

  /// No description provided for @settingsNodeUpdateDirty.
  ///
  /// In zh, this message translates to:
  /// **'检测到工作区存在未提交改动，已锁定自动更新以防覆盖本地代码'**
  String get settingsNodeUpdateDirty;

  /// No description provided for @settingsNodeUpdateUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本'**
  String get settingsNodeUpdateUpToDate;

  /// No description provided for @settingsNodeUpdateBehindRunning.
  ///
  /// In zh, this message translates to:
  /// **'发现 {behind} 个新提交，但当前有 {running} 个会话正在运行'**
  String settingsNodeUpdateBehindRunning(int behind, int running);

  /// No description provided for @settingsNodeUpdateBehindReady.
  ///
  /// In zh, this message translates to:
  /// **'发现 {behind} 个新提交，可一键更新'**
  String settingsNodeUpdateBehindReady(int behind);

  /// No description provided for @onboardingEntryLabel.
  ///
  /// In zh, this message translates to:
  /// **'新手引导'**
  String get onboardingEntryLabel;

  /// No description provided for @onboardingSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'新手使用向导'**
  String get onboardingSettingsTitle;

  /// No description provided for @onboardingSettingsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'查看虚拟内网组网（Tailscale / ZeroTier 等）、节点接入与核心功能说明'**
  String get onboardingSettingsSubtitle;

  /// No description provided for @onboardingSettingsAction.
  ///
  /// In zh, this message translates to:
  /// **'打开向导'**
  String get onboardingSettingsAction;

  /// No description provided for @onboardingSkip.
  ///
  /// In zh, this message translates to:
  /// **'跳过'**
  String get onboardingSkip;

  /// No description provided for @onboardingPrev.
  ///
  /// In zh, this message translates to:
  /// **'上一步'**
  String get onboardingPrev;

  /// No description provided for @onboardingNext.
  ///
  /// In zh, this message translates to:
  /// **'下一步'**
  String get onboardingNext;

  /// No description provided for @onboardingDone.
  ///
  /// In zh, this message translates to:
  /// **'开始使用'**
  String get onboardingDone;

  /// No description provided for @onboardingCopiedToast.
  ///
  /// In zh, this message translates to:
  /// **'命令已复制'**
  String get onboardingCopiedToast;

  /// No description provided for @onboardingCrumbSingle.
  ///
  /// In zh, this message translates to:
  /// **'单机使用'**
  String get onboardingCrumbSingle;

  /// No description provided for @onboardingCrumbMulti.
  ///
  /// In zh, this message translates to:
  /// **'多机协同'**
  String get onboardingCrumbMulti;

  /// No description provided for @onboardingCrumbWin.
  ///
  /// In zh, this message translates to:
  /// **'Windows'**
  String get onboardingCrumbWin;

  /// No description provided for @onboardingCrumbLinux.
  ///
  /// In zh, this message translates to:
  /// **'Linux'**
  String get onboardingCrumbLinux;

  /// No description provided for @onboardingCrumbIde.
  ///
  /// In zh, this message translates to:
  /// **'桌面 IDE'**
  String get onboardingCrumbIde;

  /// No description provided for @onboardingCrumbCli.
  ///
  /// In zh, this message translates to:
  /// **'CLI'**
  String get onboardingCrumbCli;

  /// No description provided for @onboardingS1Title.
  ///
  /// In zh, this message translates to:
  /// **'选择部署方式'**
  String get onboardingS1Title;

  /// No description provided for @onboardingS1Sub.
  ///
  /// In zh, this message translates to:
  /// **'本应用需要运行 Gateway（网关）服务，但单台电脑无需额外服务器：'**
  String get onboardingS1Sub;

  /// No description provided for @onboardingS1SingleTitle.
  ///
  /// In zh, this message translates to:
  /// **'单机使用'**
  String get onboardingS1SingleTitle;

  /// No description provided for @onboardingS1SingleBadge.
  ///
  /// In zh, this message translates to:
  /// **'1 台电脑'**
  String get onboardingS1SingleBadge;

  /// No description provided for @onboardingS1SingleDesc.
  ///
  /// In zh, this message translates to:
  /// **'同一台电脑同时运行 Gateway 与节点，通过虚拟内网或局域网直连。'**
  String get onboardingS1SingleDesc;

  /// No description provided for @onboardingS1MultiTitle.
  ///
  /// In zh, this message translates to:
  /// **'多机协同'**
  String get onboardingS1MultiTitle;

  /// No description provided for @onboardingS1MultiBadge.
  ///
  /// In zh, this message translates to:
  /// **'多台电脑'**
  String get onboardingS1MultiBadge;

  /// No description provided for @onboardingS1MultiDesc.
  ///
  /// In zh, this message translates to:
  /// **'一台常开电脑跑总网关，其余电脑安装节点端通过 6 位配对码接入。'**
  String get onboardingS1MultiDesc;

  /// No description provided for @onboardingS2Title.
  ///
  /// In zh, this message translates to:
  /// **'选择系统与引擎'**
  String get onboardingS2Title;

  /// No description provided for @onboardingS2Sub.
  ///
  /// In zh, this message translates to:
  /// **'选择你要远程控制的电脑环境：'**
  String get onboardingS2Sub;

  /// No description provided for @onboardingS2OsLabel.
  ///
  /// In zh, this message translates to:
  /// **'操作系统'**
  String get onboardingS2OsLabel;

  /// No description provided for @onboardingS2WinTitle.
  ///
  /// In zh, this message translates to:
  /// **'Windows'**
  String get onboardingS2WinTitle;

  /// No description provided for @onboardingS2WinBadge.
  ///
  /// In zh, this message translates to:
  /// **'托盘节点 App'**
  String get onboardingS2WinBadge;

  /// No description provided for @onboardingS2WinDesc.
  ///
  /// In zh, this message translates to:
  /// **'提供独立托盘程序，图形化配对与一键启动。'**
  String get onboardingS2WinDesc;

  /// No description provided for @onboardingS2LinuxTitle.
  ///
  /// In zh, this message translates to:
  /// **'Linux'**
  String get onboardingS2LinuxTitle;

  /// No description provided for @onboardingS2LinuxBadge.
  ///
  /// In zh, this message translates to:
  /// **'CLI + systemd'**
  String get onboardingS2LinuxBadge;

  /// No description provided for @onboardingS2LinuxDesc.
  ///
  /// In zh, this message translates to:
  /// **'无独立托盘 App，命令行配对并作为后台服务运行。'**
  String get onboardingS2LinuxDesc;

  /// No description provided for @onboardingS2MacNote.
  ///
  /// In zh, this message translates to:
  /// **'注：暂不支持控制 macOS 宿主机。'**
  String get onboardingS2MacNote;

  /// No description provided for @onboardingS2EngLabel.
  ///
  /// In zh, this message translates to:
  /// **'Antigravity 引擎'**
  String get onboardingS2EngLabel;

  /// No description provided for @onboardingS2IdeTitle.
  ///
  /// In zh, this message translates to:
  /// **'桌面 IDE'**
  String get onboardingS2IdeTitle;

  /// No description provided for @onboardingS2IdeBadge.
  ///
  /// In zh, this message translates to:
  /// **'Windows 推荐'**
  String get onboardingS2IdeBadge;

  /// No description provided for @onboardingS2IdeDesc.
  ///
  /// In zh, this message translates to:
  /// **'接管桌面版 Antigravity（--engine ide）。'**
  String get onboardingS2IdeDesc;

  /// No description provided for @onboardingS2CliTitle.
  ///
  /// In zh, this message translates to:
  /// **'CLI 命令行'**
  String get onboardingS2CliTitle;

  /// No description provided for @onboardingS2CliBadge.
  ///
  /// In zh, this message translates to:
  /// **'Linux 推荐'**
  String get onboardingS2CliBadge;

  /// No description provided for @onboardingS2CliDesc.
  ///
  /// In zh, this message translates to:
  /// **'无需桌面环境，后台托管 agy 进程（--engine cli）。'**
  String get onboardingS2CliDesc;

  /// No description provided for @onboardingS3Title.
  ///
  /// In zh, this message translates to:
  /// **'接入步骤'**
  String get onboardingS3Title;

  /// No description provided for @onboardingPlanNetTitle.
  ///
  /// In zh, this message translates to:
  /// **'1. 网络与网关设置'**
  String get onboardingPlanNetTitle;

  /// No description provided for @onboardingPlanNetDesc.
  ///
  /// In zh, this message translates to:
  /// **'使用 Tailscale / ZeroTier / EasyTier 等虚拟内网组网（http://<内网IP>:8768），进阶用户也可自建私有中继（Moon / DERP）；如有自有域名，配置反代后可在登录页展开「配置网关地址」填入。（如手机连不上请放行 8768/8765 端口）'**
  String get onboardingPlanNetDesc;

  /// No description provided for @onboardingPlanGwTitle.
  ///
  /// In zh, this message translates to:
  /// **'2. 创建账号并启动 Gateway'**
  String get onboardingPlanGwTitle;

  /// No description provided for @onboardingPlanGwDesc.
  ///
  /// In zh, this message translates to:
  /// **'先创建首个管理员账号，再在本机启动网关（:8768）：'**
  String get onboardingPlanGwDesc;

  /// No description provided for @onboardingPlanWinSingleTitle.
  ///
  /// In zh, this message translates to:
  /// **'3. 启动托盘节点 App 并登录'**
  String get onboardingPlanWinSingleTitle;

  /// No description provided for @onboardingPlanWinSingleDesc.
  ///
  /// In zh, this message translates to:
  /// **'运行 Windows 托盘节点端（{engine}），在登录页填入网关地址并完成登录。（若需远程切换官方账号，还需安装 agy CLI）'**
  String onboardingPlanWinSingleDesc(String engine);

  /// No description provided for @onboardingPlanLinuxSingleTitle.
  ///
  /// In zh, this message translates to:
  /// **'2. 创建账号并启动网关与节点'**
  String get onboardingPlanLinuxSingleTitle;

  /// No description provided for @onboardingPlanLinuxSingleDesc.
  ///
  /// In zh, this message translates to:
  /// **'先创建管理员账号，再启动网关与节点（建议配合 systemd 常驻）：'**
  String get onboardingPlanLinuxSingleDesc;

  /// No description provided for @onboardingPlanLinuxSingleLoginTitle.
  ///
  /// In zh, this message translates to:
  /// **'3. 登录使用'**
  String get onboardingPlanLinuxSingleLoginTitle;

  /// No description provided for @onboardingPlanLinuxSingleLoginDesc.
  ///
  /// In zh, this message translates to:
  /// **'在登录页填入网关地址即可登录。'**
  String get onboardingPlanLinuxSingleLoginDesc;

  /// No description provided for @onboardingPlanCodeTitle.
  ///
  /// In zh, this message translates to:
  /// **'2. 生成 6 位配对码'**
  String get onboardingPlanCodeTitle;

  /// No description provided for @onboardingPlanCodeDesc.
  ///
  /// In zh, this message translates to:
  /// **'登录总网关后，在「设置 → 节点与电源」生成 6 位配对码。'**
  String get onboardingPlanCodeDesc;

  /// No description provided for @onboardingPlanWinMultiTitle.
  ///
  /// In zh, this message translates to:
  /// **'3. Windows 托盘节点配对'**
  String get onboardingPlanWinMultiTitle;

  /// No description provided for @onboardingPlanWinMultiDesc.
  ///
  /// In zh, this message translates to:
  /// **'在目标 Windows 运行托盘节点 App（{engine}），填入网关地址与 6 位码即可上线。（若需远程切换官方账号，还需安装 agy CLI）'**
  String onboardingPlanWinMultiDesc(String engine);

  /// No description provided for @onboardingPlanLinuxPairTitle.
  ///
  /// In zh, this message translates to:
  /// **'2. Linux 终端配对'**
  String get onboardingPlanLinuxPairTitle;

  /// No description provided for @onboardingPlanLinuxPairDesc.
  ///
  /// In zh, this message translates to:
  /// **'在设置生成 6 位配对码后，在目标 Linux 执行：'**
  String get onboardingPlanLinuxPairDesc;

  /// No description provided for @onboardingPlanLinuxStartTitle.
  ///
  /// In zh, this message translates to:
  /// **'3. 启动 Linux 节点'**
  String get onboardingPlanLinuxStartTitle;

  /// No description provided for @onboardingPlanLinuxStartDesc.
  ///
  /// In zh, this message translates to:
  /// **'启动节点服务（建议 systemd 常驻）：'**
  String get onboardingPlanLinuxStartDesc;

  /// No description provided for @onboardingS4Title.
  ///
  /// In zh, this message translates to:
  /// **'核心功能速览'**
  String get onboardingS4Title;

  /// No description provided for @onboardingS4Sub.
  ///
  /// In zh, this message translates to:
  /// **'登录后即可使用以下常用入口：'**
  String get onboardingS4Sub;

  /// No description provided for @onboardingS4ChatTitle.
  ///
  /// In zh, this message translates to:
  /// **'对话与审批'**
  String get onboardingS4ChatTitle;

  /// No description provided for @onboardingS4ChatDesc.
  ///
  /// In zh, this message translates to:
  /// **'支持 / 快捷指令、@ 引用文件、工具执行审批与「回退 / 重做」。'**
  String get onboardingS4ChatDesc;

  /// No description provided for @onboardingS4WsTitle.
  ///
  /// In zh, this message translates to:
  /// **'右侧工作区'**
  String get onboardingS4WsTitle;

  /// No description provided for @onboardingS4WsDesc.
  ///
  /// In zh, this message translates to:
  /// **'集成文件预览、Diff 变更评审、远程终端与不打断主对话的「顺便问 (/btw)」。'**
  String get onboardingS4WsDesc;

  /// No description provided for @onboardingS4PortalTitle.
  ///
  /// In zh, this message translates to:
  /// **'传送门（桌面端）'**
  String get onboardingS4PortalTitle;

  /// No description provided for @onboardingS4PortalDesc.
  ///
  /// In zh, this message translates to:
  /// **'边缘悬浮胶囊支持跨节点拖拽传文件与快传文字。'**
  String get onboardingS4PortalDesc;

  /// No description provided for @onboardingS2Prereq.
  ///
  /// In zh, this message translates to:
  /// **'前置：目标机需已安装并登录 Antigravity（IDE 需保持打开，CLI 需先登录）。'**
  String get onboardingS2Prereq;

  /// No description provided for @onboardingWinCliBtn.
  ///
  /// In zh, this message translates to:
  /// **'拉起会话检测 / 安装 agy CLI（可选）'**
  String get onboardingWinCliBtn;

  /// No description provided for @onboardingWinCliPrompt.
  ///
  /// In zh, this message translates to:
  /// **'请帮我检测当前 Windows 环境是否已安装 Antigravity CLI（agy / agy.exe）并加入 PATH。如未安装，请引导或自动下载安装并验证 agy --version；如已安装，请汇报当前版本与登录状态。'**
  String get onboardingWinCliPrompt;

  /// No description provided for @hubNoNodesTitle.
  ///
  /// In zh, this message translates to:
  /// **'尚未接入任何节点'**
  String get hubNoNodesTitle;

  /// No description provided for @hubNoNodesDesc.
  ///
  /// In zh, this message translates to:
  /// **'在电脑上启动节点端并通过 6 位配对码接入后，即可开始远程协同。'**
  String get hubNoNodesDesc;

  /// No description provided for @hubNoNodesPairBtn.
  ///
  /// In zh, this message translates to:
  /// **'去设置配对节点'**
  String get hubNoNodesPairBtn;

  /// No description provided for @onboardingAccountTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置网关管理员账号'**
  String get onboardingAccountTitle;

  /// No description provided for @onboardingAccountSub.
  ///
  /// In zh, this message translates to:
  /// **'仅用于本地生成下一步的建号命令，不会上传或保存；如已有账号可直接下一步。'**
  String get onboardingAccountSub;

  /// No description provided for @onboardingAccountUserLabel.
  ///
  /// In zh, this message translates to:
  /// **'管理员用户名'**
  String get onboardingAccountUserLabel;

  /// No description provided for @onboardingAccountPassLabel.
  ///
  /// In zh, this message translates to:
  /// **'管理员密码'**
  String get onboardingAccountPassLabel;

  /// No description provided for @onboardingAccountPassHint.
  ///
  /// In zh, this message translates to:
  /// **'输入密码，或点右侧生成'**
  String get onboardingAccountPassHint;

  /// No description provided for @onboardingAccountGenPass.
  ///
  /// In zh, this message translates to:
  /// **'随机生成'**
  String get onboardingAccountGenPass;

  /// No description provided for @onboardingBootstrapLockedTitle.
  ///
  /// In zh, this message translates to:
  /// **'初始管理员已创建'**
  String get onboardingBootstrapLockedTitle;

  /// No description provided for @onboardingBootstrapLockedDesc.
  ///
  /// In zh, this message translates to:
  /// **'网关已完成初始化，无法再通过新手引导创建管理员账号。如需新增账号，请使用管理员账号登录后前往「设置 → 节点与电源 → 用户管理」。'**
  String get onboardingBootstrapLockedDesc;

  /// No description provided for @onboardingBootstrapSubmitBtn.
  ///
  /// In zh, this message translates to:
  /// **'创建初始管理员并登录'**
  String get onboardingBootstrapSubmitBtn;

  /// No description provided for @loginBootstrapBannerBtn.
  ///
  /// In zh, this message translates to:
  /// **'首次部署？创建初始管理员账号'**
  String get loginBootstrapBannerBtn;

  /// No description provided for @settingsRenameNodeTitle.
  ///
  /// In zh, this message translates to:
  /// **'修改节点名称'**
  String get settingsRenameNodeTitle;

  /// No description provided for @settingsRenameNodeLabel.
  ///
  /// In zh, this message translates to:
  /// **'节点名称'**
  String get settingsRenameNodeLabel;

  /// No description provided for @settingsRenameNodeEmptyErr.
  ///
  /// In zh, this message translates to:
  /// **'节点名称不能为空'**
  String get settingsRenameNodeEmptyErr;

  /// No description provided for @settingsRenameNodeErr.
  ///
  /// In zh, this message translates to:
  /// **'修改节点名称失败：{error}'**
  String settingsRenameNodeErr(String error);

  /// No description provided for @settingsRenameNodeDone.
  ///
  /// In zh, this message translates to:
  /// **'节点名称已更新'**
  String get settingsRenameNodeDone;

  /// No description provided for @settingsEditProfileBtn.
  ///
  /// In zh, this message translates to:
  /// **'编辑账号'**
  String get settingsEditProfileBtn;

  /// No description provided for @settingsEditProfileTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑当前账号'**
  String get settingsEditProfileTitle;

  /// No description provided for @settingsEditProfileEmptyErr.
  ///
  /// In zh, this message translates to:
  /// **'用户名不能为空'**
  String get settingsEditProfileEmptyErr;

  /// No description provided for @settingsEditProfileErr.
  ///
  /// In zh, this message translates to:
  /// **'更新账号失败：{error}'**
  String settingsEditProfileErr(String error);

  /// No description provided for @settingsEditProfileDone.
  ///
  /// In zh, this message translates to:
  /// **'账号信息已更新'**
  String get settingsEditProfileDone;

  /// No description provided for @settingsChangePassBtn.
  ///
  /// In zh, this message translates to:
  /// **'修改密码'**
  String get settingsChangePassBtn;

  /// No description provided for @settingsChangePassTitle.
  ///
  /// In zh, this message translates to:
  /// **'修改当前账号密码'**
  String get settingsChangePassTitle;

  /// No description provided for @settingsCurrentPassLabel.
  ///
  /// In zh, this message translates to:
  /// **'当前密码'**
  String get settingsCurrentPassLabel;

  /// No description provided for @settingsNewPassLabel.
  ///
  /// In zh, this message translates to:
  /// **'新密码（至少 8 位）'**
  String get settingsNewPassLabel;

  /// No description provided for @settingsConfirmPassLabel.
  ///
  /// In zh, this message translates to:
  /// **'确认新密码'**
  String get settingsConfirmPassLabel;

  /// No description provided for @settingsPassMinLenErr.
  ///
  /// In zh, this message translates to:
  /// **'密码长度至少需要 8 位'**
  String get settingsPassMinLenErr;

  /// No description provided for @settingsPassMismatchErr.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的新密码不一致'**
  String get settingsPassMismatchErr;

  /// No description provided for @settingsChangePassErr.
  ///
  /// In zh, this message translates to:
  /// **'修改密码失败：{error}'**
  String settingsChangePassErr(String error);

  /// No description provided for @settingsChangePassDone.
  ///
  /// In zh, this message translates to:
  /// **'密码已修改，其他设备会话已退出'**
  String get settingsChangePassDone;

  /// No description provided for @settingsResetPassBtn.
  ///
  /// In zh, this message translates to:
  /// **'重置密码'**
  String get settingsResetPassBtn;

  /// No description provided for @settingsResetPassTitle.
  ///
  /// In zh, this message translates to:
  /// **'重置 {username} 的密码'**
  String settingsResetPassTitle(String username);

  /// No description provided for @settingsResetPassErr.
  ///
  /// In zh, this message translates to:
  /// **'重置密码失败：{error}'**
  String settingsResetPassErr(String error);

  /// No description provided for @settingsResetPassDone.
  ///
  /// In zh, this message translates to:
  /// **'已重置 {username} 的密码'**
  String settingsResetPassDone(String username);

  /// No description provided for @settingsGatewayUpdateTitle.
  ///
  /// In zh, this message translates to:
  /// **'网关自更新'**
  String get settingsGatewayUpdateTitle;

  /// No description provided for @settingsGatewayApplyBtn.
  ///
  /// In zh, this message translates to:
  /// **'一键更新网关'**
  String get settingsGatewayApplyBtn;

  /// No description provided for @settingsGatewayIdleHint.
  ///
  /// In zh, this message translates to:
  /// **'点击「检查更新」获取最新 Release 网关更新包'**
  String get settingsGatewayIdleHint;

  /// No description provided for @settingsGatewayForceTitle.
  ///
  /// In zh, this message translates to:
  /// **'强制更新网关？'**
  String get settingsGatewayForceTitle;

  /// No description provided for @settingsGatewayForceDesc.
  ///
  /// In zh, this message translates to:
  /// **'当前仍有运行中的会话，强制重启网关会短暂断开连接（约 2 秒后自动恢复）。'**
  String get settingsGatewayForceDesc;

  /// No description provided for @settingsGatewayUpdateErr.
  ///
  /// In zh, this message translates to:
  /// **'网关更新操作失败：{error}'**
  String settingsGatewayUpdateErr(String error);

  /// No description provided for @settingsGatewayAutoTitle.
  ///
  /// In zh, this message translates to:
  /// **'闲时自动更新'**
  String get settingsGatewayAutoTitle;

  /// No description provided for @settingsGatewayAutoDesc.
  ///
  /// In zh, this message translates to:
  /// **'发现新版且所有节点连续 5 分钟无运行中会话时，自动拉取校验并重启生效。'**
  String get settingsGatewayAutoDesc;

  /// No description provided for @settingsGatewayAutoOnToast.
  ///
  /// In zh, this message translates to:
  /// **'已开启网关闲时自动更新'**
  String get settingsGatewayAutoOnToast;

  /// No description provided for @settingsGatewayAutoOffToast.
  ///
  /// In zh, this message translates to:
  /// **'已关闭网关闲时自动更新'**
  String get settingsGatewayAutoOffToast;

  /// No description provided for @sidebarBatchSelect.
  ///
  /// In zh, this message translates to:
  /// **'批量选择'**
  String get sidebarBatchSelect;

  /// No description provided for @sidebarSelectedCount.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 项'**
  String sidebarSelectedCount(int count);

  /// No description provided for @sidebarSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get sidebarSelectAll;

  /// No description provided for @sidebarDeselectAll.
  ///
  /// In zh, this message translates to:
  /// **'取消全选'**
  String get sidebarDeselectAll;

  /// No description provided for @sidebarSelectGroup.
  ///
  /// In zh, this message translates to:
  /// **'全选本组'**
  String get sidebarSelectGroup;

  /// No description provided for @sidebarDeselectGroup.
  ///
  /// In zh, this message translates to:
  /// **'取消本组'**
  String get sidebarDeselectGroup;

  /// No description provided for @sidebarDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get sidebarDone;

  /// No description provided for @sidebarBatchArchiveBtn.
  ///
  /// In zh, this message translates to:
  /// **'归档 ({count})'**
  String sidebarBatchArchiveBtn(int count);

  /// No description provided for @sidebarBatchDeleteBtn.
  ///
  /// In zh, this message translates to:
  /// **'删除 ({count})'**
  String sidebarBatchDeleteBtn(int count);

  /// No description provided for @sidebarBatchDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'永久删除 {count} 个会话？'**
  String sidebarBatchDeleteTitle(int count);

  /// No description provided for @sidebarBatchDeleteDesc.
  ///
  /// In zh, this message translates to:
  /// **'此操作将从磁盘永久清除所选会话记录与附件，无法通过「已归档」恢复。'**
  String get sidebarBatchDeleteDesc;

  /// No description provided for @sidebarBatchDeleteMore.
  ///
  /// In zh, this message translates to:
  /// **'……等共 {count} 个会话'**
  String sidebarBatchDeleteMore(int count);

  /// No description provided for @hubArchiveFailedFallback.
  ///
  /// In zh, this message translates to:
  /// **'归档失败'**
  String get hubArchiveFailedFallback;

  /// No description provided for @hubBatchArchivedToast.
  ///
  /// In zh, this message translates to:
  /// **'已归档 {count} 个会话'**
  String hubBatchArchivedToast(int count);

  /// No description provided for @hubBatchRestoredToast.
  ///
  /// In zh, this message translates to:
  /// **'已恢复 {count} 个会话'**
  String hubBatchRestoredToast(int count);

  /// No description provided for @hubBatchDeletedToast.
  ///
  /// In zh, this message translates to:
  /// **'已永久删除 {count} 个会话'**
  String hubBatchDeletedToast(int count);

  /// No description provided for @settingsInAppNotifySection.
  ///
  /// In zh, this message translates to:
  /// **'应用内通知'**
  String get settingsInAppNotifySection;

  /// No description provided for @settingsInAppTaskBannerTitle.
  ///
  /// In zh, this message translates to:
  /// **'非焦点任务完成横幅'**
  String get settingsInAppTaskBannerTitle;

  /// No description provided for @settingsInAppTaskBannerDesc.
  ///
  /// In zh, this message translates to:
  /// **'查看其他会话时，后台任务完成后在顶部弹出横幅并支持一键跳转'**
  String get settingsInAppTaskBannerDesc;

  /// No description provided for @settingsPreviewBtn.
  ///
  /// In zh, this message translates to:
  /// **'预览'**
  String get settingsPreviewBtn;

  /// No description provided for @bannerTaskCompleted.
  ///
  /// In zh, this message translates to:
  /// **'任务已完成'**
  String get bannerTaskCompleted;

  /// No description provided for @bannerViewBtn.
  ///
  /// In zh, this message translates to:
  /// **'查看'**
  String get bannerViewBtn;

  /// No description provided for @bannerPreviewSampleTitle.
  ///
  /// In zh, this message translates to:
  /// **'示例：后台代码分析与测试验证已完成'**
  String get bannerPreviewSampleTitle;

  /// No description provided for @hubSplitToHorizontalTip.
  ///
  /// In zh, this message translates to:
  /// **'切换为左右分屏'**
  String get hubSplitToHorizontalTip;

  /// No description provided for @hubSplitToVerticalTip.
  ///
  /// In zh, this message translates to:
  /// **'切换为上下分屏'**
  String get hubSplitToVerticalTip;

  /// No description provided for @hubSwapVerticalSplitTip.
  ///
  /// In zh, this message translates to:
  /// **'互换上下窗格位置'**
  String get hubSwapVerticalSplitTip;

  /// No description provided for @chatMsgForkShort.
  ///
  /// In zh, this message translates to:
  /// **'分叉'**
  String get chatMsgForkShort;

  /// No description provided for @chatMsgForkedToast.
  ///
  /// In zh, this message translates to:
  /// **'已分叉到新会话'**
  String get chatMsgForkedToast;

  /// No description provided for @chatMsgForkedSessionTitle.
  ///
  /// In zh, this message translates to:
  /// **'分叉会话'**
  String get chatMsgForkedSessionTitle;

  /// No description provided for @chatPlanReviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'计划审阅'**
  String get chatPlanReviewTitle;

  /// No description provided for @chatPlanProceed.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get chatPlanProceed;

  /// No description provided for @chatPlanProceeded.
  ///
  /// In zh, this message translates to:
  /// **'已继续'**
  String get chatPlanProceeded;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ja', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
