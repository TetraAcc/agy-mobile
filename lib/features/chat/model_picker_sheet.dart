import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import 'model_brand_icon.dart';

class _ModelFamilyGroup {
  final String familyName;
  final String group;
  final String icon;
  final String tag;
  final double? remainingFraction;
  final bool isOrchestrator;
  final List<_ModelVariantEntry> variants;

  const _ModelFamilyGroup({
    required this.familyName,
    required this.group,
    required this.icon,
    required this.tag,
    required this.remainingFraction,
    required this.isOrchestrator,
    required this.variants,
  });

  String get shortName => isOrchestrator ? 'Orchestrator' : formatCompactFamilyName(familyName);

  bool containsModelId(String id) => id.isNotEmpty && variants.any((v) => v.option.id == id);

  _ModelVariantEntry? findVariant(String id) {
    if (id.isEmpty) return null;
    for (final v in variants) {
      if (v.option.id == id) return v;
    }
    return null;
  }
}

class _ModelVariantEntry {
  final String variantLabel;
  final OfficialModelOption option;

  const _ModelVariantEntry({
    required this.variantLabel,
    required this.option,
  });
}

class ModelPickerSheet extends StatefulWidget {
  final bool isDark;
  final List<OfficialModelOption> models;
  final String activeModel;
  final String pendingModel;
  final String selectedExecutionModel;
  final ValueChanged<String?> onSelectModel;
  final ValueChanged<String?>? onSelectExecutionModel;
  final String? sheetTitle;
  final String? subtitleOverride;
  final bool allowKeepCurrent;
  final String? selectedMode;
  final ValueChanged<String>? onSelectMode;
  final String? selectedEffort;
  final ValueChanged<String>? onSelectEffort;

  const ModelPickerSheet({
    super.key,
    required this.isDark,
    required this.models,
    required this.activeModel,
    required this.pendingModel,
    this.selectedExecutionModel = '',
    required this.onSelectModel,
    this.onSelectExecutionModel,
    this.sheetTitle,
    this.subtitleOverride,
    this.allowKeepCurrent = true,
    this.selectedMode,
    this.onSelectMode,
    this.selectedEffort,
    this.onSelectEffort,
  });

