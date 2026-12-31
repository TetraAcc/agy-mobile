import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_runtime_config.dart';
import '../../core/config/responsive_layout.dart';
import '../../core/config/server_config.dart';
import '../../core/l10n/error_l10n.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/l10n/locale_provider.dart';
import '../../core/platform/desktop_window_service.dart';
import '../../core/theme/surface_tokens.dart';
import '../../core/widgets/tactile_scale.dart';
import '../onboarding/onboarding_wizard_dialog.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  @visibleForTesting
  final bool? forceDesktopTitleBar;
  final bool? autoCheckBootstrap;

  const LoginScreen({
    super.key,
    this.forceDesktopTitleBar,
    this.autoCheckBootstrap,
  });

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
  List<SavedGatewayEntry> _savedGateways = const [];
  bool _didCheckBootstrap = false;

  bool get _allowBootstrapProbe =>
      widget.autoCheckBootstrap ?? AppRuntimeConfig.of(context).enableBackgroundProbes;

  @override
  void initState() {
    super.initState();
    _serverUrlController.text =
        ref.read(authControllerProvider).serverConfig.effectivePrimaryUrl;
    Future.microtask(_loadSavedGateways);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didCheckBootstrap) {
      _didCheckBootstrap = true;
      if (_allowBootstrapProbe) {
        Future.microtask(_checkBootstrapStatus);
      }
    }
  }

  Future<void> _loadSavedGateways() async {
    final items = await ServerConfig.loadSavedGateways();
    if (mounted) {
      setState(() => _savedGateways = items);
    }
  }

  Future<void> _selectSavedGateway(SavedGatewayEntry entry) async {
    _serverUrlController.text = entry.url;
    if (entry.lastUsername.isNotEmpty) {
      _usernameController.text = entry.lastUsername;
    }
    await ref.read(authControllerProvider.notifier).updateServerUrl(entry.url);
    if (!mounted) return;
    if (_allowBootstrapProbe) {
      await _checkBootstrapStatus();
    }
  }

  Future<void> _removeSavedGateway(SavedGatewayEntry entry) async {
    final next = await ServerConfig.removeSavedGateway(entry.url);
    if (mounted) {
      setState(() => _savedGateways = next);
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
    final currentCfg = ref.read(authControllerProvider).serverConfig;
    final rawInput = _serverUrlController.text.trim();
    final urlChanged = rawInput.isNotEmpty &&
        ServerConfig.normalizeBaseUrl(rawInput) != currentCfg.effectivePrimaryUrl;
    if (username.trim().isNotEmpty &&
        password.trim().isNotEmpty &&
        (_showServerField || !kIsWeb || urlChanged)) {
      await notifier.updateServerUrl(_serverUrlController.text);
      if (!mounted) return;
      if (_allowBootstrapProbe) {
        await _checkBootstrapStatus();
      }
    }
    if (!mounted) return;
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
    final tokens = context.surfaces;
    final bgColor = tokens.shellBg;
    final useDesktopCard = ResponsiveLayout.isTabletOrLarger(context);
    final cardFill = tokens.canvasBg;
    final fieldFill = tokens.elevatedBg;
    final borderColor = tokens.hairline;
    final textColor = tokens.textPrimary;
    final mutedColor = tokens.textSecondary;
    final accentPrimary = Theme.of(context).colorScheme.primary;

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
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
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
                    style: tokens.headingStyle(
                      TextStyle(
                        fontSize: tokens.isEditorial ? 24 : 22,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.3,
                        color: textColor,
                      ),
                      Theme.of(context),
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

                  Center(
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
                    if (_savedGateways.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _serverUrlController,
                        builder: (context, urlValue, _) {
                          final rawTrim = urlValue.text.trim();
                          final currentNorm = rawTrim.isEmpty
                              ? ''
                              : ServerConfig.normalizeBaseUrl(rawTrim);
                          return Wrap(
                            key: const ValueKey('login_saved_gateways_wrap'),
                            spacing: 6,
                            runSpacing: 6,
                            children: _savedGateways.map((entry) {
                              final selected = currentNorm == entry.url;
                              final label = entry.lastUsername.isNotEmpty
                                  ? '${entry.displayLabel} · ${entry.lastUsername}'
                                  : entry.displayLabel;
                              return Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  key: ValueKey('login_gateway_chip_${entry.url}'),
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => _selectSavedGateway(entry),
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(9, 4, 4, 4),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? accentPrimary.withValues(alpha: isDark ? 0.16 : 0.11)
                                          : bgColor.withValues(alpha: isDark ? 0.6 : 0.8),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: selected
                                            ? accentPrimary.withValues(alpha: isDark ? 0.62 : 0.48)
                                            : borderColor,
                                        width: 0.9,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          selected ? Icons.check_circle_rounded : Icons.dns_outlined,
                                          size: 12.5,
                                          color: selected ? accentPrimary : mutedColor,
                                        ),
                                        const SizedBox(width: 5),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(maxWidth: 240),
                                          child: Text(
                                            label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                                              color: selected ? accentPrimary : textColor,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        InkWell(
                                          key: ValueKey('login_gateway_remove_${entry.url}'),
                                          borderRadius: BorderRadius.circular(999),
                                          onTap: () => _removeSavedGateway(entry),
                                          child: Padding(
                                            padding: const EdgeInsets.all(2),
                                            child: Icon(
                                              Icons.close_rounded,
                                              size: 12.5,
                                              color: mutedColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(growable: false),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 14),
                  ],

                  const SizedBox(height: 10),
                  TactileScale(
                    enabled: !auth.isLoading,
                    pressedScale: 0.97,
                    child: FilledButton(
                      onPressed: auth.isLoading ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: accentPrimary,
                        foregroundColor: tokens.onAccent,
                        disabledBackgroundColor: accentPrimary.withValues(alpha: 0.45),
                        disabledForegroundColor: tokens.onAccent.withValues(alpha: 0.65),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(tokens.radiusMd),
                        ),
                      ),
                      child: auth.isLoading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: tokens.onAccent,
                              ),
                            )
                          : Text(
                              l10n.loginButton,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                    ),
                  ),
      ],
    );

    final showDesktopTitleBar =
        widget.forceDesktopTitleBar ?? DesktopWindowService.isWindowsDesktop;

    final actionButtons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: const ValueKey('login_onboarding_btn'),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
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
              borderRadius: BorderRadius.circular(tokens.radiusMd),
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
                    padding: EdgeInsets.fromLTRB(24, showDesktopTitleBar ? 56 : 32, 24, 32),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: useDesktopCard ? 420 : 380),
                      child: useDesktopCard
                          ? Container(
                              padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
                              decoration: BoxDecoration(
                                color: cardFill,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: tokens.shadowColor,
                                    blurRadius: 36,
                                    spreadRadius: -8,
                                    offset: const Offset(0, 16),
                                  ),
                                ],
                              ),
                              child: formColumn,
                            )
                          : formColumn,
                    ),
                  ),
                ),
                if (showDesktopTitleBar)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 42,
                    child: Row(
                      key: const ValueKey('login_desktop_titlebar'),
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onPanStart: (_) => DesktopWindowService.instance.startWindowDrag(),
                            onDoubleTap: () => DesktopWindowService.instance.toggleMaximizeWindow(),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: actionButtons,
                        ),
                        Container(
                          width: 1,
                          height: 18,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          color: borderColor,
                        ),
                        _LoginCaptionButton(
                          key: const ValueKey('login_win_minimize_btn'),
                          tooltip: l10n.hubWinMinimizeTip,
                          icon: Icons.remove_rounded,
                          iconColor: mutedColor,
                          isDark: isDark,
                          onTap: () => DesktopWindowService.instance.minimizeWindow(),
                        ),
                        ValueListenableBuilder<bool>(
                          valueListenable: DesktopWindowService.instance.maximizedNotifier,
                          builder: (_, maximized, __) => _LoginCaptionButton(
                            key: const ValueKey('login_win_maximize_btn'),
                            tooltip: maximized ? l10n.hubWinRestoreTip : l10n.hubWinMaximizeTip,
                            icon: maximized
                                ? Icons.filter_none_rounded
                                : Icons.crop_square_rounded,
                            iconSize: maximized ? 13 : 15,
                            iconColor: mutedColor,
                            isDark: isDark,
                            onTap: () => DesktopWindowService.instance.toggleMaximizeWindow(),
                          ),
                        ),
                        _LoginCaptionButton(
                          key: const ValueKey('login_win_close_btn'),
                          tooltip: l10n.hubWinCloseTip,
                          icon: Icons.close_rounded,
                          iconColor: mutedColor,
                          isDark: isDark,
                          isClose: true,
                          onTap: () => DesktopWindowService.instance.closeWindow(),
                        ),
                      ],
                    ),
                  )
                else
                  Positioned(
                    top: 12,
                    right: 16,
                    child: actionButtons,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginCaptionButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final double iconSize;
  final Color iconColor;
  final bool isDark;
  final bool isClose;
  final VoidCallback onTap;

  const _LoginCaptionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    this.iconSize = 16,
    required this.iconColor,
    required this.isDark,
    this.isClose = false,
    required this.onTap,
  });

  @override
  State<_LoginCaptionButton> createState() => _LoginCaptionButtonState();
}

class _LoginCaptionButtonState extends State<_LoginCaptionButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final hoverBg = widget.isClose
        ? const Color(0xFFE81123)
        : (widget.isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.06));
    final fg = (_hovering && widget.isClose) ? Colors.white : widget.iconColor;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 44,
            height: 42,
            color: _hovering ? hoverBg : Colors.transparent,
            alignment: Alignment.center,
            child: Icon(widget.icon, size: widget.iconSize, color: fg),
          ),
        ),
      ),
    );
  }
}
