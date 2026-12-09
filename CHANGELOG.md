# Changelog

所有面向用户与运维的核心变更均按时间倒序记录在此文件中。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.0.0/)。

---

## [Unreleased]

---

## [2.6.3] - 2026-12-09

### Added
- **平板/宽屏双原生分屏工作台（`SplitWorkspaceHost`）**：
  - 宽屏与平板横屏支持一键开启双原生 `HomeScreen` 独立分屏，两栏可独立连接不同节点与会话。
- **全自动无头官方账号切换与远程重启桌面端 IDE**：
  - 新增 `AccountOAuthManager`（`/agent/account/oauth/start|complete|relay` 与 `/agent/engine/restart`）：在后台宽终端 PTY 中自动执行官方 `agy` `/logout` 与登录流程，通过会话级浏览器拦截垫片（Linux `xdg-open`/`gio` + Windows `rundll32_capture_v2.exe`）零弹窗捕获 OAuth 链接并校验登录态；
  - Windows 端重启 Antigravity IDE 时等待进程树彻底退出后经 `explorer.exe` 拉起新实例；
  - Linux / Steam Deck 端配额查询改用官方只读 `agy usage` 命令并注入无害垫片，消除后台刷新时的浏览器标签风暴，并修复切号后复用旧账号缓存的问题。
- **Agent Platform (Google Cloud) 识别与 Token 用量统计展示**：
  - 自动识别个人账户与 Agent Platform (GCP) 登录态，聚合统计输入、缓存读取、输出、思考输出与对话轮次（个人账户展示当日用量，Agent Platform 展示当日 + 累计总用量）。
- **节点写权限解锁终端/切号/重启 IDE + 设置页用户与权限管理 + 终端按需提权开关**：
  - 将远程终端、切号与重启 IDE 准入条件改为按节点写权限（`canWrite`）控制；
  - 设置页「节点控制」新增管理员专属「用户与权限管理」卡片，支持查看/新建用户、按节点调整「读 / 写 / 删 / 默认」权限及强制踢下线；
  - `install_windows_task.ps1` 新增可选 `-Elevated` 参数；Windows Node Agent 在管理员上下文运行时默认通过 `SaferCreateLevel(SAFER_LEVELID_NORMALUSER)` 降权启动标准用户 PowerShell，仅当管理员在终端顶栏手动开启「🛡 管理员」开关（`?elevated=1`）时才切入管理员终端。
- **代码块与远程终端选择复制增强**：
  - 对话内代码块改用 `highlight.parse` + `SelectableText.rich`，保留语法高亮并支持局部选择复制；
  - `TerminalPanel` 新增「复制 / 选文」视图与终端 `https://` 链接一键提取，Windows ConPTY 自动合并注册表最新 `PATH`。

### Fixed
- **修复同标签页退出或切换账号后 `HubState` 残留旧节点 ID 的问题**：
  - `HubController` 监听 `authControllerProvider`，在退出登录或切换用户时自动重置 `HubState`。

---

## [2.6.0] - 2026-12-08

### Added
- **Android 原生桌面小组件全家桶（含平板横屏三列自适应 & Canvas 多字体渲染）**：
  - 新增 5 款桌面小组件：`综合看板（4×7 竖屏 / 平板横屏三列）`、`极简时钟`、`紧凑双行时钟`、`今日日程` 与 `节点与配额`；
  - 采用 Canvas 1:1 离屏渲染 6 款时钟字体（DotGothic16、Outfit、Barlow Condensed、DM Serif Display、Space Grotesk、Quicksand）与融合像素中文字体（`fusion_pixel_12px`），搭配 `AlarmManager` 分钟级 `ACTION_CLOCK_TICK` 走分，在 ColorOS / MIUI 等第三方桌面稳定显示自定义字体；
  - 网关新增 `/api/v2/widget/summary`，聚合多节点在线状态、模型配额与关注会话（支持点击直达指定节点/会话），并支持通过可选环境变量 `AGY_WIDGET_ICS_PATH` 接入标准 `.ics`（iCalendar）本地日程文件；
  - 设置页新增「Android 桌面小组件」配置中心：支持时钟字体实时切换、固定最多 5 条关注会话、以及「后台保活 / 忽略电池优化」状态检测与一键跳转。
- **聊天区右侧 Prompt 快速定位条（Prompt Jump Rail）**：
  - 对话达 3 轮及以上时在右侧自动浮现定位条，支持桌面端鼠标悬停浮出预览卡片（Prompt 前 2 行 + 回复摘要 + `x of N` + 时间）与点击跳转，手机竖屏支持按住上下滑动（Scrubbing）松手跳转与左滑取消；
  - 长对话超过可视上限（手机 22 点 / 桌面 34 点）自动窗口压缩映射，顶部集成「更早历史」短竖条，跳转后触发柔和脉冲高亮。
- **跨会话全局历史正文搜索 & 会话内「搜更早历史」**：
  - 节点新增 `GET /agent/sessions/search`（支持 `include_archived` 与单会话 `session_id` 检索），`/messages` 接口新增 `include_step` 自动扩展加载目标历史区间；
  - 侧边栏搜索升级为「本地标题/工程即时过滤 + 300ms 防抖同步检索历史对话正文」，展示高亮摘要片段并支持切换「含已归档」，点击直接切换会话并精确定位到对应消息；
  - 会话内搜索栏新增「搜更早历史」按钮，突破默认最近 60 条 step 分页限制。
