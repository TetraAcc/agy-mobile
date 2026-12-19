import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/responsive_layout.dart';
import '../../core/l10n/error_l10n.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/l10n/locale_provider.dart';
import '../../core/theme/app_colors.dart';
import '../onboarding/onboarding_wizard_dialog.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _serverUrlController = TextEditingController();
  bool _obscurePassword = true;
  bool _showServerField = !kIsWeb;
  bool _needsBootstrap = false;

  @override
  void initState() {
    super.initState();
    _serverUrlController.text = ref.read(authControllerProvider).serverConfig.baseUrl;
    if (!WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding')) {
      Future.microtask(_checkBootstrapStatus);
    }
  }

  Future<void> _checkBootstrapStatus() async {
    try {
      final needs = await ref.read(apiClientProvider).getBootstrapStatus();
      if (mounted) {
        setState(() => _needsBootstrap = needs);
      }
    } catch (_) {
      if (mounted && _needsBootstrap) {
        setState(() => _needsBootstrap = false);
      }
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _serverUrlController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final notifier = ref.read(authControllerProvider.notifier);
    final username = _usernameController.text;
    final password = _passwordController.text;
    if (username.trim().isNotEmpty && password.trim().isNotEmpty && (_showServerField || !kIsWeb)) {
      await notifier.updateServerUrl(_serverUrlController.text);
      await _checkBootstrapStatus();
    }
    await notifier.login(
      username: username,
      password: password,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final appLang = ref.watch(localeProvider);
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.darkBg : AppColors.lightBg;
    final useDesktopCard = ResponsiveLayout.isTabletOrLarger(context);
    final cardFill = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final fieldFill = useDesktopCard
        ? bgColor
        : (isDark ? AppColors.darkSurface : AppColors.lightSurface);
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final mutedColor = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final accentPrimary = Theme.of(context).colorScheme.primary;
    final loginBtnBg = isDark
        ? Color.alphaBlend(accentPrimary.withValues(alpha: 0.14), const Color(0xFF0E1418))
        : Color.alphaBlend(accentPrimary.withValues(alpha: 0.10), Colors.white);
    final loginBtnBorder = accentPrimary.withValues(alpha: isDark ? 0.55 : 0.42);

    InputDecoration inputDec({
      required String label,
      required String hint,
      required IconData icon,
      Widget? suffixIcon,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: TextStyle(color: mutedColor, fontSize: 13.5),
        hintStyle: TextStyle(color: mutedColor.withValues(alpha: 0.6), fontSize: 13.5),
        prefixIcon: Icon(icon, size: 19, color: mutedColor),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: fieldFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: accentPrimary.withValues(alpha: 0.85), width: 1.3),
        ),
      );
    }

    final formColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
                  Center(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF030C0E) : const Color(0xFFF1F6FD),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderColor),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        isDark
                            ? 'assets/branding/tetrasync_icon_dark.png'
                            : 'assets/branding/tetrasync_icon_light.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l10n.appTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.loginSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: mutedColor),
                  ),
                  const SizedBox(height: 28),

                  if (auth.errorMessage.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              localizeError(context, auth.errorMessage),
                              style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (_needsBootstrap) ...[
                    FilledButton.tonalIcon(
                      key: const ValueKey('login_bootstrap_btn'),
                      onPressed: () => showOnboardingWizardDialog(
                        context,
                        allowAdminBootstrap: true,
                        initialStep: 2,
                        onBootstrapAdmin: ({
                          required String username,
                          required String password,
                          String displayName = '',
                        }) =>
                            ref.read(authControllerProvider.notifier).bootstrapInitialAdmin(
                                  username: username,
                                  password: password,
                                  displayName: displayName,
                                ),
                      ),
                      icon: const Icon(Icons.admin_panel_settings_outlined, size: 17),
                      label: Text(l10n.loginBootstrapBannerBtn),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  TextField(
                    controller: _usernameController,
                    textInputAction: TextInputAction.next,
                    style: TextStyle(color: textColor, fontSize: 14.5),
                    decoration: inputDec(
                      label: l10n.loginUsernameLabel,
                      hint: l10n.loginUsernameHint,
                      icon: Icons.person_outline_rounded,
                    ),
                  ),
                  const SizedBox(height: 14),

                  TextField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => auth.isLoading ? null : _submit(),
                    style: TextStyle(color: textColor, fontSize: 14.5),
                    decoration: inputDec(
                      label: l10n.loginPasswordLabel,
                      hint: l10n.loginPasswordHint,
                      icon: Icons.lock_outline_rounded,
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 19,
                          color: mutedColor,
                        ),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _showServerField = !_showServerField),
                      icon: Icon(
                        _showServerField ? Icons.expand_less_rounded : Icons.dns_outlined,
                        size: 15,
                        color: mutedColor,
                      ),
                      label: Text(
                        _showServerField
                            ? l10n.loginServerHide
                            : '${l10n.loginServerShow}: ${auth.serverConfig.baseUrl}',
                        style: TextStyle(fontSize: 12, color: mutedColor),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),

                  if (_showServerField) ...[
                    TextField(
                      controller: _serverUrlController,
                      keyboardType: TextInputType.url,
                      style: TextStyle(color: textColor, fontSize: 13.5),
                      decoration: inputDec(
                        label: l10n.loginServerLabel,
                        hint: l10n.loginServerHint,
                        icon: Icons.link_rounded,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: auth.isLoading ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: loginBtnBg,
                      foregroundColor: accentPrimary,
                      disabledBackgroundColor: loginBtnBg.withValues(alpha: 0.6),
                      disabledForegroundColor: accentPrimary.withValues(alpha: 0.6),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      side: BorderSide(color: loginBtnBorder, width: 1.1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: auth.isLoading
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: accentPrimary,
                            ),
                          )
                        : Text(
                            l10n.loginButton,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                  ),
      ],
    );

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          if (useDesktopCard)
            Positioned(
              top: -120,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    width: 440,
                    height: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          accentPrimary.withValues(alpha: isDark ? 0.14 : 0.10),
                          accentPrimary.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          SafeArea(
            child: Stack(
              children: [
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: useDesktopCard ? 420 : 380),
                      child: useDesktopCard
                          ? Container(
                              padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
                              decoration: BoxDecoration(
                                color: cardFill,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isDark
                                      ? AppColors.darkBorderStrong
                                      : AppColors.lightBorderStrong,
                                  width: 0.9,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.07),
                                    blurRadius: 32,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: formColumn,
                            )
                          : formColumn,
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 16,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        key: const ValueKey('login_onboarding_btn'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => showOnboardingWizardDialog(
                          context,
                          allowAdminBootstrap: _needsBootstrap,
                          onBootstrapAdmin: _needsBootstrap
                              ? ({
                                  required String username,
                                  required String password,
                                  String displayName = '',
                                }) =>
                                    ref.read(authControllerProvider.notifier).bootstrapInitialAdmin(
                                          username: username,
                                          password: password,
                                          displayName: displayName,
                                        )
                              : null,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: cardFill,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.help_outline_rounded, size: 15, color: mutedColor),
                              const SizedBox(width: 5),
                              Text(
                                l10n.onboardingEntryLabel,
                                style: TextStyle(fontSize: 12, color: textColor),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<AppLanguageOption>(
                        key: const ValueKey('login_language_btn'),
                        tooltip: l10n.loginSwitchLanguage,
                        onSelected: (opt) => ref.read(localeProvider.notifier).setLanguage(opt),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: AppLanguageOption.system,
                            child: Text(l10n.langFollowSystem),
                          ),
                          PopupMenuItem(
                            value: AppLanguageOption.zh,
                            child: Text(l10n.langZh),
                          ),
                          PopupMenuItem(
                            value: AppLanguageOption.ja,
                            child: Text(l10n.langJa),
                          ),
                          PopupMenuItem(
                            value: AppLanguageOption.en,
                            child: Text(l10n.langEn),
                          ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: cardFill,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.translate_rounded, size: 15, color: mutedColor),
                              const SizedBox(width: 6),
                              Text(
                                switch (appLang) {
                                  AppLanguageOption.zh => l10n.langZh,
                                  AppLanguageOption.ja => l10n.langJa,
                                  AppLanguageOption.en => l10n.langEn,
                                  AppLanguageOption.system => l10n.langFollowSystem,
                                },
                                style: TextStyle(fontSize: 12, color: textColor),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
