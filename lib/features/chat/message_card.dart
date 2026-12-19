import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/utils/duration_utils.dart';
import '../../core/utils/file_utils.dart';
import '../../core/utils/search_highlight_utils.dart';
import '../../core/utils/text_utils.dart';
import '../../core/widgets/app_top_toast.dart';
import '../../core/widgets/context_menu_region.dart';
import '../../core/widgets/selection_quote_area.dart';
import '../../models/models.dart';
import '../workspace/session_changes_bar.dart';
import 'image_lightbox_dialog.dart';
import 'markdown_message_body.dart';
import 'rich_presence_cards.dart';

class MessageCard extends StatelessWidget {
  final AgentMessage msg;
  final bool isDark;
  final String nodeName;
  final String Function(String rawPath) resolveMediaUrl;
  final Map<String, String>? mediaHeaders;
  final void Function(String path, {String? filename}) onDownloadFile;
  final void Function(String path, {String? filename})? onOpenFile;
  final void Function(String url) onOpenUrl;
  final void Function(String rawPath)? onOpenMediaExternal;
  final void Function(String filePath, int stepIndex)? onOpenEditDiff;
  final void Function(int stepIndex, ToolCallItem tool)? onOpenToolDetail;
  final Future<String?> Function(String replyText)? onSubmitQuickReply;
  final SessionTurnChange? turnChanges;
  final Duration? turnDuration;
  final String modelLabel;
  final VoidCallback? onSwitchModel;
  final VoidCallback? onOpenTurnReview;
  final ValueChanged<SessionFileChange>? onOpenTurnFile;
  final String searchQuery;
  final bool isFocusedSearchMatch;
  final bool isJumpHighlighted;
  final bool showFooterMeta;
  final bool isProcessStep;

  final VoidCallback? onRewindHere;
  final VoidCallback? onForkHere;
  final VoidCallback? onRetryHere;
  final List<FeedbackArtifactRequest> turnFeedbackArtifacts;
  final bool canProceedFeedback;
  final Future<bool> Function(PluginCardInfo info)? onRemotePluginSignIn;
  final QuoteDraftCallback? onAddQuote;

  const MessageCard({
    super.key,
    required this.msg,
    required this.isDark,
    this.nodeName = '',
    required this.resolveMediaUrl,
    this.mediaHeaders,
    required this.onDownloadFile,
    this.onOpenFile,
    required this.onOpenUrl,
    this.onOpenMediaExternal,
    this.onOpenEditDiff,
    this.onOpenToolDetail,
    this.onSubmitQuickReply,
    this.turnChanges,
    this.turnDuration,
    this.modelLabel = '',
    this.onSwitchModel,
    this.onOpenTurnReview,
    this.onOpenTurnFile,
    this.searchQuery = '',
    this.isFocusedSearchMatch = false,
    this.isJumpHighlighted = false,
    this.showFooterMeta = true,
    this.isProcessStep = false,
    this.onRewindHere,
    this.onForkHere,
    this.onRetryHere,
    this.turnFeedbackArtifacts = const <FeedbackArtifactRequest>[],
    this.canProceedFeedback = false,
    this.onRemotePluginSignIn,
    this.onAddQuote,
  });

  List<AskQuestionItem> get _askQuestions {
    final items = <AskQuestionItem>[];
    for (final tool in msg.toolCalls) {
      if (tool.name == 'ask_question') {
        items.addAll(AskQuestionItem.parseFromTool(tool));
      }
    }
    return items;
  }

  List<ToolCallItem> get _blockedNotifyCalls {
    final items = <ToolCallItem>[];
    for (final tool in msg.toolCalls) {
      if (tool.name == 'notify_user' &&
          (tool.args['BlockedOnUser'] == true || tool.args['blocked_on_user'] == true)) {
        items.add(tool);
      }
    }
    return items;
  }