- **待发附件取消即自动清理服务端临时文件**：
  - 节点新增 `POST /agent/sessions/{sid}/uploads/remove`（含路径越界校验与幂等删除），待发附件栏点击「×」取消时自动清理刚上传的临时文件（含上传中取消的竞态补删）。
- **斜杠技能菜单（`/skill`）与自动化 Cron 倒计时**：
  - 输入 `/` 自动联想并展开可用 Skill；自动化面板实时计算并展示下次执行倒计时。
- **管理员远程全节点自更新 & QQ / Discord 多节点隔离通知路由**：
  - 网关新增 `/api/v2/admin/nodes/{node_id}/update/{status,apply}`，管理员可在「节点控制」远程查看并一键升级所有在线受控节点；
  - 外部通知网关新增 `notify_channels` 与 `notify_node_routes`（支持按节点路由至不同 QQ / Discord 接收目标）。
- **跟随系统主题 & 按需字体加载增强**：
  - 主题模式新增「跟随系统（`ThemeMode.system`）」，登录页同步适配主题强调色；Web 端支持从 `version.json` 动态解析版本号。

### Fixed
- 修复桌面小组件在 3x/3.5x 屏幕下离屏 Bitmap 总体积超过 Android Binder 1MB 上限导致静默丢弃更新的问题（文本 `1.25f` / 时钟 `1.65f` 倍率上限 + `bmp.density` 1:1 校准 + 裁剪空白边距）。
- 将小组件刷新改为同步直推 `AppWidgetManager.updateAppWidget`，消除广播延迟与 `onUpdate` 递归重入，扩大刷新按钮热区至 `34dp` 并明确展示同步失败原因。

---

## [2.5.0] - 2026-12-06

### Added
- **官方模型矢量图标与精简短名**：
  - 新增 `ModelBrandIcon` 矢量绘制组件，替换原有的 Emoji 图标，清晰呈现 Gemini 四色星标、Claude 星芒与 GPT 图标；
  - 底栏模型胶囊切换为精简短名（如 `Neon`、`Carbon`、`Opus 5.5`、`Pro 3.1`），不挤占手机端空间，列表内保留完整官方名称。
- **会话内执行模式与思考强度控制（含 Orchestrator）**：
  - 将「执行模式（自动 / 接受编辑 / 规划模式）」与「思考强度（默认 / 低 / 中 / 高 / 最高）」整合进模型选择面板顶部，不新增底栏按钮；
  - 后端 `IdeEngineProvider`（`thinkingLevel` / `conversationalPlannerMode`）与 `CliEngineProvider`（`--mode` / `--effort`）双端透传。
- **`@` 提及联想与 `/` 斜杠工作流菜单**：
  - 输入框输入 `@` 自动联想本轮变更文件、工作区文件与历史会话；
  - 输入框开头输入 `/` 自动弹出精选斜杠工作流（`/grill-me` 访谈对齐、`/learn`、`/plan`、`/goal`、`/review`），点击即展开。
- **IDE 原生 `/rewind` 对话回退**：
  - 接入 `GetRevertPreview` 与 `RevertToCascadeStep`，支持在消息操作栏点击「回退」预览受影响代码文件，并自由选择「仅回退对话（保留代码）」或「回退对话并撤回代码修改」。
- **节点能力面板与原生远程 OAuth 登录**：
  - 侧边栏新增「节点能力」入口，查看当前节点实时 MCP 状态/工具数（IDE 端支持开关与刷新重连）、已装插件及可搜索 Skills；
  - 新增统一远程 OAuth 授权流程（MCP 粘贴授权码模式 + Google Workspace 插件严格受限 `127.0.0.1/callback` 安全转发），并同步接入聊天 `<plugin-card>` 富显示卡片的「远程登录授权」按钮。
- **私有仓库自更新支持**：
  - `NodeSelfUpdater` 支持通过 `AGY_GITHUB_TOKEN` / `GITHUB_TOKEN` 环境变量注入临时 HTTP Basic 认证头拉取私有仓库更新，为仓库转 Private 后继续远程自更新铺路。

### Fixed
- 修复模型选择器内 Claude 配额不随抽屉刷新同步（`GetCascadeModelConfigData` 返回陈旧 100%）的问题，改为实时对齐抽屉真实配额（`GetUserStatus`）。
- Markdown 多列表格改用 `IntrinsicColumnWidth()` 与横向滚动条，修复手机端竖排挤压不可读的问题。
- 执行过程折叠卡片在运行中也默认折叠（保留点击展开与交互提问自动展开），避免过程步骤刷屏。
- 侧栏「按活跃」视图移除「已置顶」分组（置顶仅在「按项目」视图生效）；上下文圆环 `/compact` 入口限定仅 CLI 节点展示。

---

## [2.4.8] - 2026-12-06

### Added
- **上下文容量原生圆环与明细弹窗（IDE + CLI 双端）**：
  - `IdeEngineProvider` 通过 `GetCascadeTrajectoryGeneratorMetadata`（支持 `generatorMetadataOffset` 增量拉取与 2.5s 缓存）读取 `contextWindowMetadata` 与单轮 `usage`；`CliEngineProvider` 只读解析 `conversations/<sid>.db` 中的 `gen_metadata` protobuf 记录；
  - 前端在输入框发送按钮旁新增 20px 官方原生极简圆环（三档状态色、桌面端悬停提示），点击展开多段占比条、中文化分类明细（保留英文原名供后续英文模式复用）、上轮输入/缓存/输出统计及一键 `/compact` 入口。
