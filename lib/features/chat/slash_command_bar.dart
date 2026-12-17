import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';

class SlashCommandOption {
  final String command;
  final String title;
  final String description;
  final IconData icon;
  final String expandedPrompt;
  final bool isSkill;

  const SlashCommandOption({
    required this.command,
    required this.title,
    required this.description,
    required this.icon,
    required this.expandedPrompt,
    this.isSkill = false,
  });
}

const List<SlashCommandOption> kBuiltinSlashCommands = [
  SlashCommandOption(
    command: '/grill-me',
    title: '访谈对齐需求',
    description: '先不写代码，用多轮简短提问把边界与方案全部对齐',
    icon: Icons.forum_outlined,
    expandedPrompt:
        '请先不要写代码。围绕我接下来的需求，通过多轮简短提问（优先使用选项卡片）和我逐一确认边界条件、交互细节和技术取舍；全部对齐并由我确认后再动手实施。需求如下：',
  ),
  SlashCommandOption(
    command: '/learn',
    title: '沉淀规则/技能',
    description: '复盘本轮纠偏与经验，先出修改提案待确认后再落盘',
    icon: Icons.school_outlined,
    expandedPrompt:
        '请复盘本次对话中我纠正过你的做法、踩过的坑或可复用的流程，整理一份精简的持久化修改提案（写明建议更新到哪个 SKILL.md 或全局规则及具体改动内容），先给我确认，获得同意后再写入文件。',
  ),
  SlashCommandOption(
    command: '/plan',
    title: '先规划再改码',
    description: '先读源码与现状，输出分步方案和验收标准',
    icon: Icons.checklist_rounded,
    expandedPrompt:
        '请先不要修改代码。先阅读相关源码与当前状态，给出清晰的分步修改方案、涉及文件清单、潜在风险与验收方式，等我确认后再开始改动。目标如下：',
  ),
  SlashCommandOption(
    command: '/goal',
    title: '自主闭环推进',
    description: '持续执行、自测修复，直到全部验收条件通过',
    icon: Icons.flag_outlined,
    expandedPrompt:
        '请围绕以下目标自主持续推进，按步骤修改代码、运行真实测试并修复发现的问题，不要中途停下，直到全部验收标准真实通过后再汇总结果。目标如下：',
  ),
  SlashCommandOption(
    command: '/review',
    title: '代码自查评审',
    description: '审查当前改动，按严重程度列出逻辑与边界风险',
    icon: Icons.fact_check_outlined,
    expandedPrompt:
        '请对当前工作区的未提交改动（或我指定的文件）做一次严格代码审查，按严重程度列出潜在 Bug、边界漏判、并发/权限隐患与最小修复建议，不要空泛评价。',
  ),
];

class SlashCommandPopup extends StatelessWidget {
  final bool isDark;
  final String query;
  final List<SlashCommandOption> items;
  final ValueChanged<SlashCommandOption> onSelect;
  final VoidCallback onDismiss;

  const SlashCommandPopup({
    super.key,
    required this.isDark,
    required this.query,
    required this.items,
    required this.onSelect,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final elevated = isDark ? AppColors.darkBg : AppColors.lightBg;
    final border = isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong;
    final hairline = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    final workflows = items.where((e) => !e.isSkill).toList();
    final skills = items.where((e) => e.isSkill).toList();
    final skillColor = AppColors.statusGreen(isDark);

    final l10n = context.l10n;
    String localizedTitle(SlashCommandOption item) => switch (item.command) {
          '/grill-me' => l10n.chatSlashGrillTitle,
          '/learn' => l10n.chatSlashLearnTitle,
          '/plan' => l10n.chatSlashPlanTitle,
          '/goal' => l10n.chatSlashGoalTitle,
          '/review' => l10n.chatSlashReviewTitle,
          _ => item.title,
        };
    String localizedDesc(SlashCommandOption item) => switch (item.command) {
          '/grill-me' => l10n.chatSlashGrillDesc,
          '/learn' => l10n.chatSlashLearnDesc,
          '/plan' => l10n.chatSlashPlanDesc,
          '/goal' => l10n.chatSlashGoalDesc,
          '/review' => l10n.chatSlashReviewDesc,
          _ => item.description,
        };

    Widget buildItemRow(SlashCommandOption item) {
      final cmdColor = item.isSkill ? skillColor : primary;
      return InkWell(
        onTap: () => onSelect(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Row(
            children: [
              Icon(item.icon, size: 15, color: cmdColor),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          item.command,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            color: cmdColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            localizedTitle(item),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (localizedDesc(item).isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        localizedDesc(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget buildSectionHeader(String label) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
        decoration: BoxDecoration(
          color: elevated,
          border: Border(top: BorderSide(color: hairline), bottom: BorderSide(color: hairline)),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: textTertiary),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: elevated,
              border: Border(bottom: BorderSide(color: hairline)),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, size: 13.5, color: primary),
                const SizedBox(width: 5),
                Text(
                  context.l10n.chatSlashTitle,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: textPrimary),
                ),
                const Spacer(),
                if (query.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      '/$query',
                      style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: textTertiary),
                    ),
                  ),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: onDismiss,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close_rounded, size: 14, color: textTertiary),
                  ),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (workflows.isNotEmpty) ...[
                    if (skills.isNotEmpty) buildSectionHeader(context.l10n.chatSlashWorkflows),
                    for (var i = 0; i < workflows.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: hairline),
                      buildItemRow(workflows[i]),
                    ],
                  ],
                  if (skills.isNotEmpty) ...[
                    buildSectionHeader('Skills'),
                    for (var i = 0; i < skills.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: hairline),
                      buildItemRow(skills[i]),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