  void _copyMessage(BuildContext context, String text) {
    if (text.trim().isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    AppTopToast.show(
      context,
      context.l10n.chatMsgCopiedRaw,
      duration: const Duration(milliseconds: 1600),
    );
  }

  Future<void> _showMessageContextMenu(
    BuildContext context,
    Offset globalPosition, {
    required String copyText,
    required bool isUserBubble,
  }) async {
    final primary = Theme.of(context).colorScheme.primary;
    final hasCopy = copyText.trim().isNotEmpty;
    final hasReview = !isUserBubble &&
        turnChanges != null &&
        turnChanges!.totalFiles > 0 &&
        onOpenTurnReview != null;
    final cleanModel = modelLabel.trim();

    final items = <PopupMenuEntry<String>>[
      if (hasCopy)
        buildAppContextMenuItem<String>(
          value: 'copy',
          icon: Icons.copy_rounded,
          label: isUserBubble ? context.l10n.chatMsgCopyUserRaw : context.l10n.chatMsgCopyAiRaw,
          isDark: isDark,
        ),
      if (hasReview)
        buildAppContextMenuItem<String>(
          value: 'review',
          icon: Icons.difference_outlined,
          label: context.l10n.chatMsgReviewChanges,
          isDark: isDark,
          iconColor: primary,
        ),
      if (isUserBubble && onRewindHere != null)
        buildAppContextMenuItem<String>(
          value: 'rewind',
          icon: Icons.undo_rounded,
          label: context.l10n.chatMsgRewindToHere,
          isDark: isDark,
        ),
      if (!isUserBubble && onRetryHere != null)
        buildAppContextMenuItem<String>(
          value: 'retry',
          icon: Icons.refresh_rounded,
          label: context.l10n.chatMsgRegenerate,
          isDark: isDark,
        ),
      if (!isUserBubble && cleanModel.isNotEmpty) ...[
        if (hasCopy || hasReview || onRetryHere != null)
          const PopupMenuDivider(height: 8),
        buildAppContextMenuItem<String>(
          value: 'copy_model',
          icon: Icons.auto_awesome_outlined,
          label: context.l10n.chatMsgCopyModel(cleanModel),
          isDark: isDark,
        ),
      ],
    ];
    if (items.isEmpty) return;

    final action = await showAppContextMenu<String>(
      context: context,
      globalPosition: globalPosition,
      isDark: isDark,
      items: items,
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'copy':
        _copyMessage(context, copyText);
        break;
      case 'review':
        onOpenTurnReview?.call();
        break;
      case 'rewind':
        onRewindHere?.call();
        break;
      case 'retry':
        onRetryHere?.call();
        break;
      case 'copy_model':
        Clipboard.setData(ClipboardData(text: cleanModel));
        AppTopToast.show(
          context,
          context.l10n.chatMsgCopiedModel(cleanModel),
          duration: const Duration(milliseconds: 1600),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (msg.isUser) {
      final imgPaths = FileUtils.extractImagePaths(msg.content);
      String normMediaPath(String raw) {
        final s = raw.replaceAll('\\', '/');
        final isWinDrive = s.length >= 2 && s[1] == ':' && RegExp(r'^[A-Za-z]').hasMatch(s[0]);
        return isWinDrive ? s.toLowerCase() : s;
      }
      final inlineImgNorm = imgPaths.map(normMediaPath).toSet();
      final externalMedia = msg.media
          .where((m) => !inlineImgNorm.contains(normMediaPath(m.uri)))
          .toList();
      var displayContent = msg.content.replaceAll(RegExp(r'\[用户上传图片:\s*.*?\]\n?'), '').trim();
      displayContent = displayContent.replaceAll(RegExp(r'\[用户上传文件:\s*.*?\]\n?'), '').trim();

      final userTextStyle = TextStyle(
        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
        fontSize: 14.5,
        height: 1.62,
      );

      final timeLabel = formatMessageTimestamp(msg.timestamp);
      final mutedColor =
          isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

      return Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 22, left: 64),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectionQuoteArea(
                sourceLabel: context.l10n.chatMsgSourceUser,
                isDark: isDark,
                onAddQuote: onAddQuote,
                child: AppContextMenuRegion(
                  onOpenMenu: (pos) => _showMessageContextMenu(
                    context,
                    pos,
                    copyText: displayContent.isNotEmpty ? displayContent : msg.content,
                    isUserBubble: true,
                  ),
                  child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkUserBubble : AppColors.lightUserBubble,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(4),
                  ),
                  border: isFocusedSearchMatch
                      ? Border.all(
                          color: SearchHighlightColors.cardBorder(isDark: isDark),
                          width: 1.6,
                        )
                      : (isJumpHighlighted
                          ? Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1.6,
                            )
                          : null),
                  boxShadow: isJumpHighlighted
                      ? [
                          BoxShadow(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.28),
                            blurRadius: 16,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (displayContent.isNotEmpty)
                      searchQuery.trim().isNotEmpty
                          ? Text.rich(
                              buildHighlightedTextSpan(
                                text: displayContent,
                                query: searchQuery,
                                baseStyle: userTextStyle,
                                isDark: isDark,
                                isFocused: isFocusedSearchMatch,
                              ),
                            )
                          : Text(
                              displayContent,
                              style: userTextStyle,
                            ),
                    for (final imgPath in imgPaths) _buildUserImagePreview(context, imgPath),
                    if (externalMedia.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(
                          top: (displayContent.isNotEmpty || imgPaths.isNotEmpty) ? 8 : 0,
                        ),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          alignment: WrapAlignment.end,
                          children: [
                            for (final item in externalMedia)
                              _buildUserMediaChip(context, item),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              ),
              ),
              if (timeLabel.isNotEmpty || onRewindHere != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5, right: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (onRewindHere != null) ...[
                        _miniActionButton(
                          key: const ValueKey('user_rewind_btn'),
                          icon: Icons.undo_rounded,
                          label: context.l10n.chatMsgRewindShort,
                          color: mutedColor,
                          onTap: onRewindHere!,
                        ),
                        if (timeLabel.isNotEmpty) const SizedBox(width: 8),
                      ],
                      if (timeLabel.isNotEmpty)
                        Text(
                          timeLabel,
                          key: const ValueKey('user_msg_timestamp'),
                          style: TextStyle(
                            fontSize: 11,
                            color: mutedColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final isErrorMessage = msg.msgType == 'ERROR_MESSAGE' || msg.status.toUpperCase() == 'ERROR';
    if (isErrorMessage && msg.content.trim().isNotEmpty) {
      return _buildErrorCard(context);
    }

    final askQuestions = _askQuestions;
    final blockedNotifies = _blockedNotifyCalls;
    final pluginCards = RichPresenceParser.extractPluginCards(msg.content);
    final agentEmbeds = RichPresenceParser.extractAgentEmbeds(msg.content);
    var displayMarkdown =
        pluginCards.isNotEmpty ? RichPresenceParser.stripPluginCardTags(msg.content) : msg.content;
    if (agentEmbeds.isNotEmpty) {
      displayMarkdown = RichPresenceParser.stripAgentEmbedTags(displayMarkdown);
    }
    final actionNotice = RichPresenceParser.detectActionNeededNotice(
      msg.content,
      hasPluginCards: pluginCards.isNotEmpty,
      nodeName: nodeName,
      l10n: context.l10n,
    );
    final hasTurnChanges = turnChanges != null && turnChanges!.totalFiles > 0 && turnChanges!.files.isNotEmpty;
    if (displayMarkdown.trim().isEmpty &&
        msg.toolCalls.isEmpty &&
        msg.thinking.trim().isEmpty &&
        pluginCards.isEmpty &&
        agentEmbeds.isEmpty &&
        actionNotice == null &&
        askQuestions.isEmpty &&
        blockedNotifies.isEmpty &&
        turnFeedbackArtifacts.isEmpty &&
        !hasTurnChanges &&
        msg.status != 'WAITING_APPROVAL' &&
        msg.status != 'WAITING_INPUT') {
      return const SizedBox.shrink();
    }
    final embedPaths = agentEmbeds
        .map((e) => FileUtils.parseFileLinkTarget(e.src).cleanPath
            .replaceAll('file:///', '')
            .replaceAll('file://', '')
            .trim()
            .toLowerCase())
        .toSet();

    final assistantBody = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (msg.toolCalls.isNotEmpty) _buildCompactToolCallsBar(context, msg.stepIndex, msg.toolCalls),
        if (msg.thinking.isNotEmpty) ...[
          _buildThinkingFold(context, msg.thinking),
          const SizedBox(height: 10),
        ],
        if (displayMarkdown.isNotEmpty)
          MarkdownMessageBody(
            text: displayMarkdown,
            isDark: isDark,
            resolveMediaUrl: resolveMediaUrl,
            mediaHeaders: mediaHeaders,
            onOpenUrl: onOpenUrl,
            onDownloadPath: (p) => (onOpenFile ?? onDownloadFile)(p),
            onOpenMediaExternal: onOpenMediaExternal,
            highlightQuery: searchQuery,
            isFocusedMatch: isFocusedSearchMatch,
          ),
          for (final pc in pluginCards)
            PluginPresenceCard(
              info: pc,
              isDark: isDark,
              nodeName: nodeName,
              onQuickReply: onSubmitQuickReply,
              onRemoteSignIn: onRemotePluginSignIn,
            ),
          for (final embed in agentEmbeds)
            AgentEmbedCard(
              info: embed,
              isDark: isDark,
              onOpenPreview: () {
                final fileName = FileUtils.extractFilename(embed.src);
                if (onOpenFile != null) {
                  onOpenFile!(embed.src, filename: fileName);
                } else {
                  onDownloadFile(embed.src, filename: fileName);
                }
              },
            ),
          if (actionNotice != null)
            ActionNeededCard(
              notice: actionNotice,
              isDark: isDark,
              onQuickReply: onSubmitQuickReply,
            ),
          for (final fPath in FileUtils.extractDownloadableFiles(displayMarkdown))
            if (!embedPaths.contains(
              FileUtils.parseFileLinkTarget(fPath).cleanPath
                  .replaceAll('file:///', '')
                  .replaceAll('file://', '')
                  .trim()
                  .toLowerCase(),
            ))
              _buildDownloadCard(context, fPath),
          if (askQuestions.isNotEmpty)
            _AskQuestionCard(
              questions: askQuestions,
              isDark: isDark,
              onSubmit: onSubmitQuickReply,
            ),
          for (final notifyTool in blockedNotifies)
            _PlanConfirmCard(
              tool: notifyTool,
              isDark: isDark,
              onOpenFile: (path) => onOpenFile?.call(path),
              onProceed: (canProceedFeedback && onSubmitQuickReply != null)
                  ? () => onSubmitQuickReply!('Proceed')
                  : null,
            ),
          if (!isProcessStep)
            for (final artifact in turnFeedbackArtifacts)
              _FeedbackArtifactCard(
                artifact: artifact,
                isDark: isDark,
                onOpenFile: (onOpenFile != null && artifact.path.isNotEmpty)
                    ? () => onOpenFile!(artifact.path)
                    : null,
                onProceed: (canProceedFeedback && onSubmitQuickReply != null)
                    ? () => onSubmitQuickReply!('Proceed')
                    : null,
              ),
          if (hasTurnChanges)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SessionChangesBar(
                changes: turnChanges!.toChangesData(),
                isDark: isDark,
                badgeText: context.l10n.chatMsgTurnEditedBadge,
                onOpenReview: () => onOpenTurnReview?.call(),
                onOpenFile: (f) => onOpenTurnFile?.call(f),
              ),
            ),
          if (showFooterMeta && msg.content.trim().isNotEmpty)
            Builder(
              builder: (context) {
                final durationLabel =
                    turnDuration != null ? formatTaskDuration(turnDuration!) : '';
                final timeLabel = formatMessageTimestamp(msg.timestamp);
                final cleanModel = modelLabel.trim();
                final mutedColor =
                    isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
                final hasLeftMeta =
                    durationLabel.isNotEmpty || timeLabel.isNotEmpty || cleanModel.isNotEmpty;

                Widget buildMetaContent() {
                  final parts = <Widget>[];
                  if (durationLabel.isNotEmpty) {
                    parts.addAll([
                      Icon(Icons.schedule_rounded, size: 12, color: mutedColor),
                      const SizedBox(width: 4),
                      Text(
                        context.l10n.chatMsgDuration(durationLabel),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: mutedColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ]);
                  }
                  if (timeLabel.isNotEmpty) {
                    if (parts.isNotEmpty) {
                      parts.add(
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text('·', style: TextStyle(fontSize: 11.5, color: mutedColor)),
                        ),
                      );
                    }
                    parts.add(
                      Flexible(
                        child: Text(
                          timeLabel,
                          key: const ValueKey('assistant_msg_timestamp'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: mutedColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    );
                  }
                  if (parts.isEmpty && cleanModel.isNotEmpty) {
                    parts.add(
                      Icon(Icons.info_outline_rounded, size: 13, color: mutedColor),
                    );
                  }
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: parts,
                  );
                }

                Widget leftMeta = buildMetaContent();
                if (cleanModel.isNotEmpty) {
                  leftMeta = Tooltip(
                    message: context.l10n.chatMsgModelTooltip(cleanModel),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () {
                        AppTopToast.show(
                          context,
                          context.l10n.chatMsgModelTooltip(cleanModel),
                          duration: const Duration(milliseconds: 1800),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                        child: leftMeta,
                      ),
                    ),
                  );
                }

                return SelectionContainer.disabled(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                    mainAxisAlignment: hasLeftMeta
                        ? MainAxisAlignment.spaceBetween
                        : MainAxisAlignment.end,
                    children: [
                      if (hasLeftMeta)
                        Flexible(child: leftMeta),
                      if (hasLeftMeta) const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onForkHere != null) ...[
                            _miniActionButton(
                              key: const ValueKey('assistant_fork_btn'),
                              icon: Icons.call_split_rounded,
                              label: 'Fork',
                              color: mutedColor,
                              onTap: onForkHere!,
                            ),
                            const SizedBox(width: 6),
                          ],
                          if (onRetryHere != null) ...[
                            _miniActionButton(
                              key: const ValueKey('assistant_retry_btn'),
                              icon: Icons.refresh_rounded,
                              label: context.l10n.chatMsgRegenerateShort,
                              color: mutedColor,
                              onTap: onRetryHere!,
                            ),
                            const SizedBox(width: 6),
                          ],
                          _miniActionButton(
                            icon: Icons.copy_rounded,
                            label: context.l10n.chatMsgCopyMarkdownShort,
                            color: mutedColor,
                            onTap: () => _copyMessage(context, msg.content),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                );
              },
            ),
      ],
    );

    final bottomSpacing = isProcessStep ? 10.0 : 22.0;

    final wrappedBody = SelectionQuoteArea(
      sourceLabel: context.l10n.chatMsgSourceAi,
      isDark: isDark,
      onAddQuote: onAddQuote,
      child: AppContextMenuRegion(
        onOpenMenu: (pos) => _showMessageContextMenu(
          context,
          pos,
          copyText: msg.content,
          isUserBubble: false,
        ),
        child: assistantBody,
      ),
    );

    if (isFocusedSearchMatch) {
      return Container(
        margin: EdgeInsets.only(bottom: bottomSpacing),
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        decoration: BoxDecoration(
          color: SearchHighlightColors.cardTint(isDark: isDark),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: SearchHighlightColors.cardBorder(isDark: isDark),
            width: 1.2,
          ),
        ),
        child: wrappedBody,
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: wrappedBody,
    );
  }

  Widget _miniActionButton({
    Key? key,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
            Text(label, style: TextStyle(fontSize: 10.5, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _buildUserMediaChip(BuildContext context, MediaAttachment item) {
    final filename = item.displayName;
    final icon = item.isImage
        ? Icons.image_outlined
        : (item.isAudio
            ? Icons.audiotrack_outlined
            : (item.isVideo ? Icons.videocam_outlined : Icons.attach_file_rounded));
    final fg = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final bg = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final border = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.12);
    final heroTag = 'user_media_${msg.messageKey}_${item.uri}';
    return Tooltip(
      message: filename,
      child: InkWell(
        key: ValueKey('user_media_chip_$filename'),
        borderRadius: BorderRadius.circular(8),
        onTap: item.uri.isEmpty
            ? null
            : () {
                if (item.isImage) {
                  _openUserImageDialog(
                    context,
                    resolveMediaUrl(item.uri),
                    item.uri,
                    filename,
                    heroTag,
                  );
                } else if (onOpenFile != null) {
                  onOpenFile!(item.uri, filename: filename);
                } else {
                  onDownloadFile(item.uri, filename: filename);
                }
              },
        child: Container(
          constraints: const BoxConstraints(maxWidth: 220),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  filename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: fg, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserImagePreview(BuildContext context, String rawPath) {
    final url = resolveMediaUrl(rawPath);
    final filename = rawPath.split(RegExp(r'[\\/]')).last;
    final heroTag = 'user_img_${msg.messageKey}_$rawPath';
    return InkWell(
      onTap: () => _openUserImageDialog(context, url, rawPath, filename, heroTag),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        constraints: const BoxConstraints(maxHeight: 240, maxWidth: 320),
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isDark ? Colors.white24 : Colors.black12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Hero(
          tag: heroTag,
          child: Image.network(
            url,
            headers: mediaHeaders,
            fit: BoxFit.contain,
            errorBuilder: (ctx, err, stack) => Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.image_outlined, size: 16, color: Colors.white70),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      context.l10n.chatMsgImageUploaded(filename),
                      style: const TextStyle(fontSize: 10, color: Colors.white70),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openUserImageDialog(
    BuildContext context,
    String imageUrl,
    String rawPath,
    String filename,
    Object heroTag,
  ) {
    showImmersiveImageLightbox(
      context,
      imageUrl: imageUrl,
      title: filename,
      headers: mediaHeaders,
      heroTag: heroTag,
      onOpenExternal: () {
        if (onOpenMediaExternal != null) {
          onOpenMediaExternal!(rawPath);
        } else {
          onDownloadFile(rawPath, filename: filename);
        }
      },
    );
  }

  Widget _buildCompactToolCallsBar(BuildContext context, int stepIndex, List<ToolCallItem> toolCalls) {
    final primary = Theme.of(context).colorScheme.primary;
    final lineBorder = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: lineBorder, width: 2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: toolCalls.map((tool) {
          final name = tool.name;
          final args = tool.args;
          final presentation = RichPresenceParser.describeToolCall(tool, context.l10n);
          final label = presentation.label;
          final icon = presentation.icon;
          final editTargetPath = presentation.editTargetPath;
          final isPluginOrMcp = presentation.isPluginOrMcp;

          final canOpenDiff = editTargetPath != null && onOpenEditDiff != null;
          final canOpenDetail = !canOpenDiff && onOpenToolDetail != null;
          final isInteractive = canOpenDiff || canOpenDetail;
          final highlightAccent = canOpenDiff || isPluginOrMcp;
          final trimmedQuery = searchQuery.trim().toLowerCase();
          final toolMatchesSearch = trimmedQuery.isNotEmpty &&
              (name.toLowerCase().contains(trimmedQuery) ||
                  label.toLowerCase().contains(trimmedQuery) ||
                  args.values.any((v) => v.toString().toLowerCase().contains(trimmedQuery)));

          final rowTextStyle = TextStyle(
            fontSize: 12.5,
            fontFamily: AppFonts.codeFontFamily,
            fontFamilyFallback: AppFonts.codeFallbacks,
            color: isInteractive ? textPrimary : textSecondary,
          );

          final rowContent = Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: toolMatchesSearch
                ? BoxDecoration(
                    color: SearchHighlightColors.cardTint(isDark: isDark),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: SearchHighlightColors.cardBorder(isDark: isDark)),
                  )
                : null,
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 13,
                  color: highlightAccent
                      ? primary
                      : (canOpenDetail ? textSecondary : textTertiary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: toolMatchesSearch
                      ? Text.rich(
                          buildHighlightedTextSpan(
                            text: label,
                            query: searchQuery,
                            baseStyle: rowTextStyle,
                            isDark: isDark,
                            isFocused: isFocusedSearchMatch,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : Text(
                          label,
                          style: rowTextStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                if (canOpenDiff) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.difference_outlined, size: 13, color: primary),
                ] else if (canOpenDetail) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.open_in_new_rounded, size: 12, color: textTertiary),
                ],
              ],
            ),
          );

          if (!isInteractive) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: rowContent,
            );
          }

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  if (canOpenDiff) {
                    onOpenEditDiff!(editTargetPath, stepIndex);
                  } else if (canOpenDetail) {
                    onOpenToolDetail!(stepIndex, tool);
                  }
                },
                child: rowContent,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  (String, IconData) _resolveErrorPresentation(BuildContext context, String text) {
    final l10n = context.l10n;
    final lower = text.toLowerCase();
    if (lower.contains('429') ||
        lower.contains('resource_exhausted') ||
        lower.contains('quota') ||
        lower.contains('额度')) {
      return (l10n.chatMsgErrQuotaExhausted, Icons.hourglass_disabled_rounded);
    }
    if (lower.contains('503') ||
        lower.contains('unavailable') ||
        lower.contains('no capacity')) {
      return (l10n.chatMsgErrServiceUnavailable, Icons.cloud_off_rounded);
    }
    if (lower.contains('timeout') || lower.contains('deadline exceeded')) {
      return (l10n.chatMsgErrTimeout, Icons.timer_off_rounded);
    }
    return (l10n.chatMsgErrFailed, Icons.error_outline_rounded);
  }

  Widget _buildErrorCard(BuildContext context) {
    final errorText = msg.content.trim();
    final (title, icon) = _resolveErrorPresentation(context, errorText);
    final bgColor = isDark ? const Color(0xFF2B181A) : const Color(0xFFFEF2F2);
    final borderColor = isDark ? const Color(0xFF6E2930) : const Color(0xFFFECACA);
    final accentColor = isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
    final bodyColor = isDark ? const Color(0xFFFEE2E2) : const Color(0xFF7F1D1D);
    final mutedColor = isDark ? const Color(0xFFFCA5A5).withValues(alpha: 0.72) : const Color(0xFF991B1B);
    final durationLabel = turnDuration != null ? formatTaskDuration(turnDuration!) : '';
    final timeLabel = formatMessageTimestamp(msg.timestamp);
    final cleanModel = modelLabel.trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isFocusedSearchMatch ? SearchHighlightColors.cardBorder(isDark: isDark) : borderColor,
          width: isFocusedSearchMatch ? 1.6 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: accentColor),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
              if (durationLabel.isNotEmpty || timeLabel.isNotEmpty)
                Tooltip(
                  message: cleanModel.isNotEmpty ? context.l10n.chatMsgModelTooltip(cleanModel) : '',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (durationLabel.isNotEmpty) ...[
                        Icon(Icons.schedule_rounded, size: 11, color: mutedColor),
                        const SizedBox(width: 3),
                        Text(
                          context.l10n.chatMsgDuration(durationLabel),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: mutedColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                      if (durationLabel.isNotEmpty && timeLabel.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text('·', style: TextStyle(fontSize: 10.5, color: mutedColor)),
                        ),
                      if (timeLabel.isNotEmpty)
                        Text(
                          timeLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: mutedColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          searchQuery.trim().isNotEmpty
              ? Text.rich(
                  buildHighlightedTextSpan(
                    text: errorText,
                    query: searchQuery,
                    baseStyle: TextStyle(
                      fontSize: 13,
                      height: 1.48,
                      color: bodyColor,
                    ),
                    isDark: isDark,
                    isFocused: isFocusedSearchMatch,
                  ),
                )
              : Text(
                  errorText,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.48,
                    color: bodyColor,
                  ),
                ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (onSwitchModel != null &&
                  (errorText.toLowerCase().contains('429') ||
                      errorText.toLowerCase().contains('quota') ||
                      errorText.toLowerCase().contains('resource_exhausted') ||
                      errorText.toLowerCase().contains('503') ||
                      errorText.contains('额度'))) ...[
                _miniActionButton(
                  icon: Icons.swap_horiz_rounded,
                  label: context.l10n.chatModelSwitchLabel,
                  color: accentColor,
                  onTap: onSwitchModel!,
                ),
                const SizedBox(width: 10),
              ],
              _miniActionButton(
                icon: Icons.copy_rounded,
                label: context.l10n.chatMsgCopyError,
                color: mutedColor,
                onTap: () => _copyMessage(context, errorText),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildThinkingFold(BuildContext context, String thinkingText) {
    final preview = thinkingText.trim().split('\n').first;
    final cleanPreview = TextUtils.truncateSafe(preview, 36, ellipsis: '...');
    final muted = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final trimmedQuery = searchQuery.trim();
    final thinkingMatches = trimmedQuery.isNotEmpty &&
        thinkingText.toLowerCase().contains(trimmedQuery.toLowerCase());
    final thinkingStyle = TextStyle(
      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
      fontSize: 12.5,
      height: 1.5,
    );

    return Material(
      color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: thinkingMatches
              ? SearchHighlightColors.cardBorder(isDark: isDark)
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('think_${msg.messageKey}_$thinkingMatches'),
          initiallyExpanded: thinkingMatches,
          expansionAnimationStyle: const AnimationStyle(
            duration: Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          childrenPadding: const EdgeInsets.only(left: 10, right: 10, bottom: 10),
          leading: Icon(Icons.auto_awesome_outlined, color: muted, size: 16),
          title: Text(
            thinkingMatches ? context.l10n.chatMsgThinkingSearchHit(cleanPreview) : context.l10n.chatMsgThinkingPreview(cleanPreview),
            style: TextStyle(
              color: thinkingMatches ? SearchHighlightColors.cardBorder(isDark: isDark) : muted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          children: [
            thinkingMatches
                ? Text.rich(
                    buildHighlightedTextSpan(
                      text: thinkingText,
                      query: trimmedQuery,
                      baseStyle: thinkingStyle,
                      isDark: isDark,
                      isFocused: isFocusedSearchMatch,
                    ),
                  )
                : Text(
                    thinkingText,
                    style: thinkingStyle,
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadCard(BuildContext context, String filePath) {
    final parsed = FileUtils.parseFileLinkTarget(filePath);
    final cleanPath = parsed.cleanPath.replaceAll('file:///', '').replaceAll('file://', '').trim();
    final fileName = cleanPath.split(RegExp(r'[\\/]')).last;
    final canPreview = onOpenFile != null &&
        (!FileUtils.isBinaryFile(cleanPath) ||
            FileUtils.isImageFile(cleanPath) ||
            FileUtils.isPdfFile(cleanPath) ||
            FileUtils.isOfficePreviewableFile(cleanPath) ||
            FileUtils.isHtmlFile(cleanPath));
    final primary = Theme.of(context).colorScheme.primary;
    final surfaceBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Tooltip(
      message: cleanPath,
      waitDuration: const Duration(milliseconds: 350),
      child: InkWell(
        onTap: canPreview
            ? () => onOpenFile!(filePath, filename: fileName)
            : () => onDownloadFile(cleanPath, filename: fileName),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: surfaceBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border, width: 1.0),
          ),
          child: Row(
            children: [
              Icon(
                FileUtils.getFileIconData(fileName, false),
                size: 18,
                color: FileUtils.getFileIconColor(fileName, false, context),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  fileName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    fontFamily: AppFonts.codeFontFamily,
                    fontFamilyFallback: AppFonts.codeFallbacks,
                    color: textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (canPreview) ...[
                InkWell(
                  onTap: () => onOpenFile!(filePath, filename: fileName),
                  borderRadius: BorderRadius.circular(7),
                  child: Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: isDark ? 0.12 : 0.08),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: primary.withValues(alpha: isDark ? 0.34 : 0.28),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.visibility_outlined, size: 13.5, color: primary),
                        const SizedBox(width: 4),
                        Text(
                          context.l10n.chatMsgPreview,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: context.l10n.chatMsgDownloadFileTooltip,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  onPressed: () => onDownloadFile(cleanPath, filename: fileName),
                  icon: Icon(
                    Icons.download_rounded,
                    size: 17,
                    color: textSecondary,
                  ),
                ),
              ] else
                OutlinedButton.icon(
                  onPressed: () => onDownloadFile(cleanPath, filename: fileName),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primary,
                    side: BorderSide(color: primary.withValues(alpha: 0.35), width: 1.0),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: const Size(0, 28),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                  ),
                  icon: const Icon(Icons.download_rounded, size: 13.5),
                  label: Text(context.l10n.chatMsgDownload, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AskQuestionCard extends StatefulWidget {
  final List<AskQuestionItem> questions;
  final bool isDark;
  final Future<String?> Function(String replyText)? onSubmit;

  const _AskQuestionCard({
    required this.questions,
    required this.isDark,
    this.onSubmit,
  });

  @override
  State<_AskQuestionCard> createState() => _AskQuestionCardState();
}

class _AskQuestionCardState extends State<_AskQuestionCard> {
  final Map<int, Set<String>> _selected = {};
  final TextEditingController _noteCtrl = TextEditingController();
  bool _submitting = false;
  bool _submitted = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  void _toggleOption(int qIdx, String opt, bool multiSelect) {
    if (_submitted) return;
    setState(() {
      final current = Set<String>.from(_selected[qIdx] ?? const <String>{});
      if (multiSelect) {
        if (!current.add(opt)) current.remove(opt);
      } else {
        current
          ..clear()
          ..add(opt);
      }
      _selected[qIdx] = current;
    });
  }

  Future<void> _handleSubmit() async {
    if (widget.onSubmit == null || _submitting) return;
    final buf = StringBuffer('[选择回复]\n');
    for (var i = 0; i < widget.questions.length; i++) {
      final q = widget.questions[i];
      final chosen = _selected[i]?.toList() ?? const [];
      buf.writeln('${i + 1}. ${q.question}');
      buf.writeln('   选择: ${chosen.isEmpty ? "（未选）" : chosen.join("、")}');
    }
    final extra = _noteCtrl.text.trim();
    if (extra.isNotEmpty) {
      buf.writeln('补充说明: $extra');
    }

    setState(() => _submitting = true);
    final err = await widget.onSubmit!(buf.toString().trim());
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (err == null) {
        _submitted = true;
      }
    });
    if (err != null) {
      AppTopToast.show(context, err, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final hasAnySelection = _selected.values.any((s) => s.isNotEmpty) || _noteCtrl.text.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.quiz_outlined, size: 16, color: primary),
              const SizedBox(width: 6),
              Text(
                context.l10n.chatMsgConfirmOptionsTitle,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const Spacer(),
              if (_submitted)
                Text(
                  context.l10n.chatMsgSentBadge,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.greenAccent.shade400),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < widget.questions.length; i++) ...[
            Text(
              '${i + 1}. ${widget.questions[i].question}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            for (final opt in widget.questions[i].options)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: InkWell(
                  onTap: _submitted ? null : () => _toggleOption(i, opt, widget.questions[i].isMultiSelect),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: (_selected[i]?.contains(opt) ?? false)
                          ? primary.withValues(alpha: 0.16)
                          : (isDark ? const Color(0xFF161F30) : Colors.white),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (_selected[i]?.contains(opt) ?? false)
                            ? primary
                            : (isDark ? Colors.white12 : Colors.black12),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          widget.questions[i].isMultiSelect
                              ? ((_selected[i]?.contains(opt) ?? false)
                                  ? Icons.check_box_rounded
                                  : Icons.check_box_outline_blank_rounded)
                              : ((_selected[i]?.contains(opt) ?? false)
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded),
                          size: 16,
                          color: (_selected[i]?.contains(opt) ?? false)
                              ? primary
                              : (isDark ? Colors.white38 : Colors.black38),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            opt,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 6),
          ],
          if (!_submitted && widget.onSubmit != null) ...[
            TextField(
              controller: _noteCtrl,
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 12, color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                isDense: true,
                hintText: context.l10n.chatMsgOptionsExtraHint,
                hintStyle: TextStyle(fontSize: 11.5, color: isDark ? Colors.white30 : Colors.black26),
                filled: true,
                fillColor: isDark ? const Color(0xFF161F30) : Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: (_submitting || !hasAnySelection) ? null : _handleSubmit,
                icon: _submitting
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded, size: 14),
                label: Text(_submitting ? context.l10n.chatMsgSubmitting : context.l10n.chatMsgSubmitOptions, style: const TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Collapsible container that aggregates intermediate AI process steps for a turn.
class TurnProcessFoldCard extends StatefulWidget {
  final int stepCount;
  final int toolCount;
  final String previewText;
  final bool isExpanded;
  final bool isDark;
  final bool isRunning;
  final bool highlightMatch;
  final VoidCallback onToggle;
  final List<Widget> children;

  const TurnProcessFoldCard({
    super.key,
    required this.stepCount,
    required this.toolCount,
    required this.previewText,
    required this.isExpanded,
    required this.isDark,
    this.isRunning = false,
    this.highlightMatch = false,
    required this.onToggle,
    required this.children,
  });

  @override
  State<TurnProcessFoldCard> createState() => _TurnProcessFoldCardState();
}

class _TurnProcessFoldCardState extends State<TurnProcessFoldCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerCtrl;

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .contains('TestWidgetsFlutterBinding');

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _syncShimmer();
  }

  @override
  void didUpdateWidget(covariant TurnProcessFoldCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isRunning != widget.isRunning) {
      _syncShimmer();
    }
  }

  void _syncShimmer() {
    if (widget.isRunning && !_isWidgetTest) {
      if (!_shimmerCtrl.isAnimating) {
        _shimmerCtrl.repeat();
      }
    } else {
      if (_shimmerCtrl.isAnimating) {
        _shimmerCtrl.stop();
      }
      _shimmerCtrl.value = 0.0;
    }
  }

  @override
  void dispose() {
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final surface = widget.isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = widget.highlightMatch
        ? SearchHighlightColors.cardBorder(isDark: widget.isDark)
        : (widget.isDark ? AppColors.darkBorder : AppColors.lightBorder);
    final textPrimary = widget.isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textTertiary = widget.isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    final titleParts = <String>[
      context.l10n.chatMsgExecutionProcess,
      context.l10n.chatMsgStepsCount(widget.stepCount),
    ];
    if (widget.toolCount > 0) {
      titleParts.add(context.l10n.chatMsgToolsCount(widget.toolCount));
    }
    final titleText = titleParts.join(' · ');

    final headerBody = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_outlined, size: 14, color: primary),
          const SizedBox(width: 8),
          Text(
            titleText,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (widget.previewText.isNotEmpty) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.previewText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: textTertiary,
                ),
              ),
            ),
          ] else
            const Spacer(),
          const SizedBox(width: 6),
          AnimatedRotation(
            turns: widget.isExpanded ? 0.5 : 0.0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: textTertiary,
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(9.0),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: const ValueKey('turn_process_fold_toggle'),
              mouseCursor: SystemMouseCursors.click,
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onToggle();
              },
              child: widget.isRunning
                  ? AnimatedBuilder(
                      animation: _shimmerCtrl,
                      builder: (_, child) {
                        final shift = -1.6 + _shimmerCtrl.value * 3.2;
                        final glintColor = widget.isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : primary.withValues(alpha: 0.06);
                        return DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(shift - 0.6, 0),
                              end: Alignment(shift + 0.6, 0),
                              colors: [
                                Colors.transparent,
                                glintColor,
                                Colors.transparent,
                              ],
                            ),
                          ),
                          child: child,
                        );
                      },
                      child: headerBody,
                    )
                  : headerBody,
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: widget.isExpanded
                  ? Container(
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: borderColor, width: 1.0)),
                      ),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: widget.children,
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}


class _PlanConfirmCard extends StatefulWidget {
  final ToolCallItem tool;
  final bool isDark;
  final ValueChanged<String>? onOpenFile;
  final VoidCallback? onProceed;

  const _PlanConfirmCard({
    required this.tool,
    required this.isDark,
    this.onOpenFile,
    this.onProceed,
  });

  @override
  State<_PlanConfirmCard> createState() => _PlanConfirmCardState();
}

class _PlanConfirmCardState extends State<_PlanConfirmCard> {
  bool _submitted = false;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final borderColor = widget.isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final cardBg = widget.isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textPrimary = widget.isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = widget.isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    final rawMsg = (widget.tool.args['Message'] ?? widget.tool.args['message'] ?? '').toString().trim();
    final rawPaths = widget.tool.args['PathsToReview'] ?? widget.tool.args['paths_to_review'];
    final paths = rawPaths is List
        ? rawPaths.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : const <String>[];

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.assignment_turned_in_outlined, size: 16, color: primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Plan Review',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (rawMsg.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              rawMsg,
              style: TextStyle(fontSize: 12.5, color: textSecondary, height: 1.45),
            ),
          ],
          if (paths.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in paths)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: widget.onOpenFile != null ? () => widget.onOpenFile!(p) : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.description_outlined, size: 13, color: primary),
                          const SizedBox(width: 4),
                          Text(
                            p.split(RegExp(r'[/\\]')).last,
                            style: TextStyle(fontSize: 11.5, color: textPrimary),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (widget.onProceed != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _submitted
                    ? null
                    : () {
                        setState(() => _submitted = true);
                        widget.onProceed!();
                      },
                icon: Icon(_submitted ? Icons.check_rounded : Icons.play_arrow_rounded, size: 16),
                label: Text(_submitted ? 'Proceeded' : 'Proceed'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}


class FeedbackArtifactRequest {
  final String title;
  final String summary;
  final String path;

  const FeedbackArtifactRequest({
    required this.title,
    required this.summary,
    required this.path,
  });
}

String _unwrapJsonQuotedString(dynamic raw) {
  final s = (raw ?? '').toString().trim();
  if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
    try {
      final decoded = jsonDecode(s);
      if (decoded is String) return decoded.trim();
    } catch (_) {}
  }
  return s;
}

String _prettyArtifactTitle(String filePath) {
  final name = filePath.split(RegExp(r'[/\\]')).last.trim();
  if (name.isEmpty) return 'Implementation Plan';
  final stem = name.replaceFirst(RegExp(r'\.[^.]+$'), '');
  final lower = stem.toLowerCase();
  if (lower == 'implementation_plan') return 'Implementation Plan';
  if (lower == 'walkthrough') return 'Walkthrough';
  if (lower == 'task') return 'Task';
  return stem
      .split(RegExp(r'[_-]+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

List<FeedbackArtifactRequest> extractFeedbackArtifacts(Iterable<ToolCallItem> tools) {
  const artifactTools = {
    'write_file',
    'edit_file',
    'write_to_file',
    'replace_file_content',
    'multi_replace_file_content',
  };
  final byPath = <String, FeedbackArtifactRequest>{};
  for (final tool in tools) {
    if (!artifactTools.contains(tool.name)) continue;
    final rawMeta = tool.args['ArtifactMetadata'] ?? tool.args['artifact_metadata'];
    Map<String, dynamic>? meta;
    if (rawMeta is Map) {
      meta = Map<String, dynamic>.from(rawMeta);
    } else if (rawMeta is String && rawMeta.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMeta);
        if (decoded is Map) meta = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    if (meta == null) continue;
    final reqFb = meta['RequestFeedback'] ?? meta['request_feedback'];
    if (reqFb != true) continue;
    final path = _unwrapJsonQuotedString(
      tool.args['Path'] ?? tool.args['TargetFile'] ?? tool.args['path'] ?? '',
    );
    final summary = _unwrapJsonQuotedString(
      meta['Summary'] ?? meta['summary'] ?? '',
    );
    final key = path.toLowerCase();
    byPath[key] = FeedbackArtifactRequest(
      title: _prettyArtifactTitle(path),
      summary: summary,
      path: path,
    );
  }
  return byPath.values.toList();
}

class _FeedbackArtifactCard extends StatefulWidget {
  final FeedbackArtifactRequest artifact;
  final bool isDark;
  final VoidCallback? onOpenFile;
  final VoidCallback? onProceed;

  const _FeedbackArtifactCard({
    required this.artifact,
    required this.isDark,
    this.onOpenFile,
    this.onProceed,
  });

  @override
  State<_FeedbackArtifactCard> createState() => _FeedbackArtifactCardState();
}

class _FeedbackArtifactCardState extends State<_FeedbackArtifactCard> {
  bool _submitted = false;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final borderColor = widget.isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final cardBg = widget.isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textPrimary = widget.isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = widget.isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final lang = Localizations.localeOf(context).languageCode;
    final proceedLabel = switch (lang) {
      'zh' => _submitted ? '已继续' : '继续',
      'ja' => _submitted ? '続行済み' : '続行',
      _ => _submitted ? 'Proceeded' : 'Proceed',
    };

    return Container(
      key: const ValueKey('feedback_artifact_card'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: widget.onOpenFile,
            child: Row(
              children: [
                Icon(Icons.description_outlined, size: 16, color: primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.artifact.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                ),
                if (widget.onOpenFile != null)
                  Icon(Icons.open_in_new_rounded, size: 14, color: textSecondary),
              ],
            ),
          ),
          if (widget.artifact.summary.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              widget.artifact.summary,
              style: TextStyle(fontSize: 12.5, color: textSecondary, height: 1.45),
            ),
          ],
          if (widget.onProceed != null) ...[
            const SizedBox(height: 10),
            FilledButton(
              key: const ValueKey('feedback_artifact_proceed_btn'),
              onPressed: _submitted
                  ? null
                  : () {
                      setState(() => _submitted = true);
                      widget.onProceed!();
                    },
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              ),
              child: Text(
                proceedLabel,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