- **成员节点版本与自更新权限**：
  - 放开普通成员在已授权可写且非网关本机（`is_local=False`）节点上查看版本状态与触发自更新的权限；网关宿主机节点（`is_local=True`）仍严格限定仅管理员可更新。
- **原生 IDE `/btw` 旁路提问与临时会话隐藏**：
  - IDE 端 `/btw` 切换为原生 `StartCascade(CORTEX_TRAJECTORY_TYPE_SIDE_QUESTION)` + `DeleteCascadeTrajectory` 流程，并过滤临时 `/btw` 会话。
- **OS 与执行引擎解耦（Windows/Linux × IDE/CLI）**：
  - `AgentConfig` 新增 `engine`（`auto | ide | cli`）并将 `platform` 放宽支持 `linux`，`server.py agent` 新增 `--engine` 参数；
  - `IdeEngineProvider`（`WindowsEngineProvider`）支持 Linux `~/.config/Antigravity/app_storage.json`、`/proc/{pid}/exe` 与 `PATH` 自动探测，`CliEngineProvider`（`DeckEngineProvider`）支持 Windows 原生 `agy.exe` 探测；
  - `/internal/health` 与网关 `NodeStatus` 补充 `engine`、`os`、`engine_status`、`engine_message`，支持零开销 CLI 鉴权失败感知（`auth_required` / `missing_binary` / `invalid_binary`）。
- **网关节点热管理与公网隧道适配**：
  - 公网 HTTPS 隧道节点未显式配置探测超时时自动采用 `5.0s`；
  - 新增管理员节点热管理接口 `PUT/DELETE /api/v2/admin/nodes/{node_id}` 与 `GET /api/v2/admin/nodes?include_all=true`，支持原子写回 `gateway_config.json`、并发迭代快照保护、协议白名单及本机 `is_local` 防护。

### Fixed
- **修复「执行过程」折叠卡片展开空白**：`MessageCard` 空消息早退条件补齐 `msg.toolCalls.isEmpty` 与 `msg.thinking.trim().isEmpty` 判断，解决纯工具调用步骤在展开后不可见的问题。
- 修复 `ask_btw` 清理逻辑误调不存在的 `delete_session` 导致临时会话长期残留的问题，并增加 `request-id` 归属校验以消除并发新建会话被误删的竞态。
- 修复 `DeckEngineProvider` 在 Windows 下 `start_new_session` / `os.killpg` / `systemd-run` 的跨平台兼容问题，显式拦截 `.cmd`/`.bat` 包装器，并在 `default_power_executor` 改用真实宿主机 OS 判定电源指令。

---

## [2.4.7] - 2026-12-04

### Added
- **移动端与 Web 端多选上传**：
  - `PlatformBridge.pickFiles` 底层切换至 `FilePicker.pickFiles(...)`，支持手机/平板端与桌面端一次多选多张图片或多份本地文件，Web 端同步放开多图粘贴与多文件拖拽；
  - `HomeScreen` 对多选附件通过 `Future.wait` 并发上传并弹出汇总轻提示，避免连续 Toast 遮挡输入框。

### Fixed
- **Deck 绑定账号实时同步**：
  - `DeckEngineProvider._read_account_email_sync` 改为优先扫描最新 `agy` CLI 日志（`log/cli-*.log` / `cli.log`）中的 `applyAuthResult: email=...` 并脱敏返回，再回退旧 `google_accounts.json`，并在 `fetch_quota(force=True)` 执行 `/quota` 后重新读取，解决切换 Deck 账号后配额刷新但账号显示不更新的问题。
- **Deck 默认目录归属与新建交付物绑定**：
  - 后端过滤 `default-cli-project` / `CLI Project` 伪项目名及节点主目录路径，Deck 选「默认目录 (scratch)」新建对话统一归入通用会话（`general_sessions`），保留真实子目录项目归属；
  - 延长 `DeckEngineProvider.create_session` 探测新建 `brain/<sid>` 的等待上限（最多 10 秒，命中即返）及前端匿名新建绑定轮询（15 次），解决新建默认目录对话错入 `CLI Project` 或停留在假 ID `creating:...` 导致交付物/生成文件不可见的问题。

---

## [2.4.6] - 2026-12-03

### Added
- **Native App 长驻登录态与离线容错**：
  - 网关区分 `flutter-native` 与 Web 会话：Native App 刷新采用 365 天滑动有效期且免轮换（防止弱网重试丢失凭证），Web 端复用检测仅吊销非 Native 会话，不再连坐踢掉手机/平板 App；
  - 前端 `PlatformTokenStore` 持久化 `access_token` 与 `UserProfile` 缓存，`AuthController.restoreSession` 在冷启动遇到网络或网关瞬断时保持已登录状态。
- **Android 平板自由浮窗 / 多窗口适配（联想 ZUI 等）**：
  - `AndroidManifest.xml` 显式声明 `resizeableActivity="true"`、`<layout>` 自由窗口默认/最小尺寸及 `android.supports_size_changes="true"`，移除 `taskAffinity=""` 以兼容 ZUI 自由小窗调度。

