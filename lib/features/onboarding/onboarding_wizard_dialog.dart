import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/onboarding_prefs.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_top_toast.dart';

enum _DeployTopology { single, multi }

enum _TargetOs { windows, linux }

enum _EngineType { ide, cli }

/// Opens the 4-step interactive decision-tree onboarding wizard.
Future<void> showOnboardingWizardDialog(
  BuildContext context, {
  Future<void> Function(String prompt)? onLaunchCliInstallSession,
  bool allowAdminBootstrap = true,
  int initialStep = 0,
  Future<String?> Function({
    required String username,
    required String password,
    String displayName,
  })? onBootstrapAdmin,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => OnboardingWizardDialog(
      onLaunchCliInstallSession: onLaunchCliInstallSession,
      allowAdminBootstrap: allowAdminBootstrap,
      initialStep: initialStep,
      onBootstrapAdmin: onBootstrapAdmin,
    ),
  );
}

class OnboardingWizardDialog extends StatefulWidget {
  final Future<void> Function(String prompt)? onLaunchCliInstallSession;
  final bool allowAdminBootstrap;
  final int initialStep;
  final Future<String?> Function({
    required String username,
    required String password,
    String displayName,
  })? onBootstrapAdmin;

  const OnboardingWizardDialog({
    super.key,
    this.onLaunchCliInstallSession,
    this.allowAdminBootstrap = true,
    this.initialStep = 0,
    this.onBootstrapAdmin,
  });

  @override
  State<OnboardingWizardDialog> createState() => _OnboardingWizardDialogState();
}

class _OnboardingWizardDialogState extends State<OnboardingWizardDialog> {
  late int _step = widget.initialStep.clamp(0, 4);
  _DeployTopology _topology = _DeployTopology.single;
  _TargetOs _os = _TargetOs.windows;
  _EngineType _engine = _EngineType.ide;
  final TextEditingController _userCtrl = TextEditingController(text: 'admin');
  final TextEditingController _displayNameCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _bootstrapping = false;
  String _bootstrapError = '';

