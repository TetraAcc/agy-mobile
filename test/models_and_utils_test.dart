import 'dart:io';

import 'package:agy_remote/core/config/app_update_service.dart';
import 'package:agy_remote/core/config/session_cache_store.dart';
import 'package:agy_remote/core/platform/android_native_bridge.dart';
import 'package:agy_remote/core/platform/platform_bridge.dart';
import 'package:agy_remote/core/theme/app_colors.dart';
import 'package:agy_remote/core/theme/app_fonts.dart';
import 'package:agy_remote/core/theme/surface_tokens.dart';
import 'package:agy_remote/core/theme/theme_provider.dart';
import 'package:agy_remote/core/utils/duration_utils.dart';
import 'package:agy_remote/core/utils/file_utils.dart';
import 'package:agy_remote/core/utils/latex_math_converter.dart';
import 'package:agy_remote/core/utils/text_utils.dart';
import 'package:agy_remote/features/workspace/terminal_panel.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('v2 模型与官方配置测试', () {
    test('官方模型矩阵完整性与动态解析格式化', () {
      final modelIds = kAllOfficialModels.map((m) => m.id).toList();
      expect(
        modelIds,
        containsAll(['gemini-4-neon-high', 'claude-sonnet-5-5-medium', 'gemini-3.8-flash-high']),
      );
      final parsed = OfficialModelOption.fromJson({
        'id': 'gemini-4-carbon-high',
        'label': 'Gemini 4 Carbon (High)',
        'group': 'Gemini',
        'tag': 'New',
        'remaining_fraction': 0.82,
        'is_default': true,
      });
      expect(parsed.displayName, 'Gemini 4 Carbon (High)');
      expect(parsed.remainingFraction, closeTo(0.82, 1e-6));
      expect(parsed.isDefault, true);
      expect(formatModelDisplayName('claude-opus-5-5-high', const []), 'Claude Opus 5.5 (High)');
    });

    test('SessionChangesData、GitRepoItem 与 ReviewCommentItem 解析与格式化', () {
      final changes = SessionChangesData.fromJson({
        'session_id': 's1',
        'total_files': 1,
        'total_added': 2,
        'total_removed': 1,
        'files': [
          {
            'file_path': 'C:/novel/ch1.md',
            'file_name': 'ch1.md',
            'directory': 'C:/novel',
            'added_lines': 2,
            'removed_lines': 1,
            'edit_count': 1,
            'last_step_index': 5,
            'hunks': [
              {
                'hunk_id': 's5_h1',
                'step_index': 5,
                'tool_name': 'edit_file',
                'start_line': 12,
                'end_line': 12,
                'added_lines': 1,
                'removed_lines': 1,
                'before_text': '旧句子',
                'after_text': '新句子',
                'inline_segments': [
                  {'kind': 'delete', 'text': '旧'},
                  {'kind': 'insert', 'text': '新'},
                  {'kind': 'equal', 'text': '句子'},
                ],
              },
            ],
          },
        ],
      });
      expect(changes.totalFiles, 1);
      expect(changes.files.first.hunks.first.lineLabel, 'L12 · Step 5');
      expect(changes.files.first.hunks.first.inlineSegments.length, 3);

      final repo = GitRepoItem.fromJson({
        'id': 'scratch/agy_mobile_app',
        'root_id': 'scratch',
        'sub_path': 'agy_mobile_app',
        'name': 'agy_mobile_app',
        'branch': 'main',
        'change_count': 3,
      });
      expect(repo.displayLabel, 'agy_mobile_app (main · 3 处变更)');

      final prompt = ReviewCommentItem.formatReviewPrompt([
        const ReviewCommentItem(
          id: 'c1',
          filePath: 'C:/novel/ch1.md',
          fileName: 'ch1.md',
          locationLabel: 'L12 · Step 5',
          excerpt: '新句子',
          comment: '语气再克制一些',
        ),
      ]);
      expect(prompt, contains('**ch1.md**'));
      expect(prompt, contains('L12 · Step 5'));
      expect(prompt, contains('语气再克制一些'));
    });

    test('UserProfile 与 HostNode 权限解析', () {
      final user = UserProfile.fromJson({
        'id': 1,
        'username': 'tetra',
        'display_name': 'Tetra',
        'role': 'admin',
        'default_node': 'windows',
        'allowed_nodes': ['windows', 'deck'],
        'node_permissions': {
          'windows': {'node_id': 'windows', 'can_write': true, 'can_delete': true},
          'deck': {'node_id': 'deck', 'can_write': true, 'can_delete': false},
        },
      });
      expect(user.isAdmin, true);
      expect(user.permissionFor('windows')?.canDelete, true);
      expect(user.permissionFor('deck')?.canDelete, false);

      final node = HostNode.fromJson({
        'id': 'windows',
        'name': 'Windows PC',
        'online': true,
        'engine_alive': true,
        'can_write': true,
        'can_delete': false,
      });
      expect(node.isOnline, true);
      expect(node.engineAlive, true);
      expect(node.canWrite, true);
      expect(node.canDelete, false);
    });

    test('SessionTreeData 解析 is_pinned 与 root_id', () {
      final tree = SessionTreeData.fromJson({
        'projects': {
          'DemoProj': [
            {
              'id': 's1',
              'title': 'Pinned Task',
              'updated_at': '2026-11-23',
              'is_pinned': true,
              'is_running': true,
              'workspace_path': r'C:\proj',
              'root_id': 'ws_123',
            },
          ],
        },
        'general_sessions': [],
        'engine_alive': true,
        'running_session_ids': ['s1'],
      });
      expect(tree.projects['DemoProj']?.first.isPinned, true);
      expect(tree.projects['DemoProj']?.first.rootId, 'ws_123');
      expect(tree.runningSessionIds.contains('s1'), true);
    });

    test('AgentMessage 清洗用户请求并解析 tool_calls.args', () {
      final userMsg = AgentMessage.fromJson({
        'step_index': 1,
        'source': 'USER_EXPLICIT',
        'msg_type': 'USER_INPUT',
        'status': 'DONE',
        'content': '<USER_REQUEST>\n测试内容\n</USER_REQUEST>\n<SYSTEM_MESSAGE>hidden</SYSTEM_MESSAGE>',
        'tool_calls': [],
      });
      expect(userMsg.isUser, true);
      expect(userMsg.content, '测试内容');

      final toolMsg = AgentMessage.fromJson({
        'step_index': 2,
        'source': 'MODEL',
        'msg_type': 'PLANNER_RESPONSE',
        'status': 'DONE',
        'content': '',
        'thinking': '',
        'tool_calls': [
          {'name': 'edit_file', 'args': {'Path': 'lib/main.dart'}},
        ],
      });
      expect(toolMsg.isPureToolStep, true);
      expect(toolMsg.toolCalls.first.args['Path'], 'lib/main.dart');
    });

    test('QuotaData 解析 snake_case 契约', () {
      final quota = QuotaData.fromJson({
        'groups': [
          {
            'display_name': 'Gemini',
            'buckets': [
              {
                'bucket_id': '5h',
                'display_name': '5h Sliding',
                'window': '5h',
                'remaining_fraction': 0.769,
                'reset_time': '2026-11-23T06:00:00Z',
              },
            ],
          },
        ],
        'description': 'ok',
        'account_email': 'user@example.com',
        'account_tier': 'Google AI Pro',
      });
      expect(quota.groups.length, 1);
      expect(quota.groups.first.displayName, 'Gemini');
      expect(quota.groups.first.buckets.first.remainingFraction, closeTo(0.769, 0.0001));
      expect(quota.accountEmail, 'user@example.com');
      expect(quota.accountTier, 'Google AI Pro');
    });
  });

  group('AppColors 与 FileUtils 测试', () {
    test('AppColors 常量检查与日/夜间双色适配', () {
      expect(AppColors.darkRail.toARGB32(), 0xFF0D1014);
      expect(AppColors.darkBg.toARGB32(), 0xFF13171D);
      expect(AppColors.lightRail.toARGB32(), 0xFFF2F4F7);
      expect(AppColors.lightBg.toARGB32(), 0xFFFFFFFF);
      expect(AppColors.accentThemes.length, 5);
      expect(AppColors.getThemeById('non_existent').id, 'auto');
      expect(AppColors.followStyleAccent.isAuto, true);
      for (final opt in AppColors.accentThemes) {
        expect(opt.lightPrimary, isNot(opt.primary));
        expect(opt.lightPrimary.computeLuminance(), lessThan(0.25));
        expect(opt.primaryFor(true), opt.primary);
        expect(opt.primaryFor(false), opt.lightPrimary);
        expect(opt.secondaryFor(true), opt.secondary);
        expect(opt.secondaryFor(false), opt.lightSecondary);
        expect(opt.previewFor(true), opt.previewColor);
        expect(opt.previewFor(false), opt.lightPreviewColor);
      }
      expect(AppColors.statusGreen(false).computeLuminance(), lessThan(0.25));
      expect(AppColors.statusAmber(false).computeLuminance(), lessThan(0.25));
      expect(AppColors.statusRed(false).computeLuminance(), lessThan(0.25));
    });

    test('AppSurfaceTokens 四态设计与跟随风格强调色解析', () {
      final slateLight = AppSurfaceTokens.resolve(style: AppVisualStyle.studioShell, isDark: false);
      final slateDark = AppSurfaceTokens.resolve(style: AppVisualStyle.studioShell, isDark: true);
      final warmLight = AppSurfaceTokens.resolve(style: AppVisualStyle.warmEditorial, isDark: false);
      final warmDark = AppSurfaceTokens.resolve(style: AppVisualStyle.warmEditorial, isDark: true);

      // Slate tool palette & geometry
      expect(slateLight.canvasBg, const Color(0xFFF7F9FC));
      expect(slateLight.styleAccent, const Color(0xFF2F6FEB));
      expect(slateDark.canvasBg, const Color(0xFF0F1620));
      expect(slateDark.styleAccent, const Color(0xFF4C8DFF));
      expect(slateDark.syntax.key, const Color(0xFF79B8FF));
      expect(slateDark.radiusMd, 6.0);
      expect(slateDark.showStructuralBorders, true);
      expect(slateDark.showSelectedAccentBar, true);
      expect(slateDark.useMonoMeta, true);

      // Warm reading palette & geometry
      expect(warmLight.canvasBg, const Color(0xFFF6F1EA));
      expect(warmLight.styleAccent, const Color(0xFFB95025));
      expect(warmLight.userBubble, const Color(0xFFB95025));
      expect(warmLight.userBubbleText, const Color(0xFFFFFFFF));
      expect(warmDark.canvasBg, const Color(0xFF1C1814));
      expect(warmDark.styleAccent, const Color(0xFFE0894F));
      expect(warmDark.userBubble, const Color(0xFF673D28));
      expect(warmDark.syntax.key, const Color(0xFFF0A16F));
      expect(warmDark.radiusMd, 12.0);
      expect(warmDark.pillRadius, 999.0);
      expect(warmDark.showStructuralBorders, false);
      expect(warmDark.structuralBorder, Colors.transparent);
      expect(warmDark.hairline.a, greaterThan(0));
      expect(warmDark.useSerifHeadings, true);
      expect(warmDark.bodyFontSize, 15.5);
      expect(warmDark.bodyLineHeight, 1.80);

      // Smooth lerp between Slate and Warm
      final mid = slateDark.lerp(warmDark, 0.5);
      expect(mid.radiusMd, closeTo(9.0, 1e-6));
      expect(mid.bodyFontSize, closeTo(14.75, 1e-6));

      // Follow-style accent vs manual override
      const slateAuto = ThemeState(
        visualStyle: AppVisualStyle.studioShell,
        accent: AppColors.followStyleAccent,
      );
      const warmAuto = ThemeState(
        visualStyle: AppVisualStyle.warmEditorial,
        accent: AppColors.followStyleAccent,
      );
      expect(slateAuto.effectiveAccent.primary, const Color(0xFF4C8DFF));
      expect(warmAuto.effectiveAccent.primary, const Color(0xFFE0894F));

      final emerald = AppColors.getThemeById('emerald');
      final warmEmerald = ThemeState(
        visualStyle: AppVisualStyle.warmEditorial,
        accent: emerald,
      );
      expect(warmEmerald.effectiveAccent.id, 'emerald');
      final overridden = AppSurfaceTokens.resolve(
        style: AppVisualStyle.warmEditorial,
        isDark: false,
        accentOverride: emerald,
      );
      expect(overridden.styleAccent, emerald.lightPrimary);
      expect(overridden.userBubble, emerald.lightPrimary);
    });

    test('FileUtils 二进制、图片与 PDF 识别与路径提取', () {
      expect(FileUtils.isBinaryFile('app.dart'), false);
      expect(FileUtils.isBinaryFile('bundle.zip'), true);
      expect(FileUtils.isBinaryFile('doc.pdf'), true);
      expect(FileUtils.isPdfFile('讲义_100%.PDF'), true);
      expect(FileUtils.isPdfFile('app.dart'), false);
      expect(FileUtils.isImageFile('shot.png'), true);
      expect(FileUtils.isImageFile('diagram.SVG'), true);
      expect(FileUtils.isImageFile('doc.pdf'), false);
      final files = FileUtils.extractDownloadableFiles(r'生成文件 C:\temp\out.pdf 和 /home/user/a.zip');
      expect(files.length, 2);
    });

    test('桌面端移植模型 PlanStepItem AskQuestionItem 与 ToolCallOutputData 解析', () {
      const msg1 = AgentMessage(
        stepIndex: 1,
        source: 'MODEL',
        msgType: 'PLANNER_RESPONSE',
        status: 'DONE',
        content: '',
        thinking: '',
        toolCalls: [
          ToolCallItem(
            name: 'update_steps',
            args: {
              'steps': [
                {'title': '准备环境', 'status': 'done'},
                {'title': '运行测试', 'status': 'in_progress'},
              ],
            },
          ),
          ToolCallItem(name: 'update_focus', args: {'focus': '正在排查测试日志'}),
          ToolCallItem(
            name: 'ask_question',
            args: {
              'questions': [
                {
                  'question': '希望先移植哪项？',
                  'options': ['Artifacts 面板', '文件轻编辑'],
                  'is_multi_select': true,
                },
              ],
            },
          ),
        ],
        timestamp: '',
      );

      final steps = PlanStepItem.extractLatestSteps([msg1]);
      expect(steps.length, 2);
      expect(steps.first.status, 'done');
      expect(steps.last.title, '运行测试');
      expect(PlanStepItem.extractLatestFocus([msg1]), '正在排查测试日志');

      const userMsg = AgentMessage(
        stepIndex: 2,
        source: 'USER_EXPLICIT',
        msgType: 'USER_INPUT',
        status: 'DONE',
        content: '继续',
        thinking: '',
        toolCalls: [],
        timestamp: '',
      );
      expect(PlanStepItem.extractLatestFocus([msg1, userMsg]), '');

      final qs = AskQuestionItem.parseFromTool(msg1.toolCalls[2]);
      expect(qs.length, 1);
      expect(qs.first.isMultiSelect, true);
      expect(qs.first.options, ['Artifacts 面板', '文件轻编辑']);

      final toolOut = ToolCallOutputData.fromJson({
        'session_id': 's1',
        'step_index': 3,
        'result_step_index': 4,
        'status': 'DONE',
        'output': 'all green',
        'truncated': false,
        'tool_calls': [
          {'name': 'run_command', 'args': {'CommandLine': 'pytest'}},
        ],
      });
      expect(toolOut.resultStepIndex, 4);
      expect(toolOut.output, 'all green');

      final saveRes = FileSaveResult.fromJson({
        'ok': true,
        'root_id': 'scratch',
        'path': 'ch01.md',
        'name': 'ch01.md',
        'size': 20,
        'total_lines': 2,
        'mtime': 1234.5,
      });
      expect(saveRes.mtime, closeTo(1234.5, 0.01));

      final queueData = SessionQueueData.fromJson({
        'session_id': 's9',
        'paused': true,
        'last_error': 'timeout',
        'items': [
          {'id': 'q1', 'content': '下一条指令', 'model': 'gemini-3.8-flash-high', 'created_at': 99.5},
        ],
      });
      expect(queueData.sessionId, 's9');
      expect(queueData.paused, true);
      expect(queueData.lastError, 'timeout');
      expect(queueData.items.length, 1);
      expect(queueData.items.first.id, 'q1');
      expect(queueData.items.first.content, '下一条指令');
    });

    test('AndroidNativeBridge inferMimeType 与 SharedIncomingPayload 解析', () {
      expect(AndroidNativeBridge.inferMimeType('report.pdf'), 'application/pdf');
      expect(AndroidNativeBridge.inferMimeType('shot.PNG'), 'image/png');
      expect(AndroidNativeBridge.inferMimeType('photo.jpeg'), 'image/jpeg');
      expect(AndroidNativeBridge.inferMimeType('demo.mp4'), 'video/mp4');
      expect(AndroidNativeBridge.inferMimeType('clip.mkv'), 'video/x-matroska');
      expect(AndroidNativeBridge.inferMimeType('voice.mp3'), 'audio/mpeg');
      expect(AndroidNativeBridge.inferMimeType('notes.md'), 'text/markdown');
      expect(AndroidNativeBridge.inferMimeType('archive.zip'), 'application/zip');
      expect(AndroidNativeBridge.inferMimeType('noext'), '*/*');
      expect(FileUtils.isVideoFile('demo.mp4'), true);
      expect(FileUtils.isAudioFile('voice.mp3'), true);
      expect(FileUtils.isMediaStreamFile('demo.mp4'), true);

      final share = SharedIncomingPayload.fromMap({
        'text': 'https://example.com/issue',
        'files': [
          {'path': '/tmp/a.png', 'name': 'a.png', 'mimeType': 'image/png'},
          {'path': '/tmp/doc.pdf', 'name': 'doc.pdf', 'mimeType': 'application/pdf'},
        ],
      });
      expect(share.isEmpty, false);
      expect(share.files.length, 2);
      expect(share.files[0].isImage, true);
      expect(share.files[1].isImage, false);

      expect(AppFonts.options.length, 8);
      expect(AppFonts.cjkOptions.length, 6);
      expect(AppFonts.latinOptions.length, 3);
      expect(AppFonts.getById('wenkai').remoteFile, 'TsangerJinKai02-W03.ttf');
      expect(AppFonts.getById('pixel').remoteFile, 'FusionPixel12px-Regular.ttf');
      expect(AppFonts.getById('serif').remoteFile, 'NotoSerifSC-Regular.ttf');
      expect(AppFonts.getById('inter').remoteFile, 'Inter-Regular.ttf');
      expect(AppFonts.getById('biz_udp_gothic').remoteFile, 'BIZUDPGothic-Regular.ttf');
      expect(AppFonts.getById('shippori_mincho').remoteFile, 'ShipporiMincho-Regular.ttf');
      expect(AppFonts.getById('unknown').id, 'system');
      expect(AppFonts.getCjkById('inter').id, 'system');
      expect(AppFonts.getCjkById('wenkai').id, 'wenkai');
      expect(AppFonts.getLatinById('wenkai').id, 'inter');
      expect(AppFonts.getLatinById('mono').fontFamily, AppFonts.codeFontFamily);

      final unifiedTheme = ThemeState(
        accent: AppColors.accentThemes.first,
        cjkFont: AppFonts.pixel,
        latinFont: AppFonts.inter,
        fontMode: FontPairMode.unified,
      );
      expect(unifiedTheme.resolvedFontFamily, 'AgyFusionPixel');
      expect(unifiedTheme.resolvedFontFamilyFallback, isNot(contains('AgyInter')));

      final isolatedTheme = ThemeState(
        accent: AppColors.accentThemes.first,
        cjkFont: AppFonts.wenkai,
        latinFont: AppFonts.inter,
        fontMode: FontPairMode.mix,
      );
      expect(isolatedTheme.resolvedFontFamily, 'AgyInter');
      expect(isolatedTheme.resolvedFontFamilyFallback, contains('AgyTsangerJinKai'));

      final cjkOnlyTheme = ThemeState(
        accent: AppColors.accentThemes.first,
        cjkFont: AppFonts.shipporiMincho,
        latinFont: AppFonts.latinSystem,
        fontMode: FontPairMode.mix,
      );
      expect(cjkOnlyTheme.resolvedFontFamily, 'AgyShipporiMincho');
      expect(cjkOnlyTheme.resolvedFontFamilyFallback, isNot(contains('AgyInter')));

      final compact = ThemeState.buildCompactTextTheme(
        ThemeData(useMaterial3: true, brightness: Brightness.dark).textTheme,
        fontFamily: 'AgyInter',
        fontFamilyFallback: const ['PingFang SC'],
      );
      expect(compact.bodyLarge?.letterSpacing, 0.0);
      expect(compact.bodyMedium?.letterSpacing, 0.0);
      expect(compact.bodySmall?.letterSpacing, 0.0);
      expect(compact.labelMedium?.letterSpacing, 0.0);
      expect(compact.labelSmall?.letterSpacing, 0.0);
    });

    test('LatexMathConverter 转译行内与块级公式并跳过代码块与货币数字', () {
      const sample = r'「最小化（$\min$）」或「保底条件（$\ge$）」以及 $x_1 + x_2 \le y^2$';
      expect(
        LatexMathConverter.normalizeMarkdownMath(sample),
        '「最小化（min）」或「保底条件（≥）」以及 x₁ + x₂ ≤ y²',
      );

      const withCode = r'代码 `$HOME` 和 `$\min$` 不变，正文 $\alpha \to \infty$ 转换';
      expect(
        LatexMathConverter.normalizeMarkdownMath(withCode),
        r'代码 `$HOME` 和 `$\min$` 不变，正文 α → ∞ 转换',
      );

      const withFracAndSub = r'公式 $\frac{a+b}{2}$ 与 $x_{max} + y_{min}$ 以及 $x_{best} + y_{cur}$';
      expect(
        LatexMathConverter.normalizeMarkdownMath(withFracAndSub),
        r'公式 (a+b)/2 与 xₘₐₓ + yₘᵢₙ 以及 x\_best + y\_cur',
      );

      // 真实嵌套花括号公式：\mathbf 内嵌套上标、分数、\text、旧式 \bf、\overline、\vec、\stackrel
      const signedRange = r'范围公式：$n$ 位有符号数（补码）$= \mathbf{-2^{n-1} \sim 2^{n-1}-1}$';
      expect(
        LatexMathConverter.normalizeMarkdownMath(signedRange),
        '范围公式：n 位有符号数（补码）= -2ⁿ⁻¹ ∼ 2ⁿ⁻¹-1',
      );

      const nestedBoldFrac = r'$\mathbf{x = \frac{120 - t}{5}}$ 且 $2^{24}\text{ Byte} = \mathbf{16\text{ MB}}$';
      expect(
        LatexMathConverter.normalizeMarkdownMath(nestedBoldFrac),
        'x = (120 - t)/5 且 2²⁴ Byte = 16 MB',
      );

      const legacyAndAccents =
          r'${\bf x} + \boldsymbol{\alpha} + \vec{v} + \overline{\text{IOR}} \stackrel{?}{=} 2^N$';
      final converted = LatexMathConverter.normalizeMarkdownMath(legacyAndAccents);
      expect(converted, isNot(contains(r'\bf')));
      expect(converted, isNot(contains(r'\math')));
      expect(converted, isNot(contains(r'\boldsymbol')));
      expect(converted, isNot(contains(r'\overline')));
      expect(converted, isNot(contains(r'\stackrel')));
      expect(converted, contains('α'));
      expect(converted, contains('v\u20D7'));
      expect(converted, contains('≟'));
      expect(converted, contains('2ᴺ'));
    });

    test('DurationUtils 格式化任务耗时、实时正计时与按轮次时长聚合', () {
      expect(formatTaskDuration(const Duration(milliseconds: 500)), '');
      expect(formatTaskDuration(const Duration(seconds: 42)), '42s');
      expect(formatTaskDuration(const Duration(minutes: 2, seconds: 0)), '2m');
      expect(formatTaskDuration(const Duration(minutes: 1, seconds: 24)), '1m 24s');
      expect(formatTaskDuration(const Duration(hours: 1, minutes: 5)), '1h 5m');

      expect(formatLiveElapsed(const Duration(seconds: 9)), '00:09');
      expect(formatLiveElapsed(const Duration(minutes: 3, seconds: 15)), '03:15');
      expect(formatLiveElapsed(const Duration(hours: 1, minutes: 2, seconds: 5)), '1:02:05');

      final refNow = DateTime(2026, 12, 2, 18, 0);
      final sameDayLocal = DateTime(2026, 12, 2, 9, 5).toIso8601String();
      final prevDayLocal = DateTime(2026, 11, 30, 21, 45).toIso8601String();
      final prevYearLocal = DateTime(2025, 8, 12, 7, 3).toIso8601String();
      expect(formatMessageTimestamp(sameDayLocal, now: refNow), '09:05');
      expect(formatMessageTimestamp(prevDayLocal, now: refNow), '11-30 21:45');
      expect(formatMessageTimestamp(prevYearLocal, now: refNow), '2025-08-12 07:03');
      expect(formatMessageTimestamp('', now: refNow), '');

      const messages = [
        AgentMessage(
          stepIndex: 1,
          source: 'USER_EXPLICIT',
          msgType: 'USER_INPUT',
          status: 'DONE',
          content: '帮我修 bug',
          thinking: '',
          toolCalls: [],
          timestamp: '2026-11-25T09:00:00Z',
        ),
        AgentMessage(
          stepIndex: 2,
          source: 'MODEL',
          msgType: 'PLANNER_RESPONSE',
          status: 'DONE',
          content: '',
          thinking: '读文件',
          toolCalls: [],
          timestamp: '2026-11-25T09:00:30Z',
        ),
        AgentMessage(
          stepIndex: 3,
          source: 'MODEL',
          msgType: 'PLANNER_RESPONSE',
          status: 'DONE',
          content: '已修复完毕',
          thinking: '',
          toolCalls: [],
          timestamp: '2026-11-25T09:01:24Z',
        ),
      ];
      final durations = computeTurnDurationsByMsgIdx(messages);
      expect(durations.length, 1);
      expect(durations[2], const Duration(minutes: 1, seconds: 24));
      expect(findActiveTurnStartTime(messages), DateTime.parse('2026-11-25T09:00:00Z'));
    });

    test('SessionCacheStore 支持轻量 LRU（最多8会话/每会话40条）读写与清理', () async {
      SharedPreferences.setMockInitialValues({});

      await SessionCacheStore.saveNodes(
        const [HostNode(id: 'win', name: 'Windows PC', isOnline: true, engineAlive: true)],
        selectedNodeId: 'win',
      );
      await SessionCacheStore.saveSessionTree(
        'win',
        {
          'Demo': [const SessionItem(id: 's1', title: '测试会话', rootId: 'scratch')],
        },
        const [],
      );

      // Save 10 sessions -> only 8 most recent kept; first session has 50 messages -> last 40 kept
      for (var i = 1; i <= 10; i++) {
        final msgs = List.generate(
          i == 1 ? 50 : 2,
          (m) => AgentMessage(
            stepIndex: m + 1,
            source: 'MODEL',
            msgType: 'PLANNER_RESPONSE',
            status: 'DONE',
            content: 'msg_${i}_$m',
            thinking: '',
            toolCalls: const [],
            timestamp: '',
            model: 'gemini-4-neon-high',
          ),
        );
        await SessionCacheStore.saveSessionMessages(
          nodeId: 'win',
          sessionId: 's$i',
          title: '会话 $i',
          rootId: 'scratch',
          activeModel: 'gemini-4-neon-high',
          messages: msgs,
        );
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }

      var snap = await SessionCacheStore.loadSnapshot();
      expect(snap.nodes.length, 1);
      expect(snap.lastNodeId, 'win');
      expect(snap.sessionsByKey.length, SessionCacheStore.maxCachedSessions);
      expect(snap.getSession('win', 's1'), isNull);
      expect(snap.getSession('win', 's2'), isNull);
      expect(snap.getSession('win', 's10')?.messages.length, 2);
      expect(snap.latestSessionForNode('win')?.sessionId, 's10');

      // Verify 40 message cap on a single session
      final longMsgs = List.generate(
        55,
        (m) => AgentMessage(
          stepIndex: m + 1,
          source: 'MODEL',
          msgType: 'PLANNER_RESPONSE',
          status: 'DONE',
          content: 'long_$m',
          thinking: '',
          toolCalls: const [],
          timestamp: '',
        ),
      );
      await SessionCacheStore.saveSessionMessages(
        nodeId: 'win',
        sessionId: 's10',
        title: '长会话 10',
        rootId: 'scratch',
        activeModel: 'gemini-4-neon-high',
        messages: longMsgs,
      );
      snap = await SessionCacheStore.loadSnapshot();
      final cached10 = snap.getSession('win', 's10')!;
      expect(cached10.messages.length, SessionCacheStore.maxMessagesPerSession);
      expect(cached10.messages.first.stepIndex, 16);
      expect(cached10.messages.last.stepIndex, 55);

      await SessionCacheStore.removeSession('win', 's10');
      snap = await SessionCacheStore.loadSnapshot();
      expect(snap.getSession('win', 's10'), isNull);

      await SessionCacheStore.clear();
      snap = await SessionCacheStore.loadSnapshot();
      expect(snap.nodes, isEmpty);
      expect(snap.sessionsByKey, isEmpty);
    });

    test('AppUpdateService 版本比较、Release 解析与忽略版本读写', () async {
      SharedPreferences.setMockInitialValues({});

      expect(normalizeSemver('v2.3.2+5027'), '2.3.2');
      expect(normalizeSemver('V2.10.0-rc1'), '2.10.0');
      expect(compareSemver('2.10.0', '2.3.2'), greaterThan(0));
      expect(compareSemver('v2.3.2+5027', '2.3.2'), 0);
      expect(isAppUpdateAvailable('2.3.2', 'v2.4.0'), true);
      expect(isAppUpdateAvailable('2.3.2', 'v2.3.2'), false);
      expect(isAppUpdateAvailable('2.3.2', 'v2.3.1'), false);

      final info = AppReleaseInfo.fromJson({
        'latest_version': '2.4.0',
        'tag_name': 'v2.4.0',
        'release_name': 'v2.4.0',
        'release_notes': '新增应用内更新',
        'apk_url': 'https://example.com/app.apk',
        'apk_name': 'agy-remote-v2.4.0.apk',
        'apk_size': 21000000,
        'html_url': 'https://example.com/release',
        'source': 'github',
      });
      expect(info.latestVersion, '2.4.0');
      expect(info.apkName, 'agy-remote-v2.4.0.apk');
      expect(info.apkSize, 21000000);

      expect(await AppUpdateService.getIgnoredVersion(), '');
      await AppUpdateService.setIgnoredVersion('v2.4.0');
      expect(await AppUpdateService.getIgnoredVersion(), '2.4.0');
      await AppUpdateService.clearIgnoredVersion();
      expect(await AppUpdateService.getIgnoredVersion(), '');
    });

    test('ThemeController 界面字号缩放边界 clamp 与持久化恢复', () async {
      SharedPreferences.setMockInitialValues({'app_font_scale': 1.25});

      final container1 = ProviderContainer();
      addTearDown(container1.dispose);
      final notifier = container1.read(themeProvider.notifier);
      await Future<void>.delayed(Duration.zero);

      expect(container1.read(themeProvider).fontScale, closeTo(1.25, 0.001));

      await notifier.stepFontScale(0.10);
      expect(container1.read(themeProvider).fontScale, closeTo(1.35, 0.001));

      await notifier.setFontScale(9.9);
      expect(container1.read(themeProvider).fontScale, closeTo(ThemeState.maxFontScale, 0.001));

      await notifier.setFontScale(0.1);
      expect(container1.read(themeProvider).fontScale, closeTo(ThemeState.minFontScale, 0.001));

      await notifier.setFontScale(1.15);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('app_font_scale'), closeTo(1.15, 0.001));

      // 新容器初始化应自动恢复 1.15
      final container2 = ProviderContainer();
      addTearDown(container2.dispose);
      container2.read(themeProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container2.read(themeProvider).fontScale, closeTo(1.15, 0.001));

      await container2.read(themeProvider.notifier).resetFontScale();
      expect(container2.read(themeProvider).fontScale, closeTo(1.0, 0.001));
    });

    test('FileUtils.parseFileLinkTarget 解析行号区间锚点、查询串与 Markdown/图片类型判定', () {
      final range = FileUtils.parseFileLinkTarget('file:///C:/repo/lib/main.dart#L12-L28');
      expect(range.cleanPath, 'file:///C:/repo/lib/main.dart');
      expect(range.startLine, 12);
      expect(range.endLine, 28);

      final reversed = FileUtils.parseFileLinkTarget('/home/user/notes.md?raw=1#L40-20');
      expect(reversed.cleanPath, '/home/user/notes.md');
      expect(reversed.startLine, 20);
      expect(reversed.endLine, 40);

      final single = FileUtils.parseFileLinkTarget('src/app.py#L7');
      expect(single.cleanPath, 'src/app.py');
      expect(single.startLine, 7);
      expect(single.endLine, 7);

      final plain = FileUtils.parseFileLinkTarget('docs/README.markdown');
      expect(plain.cleanPath, 'docs/README.markdown');
      expect(plain.startLine, isNull);
      expect(plain.endLine, isNull);

      expect(FileUtils.extractFilename('file:///C:/repo/lib/main.dart#L10'), 'main.dart');
      expect(FileUtils.isMarkdownFile('docs/README.md#L1-L5'), true);
      expect(FileUtils.isMarkdownFile('docs/guide.mdx'), true);
      expect(FileUtils.isMarkdownFile('lib/main.dart'), false);
      expect(FileUtils.isImageFile('media/screen.png#L1'), true);
      expect(FileUtils.isImageFile('media/photo.webp?v=2'), true);
      expect(FileUtils.isBinaryFile('dist/app.zip?download=1'), true);
    });

    test('TerminalPanel.applyKeyModifiers 正确处理 Ctrl/Alt/Shift 组合与 Shift+Tab', () {
      expect(TerminalPanel.applyKeyModifiers('c', ctrl: true), '\x03');
      expect(TerminalPanel.applyKeyModifiers('l', ctrl: true), '\x0c');
      expect(TerminalPanel.applyKeyModifiers('x', ctrl: true), '\x18');
      expect(TerminalPanel.applyKeyModifiers('b', alt: true), '\x1bb');
      expect(TerminalPanel.applyKeyModifiers('1', shift: true), '!');
      expect(TerminalPanel.applyKeyModifiers('a', shift: true), 'A');
      expect(TerminalPanel.applyKeyModifiers('\t', shift: true), '\x1b[Z');
      expect(TerminalPanel.applyKeyModifiers('d', ctrl: true, alt: true), '\x1b\x04');
      expect(TerminalPanel.applyKeyModifiers('-', ctrl: true), '\x1f');
      expect(TerminalPanel.applyKeyModifiers('/', ctrl: true), '\x1f');
      // CSI / SS3 多字节控制序列与 Backspace/Enter 组合修饰键
      expect(TerminalPanel.applyKeyModifiers('\x1b[D', ctrl: true), '\x1b[1;5D');
      expect(TerminalPanel.applyKeyModifiers('\x1b[C', alt: true), '\x1b[1;3C');
      expect(TerminalPanel.applyKeyModifiers('\x1b[A', shift: true), '\x1b[1;2A');
      expect(TerminalPanel.applyKeyModifiers('\x1b[5~', shift: true), '\x1b[5;2~');
      expect(TerminalPanel.applyKeyModifiers('\x1b[3~', ctrl: true, alt: true), '\x1b[3;7~');
      expect(TerminalPanel.applyKeyModifiers('\x1b[15~', ctrl: true), '\x1b[15;5~');
      expect(TerminalPanel.applyKeyModifiers('\x1bOP', ctrl: true), '\x1b[1;5P');
      expect(TerminalPanel.applyKeyModifiers('\x7f', alt: true), '\x1b\x7f');
      expect(TerminalPanel.applyKeyModifiers('\x7f', ctrl: true), '\x08');
      expect(TerminalPanel.applyKeyModifiers('\r', alt: true), '\x1b\r');
    });

    test('ToolApprovalItem 与 SessionMessagesPage 正确反序列化工具审批数据', () {
      final page = SessionMessagesPage.fromJson({
        'session_id': 's-approval',
        'messages': [],
        'is_running': true,
        'supports_tool_approval': true,
        'pending_approvals': [
          {
            'approval_id': 'traj-1:8:permission',
            'session_id': 's-approval',
            'trajectory_id': 'traj-1',
            'step_index': 8,
            'step_type': 'CORTEX_STEP_TYPE_RUN_COMMAND',
            'interaction_kind': 'permission',
            'raw_interaction_field': 'permission',
            'category': 'command',
            'title': '终端命令权限审批',
            'action_label': 'Run shell command',
            'target': 'git push origin main',
            'cwd': r'C:\repo',
            'reason': '命中权限询问规则',
            'shell_name': 'pwsh',
            'can_remember': true,
            'allowed_scopes': ['once', 'conversation', 'workspace'],
            'suggested_persist_pattern': 'git push *',
            'editable_command': true,
            'detail': {'once_covers_task': true},
          },
        ],
      });
      expect(page.supportsToolApproval, true);
      expect(page.pendingApprovals.length, 1);
      final item = page.pendingApprovals.first;
      expect(item.approvalId, 'traj-1:8:permission');
      expect(item.category, 'command');
      expect(item.allowedScopes, ['once', 'conversation', 'workspace']);
      expect(item.editableCommand, true);
      expect(item.toJson()['raw_interaction_field'], 'permission');

      final pendingResp = PendingApprovalsData.fromJson({
        'session_id': 'deck-s1',
        'supported': false,
        'approvals': [],
      });
      expect(pendingResp.supported, false);
      expect(pendingResp.approvals, isEmpty);

      final decisionRes = ApprovalDecisionResult.fromJson({
        'ok': true,
        'session_id': 's-approval',
        'step_index': 8,
        'decision': 'allow',
        'message': '已允许步骤 #8 的工具调用',
        'remaining_approvals': [],
      });
      expect(decisionRes.ok, true);
      expect(decisionRes.stepIndex, 8);
      expect(decisionRes.remainingApprovals, isEmpty);
    });

    test('computeTurnProcessInfo 按回合聚合中间过程并区分最终完整回答', () {
      const msgs = [
        AgentMessage(
          stepIndex: 0,
          source: 'USER_EXPLICIT',
          msgType: 'USER_INPUT',
          status: 'DONE',
          content: '修一下脚本',
          thinking: '',
          toolCalls: [],
          timestamp: '2026-12-02T09:48:00Z',
        ),
        AgentMessage(
          stepIndex: 1,
          source: 'MODEL',
          msgType: 'PLANNER_RESPONSE',
          status: 'DONE',
          content: '我们先看一下脚本定义',
          thinking: '定位脚本',
          toolCalls: [ToolCallItem(name: 'read_file', args: {'path': 'a.py'})],
          timestamp: '2026-12-02T09:49:00Z',
        ),
        AgentMessage(
          stepIndex: 2,
          source: 'MODEL',
          msgType: 'PLANNER_RESPONSE',
          status: 'DONE',
          content: '现在补充确认提示',
          thinking: '',
          toolCalls: [ToolCallItem(name: 'edit_file', args: {'path': 'a.py'})],
          timestamp: '2026-12-02T09:49:30Z',
        ),
        AgentMessage(
          stepIndex: 3,
          source: 'MODEL',
          msgType: 'PLANNER_RESPONSE',
          status: 'DONE',
          content: '已完成修改，现在每次调用前都会提示确认。',
          thinking: '',
          toolCalls: [],
          timestamp: '2026-12-02T09:50:00Z',
        ),
      ];

      final doneInfo = computeTurnProcessInfo(msgs, isActiveSessionRunning: false);
      expect(doneInfo.groupsByLeadIdx.keys, [1]);
      expect(doneInfo.groupsByLeadIdx[1]!.stepIndices, [1, 2]);
      expect(doneInfo.groupsByLeadIdx[1]!.totalToolCalls, 2);
      expect(doneInfo.groupsByLeadIdx[1]!.forceExpanded, false);
      expect(doneInfo.isProcessStep(1), true);
      expect(doneInfo.isProcessStep(2), true);
      expect(doneInfo.isProcessStep(3), false);
      expect(doneInfo.finalReplyIndices, {3});

      // 运行中 Turn 同样默认折叠进 groupsByLeadIdx（isLiveTurn=true, forceExpanded=false）
      final liveMsgs = msgs.sublist(0, 3);
      final liveInfo = computeTurnProcessInfo(liveMsgs, isActiveSessionRunning: true);
      expect(liveInfo.groupsByLeadIdx.keys, [1]);
      expect(liveInfo.groupsByLeadIdx[1]!.isLiveTurn, true);
      expect(liveInfo.groupsByLeadIdx[1]!.forceExpanded, false);
      expect(liveInfo.intermediateIndices, {1, 2});
      expect(liveInfo.finalReplyIndices, isEmpty);
    });
  });

  group('LatexMathConverter & TextUtils hardening', () {
    test('preserves isolated/prose escaped parentheses and double-escaped sequences', () {
      expect(
        LatexMathConverter.normalizeMarkdownMath(r'请查看 \(说明\) 和 \[注：草稿\]'),
        r'请查看 \(说明\) 和 \[注：草稿\]',
      );
      expect(
        LatexMathConverter.normalizeMarkdownMath(r'正则 \\(a+b\\) 保持原样'),
        r'正则 \\(a+b\\) 保持原样',
      );
      expect(
        LatexMathConverter.normalizeMarkdownMath(r'Unclosed \(x + y'),
        r'Unclosed \(x + y',
      );
      expect(
        LatexMathConverter.normalizeMarkdownMath(r'已知 \(x^2 + y^2 = 1\) 成立'),
        '已知 x² + y² = 1 成立',
      );
    });

    test('TextUtils.truncateSafe never splits emoji surrogate pairs or ZWJ sequences', () {
      const text = '任务进度🚀完成';
      final truncated = TextUtils.truncateSafe(text, 5, ellipsis: '…');
      expect(truncated, '任务进度🚀…');
      // Cutting right after a base emoji before a variation selector keeps whole sequence or backs off cleanly
      const vsText = '图标❤️测试';
      final cutVs = TextUtils.truncateSafe(vsText, 3, ellipsis: '…');
      expect(cutVs.contains('\uFFFD'), isFalse);
      const family = 'A👨‍👩‍👧‍👦B';
      final cutFamily = TextUtils.truncateSafe(family, 4, ellipsis: '…');
      expect(cutFamily, 'A…');
      expect(TextUtils.firstCharSafe('🚀启动'), '🚀');
    });

    test('AppFonts.latinOptions includes latinPixel sharing AgyFusionPixel', () {
      expect(AppFonts.latinOptions, contains(AppFonts.latinPixel));
      expect(AppFonts.getLatinById('latin_pixel'), AppFonts.latinPixel);
      expect(AppFonts.latinPixel.fontFamily, AppFonts.pixel.fontFamily);
      expect(AppFonts.latinPixel.remoteFile, AppFonts.pixel.remoteFile);
    });

    test('Theme Redesign Step 2: style typography roles, lazy preload isolation & user overrides', () {
      final slateDefault = ThemeState(
        visualStyle: AppVisualStyle.studioShell,
        accent: AppColors.followStyleAccent,
        cjkFont: AppFonts.system,
        latinFont: AppFonts.inter,
        fontMode: FontPairMode.unified,
      );
      expect(slateDefault.isUsingDefaultTypography, isTrue);
      expect(slateDefault.resolvedFontFamily, 'AgyInter');
      expect(slateDefault.resolvedHeadingFontFamilyForLocale('zh'), 'AgyInter');
      expect(slateDefault.stylePreloadFonts, containsAll([AppFonts.inter, AppFonts.mono]));
      expect(slateDefault.stylePreloadFonts, isNot(contains(AppFonts.serifHeading)));
      expect(slateDefault.stylePreloadFonts, isNot(contains(AppFonts.sourceSans3)));

      final warmDefault = ThemeState(
        visualStyle: AppVisualStyle.warmEditorial,
        accent: AppColors.followStyleAccent,
        cjkFont: AppFonts.system,
        latinFont: AppFonts.inter,
        fontMode: FontPairMode.unified,
      );
      expect(warmDefault.isUsingDefaultTypography, isTrue);
      expect(warmDefault.resolvedFontFamily, 'AgySourceSans3');
      expect(warmDefault.resolvedHeadingFontFamilyForLocale('zh'), 'AgySerifHeading');
      expect(
        warmDefault.resolvedHeadingFontFallbackForLocale('zh'),
        containsAll(['Noto Serif SC', 'Georgia', 'serif']),
      );
      expect(
        warmDefault.stylePreloadFonts,
        containsAll([AppFonts.sourceSans3, AppFonts.serifHeading, AppFonts.mono]),
      );

      // Explicit user font choice always overrides style default (even in Warm)
      final warmCustom = ThemeState(
        visualStyle: AppVisualStyle.warmEditorial,
        accent: AppColors.followStyleAccent,
        cjkFont: AppFonts.wenkai,
        latinFont: AppFonts.inter,
        fontMode: FontPairMode.unified,
      );
      expect(warmCustom.isUsingDefaultTypography, isFalse);
      expect(warmCustom.resolvedFontFamily, 'AgyTsangerJinKai');
      expect(warmCustom.resolvedHeadingFontFamilyForLocale('zh'), 'AgyTsangerJinKai');

      // buildCompactTextTheme separates heading family from body family
      final built = ThemeState.buildCompactTextTheme(
        ThemeData.light().textTheme,
        fontFamily: 'AgySourceSans3',
        headingFontFamily: 'AgySerifHeading',
      );
      expect(built.headlineSmall?.fontFamily, 'AgySerifHeading');
      expect(built.titleLarge?.fontFamily, 'AgySerifHeading');
      expect(built.bodyMedium?.fontFamily, 'AgySourceSans3');
      expect(built.labelMedium?.fontFamily, 'AgySourceSans3');

      // AppSurfaceTokens metaStyle / headingStyle helpers
      final slateTokens = AppSurfaceTokens.resolve(
        style: AppVisualStyle.studioShell,
        isDark: true,
      );
      final warmTokens = AppSurfaceTokens.resolve(
        style: AppVisualStyle.warmEditorial,
        isDark: true,
      );
      expect(slateTokens.metaStyle().fontFamily, AppFonts.codeFontFamily);
      expect(slateTokens.metaStyle().fontSize, 11.5);
      expect(warmTokens.metaStyle().fontFamily, isNull);
      expect(warmTokens.metaStyle().fontSize, 12.5);
      final warmTheme = ThemeData.dark().copyWith(textTheme: built);
      expect(
        warmTokens.headingStyle(const TextStyle(fontSize: 18), warmTheme).fontFamily,
        'AgySerifHeading',
      );
      expect(
        slateTokens.headingStyle(const TextStyle(fontSize: 18), warmTheme).fontFamily,
        isNull,
      );
    });

    test('AppReleaseInfo parses sha256 fields and PlatformBridge.computeFileSha256 matches digest', () async {
      final info = AppReleaseInfo.fromJson({
        'latest_version': '2.9.16',
        'apk_sha256': 'AA' * 32,
        'windows_sha256': 'bb' * 32,
      });
      expect(info.apkSha256, 'aa' * 32);
      expect(info.windowsSha256, 'bb' * 32);

      final tmpDir = await Directory.systemTemp.createTemp('agy_sha_test_');
      try {
        final f = File('${tmpDir.path}/sample.bin');
        await f.writeAsString('hello');
        final hash = await PlatformBridge.computeFileSha256(f.path);
        expect(hash, '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824');
      } finally {
        await tmpDir.delete(recursive: true);
      }
    });
  });
}