### Improved
- **事件流 WebSocket 建连与推送速度优化**：
  - Gateway WS 握手并行化与早期帧保序缓冲；Agent `/agent/ws/events` 支持查询参数免 RTT 预订阅与自适应轮询（`0.1s` 活跃 / `0.4s` 空闲）；
  - 前端预订阅去重、亚秒级退避重连（`500ms` 起步）、Web `online` 事件恢复监听及冷启动并行预连复用。
- **对话切换滚动定位记忆与代码清理**：
  - 按会话记忆上次阅读位置（新进入默认底部，避免跳到中间不明位置）；清理废弃 `new_session_dialog.dart` 与冗余导入。

---

## [2.4.5] - 2026-12-02

### Added
- **右侧工作区「顺便问 (`/btw`)」旁路提问**：
  - 桌面端右侧工作区新增「顺便问」页签（移动端支持弹窗），在主输入框发送 `/btw <问题>` 或直接在旁路面板提问时，不打断主对话、不进发送队列、不写入主会话历史；
  - 后端新增 `POST /agent/sessions/{sid}/btw`（网关通用代理自动透传），自动读取当前会话最近上下文通过临时会话/无状态 CLI 获取简明回答，并在完成后自动清理临时会话，不留历史垃圾记录；
  - 支持连续追问、清空记录以及一键将旁路回答填入主输入框。

---

## [2.4.4] - 2026-12-02

### Added
- **空白窗口新建对话体验（与桌面版一致）**：
  - 点击「+ 新建会话」或项目旁 `+` 不再弹出受限的纯文本弹窗，而是直接切入空白新对话草稿窗口，提供项目/工作区切换与执行模式胶囊，直接使用完整输入坞；
  - 支持在空白新对话中直接插入图片、粘贴截图、拖拽文件并实时预览缩略图，发送首条消息时自动完成会话创建与发送（未发送不产生空会话）。

### Fixed
- **运行中执行过程保持实时展开**：
  - 修正当前仍在运行的回合内中间步骤被提前收起的问题：运行中过程保持实时展开（且过程步骤不乱出时间戳与复制按钮），回合完成后再自动收起为「执行过程」折叠卡片；并加固折叠头部的 `Material` + `InkWell` 点击热区。
- **登录会话稳定性加固（防止等待结果期间意外掉线）**：
  - 前端 `ApiClient.tryRefreshSessionDetailed` 区分明确鉴权失效（`401/403`）与网络超时/断网/`5xx` 瞬时故障，后者不再清空本地凭证或踢回登录页；
  - `HomeScreen` 增加 10 分钟周期及切回前台的静默预刷新保活，网关默认 `access_token_ttl_seconds` 提升至 `7200`（2 小时）。

---

## [2.4.3] - 2026-12-02

### Added
- **中间过程聚合折叠与消息时间戳**：
  - 同回合内最终回答之前的思考、过渡说明与工具调用自动聚合为可折叠的「执行过程」卡片（已完成默认收起，运行中/命中搜索/含审批或提问时自动展开），仅在最终完整回答底部保留耗时、时间戳与复制按钮；
  - 用消息时间戳替代原本明面展示的模型名称，模型信息改为时间戳 Tooltip / 点击轻提示。
- **Discord Webhook 在线热配置与教程**：
  - 网关新增管理员接口 `PUT /api/v2/notifications/config`，支持实时更新与原子写回 `gateway_config.json`；
  - 「设置 → 网络与通知」新增 Discord/ntfy 状态徽章、脱敏预览、URL 与阈值设置、发送测试通知及可折叠的 5 步配置教程；
  - 补齐 `User-Agent` 与 `discordapp.com` 域名规范化，避免触发 Discord/Cloudflare 拦截。
- **配额脱敏账号展示与强制刷新**：
  - 支持展示当前节点已登录账号的脱敏标识（`account_masked`），刷新按钮支持 `?force=true` 绕过缓存实时拉取。

### Fixed
- **配额系列跟随与 Deck 模型切换粘性**：
  - 侧边栏左上角总额度条改为跟随当前选中模型系列动态计算，不再固定只显示 Claude 额度；
  - 修复 Deck CLI 会话切换模型仅下一句生效问题，实现按会话持久化并沿用所选模型。
- **PWA 启动页防卡屏加固**：
  - 自动清理旧版 Service Worker、加入首帧轮询兜底以及加载超时/报错后的一键刷新重试自愈。

---

## [2.4.2] - 2026-11-30

### Fixed
- **修复 Markdown 正文丢字体回退链与排版过松问题**：
  - `MarkdownMessageBody` 改为基于 `baseSheet = MarkdownStyleSheet.fromTheme(theme)` 派生 `p`/`h1`/`h2`/`h3`/`strong`/`em`/`a`/`listBullet`/`blockquote`/`tableHead`/`tableBody`，保留全局 `Inter` + CJK 双字体回退链；
  - 收紧正文字号至 `13.5`、行高至 `1.52`，并设置 `blockSpacing: 8.0` 与 `listIndent: 18.0`，对齐原型紧凑阅读质感；
  - 行内 `code` 与 `CodeBlockWidget` 代码块在 `AgyMono` 回退链末尾追加主题 CJK 字体，确保中英混排代码与行内标签样式一致。

---

## [2.4.1] - 2026-11-30