  @override
  void dispose() {
    _userCtrl.dispose();
    _displayNameCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitBootstrapAdmin() async {
    final cb = widget.onBootstrapAdmin;
    if (cb == null || _bootstrapping) return;
    final username = _userCtrl.text.trim();
    final password = _passCtrl.text;
    if (username.isEmpty || password.length < 8) {
      setState(() => _bootstrapError = context.l10n.settingsCreateUserValidation);
      return;
    }
    setState(() {
      _bootstrapping = true;
      _bootstrapError = '';
    });
    final err = await cb(
      username: username,
      password: password,
      displayName: _displayNameCtrl.text.trim(),
    );
    if (!mounted) return;
    if (err != null && err.isNotEmpty) {
      setState(() {
        _bootstrapping = false;
        _bootstrapError = err;
      });
      return;
    }
    await OnboardingPrefs.markSeen();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _generatePassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
    final rng = Random.secure();
    final pwd = List.generate(14, (_) => chars[rng.nextInt(chars.length)]).join();
    setState(() {
      _passCtrl.text = pwd;
      _obscurePass = false;
    });
  }

  String _buildUserAddCommand() {
    final rawUser = _userCtrl.text.trim();
    final user = rawUser.isEmpty ? 'admin' : rawUser;
    final rawPass = _passCtrl.text;
    if (rawPass.isEmpty) {
      return 'python server.py user add --username $user --password <YOUR_PASSWORD> --role admin';
    }
    final escaped = rawPass.replaceAll('"', r'\"');
    return 'python server.py user add --username $user --password "$escaped" --role admin';
  }

  Future<void> _finish() async {
    await OnboardingPrefs.markSeen();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _copyCommand(String cmd) {
    unawaited(Clipboard.setData(ClipboardData(text: cmd)));
    AppTopToast.show(
      context,
      context.l10n.onboardingCopiedToast,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final l10n = context.l10n;

    final crumbs = <String>[
      if (_step >= 1)
        _topology == _DeployTopology.single ? l10n.onboardingCrumbSingle : l10n.onboardingCrumbMulti,
      if (_step >= 2) ...[
        _os == _TargetOs.windows ? l10n.onboardingCrumbWin : l10n.onboardingCrumbLinux,
        _engine == _EngineType.ide ? l10n.onboardingCrumbIde : l10n.onboardingCrumbCli,
      ],
    ];

    return Dialog(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: primary.withValues(alpha: 0.35)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top bar: badge + breadcrumbs + Skip
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: isDark ? 0.16 : 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${_step + 1} / 5',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: crumbs
                            .map(
                              (c) => Container(
                                margin: const EdgeInsets.only(right: 5),
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: border),
                                ),
                                child: Text(
                                  c,
                                  style: TextStyle(fontSize: 10.5, color: textSecondary),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('onboarding_skip_btn'),
                    onPressed: _finish,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      l10n.onboardingSkip,
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _stepTitle(l10n),
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              if (_stepSubtitle(l10n) != null) ...[
                const SizedBox(height: 4),
                Text(
                  _stepSubtitle(l10n)!,
                  style: TextStyle(fontSize: 12.5, height: 1.45, color: textSecondary),
                ),
              ],
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: _buildStepBody(
                    context: context,
                    isDark: isDark,
                    primary: primary,
                    cardBg: cardBg,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Divider(color: border, height: 1),
              const SizedBox(height: 10),
              // Footer: dots + Back / Next
              Row(
                children: [
                  Row(
                    children: List.generate(5, (idx) {
                      final active = idx == _step;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        margin: const EdgeInsets.only(right: 6),
                        width: active ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: active ? primary : border,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                  const Spacer(),
                  if (_step > 0)
                    OutlinedButton(
                      key: const ValueKey('onboarding_prev_btn'),
                      onPressed: () => setState(() => _step--),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: border),
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        minimumSize: Size.zero,
                      ),
                      child: Text(l10n.onboardingPrev, style: TextStyle(color: textPrimary, fontSize: 12.5)),
                    ),
                  if (_step > 0) const SizedBox(width: 8),
                  FilledButton(
                    key: const ValueKey('onboarding_next_btn'),
                    onPressed: _step < 4 ? () => setState(() => _step++) : _finish,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      minimumSize: Size.zero,
                    ),
                    child: Text(
                      _step == 4 ? l10n.onboardingDone : l10n.onboardingNext,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _stepTitle(dynamic l10n) {
    return switch (_step) {
      0 => l10n.onboardingS1Title,
      1 => l10n.onboardingS2Title,
      2 => l10n.onboardingAccountTitle,
      3 => l10n.onboardingS3Title,
      _ => l10n.onboardingS4Title,
    };
  }

  String? _stepSubtitle(dynamic l10n) {
    return switch (_step) {
      0 => l10n.onboardingS1Sub,
      1 => l10n.onboardingS2Sub,
      2 => l10n.onboardingAccountSub,
      3 => null, // No subtitle line on Checklist step per user preference
      _ => l10n.onboardingS4Sub,
    };
  }

  Widget _buildStepBody({
    required BuildContext context,
    required bool isDark,
    required Color primary,
    required Color cardBg,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final l10n = context.l10n;
    if (_step == 0) {
      return _responsiveTwoCol(
        context: context,
        first: _buildChoiceCard(
          key: const ValueKey('onboarding_topo_single'),
          selected: _topology == _DeployTopology.single,
          title: l10n.onboardingS1SingleTitle,
          badge: l10n.onboardingS1SingleBadge,
          desc: l10n.onboardingS1SingleDesc,
          primary: primary,
          cardBg: cardBg,
          border: border,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          isDark: isDark,
          onTap: () => setState(() => _topology = _DeployTopology.single),
        ),
        second: _buildChoiceCard(
          key: const ValueKey('onboarding_topo_multi'),
          selected: _topology == _DeployTopology.multi,
          title: l10n.onboardingS1MultiTitle,
          badge: l10n.onboardingS1MultiBadge,
          desc: l10n.onboardingS1MultiDesc,
          primary: primary,
          cardBg: cardBg,
          border: border,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          isDark: isDark,
          onTap: () => setState(() => _topology = _DeployTopology.multi),
        ),
      );
    }

    if (_step == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.onboardingS2OsLabel,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: primary),
          ),
          const SizedBox(height: 6),
          _responsiveTwoCol(
            context: context,
            first: _buildChoiceCard(
              key: const ValueKey('onboarding_os_windows'),
              selected: _os == _TargetOs.windows,
              title: l10n.onboardingS2WinTitle,
              badge: l10n.onboardingS2WinBadge,
              desc: l10n.onboardingS2WinDesc,
              primary: primary,
              cardBg: cardBg,
              border: border,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              isDark: isDark,
              onTap: () => setState(() {
                _os = _TargetOs.windows;
                _engine = _EngineType.ide;
              }),
            ),
            second: _buildChoiceCard(
              key: const ValueKey('onboarding_os_linux'),
              selected: _os == _TargetOs.linux,
              title: l10n.onboardingS2LinuxTitle,
              badge: l10n.onboardingS2LinuxBadge,
              desc: l10n.onboardingS2LinuxDesc,
              primary: primary,
              cardBg: cardBg,
              border: border,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              isDark: isDark,
              onTap: () => setState(() {
                _os = _TargetOs.linux;
                _engine = _EngineType.cli;
              }),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.onboardingS2MacNote,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.redAccent.shade200.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.onboardingS2EngLabel,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: primary),
          ),
          const SizedBox(height: 6),
          _responsiveTwoCol(
            context: context,
            first: _buildChoiceCard(
              key: const ValueKey('onboarding_engine_ide'),
              selected: _engine == _EngineType.ide,
              title: l10n.onboardingS2IdeTitle,
              badge: l10n.onboardingS2IdeBadge,
              desc: l10n.onboardingS2IdeDesc,
              primary: primary,
              cardBg: cardBg,
              border: border,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              isDark: isDark,
              onTap: () => setState(() => _engine = _EngineType.ide),
            ),
            second: _buildChoiceCard(
              key: const ValueKey('onboarding_engine_cli'),
              selected: _engine == _EngineType.cli,
              title: l10n.onboardingS2CliTitle,
              badge: l10n.onboardingS2CliBadge,
              desc: l10n.onboardingS2CliDesc,
              primary: primary,
              cardBg: cardBg,
              border: border,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              isDark: isDark,
              onTap: () => setState(() => _engine = _EngineType.cli),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.onboardingS2Prereq,
            style: TextStyle(fontSize: 11.5, height: 1.4, color: textSecondary),
          ),
        ],
      );
    }

    if (_step == 2) {
      if (!widget.allowAdminBootstrap) {
        return Container(
          key: const ValueKey('onboarding_bootstrap_locked_notice'),
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: primary.withValues(alpha: 0.35)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline_rounded, size: 18, color: primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.onboardingBootstrapLockedTitle,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textPrimary),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      l10n.onboardingBootstrapLockedDesc,
                      style: TextStyle(fontSize: 12, height: 1.45, color: textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('onboarding_account_user_field'),
            controller: _userCtrl,
            style: TextStyle(fontSize: 13.5, color: textPrimary),
            decoration: InputDecoration(
              labelText: l10n.onboardingAccountUserLabel,
              filled: true,
              fillColor: cardBg,
              isDense: true,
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
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('onboarding_account_display_field'),
            controller: _displayNameCtrl,
            style: TextStyle(fontSize: 13.5, color: textPrimary),
            decoration: InputDecoration(
              labelText: l10n.settingsCreateUserDisplay,
              filled: true,
              fillColor: cardBg,
              isDense: true,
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
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('onboarding_account_pass_field'),
                  controller: _passCtrl,
                  obscureText: _obscurePass,
                  style: TextStyle(fontSize: 13.5, color: textPrimary),
                  decoration: InputDecoration(
                    labelText: l10n.onboardingAccountPassLabel,
                    hintText: l10n.onboardingAccountPassHint,
                    filled: true,
                    fillColor: cardBg,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: border),
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePass ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      onPressed: () => setState(() => _obscurePass = !_obscurePass),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('onboarding_account_gen_pass_btn'),
                onPressed: _generatePassword,
                icon: Icon(Icons.auto_awesome_rounded, size: 15, color: primary),
                label: Text(
                  l10n.onboardingAccountGenPass,
                  style: TextStyle(fontSize: 12, color: primary, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: primary.withValues(alpha: 0.45)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
              ),
            ],
          ),
          if (_bootstrapError.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _bootstrapError,
              style: TextStyle(fontSize: 11.5, color: AppColors.statusRed(isDark)),
            ),
          ],
          if (widget.onBootstrapAdmin != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('onboarding_bootstrap_submit_btn'),
                onPressed: _bootstrapping ? null : _submitBootstrapAdmin,
                icon: _bootstrapping
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.admin_panel_settings_outlined, size: 16),
                label: Text(l10n.onboardingBootstrapSubmitBtn),
              ),
            ),
          ],
        ],
      );
    }

    if (_step == 3) {
      final items = _buildChecklistItems(l10n);
      final showWinCliAction =
          _os == _TargetOs.windows && widget.onLaunchCliInstallSession != null;
      return Column(
        children: items.asMap().entries.map((entry) {
          final idx = entry.key;
          final item = entry.value;
          final isLast = idx == items.length - 1;
          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  item.desc,
                  style: TextStyle(fontSize: 12, height: 1.45, color: textSecondary),
                ),
                if (item.cmd != null) ...[
                  const SizedBox(height: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0B0E14) : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            item.cmd!,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: isDark ? primary : textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: l10n.commonCopy,
                          onPressed: () => _copyCommand(item.cmd!),
                          icon: Icon(Icons.copy_rounded, size: 14, color: textSecondary),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                        ),
                      ],
                    ),
                  ),
                ],
                if (isLast && showWinCliAction) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('onboarding_win_cli_install_btn'),
                    onPressed: () async {
                      final prompt = l10n.onboardingWinCliPrompt;
                      await OnboardingPrefs.markSeen();
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                      await widget.onLaunchCliInstallSession!(prompt);
                    },
                    icon: Icon(Icons.terminal_rounded, size: 15, color: primary),
                    label: Text(
                      l10n.onboardingWinCliBtn,
                      style: TextStyle(fontSize: 12, color: primary, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: primary.withValues(alpha: 0.5)),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      );
    }

    // Step 4: Core workflow overview
    final overview = [
      (title: l10n.onboardingS4ChatTitle, desc: l10n.onboardingS4ChatDesc),
      (title: l10n.onboardingS4WsTitle, desc: l10n.onboardingS4WsDesc),
      (title: l10n.onboardingS4PortalTitle, desc: l10n.onboardingS4PortalDesc),
    ];
    return Column(
      children: overview
          .map(
            (item) => Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: primary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.desc,
                    style: TextStyle(fontSize: 12, height: 1.45, color: textSecondary),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }

  List<({String title, String desc, String? cmd})> _buildChecklistItems(dynamic l10n) {
    final engFlag = _engine == _EngineType.cli ? 'cli' : 'ide';
    final engUpper = engFlag.toUpperCase();
    final netStep = (
      title: l10n.onboardingPlanNetTitle as String,
      desc: l10n.onboardingPlanNetDesc as String,
      cmd: null,
    );

    if (_topology == _DeployTopology.single && _os == _TargetOs.windows) {
      final cmd = widget.allowAdminBootstrap
          ? '${_buildUserAddCommand()}\npython server.py gateway --port 8768'
          : 'python server.py gateway --port 8768';
      return [
        netStep,
        (
          title: l10n.onboardingPlanGwTitle as String,
          desc: l10n.onboardingPlanGwDesc as String,
          cmd: cmd,
        ),
        (
          title: l10n.onboardingPlanWinSingleTitle as String,
          desc: l10n.onboardingPlanWinSingleDesc(engUpper) as String,
          cmd: null,
        ),
      ];
    }
    if (_topology == _DeployTopology.single && _os == _TargetOs.linux) {
      final cmd = widget.allowAdminBootstrap
          ? '${_buildUserAddCommand()}\npython server.py gateway & python server.py agent --platform linux --engine $engFlag'
          : 'python server.py gateway & python server.py agent --platform linux --engine $engFlag';
      return [
        netStep,
        (
          title: l10n.onboardingPlanLinuxSingleTitle as String,
          desc: l10n.onboardingPlanLinuxSingleDesc as String,
          cmd: cmd,
        ),
        (
          title: l10n.onboardingPlanLinuxSingleLoginTitle as String,
          desc: l10n.onboardingPlanLinuxSingleLoginDesc as String,
          cmd: null,
        ),
      ];
    }
    if (_topology == _DeployTopology.multi && _os == _TargetOs.windows) {
      return [
        netStep,
        (
          title: l10n.onboardingPlanCodeTitle as String,
          desc: l10n.onboardingPlanCodeDesc as String,
          cmd: null,
        ),
        (
          title: l10n.onboardingPlanWinMultiTitle as String,
          desc: l10n.onboardingPlanWinMultiDesc(engUpper) as String,
          cmd: null,
        ),
      ];
    }
    // multi + linux
    return [
      netStep,
      (
        title: l10n.onboardingPlanLinuxPairTitle as String,
        desc: l10n.onboardingPlanLinuxPairDesc as String,
        cmd: 'python -m agy_hub.agent.pair_cli --gateway http://<GATEWAY_IP>:8768 --code <CODE>',
      ),
      (
        title: l10n.onboardingPlanLinuxStartTitle as String,
        desc: l10n.onboardingPlanLinuxStartDesc as String,
        cmd: 'python server.py agent --platform linux --engine $engFlag',
      ),
    ];
  }

  Widget _responsiveTwoCol({
    required BuildContext context,
    required Widget first,
    required Widget second,
  }) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    if (narrow) {
      return Column(
        children: [
          first,
          const SizedBox(height: 8),
          second,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 10),
        Expanded(child: second),
      ],
    );
  }

  Widget _buildChoiceCard({
    required Key key,
    required bool selected,
    required String title,
    required String badge,
    required String desc,
    required Color primary,
    required Color cardBg,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: selected ? primary.withValues(alpha: isDark ? 0.14 : 0.09) : cardBg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? primary : border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textPrimary),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              desc,
              style: TextStyle(fontSize: 11.5, height: 1.4, color: textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