  static Future<void> show(
    BuildContext context, {
    required bool isDark,
    required List<OfficialModelOption> models,
    required String activeModel,
    required String pendingModel,
    String selectedExecutionModel = '',
    required ValueChanged<String?> onSelectModel,
    ValueChanged<String?>? onSelectExecutionModel,
    String? sheetTitle,
    String? subtitleOverride,
    bool allowKeepCurrent = true,
  }) {
    final isWide = MediaQuery.sizeOf(context).width >= 580;
    if (isWide) {
      return showDialog<void>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: isDark ? 0.48 : 0.24),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ModelPickerSheet(
            isDark: isDark,
            models: models,
            activeModel: activeModel,
            pendingModel: pendingModel,
            selectedExecutionModel: selectedExecutionModel,
            onSelectModel: onSelectModel,
            onSelectExecutionModel: onSelectExecutionModel,
            sheetTitle: sheetTitle,
            subtitleOverride: subtitleOverride,
            allowKeepCurrent: allowKeepCurrent,
          ),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ModelPickerSheet(
        isDark: isDark,
        models: models,
        activeModel: activeModel,
        pendingModel: pendingModel,
        selectedExecutionModel: selectedExecutionModel,
        onSelectModel: onSelectModel,
        onSelectExecutionModel: onSelectExecutionModel,
        sheetTitle: sheetTitle,
        subtitleOverride: subtitleOverride,
        allowKeepCurrent: allowKeepCurrent,
      ),
    );
  }

  @override
  State<ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<ModelPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _focusedFamily;
  String? _expandedFamily;
  String _orchPlannerId = '';
  String _orchExecId = '';
  bool _initialized = false;

  static final RegExp _parenVariantRe = RegExp(r'^(.*?)\s*\(([^()]+)\)\s*$');
  static const List<String> _variantOrder = [
    'low',
    'fast',
    'medium',
    'high',
    'xhigh',
    'max',
    'thinking',
    'neon',
    'carbon',
    'argon',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final targetId = widget.pendingModel.isNotEmpty ? widget.pendingModel : widget.activeModel;
    final families = _buildFamilies(widget.models);
    final nonOrchModels = widget.models
        .where((m) => !_isOrchestratorOption(m))
        .toList();

    final isDualActive = widget.selectedExecutionModel.trim().isNotEmpty ||
        targetId.toLowerCase().contains('orchestrator');

    if (isDualActive) {
      _focusedFamily = families.any((f) => f.isOrchestrator) ? 'Orchestrator' : null;
      _expandedFamily = _focusedFamily;
    }

    if (_focusedFamily == null) {
      for (final f in families) {
        if (f.containsModelId(targetId)) {
          _focusedFamily = f.familyName;
          if (f.variants.length > 1 || f.isOrchestrator) {
            _expandedFamily = f.familyName;
          }
          break;
        }
      }
    }
    _focusedFamily ??= families.isNotEmpty ? families.first.familyName : null;

    final plannerFamilies = _filterOrchestratorFamilies(families, _orchPlannerKeywords);
    final execFamilies = _filterOrchestratorFamilies(families, _orchExecKeywords);

    if (plannerFamilies.isNotEmpty) {
      final hasTarget = plannerFamilies.any((f) => f.containsModelId(targetId));
      _orchPlannerId = hasTarget
          ? targetId
          : _preferredVariantId(plannerFamilies.first, prefer: 'high');
    } else if (nonOrchModels.isNotEmpty) {
      final hasTargetAsNonOrch = nonOrchModels.any((m) => m.id == targetId);
      _orchPlannerId = hasTargetAsNonOrch ? targetId : nonOrchModels.first.id;
    }

    if (execFamilies.isNotEmpty) {
      final savedExec = widget.selectedExecutionModel.trim();
      if (savedExec.isNotEmpty && execFamilies.any((f) => f.containsModelId(savedExec))) {
        _orchExecId = savedExec;
      } else {
        final fallbackFamily = execFamilies.firstWhere(
          (f) => _matchesKeyword(f, 'hydrogen'),
          orElse: () => execFamilies.firstWhere(
            (f) => !f.containsModelId(_orchPlannerId),
            orElse: () => execFamilies.first,
          ),
        );
        _orchExecId = _preferredVariantId(fallbackFamily, prefer: 'medium');
      }
    } else if (nonOrchModels.isNotEmpty) {
      final savedExec = widget.selectedExecutionModel.trim();
      if (savedExec.isNotEmpty && nonOrchModels.any((m) => m.id == savedExec)) {
        _orchExecId = savedExec;
      } else {
        final fallbackExec = nonOrchModels.firstWhere(
          (m) => m.id != _orchPlannerId,
          orElse: () => nonOrchModels.first,
        );
        _orchExecId = fallbackExec.id;
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static const List<String> _orchPlannerKeywords = ['neon', 'carbon', 'opus'];
  static const List<String> _orchExecKeywords = ['neon', 'hydrogen', 'sonnet'];

  static bool _matchesKeyword(_ModelFamilyGroup family, String keyword) {
    final kw = keyword.toLowerCase();
    if (family.familyName.toLowerCase().contains(kw)) return true;
    return family.variants.any(
      (v) => v.option.id.toLowerCase().contains(kw) || v.option.displayName.toLowerCase().contains(kw),
    );
  }

  static List<_ModelFamilyGroup> _filterOrchestratorFamilies(
    List<_ModelFamilyGroup> allFamilies,
    List<String> keywords,
  ) {
    final nonOrch = allFamilies.where((f) => !f.isOrchestrator && f.variants.isNotEmpty).toList();
    final result = <_ModelFamilyGroup>[];
    final seen = <String>{};
    for (final kw in keywords) {
      final matches = nonOrch.where((f) => !seen.contains(f.familyName) && _matchesKeyword(f, kw)).toList();
      if (matches.isEmpty) continue;
      // 优先非 leaving soon 的同系列模型
      final activeMatches = matches.where((f) => !_isLeavingSoon(f.tag)).toList();
      final chosen = activeMatches.isNotEmpty ? activeMatches.first : matches.first;
      seen.add(chosen.familyName);
      result.add(chosen);
    }
    return result.isNotEmpty ? result : nonOrch;
  }

  static String _preferredVariantId(_ModelFamilyGroup family, {String prefer = 'medium'}) {
    if (family.variants.isEmpty) return '';
    final hit = family.variants.where((v) => v.variantLabel.trim().toLowerCase() == prefer);
    if (hit.isNotEmpty) return hit.first.option.id;
    return family.variants.first.option.id;
  }

  static bool _isOrchestratorOption(OfficialModelOption opt) {
    final g = opt.group.trim().toLowerCase();
    final id = opt.id.trim().toLowerCase();
    final name = opt.displayName.trim().toLowerCase();
    return g == 'orchestrator' || id.contains('orchestrator') || name.contains('orchestrator');
  }

  static bool _isLeavingSoon(String tag) => tag.toLowerCase().contains('leaving soon');

  (String family, String variant) _splitFamilyAndVariant(OfficialModelOption opt) {
    final m = _parenVariantRe.firstMatch(opt.displayName.trim());
    if (m != null) {
      final base = (m.group(1) ?? '').trim();
      final variant = (m.group(2) ?? '').trim();
      if (base.isNotEmpty && variant.isNotEmpty) {
        return (base, variant);
      }
    }
    return (opt.displayName.trim(), '');
  }

  int _variantRank(String label) {
    final idx = _variantOrder.indexOf(label.trim().toLowerCase());
    return idx >= 0 ? idx : _variantOrder.length;
  }

  List<_ModelFamilyGroup> _buildFamilies(List<OfficialModelOption> list) {
    final map = <String, List<_ModelVariantEntry>>{};
    final meta = <String, OfficialModelOption>{};
    final order = <String>[];

    double? sharedGeminiQuota;
    for (final opt in list) {
      if (opt.group.toLowerCase() == 'gemini' && opt.remainingFraction != null) {
        sharedGeminiQuota = opt.remainingFraction;
        break;
      }
    }

    final hasOrchOption = list.any(_isOrchestratorOption);
    if (hasOrchOption && widget.onSelectExecutionModel != null) {
      final orchOpt = list.firstWhere(_isOrchestratorOption);
      order.add('Orchestrator');
      meta['Orchestrator'] = orchOpt;
      map['Orchestrator'] = <_ModelVariantEntry>[];
    }

    for (final opt in list) {
      if (_isOrchestratorOption(opt)) {
        if (widget.onSelectExecutionModel != null) {
          map['Orchestrator']!.add(_ModelVariantEntry(
            variantLabel: opt.displayName,
            option: opt,
          ));
          continue;
        }
      }
      final (family, variant) = _splitFamilyAndVariant(opt);
      if (!map.containsKey(family)) {
        order.add(family);
        meta[family] = opt;
        map[family] = <_ModelVariantEntry>[];
      }
      map[family]!.add(_ModelVariantEntry(
        variantLabel: variant.isNotEmpty ? variant : context.l10n.chatModelVariantDefault,
        option: opt,
      ));
    }

    const preferredOrder = ['Orchestrator', 'Gemini', 'Claude', 'GPT', 'Other'];
    final groups = order.map((family) {
      final first = meta[family]!;
      final isOrch = family == 'Orchestrator' && widget.onSelectExecutionModel != null;
      final variants = map[family]!
        ..sort((a, b) {
          final ra = _variantRank(a.variantLabel);
          final rb = _variantRank(b.variantLabel);
          return ra != rb ? ra.compareTo(rb) : a.variantLabel.compareTo(b.variantLabel);
        });
      double? rem;
      if (isOrch) {
        rem = sharedGeminiQuota ?? first.remainingFraction;
      } else {
        for (final v in variants) {
          if (v.option.remainingFraction != null) {
            rem = v.option.remainingFraction;
            break;
          }
        }
      }
      return _ModelFamilyGroup(
        familyName: family,
        group: isOrch ? 'Orchestrator' : (first.group.isNotEmpty ? first.group : 'Other'),
        icon: first.icon,
        tag: first.thinkingBadge,
        remainingFraction: rem,
        isOrchestrator: isOrch,
        variants: variants,
      );
    }).toList();

    groups.sort((a, b) {
      final ia = preferredOrder.indexOf(a.group);
      final ib = preferredOrder.indexOf(b.group);
      final ra = ia >= 0 ? ia : preferredOrder.length;
      final rb = ib >= 0 ? ib : preferredOrder.length;
      if (ra != rb) return ra.compareTo(rb);
      final la = _isLeavingSoon(a.tag) ? 1 : 0;
      final lb = _isLeavingSoon(b.tag) ? 1 : 0;
      if (la != lb) return la.compareTo(lb);
      return 0;
    });
    return groups;
  }

  Color _quotaColor(double frac) {
    if (frac >= 0.5) return AppColors.statusGreen(widget.isDark);
    if (frac >= 0.15) return AppColors.statusAmber(widget.isDark);
    return AppColors.statusRed(widget.isDark);
  }

  Future<void> _openCustomModelDialog() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _CustomModelIdDialog(
        isDark: widget.isDark,
        initialValue: widget.pendingModel.isNotEmpty ? widget.pendingModel : widget.activeModel,
      ),
    );
    if (!mounted || result == null || result.trim().isEmpty) return;
    widget.onSelectExecutionModel?.call('');
    widget.onSelectModel(result.trim());
    Navigator.of(context).pop();
  }

  void _selectOption(OfficialModelOption opt) {
    final isCurrent = widget.allowKeepCurrent &&
        widget.activeModel == opt.id &&
        widget.selectedExecutionModel.trim().isEmpty;
    widget.onSelectExecutionModel?.call('');
    widget.onSelectModel(isCurrent ? null : opt.id);
    Navigator.of(context).pop();
  }

  void _applyOrchestrator() {
    if (_orchPlannerId.isEmpty) return;
    widget.onSelectExecutionModel?.call(_orchExecId);
    widget.onSelectModel(_orchPlannerId);
    Navigator.of(context).pop();
  }

  Widget _buildQuotaBadge(double? frac, {bool showBar = false}) {
    if (frac == null) return const SizedBox.shrink();
    final pct = (frac * 100).round().clamp(0, 100);
    final color = _quotaColor(frac);
    final muted = widget.isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showBar) ...[
          Container(
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: widget.isDark ? AppColors.darkBorder : AppColors.lightBorder,
              borderRadius: BorderRadius.circular(99),
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: frac.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Text(
          '$pct%',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: muted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildOrchestratorPanel(
    BuildContext context, {
    required List<OfficialModelOption> nonOrchModels,
    required double? sharedQuota,
    required bool compact,
  }) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final lang = Localizations.localeOf(context).languageCode;

    final titleText = switch (lang) {
      'zh' => 'Orchestrator 配置',
      'ja' => 'Orchestrator 設定',
      _ => 'Orchestrator',
    };
    final subText = switch (lang) {
      'zh' => '规划与执行分离',
      'ja' => '計画と実行を分離',
      _ => 'Separate planning & execution',
    };
    final plannerLabel = switch (lang) {
      'zh' => '编排模型',
      'ja' => '計画モデル',
      _ => 'Planner model',
    };
    final execLabel = switch (lang) {
      'zh' => '执行模型',
      'ja' => '実行モデル',
      _ => 'Execution model',
    };
    final applyLabel = switch (lang) {
      'zh' => '应用',
      'ja' => '適用',
      _ => 'Apply',
    };

    final allFamilies = _buildFamilies(nonOrchModels);
    final plannerFamilies = _filterOrchestratorFamilies(allFamilies, _orchPlannerKeywords);
    final execFamilies = _filterOrchestratorFamilies(allFamilies, _orchExecKeywords);
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final menuBg = isDark ? AppColors.darkCard : Colors.white;
    final hoverBg = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.04);

    final menuStyle = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(menuBg),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: WidgetStatePropertyAll(isDark ? 10 : 6),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6, horizontal: 4)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: border),
        ),
      ),
    );

    final itemButtonStyle = ButtonStyle(
      overlayColor: WidgetStatePropertyAll(hoverBg),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 0)),
      minimumSize: const WidgetStatePropertyAll(Size(140, 36)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );

    Widget buildCascadingPicker({
      required String keyName,
      required String label,
      required List<_ModelFamilyGroup> options,
      required String value,
      required ValueChanged<String> onChanged,
    }) {
      _ModelFamilyGroup? currentFamily;
      _ModelVariantEntry? currentVariant;
      for (final f in options) {
        final v = f.findVariant(value);
        if (v != null) {
          currentFamily = f;
          currentVariant = v;
          break;
        }
      }
      currentFamily ??= options.isNotEmpty ? options.first : null;
      currentVariant ??=
          (currentFamily != null && currentFamily.variants.isNotEmpty) ? currentFamily.variants.first : null;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: textSecondary),
          ),
          const SizedBox(height: 6),
          MenuAnchor(
            style: menuStyle,
            alignmentOffset: const Offset(0, 4),
            menuChildren: [
              for (final f in options)
                Builder(builder: (_) {
                  final isSelFamily = currentFamily?.familyName == f.familyName;
                  final previewVariant = isSelFamily
                      ? (currentVariant?.variantLabel ?? '')
                      : (f.variants
                              .where((v) => v.variantLabel.trim().toLowerCase() == 'medium')
                              .firstOrNull
                              ?.variantLabel ??
                          (f.variants.length > 1 ? f.variants.first.variantLabel : ''));
                  final rowLabel = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ModelBrandIcon(brand: f.icon, size: 15, isOrchestrator: false),
                      const SizedBox(width: 8),
                      Text(
                        f.shortName,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isSelFamily ? FontWeight.w600 : FontWeight.w500,
                          color: textPrimary,
                        ),
                      ),
                      if (previewVariant.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          previewVariant,
                          style: TextStyle(fontSize: 12, color: textTertiary),
                        ),
                      ],
                    ],
                  );

                  if (f.variants.length <= 1) {
                    return MenuItemButton(
                      style: itemButtonStyle,
                      trailingIcon: isSelFamily
                          ? Icon(Icons.check_rounded, size: 15, color: primary)
                          : const SizedBox(width: 15),
                      onPressed: f.variants.isEmpty
                          ? null
                          : () => setState(() => onChanged(f.variants.first.option.id)),
                      child: rowLabel,
                    );
                  }

                  return SubmenuButton(
                    style: itemButtonStyle,
                    menuStyle: menuStyle,
                    trailingIcon: Icon(
                      isSelFamily ? Icons.check_rounded : Icons.chevron_right_rounded,
                      size: 16,
                      color: isSelFamily ? primary : textTertiary,
                    ),
                    menuChildren: [
                      for (final v in f.variants)
                        MenuItemButton(
                          style: itemButtonStyle.copyWith(
                            minimumSize: const WidgetStatePropertyAll(Size(120, 34)),
                          ),
                          trailingIcon: v.option.id == currentVariant?.option.id
                              ? Icon(Icons.check_rounded, size: 15, color: primary)
                              : const SizedBox(width: 15),
                          onPressed: () => setState(() => onChanged(v.option.id)),
                          child: Text(
                            v.variantLabel,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: v.option.id == currentVariant?.option.id
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: textPrimary,
                            ),
                          ),
                        ),
                    ],
                    child: rowLabel,
                  );
                }),
            ],
            builder: (context, controller, child) {
              return InkWell(
                key: ValueKey(keyName),
                borderRadius: BorderRadius.circular(10),
                onTap: options.isEmpty
                    ? null
                    : () {
                        if (controller.isOpen) {
                          controller.close();
                        } else {
                          controller.open();
                        }
                      },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: controller.isOpen ? primary.withValues(alpha: 0.6) : border,
                    ),
                  ),
                  child: Row(
                    children: [
                      if (currentFamily != null) ...[
                        ModelBrandIcon(brand: currentFamily.icon, size: 15, isOrchestrator: false),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: currentFamily?.shortName ?? '-',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: textPrimary,
                                ),
                              ),
                              if (currentVariant != null &&
                                  currentVariant.variantLabel.isNotEmpty &&
                                  (currentFamily?.variants.length ?? 0) > 1) ...[
                                const TextSpan(text: '  '),
                                TextSpan(
                                  text: currentVariant.variantLabel,
                                  style: TextStyle(fontSize: 12, color: textTertiary),
                                ),
                              ],
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        controller.isOpen
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: textSecondary,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.all(compact ? 10 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    titleText,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: textPrimary),
                  ),
                ),
                _buildQuotaBadge(sharedQuota, showBar: true),
              ],
            ),
            const SizedBox(height: 3),
            Text(subText, style: TextStyle(fontSize: 11.5, color: textSecondary)),
            const SizedBox(height: 16),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: Text(subText, style: TextStyle(fontSize: 11, color: textSecondary)),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          buildCascadingPicker(
            keyName: 'orchestrator_planner_picker',
            label: plannerLabel,
            options: plannerFamilies,
            value: _orchPlannerId,
            onChanged: (v) => _orchPlannerId = v,
          ),
          const SizedBox(height: 12),
          buildCascadingPicker(
            keyName: 'orchestrator_exec_picker',
            label: execLabel,
            options: execFamilies,
            value: _orchExecId,
            onChanged: (v) => _orchExecId = v,
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const ValueKey('orchestrator_apply_btn'),
              onPressed: nonOrchModels.isEmpty ? null : _applyOrchestrator,
              icon: const Icon(Icons.check_rounded, size: 15),
              label: Text(applyLabel, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFamilyDetailPanel(
    BuildContext context, {
    required _ModelFamilyGroup family,
    required String selectedId,
  }) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    if (family.isOrchestrator) {
      final nonOrch = widget.models.where((m) => !_isOrchestratorOption(m)).toList();
      return _buildOrchestratorPanel(
        context,
        nonOrchModels: nonOrch,
        sharedQuota: family.remainingFraction,
        compact: false,
      );
    }

    final isSingleSelected = widget.selectedExecutionModel.trim().isEmpty;

    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              ModelBrandIcon(brand: family.icon, size: 18, isOrchestrator: false),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  family.familyName,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: textPrimary),
                ),
              ),
              _buildQuotaBadge(family.remainingFraction, showBar: true),
            ],
          ),
          if (family.tag.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(family.tag, style: TextStyle(fontSize: 11, color: textSecondary)),
          ],
          const SizedBox(height: 14),
          for (final entry in family.variants) ...[
            Builder(builder: (_) {
              final isSelected = isSingleSelected && entry.option.id == selectedId;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _selectOption(entry.option),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? primary.withValues(alpha: isDark ? 0.16 : 0.10)
                          : surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? primary.withValues(alpha: 0.45) : border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.variantLabel,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                              color: isSelected ? primary : textPrimary,
                            ),
                          ),
                        ),
                        if (isSelected)
                          Icon(Icons.check_rounded, size: 16, color: primary),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildLeftRow(
    BuildContext context, {
    required _ModelFamilyGroup family,
    required bool isFocused,
    required bool isActive,
    required String? activeVariantLabel,
    required VoidCallback onTap,
    required bool showChevron,
  }) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final textTertiary = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: isFocused
                ? (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05))
                : (isActive ? primary.withValues(alpha: isDark ? 0.10 : 0.07) : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
            border: isActive
                ? Border.all(color: primary.withValues(alpha: 0.35), width: 0.9)
                : null,
          ),
          child: Row(
            children: [
              ModelBrandIcon(
                brand: family.icon,
                size: 16,
                isOrchestrator: family.isOrchestrator,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tooltip(
                      message: family.familyName,
                      waitDuration: const Duration(milliseconds: 500),
                      child: Text(
                        family.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: (isFocused || isActive) ? FontWeight.w600 : FontWeight.w500,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    if (isActive && activeVariantLabel != null && activeVariantLabel.isNotEmpty)
                      Text(
                        context.l10n.chatModelBadgeCurrentVariant(activeVariantLabel),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: primary),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (!family.isOrchestrator) _buildQuotaBadge(family.remainingFraction),
              if (showChevron) ...[
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 15, color: textTertiary),
              ] else if (family.isOrchestrator && !isActive) ...[
                Icon(Icons.chevron_right_rounded, size: 15, color: textSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final primary = Theme.of(context).colorScheme.primary;
    final cardBg = isDark ? AppColors.darkCard : Colors.white;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final isWide = MediaQuery.sizeOf(context).width >= 580;

    final query = _query.trim().toLowerCase();
    final filteredModels = widget.models.where((m) {
      if (query.isEmpty) return true;
      return m.displayName.toLowerCase().contains(query) ||
          m.id.toLowerCase().contains(query) ||
          m.group.toLowerCase().contains(query);
    }).toList();

    final families = _buildFamilies(filteredModels);
    final selectedId = widget.pendingModel.isNotEmpty ? widget.pendingModel : widget.activeModel;
    final isDualActive = widget.selectedExecutionModel.trim().isNotEmpty;

    _ModelFamilyGroup? focusedGroup;
    for (final f in families) {
      if (f.familyName == _focusedFamily) {
        focusedGroup = f;
        break;
      }
    }
    focusedGroup ??= families.isNotEmpty ? families.first : null;

    final headerTitle = widget.sheetTitle ?? context.l10n.chatModelPickerTitle;

    if (isWide) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 440),
        child: Container(
          key: const ValueKey('model_picker_desktop_popover'),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.16),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 16, color: primary),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        headerTitle,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: textPrimary),
                      ),
                    ),
                    SizedBox(
                      width: 170,
                      height: 30,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _query = v),
                        style: TextStyle(fontSize: 12, color: textPrimary),
                        decoration: InputDecoration(
                          hintText: context.l10n.chatModelSearchHint,
                          hintStyle: TextStyle(fontSize: 11.5, color: textSecondary),
                          prefixIcon: Icon(Icons.search_rounded, size: 15, color: textSecondary),
                          isDense: true,
                          filled: true,
                          fillColor: surface,
                          contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: border),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: border),
              Flexible(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 230,
                      child: Column(
                        children: [
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              children: [
                                for (final f in families)
                                  Builder(builder: (_) {
                                    final active = f.isOrchestrator
                                        ? isDualActive
                                        : (!isDualActive && f.containsModelId(selectedId));
                                    final activeVar = active && !f.isOrchestrator
                                        ? f.findVariant(selectedId)?.variantLabel
                                        : null;
                                    return _buildLeftRow(
                                      context,
                                      family: f,
                                      isFocused: focusedGroup?.familyName == f.familyName,
                                      isActive: active,
                                      activeVariantLabel: activeVar,
                                      showChevron: true,
                                      onTap: () {
                                        if (!f.isOrchestrator && f.variants.length == 1) {
                                          _selectOption(f.variants.first.option);
                                        } else {
                                          setState(() => _focusedFamily = f.familyName);
                                        }
                                      },
                                    );
                                  }),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: border),
                          InkWell(
                            onTap: _openCustomModelDialog,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              child: Row(
                                children: [
                                  Icon(Icons.add_rounded, size: 15, color: textSecondary),
                                  const SizedBox(width: 6),
                                  Text(
                                    context.l10n.chatModelCustomBtn,
                                    style: TextStyle(fontSize: 12, color: textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    VerticalDivider(width: 1, color: border),
                    Expanded(
                      child: focusedGroup != null
                          ? SingleChildScrollView(
                              child: _buildFamilyDetailPanel(
                                context,
                                family: focusedGroup,
                                selectedId: selectedId,
                              ),
                            )
                          : Center(
                              child: Text(
                                context.l10n.chatModelEmptyNoMatch,
                                style: TextStyle(fontSize: 12.5, color: textSecondary),
                              ),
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

    // Mobile / narrow bottom sheet (same Option C aesthetic, inline accordion)
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.80),
        child: Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            border: Border.all(color: border),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 10, 6),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 17, color: primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          headerTitle,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: textPrimary),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _openCustomModelDialog,
                        icon: const Icon(Icons.add_rounded, size: 15),
                        label: Text(context.l10n.chatModelCustomBtn, style: const TextStyle(fontSize: 12)),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                    style: TextStyle(fontSize: 12.5, color: textPrimary),
                    decoration: InputDecoration(
                      hintText: context.l10n.chatModelSearchHint,
                      hintStyle: TextStyle(fontSize: 12, color: textSecondary),
                      prefixIcon: Icon(Icons.search_rounded, size: 16, color: textSecondary),
                      isDense: true,
                      filled: true,
                      fillColor: surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: border),
                      ),
                    ),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 12),
                    children: [
                      for (final f in families)
                        Builder(builder: (_) {
                          final active = f.isOrchestrator
                              ? isDualActive
                              : (!isDualActive && f.containsModelId(selectedId));
                          final activeVar = active && !f.isOrchestrator
                              ? f.findVariant(selectedId)?.variantLabel
                              : null;
                          final isExpanded = _expandedFamily == f.familyName || query.isNotEmpty;
                          return Column(
                            children: [
                              _buildLeftRow(
                                context,
                                family: f,
                                isFocused: isExpanded,
                                isActive: active,
                                activeVariantLabel: activeVar,
                                showChevron: false,
                                onTap: () {
                                  if (!f.isOrchestrator && f.variants.length == 1) {
                                    _selectOption(f.variants.first.option);
                                  } else {
                                    setState(() {
                                      _expandedFamily =
                                          (_expandedFamily == f.familyName) ? null : f.familyName;
                                    });
                                  }
                                },
                              ),
                              if (isExpanded && f.isOrchestrator)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: surface.withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: border),
                                    ),
                                    child: _buildOrchestratorPanel(
                                      context,
                                      nonOrchModels: widget.models
                                          .where((m) => !_isOrchestratorOption(m))
                                          .toList(),
                                      sharedQuota: f.remainingFraction,
                                      compact: true,
                                    ),
                                  ),
                                )
                              else if (isExpanded && f.variants.length > 1)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(34, 2, 16, 8),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final entry in f.variants)
                                        Builder(builder: (_) {
                                          final isSel = !isDualActive && entry.option.id == selectedId;
                                          return InkWell(
                                            borderRadius: BorderRadius.circular(999),
                                            onTap: () => _selectOption(entry.option),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isSel ? primary : surface,
                                                borderRadius: BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: isSel ? primary : border,
                                                ),
                                              ),
                                              child: Text(
                                                entry.variantLabel,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: isSel ? FontWeight.w600 : FontWeight.w500,
                                                  color: isSel
                                                      ? (isDark ? const Color(0xFF09110D) : Colors.white)
                                                      : textPrimary,
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                    ],
                                  ),
                                ),
                            ],
                          );
                        }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomModelIdDialog extends StatefulWidget {
  final bool isDark;
  final String initialValue;

  const _CustomModelIdDialog({
    required this.isDark,
    required this.initialValue,
  });

  @override
  State<_CustomModelIdDialog> createState() => _CustomModelIdDialogState();
}

class _CustomModelIdDialogState extends State<_CustomModelIdDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    return AlertDialog(
      backgroundColor: isDark ? AppColors.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(context.l10n.chatModelCustomDialogTitle, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: const TextStyle(fontSize: 13.5, fontFamily: 'monospace'),
        decoration: InputDecoration(
          hintText: context.l10n.chatModelCustomDialogHint,
          isDense: true,
        ),
        onSubmitted: (v) {
          if (v.trim().isNotEmpty) Navigator.of(context).pop(v.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isNotEmpty) Navigator.of(context).pop(text);
          },
          child: Text(context.l10n.chatModelCustomApply),
        ),
      ],
    );
  }
}