### Added
- **中/日主语言与英文次语言字体隔离**：
  - `AppFonts` 与 `ThemeState` 拆分为 `cjkFont`（系统默认、霞鹜文楷、思源宋体、BIZ UDP Gothic、Shippori Mincho）与 `latinFont`（默认 `AgyInter`、`AgyMono`、系统无衬线），应用启动挂载节点后自动预加载远端字体，代码块、路径与 Diff 统计固定使用 `AgyMono`（`JetBrains Mono`），设置页拆分为主/次语言双选择器并兼容旧 `app_font_id` 配置。
- **右侧工作区新增「评审」选项卡**：
  - 宽屏工作区升级为三段式切换栏（`文件与预览` / `评审` / `远程终端`），新增 `ChangeReviewSheet(isEmbedded: true)` 嵌入式 Diff 评审模式；桌面端点击输入坞「审查变更」、本轮变更气泡或工具调用 Diff 胶囊直接切入右侧工作区「评审」页签，窄屏保留底部弹窗。
- **Artifacts 交付物智能过滤与摘要展示**：
  - 后端 `list_session_artifacts` 排除 `scratch/`、`browser_sandbox/`、`*.metadata.json`、`.resolved*` 快照、压缩包与 `userFacing: false` 临时产物，并解析同级 `.metadata.json` 中的 `summary` 与 `artifact_type`；
  - 前端 `SessionArtifactsSheet` 新增交付物类型徽章与摘要展示，桌面端点击文本预览自动关闭弹窗并在右工作区展示。

### Changed
- **桌面工作台视觉 1:1 精细校准与移动端顶栏精简**：
  - 侧边栏移除「新建会话」右侧 `N` 角标，将 `AGY Remote` 左侧图标改造为可按需展开的全局搜索按钮，保留节点/配额卡控制按钮与可折叠多模型详细配额；
  - 移动端（`< 900px`）`AppBar.actions` 移除顶栏节点切换按钮释放标题空间（节点切换收敛至侧边抽屉）；
  - 修复 `SessionChangesBar` 嵌入式底栏中「审查变更」按钮未贴右对齐的问题，优化 Markdown 表格细线边框与「回到底部」按钮悬停位置；
  - 新增 `ThemeState.buildCompactTextTheme` 统一归零 Material 3 默认字间距（消除 `bodyLarge`/`bodyMedium`/`bodySmall`/`labelSmall` 额外的 `0.25–0.5` 字距扩张）并对齐 Markdown 正文/代码字距。

---

## [2.4.0] - 2026-11-30

### Changed
- **前端界面与视觉层级完全重构（全新桌面三栏工作台）**：
  - **三层视觉色阶体系**：重构 `AppColors` 及 `web/index.html` 启动过渡色，深色模式采用 **Graphite Ink**（`darkRail #0D1014` / `darkBg #13171D` / `darkSurface #181D25` / `darkCard #1E242E`），浅色模式采用 **Crisp Gallery Stone**（`lightRail #F2F4F7` / `lightBg #FFFFFF` / `lightSurface #F7F9FB`），以细腻材质明度差与高对比边框确立侧栏、主阅读区与浮层卡片的视觉层级；
  - **全高无遮挡三栏桌面工作台**：宽屏（`>= 900px`）取消传统全局 AppBar，左侧会话轨（`280px`）、中央对话流（`780px` 专注阅读列）与右侧工作区从 `y = 0` 全高贯通，顶栏统一 `54px` 高度；移除顶栏与侧栏重复的主题切换和设置入口，收敛为会话标题、所属项目、站内搜索、产物与统一的「工作区」开关，并在滚动后浮现细分隔线；右侧工作区采用分段切换栏（文件预览 / 远程终端）；
  - **侧边栏常驻轨与保留可展开多模型配额**：桌面常驻侧栏新增 `54px` 品牌头与侧栏收起/展开控制，「新建会话」升级为强调色主按钮，选中会话新增左侧强调指示条；底部配额模块完整保留点击展开多模型详细配额（5h / 周额度进度条、重置时间与刷新）；
  - **悬浮聚焦输入坞与移动端零破坏兼容**：重构 `BottomInputBar` 为带聚焦强调边框与轻微桌面阴影的圆角输入坞；`< 900px` 移动端与 PWA 继续保持轻量 AppBar 与抽屉交互。

### Added
- **网关 ntfy 推送通知支持**：
  - `GatewayConfig` 新增 `ntfy_url`、`ntfy_token`（Bearer 鉴权）与 `ntfy_nodes`（按节点过滤推送列表，留空默认推送全部在线节点）；
  - `DiscordNotificationMonitor` 支持 Discord 与 ntfy 双渠道独立或同时启用，通过 ntfy JSON 发布接口发送精简三行状态通知（仅推送状态、标题与节点/耗时，不泄露 AI 回复正文），并按完成（`priority=3`）、审批/`ask_question` 超时（`priority=4`）与异常中断（`priority=5`）分级推送；
  - `/api/v2/notifications/status` 新增 `ntfy_configured`、`ntfy_nodes` 字段，`/api/v2/notifications/test` 同步支持对所有已启用渠道发测试通知。

### Fixed
- **修复 Steam Deck CLI 误报 `error: interrupted` 问题**：
  - `DeckEngineProvider` 增加主动停止进程追踪与异步完成竞争保护，过滤主动打断或新任务已接管时旧进程退出产生的伪 `error: interrupted` 错误卡片，并自动剥离无害的 `--mode auto` 账户提示与兜底绑定延迟创建的会话目录。

---

## [2.3.8] - 2026-11-29

### Added
- **会话原生重命名与永久删除链路**：
  - Node Agent 新增 `POST /agent/sessions/{sid}/rename`，Windows 节点优先调用 `ConversationService/UpdateConversation` 修改标题并兼容写入 `annotations/<sid>.pbtxt`；归档/召回与删除同步支持原生接口及 `purge_disk=true` 本地清理。
- **英日开源字体按需托管**：
  - `AppFonts` 新增 `Inter 英文`（`Inter-Regular.ttf`）、`BIZ UDP 黑体`（`BIZUDPGothic-Regular.ttf`）与 `日文明朝体`（`ShipporiMincho-Regular.ttf`）三款免费商用静态字体，延续零包体按需加载方案并补齐日语回退链。

### Changed
- **会话长按 / 三点完整操作菜单重构**：
  - 移除会话条目右下角易误触的小置顶与归档图标：手机端通过长按唤起大触控区底部菜单，Web/平板端在首行右侧展示单一 `⋮` 更多菜单；
  - 双端统一提供「重命名」「置顶/取消置顶」「复制标题 / 复制会话 ID」「归档」「删除（红色确认永久删除）」完整功能，并按写/删权限精确控制。
- **聊天消息列表正向流式布局与智能滚动**：
  - 新增 `chat_scroll_policy.dart` 并重构聊天主列表为正向流式布局（`reverse: false`）：自己发消息后平滑滚至底部；收到新 AI 回复或流式输出变长时不再强行拽到最底部，而是停留在新消息开头；
  - 向上翻看历史时不打断阅读，右下角提示「有新消息 ↓」点击直达新消息开头；顶部「加载更早消息」与站内搜索同步适配位置锚定。

---

## [2.3.7] - 2026-11-28

### Added
- **Antigravity 原生 Automations 自动化管理**：
  - Node Agent 直接对接 `~/.gemini/config/sidecars/*/sidecar.json`、`~/.gemini/config/config.json` 与 `~/.gemini/antigravity/sidecar_data/*`，提供自动化列表、启停切换、立即运行、历史会话跳转、调度日志查看与新建/编辑/删除接口；
  - 侧边栏「新建会话」正下方新增原生风格「自动化」入口及 `AutomationsPanel` 看板。
- **侧边栏分组切换（按项目 / 按活跃）**：
  - 新增 `SidebarPrefsController` 持久化分组偏好，支持在「按项目」与「按活跃」（运行中 / 已置顶 / 今日 / 近 7 天 / 更早）视图间一键切换。
- **桌面端同步会话归档与召回**：
  - 归档/恢复会话同步写入 `~/.gemini/antigravity/annotations/<sid>.pbtxt` 的 `archived` 状态与时间戳；新增 `GET /agent/sessions/archived` 与 `POST /agent/sessions/{sid}/restore`；
  - 侧边栏会话删除图标统一为归档语义，并在底部新增「已归档」入口与 `ArchivedSessionsDialog`（支持搜索、查看与一键召回）。
- **多格式文件预览增强（HTML / `<agent-embed>` / PDF / Office）**：
  - Web 端新增安全沙箱 `WebEmbedFrame`（`<iframe sandbox="allow-scripts">` + 主题 CSS 变量注入），支持 `.html`/`.htm` 交互预览、源码切换与刷新，非 Web 端提供浏览器打开与源码查看兜底；
  - `MessageCard` 新增 `<agent-embed>` 解析并渲染 `AgentEmbedCard` 交互预览卡片；
  - Web 端支持 PDF 同源内嵌预览；
  - Node Agent 新增纯标准库 Office 解析器（`.docx` / `.xlsx` / `.pptx` → Markdown）及 `GET /agent/files/preview`，前端复用 `FileViewerSheet` 只读渲染表格与正文并保留原文件下载。

### Changed
- **侧边栏底部精简与响应式 5 分类设置页重构**：
  - 将侧边栏底部精简为「已归档」与单行底栏（左侧头像+用户名直达账号设置，右侧主题切换与设置入口），手机窄屏同步隐藏 AppBar 右上角冗余的主题与设置按钮；
  - 抽出独立的响应式 `SettingsView`：宽屏（≥ 720px）为居中分栏弹窗，手机端为全屏两级页（一级分类菜单带实时摘要 → 二级详情页），拆分为「外观与显示」「消息与输入」「节点控制」「连接与通知」「账号与关于」5 大分类，并将原英文 `'Input Box'` 全面中文化。

---

## [2.2.0] - 2026-11-25

### Added
- **任务执行耗时显示与实时正计时**：
  - 新增 `DurationUtils`（`formatTaskDuration` / `formatLiveElapsed` / `computeTurnDurationsByMsgIdx`），基于日志原生 ISO 时间戳精确计算每轮总耗时，在每轮末尾 AI 回复左下角展示 `耗时 1m 24s`；
  - 思考/运行指示器升级为每秒刷新的 `_LiveThinkingIndicator`（`正在思考并执行... · 01:24`）。
- **Discord Webhook 离线通知卡片**：
  - 网关新增 `DiscordNotificationMonitor`（在 `gateway_config.json` 统一配置 `discord_webhook_url`）：当无活跃 WebSocket 客户端订阅该会话且运行满 15 秒完成或异常中断时发送红/绿 Embed 卡片；当出现 `ask_question` 交互且超过 10 秒未响应时强制发送黄色 Embed 提醒；
  - 新增 `GET /api/v2/notifications/status` 与管理员专用 `POST /api/v2/notifications/test`，并在客户端「通用设置」弹窗内展示启用状态与「发送测试通知」入口。
- **快捷指令抽屉（`+` 号菜单）**：
  - 新增 `QuickCommandsController` 与 `QuickCommandsSheet`，保留输入框上方极简空间的同时在 `+` 号菜单提供「快捷指令」入口，预置常用开发协同话术并支持本机自由新增、编辑、删除与恢复默认，点按填入或右侧一键直发。
- **弱网离线发信暂存与重连自动补发**：
  - 新增 `OfflineOutboxStore` 与 `OfflineOutboxBar`：纯文本指令在节点离线或遭遇网络超时/502-504 异常时自动持久化进入本机待发区并在输入框上方展示琥珀色可展开提示条（支持编辑、撤回、手动重试），WebSocket 重连或前台恢复在线时按 FIFO 顺序自动补发（含附件消息保留附件不丢弃）。

### Fixed & Hardened
- **修复 Windows 独立计划任务下新建会话报 `ANTIGRAVITY_LS_ADDRESS is not set` 错误**：
  - `WindowsEngineProvider._discover_hub_sync()` 升级为按 `mtime` 排序并优先校验本地 TCP 端口存活，避免命中历史残留的僵尸 `hub_*.json`；
  - 调用 `language_server.exe agentapi`（新建会话与发消息回退）时自动注入 `ANTIGRAVITY_LS_ADDRESS` 与 `ANTIGRAVITY_CSRF_TOKEN` 环境变量。
- **彻底解决 `ask_question` 移动端提交死锁问题**：
  - 前端 `_AskQuestionCard` 提交交互选项改为专用直发链路（强制 `deliveryMode: 'immediate'` + `interrupt: true`），不再误入运行中会话的待发队列；
  - 后端 `SendMessageRequest` 与 `POST /agent/sessions/{sid}/messages` 新增 `interrupt` 标志：当会话处于运行挂起态时，Windows/Deck 均先干净停止悬空等待中的 `ask_question` 调用，随后立即注入 `[选择回复]` 继续执行。

---

## [2.1.3] - 2026-11-24

### Added
- **项目旁运行状态呼吸灯提示**：
  - `QuotaDrawer` 在折叠/展开的项目标题旁新增动态绿色呼吸灯（`_ProjectBreathingDot`），当该项目内存在运行中的会话时持续呼吸闪烁，存在 2 个及以上运行中会话时同步显示数量角标，无需点开项目即可一眼察觉活跃任务。

### Fixed & Hardened
- **修复长回复被 `<truncated N bytes>` 腰斩截断的问题**：
  - `BaseEngineProvider.get_transcript_path()` 与 `SessionEventHub` 实时监听流改为优先读取无损完整版 `transcript_full.jsonl`（旧会话无该文件时自动回退 `transcript.jsonl`），解决单条 AI 回复超过约 4KB 时因读取紧凑日志而丢失中间段落的问题；
  - `SessionEventHub` 新增监听路径切换时的 `step_index` 无缝衔接与多块回溯行尾偏移计算，并在聊天流工具胶囊解析时限制超长内联文件字符串体积。
- **多节点离线缓存死锁修复与实时状态同步**：
  - `HubController` 新增 `refreshNodes()` 并发去重刷新接口：在 WebSocket 断线重连/意外断开、App 从后台恢复、打开侧边栏、打开顶部节点切换菜单以及 60 秒轮询时自动向网关刷新各节点最新在线状态；
  - `switchNode()` 在遇到本地缓存显示离线或缺失的节点时，先向网关实时重探一次后再判断能否切入，消除远端主机重启上线后必须退出重新登录才能恢复连接的死锁问题；
  - 侧边栏 `目标控制主机` 标题栏新增手动刷新按钮，且点击当前处于断线/离线状态的节点也会触发重探与 WS 重连。
- **全盘代码质量与安全加固**：
  - 在 `AndroidManifest.xml` `<queries>` 中补充 `android.media.action.IMAGE_CAPTURE`，确保 Android 11+ 设备拍照上传 `resolveActivity` 可正常识别系统相机；
  - 服务端沙箱敏感文件黑名单新增 `key.properties`、`*.jks`、`*.keystore`、`*.pfx`、`*.p12` 拦截；
  - 网关登录限流增加 `_resolve_client_ip`，仅对本地回环代理（`127.0.0.1` / `::1`）信任 `CF-Connecting-IP` 与 `X-Forwarded-For`；
  - 修复 `HubController.switchNode` 切换节点时遗漏清理 `sessionQueue` 状态的问题；
  - 统一后端 `__version__`、`pyproject.toml` 与网关/节点 FastAPI 版本号源。

---

## [2.1.2] - 2026-11-24

### Added
- **每轮对话内嵌 Diff + 底部最新修改并存**：
  - 后端 `/agent/sessions/{sid}/changes` 新增 `turns`（按轮次聚合的轻量变更列表）及 `turn_id` 精确筛选参数。
  - 前端在每轮产生文件修改的 AI 回复末尾自动内嵌 `本轮修改` 可展开卡片（对齐桌面端 Antigravity 风格），同时保留底部 `最新修改` 常驻栏与单步工具胶囊跳转；`ChangeReviewSheet` 支持 `单步 #N` / `本轮修改` / `最新修改` / `全部修改` 四档范围自由切换。
- **工作区音视频免预缓存流播与系统相册联动**：
  - `FileUtils` 新增常见视频/音频格式识别与彩色图标区分，`WorkspaceFilePickerDialog` 新增音视频播放入口。
  - Android 原生层（`MainActivity.kt`）新增 `openRemoteMedia` 直接拉起系统视频/音乐播放器流式播放（无需提前下载整个文件）；图片应用内缩放弹窗支持一键拉起系统相册。
- **LaTeX 数学公式转 Unicode 渲染**：
  - 新增 `LatexMathConverter`，在 Markdown 渲染前将行内（`$...$`、`\( ... \)`）与块级（`$$...$$`、`\[ ... \]`）数学公式转译为标准 Unicode 符号与上下标（如 `$\min$` $\rightarrow$ `min`、`$\ge$` $\rightarrow$ `≥`、`$x_1$` $\rightarrow$ `x₁`），自动跳过代码块与货币数字并防止未转译下划线被误解析为斜体。
- **iOS PWA 专属打磨与 SE3 小屏适配**：
  - 生成 `180×180` 24-bit 纯白底 `apple-touch-icon.png` 及全套 iOS 原生 `AppIcon` 图集，修复透明背景在 iOS 主屏幕被染黑的问题。
  - 优化 `web/index.html` 与 `manifest.json`：加入系统明暗双态自适应启动过渡屏、`viewport-fit=cover`、`overscroll-behavior: none`，放开 `orientation: any` 旋转限制，并修复 iOS Safari 异步外链打开被弹窗拦截与 `SessionChangesBar` / 范围切换栏在 `375px` 窄屏下的溢出问题。

### Changed
- **单架构 APK 流水线与版本递增基线**：
  - 简化 `.github/workflows/build-android.yml`，移除多余的 `build_universal` 勾选项并只构建 `android-arm64` 单一 APK。
  - 将 `pubspec.yaml` 版本基线升级至 `5000+`，跨越历史 `--split-per-abi` 的 `2000` 版本号偏移量，确保持续覆盖安装升级不提示降级冲突。

### Fixed & Hardened
- **Windows 映射网络驱动器路径兼容**：修复 `RootRegistry` 在调用 `Path.resolve()` 后将 RaiDrive 等映射盘符（如 `Z:\`）改写为 `\\RaiDrive-Tetra\WebDAV\` 导致客户端路径前缀匹配失败的问题（内部保留真实路径解析与安全校验，对外清单保留客户端原始盘符）。

---

## [2.1.0] - 2026-11-23

### Added
- **Android 原生系统下载器接管**：集成 `DownloadManager` 托管后台下载（支持漫游网络与通知栏进度展示，并修复同步极速失败弹窗卡死与取消令牌）；文件签名票据 TTL 由 60 秒延长至 600 秒。
- **Android 平板与宽屏响应式布局**：新增 `ResponsiveLayout`，在 `>= 900dp` 宽度屏幕启用可折叠常驻左侧栏、`840px` 居中阅读列、`1080px` 工作区抽屉宽度与横屏紧凑输入栏。
- **品牌自适应图标**：绘制并校准了垂直视觉重心的无阴影 Google 四色几何 `A` 图标（适配 Android Adaptive Icon、Web Favicon 与 PWA）。
- **智能初始会话选择与 Diff Scope**：进入节点优先自动打开运行中会话（无则选最近修改活跃会话）；工作区根目录同步时预注册 SQLite 内全部 `workspace_uris`；前端 `file:///` 路径与 `#L...` 行号锚点解析加固。
- **Tier-2 原生能力与极简重构**：支持系统分享接收（Share Target）、系统相机直拍、前台任务运行状态常驻通知与后台完成/`ask_question` 震动提醒、4 款自托管按需字体加载及侧边栏会话置顶独立分组。

---

## [2.0.0] - 2026-11-23

### Added
- **架构重构（Edge Gateway + 无状态 Node Agent）**：废弃 v1.x 单体脚本服务端，全面解耦为独立 Gateway 与多租户受控 Agent；支持 `scrypt` 密码哈希、登录防爆破、HttpOnly Cookie + Bearer 双通道 Token 刷新复用检测、HMAC-SHA256 防重放内网签名。
- **实时与只读边界重构**：引入基于字节偏移量的 Per-Connection `SessionEventHub`、官方 `conversation_summaries.db` 严格只读（`?mode=ro`）、Connect-RPC 与 PGID 真实打断。
- **桌面级工作区协同**：新增会话变更 Diff & Comment 逐段评审、多 Git 仓库 `uncommitted / HEAD` Diff、受控文本轻编辑（带 `mtime` 冲突保护）、持久化每会话消息队列、任务步骤进度栏、工具调用输入输出详情、Artifacts 浏览器与 6 套 Catppuccin / Nord 明暗双模式主题。

---

## [1.3.7] 及早期版本 - 2026-11-22 ~ 2026-11-23

- 完成早期 Windows 守护进程重连、跨节点配额同步、侧边栏折叠配额胶囊卡片（v1.3.5）、会话切换防黑屏修复（v1.3.6）及基础 Flutter Web/Mobile 控制闭环。
