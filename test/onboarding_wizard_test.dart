import 'package:agy_remote/core/config/onboarding_prefs.dart';
import 'package:agy_remote/core/config/server_config.dart';
import 'package:agy_remote/features/auth/auth_controller.dart';
import 'package:agy_remote/features/auth/login_screen.dart';
import 'package:agy_remote/features/onboarding/onboarding_wizard_dialog.dart';
import 'package:agy_remote/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agy_remote/core/config/app_runtime_config.dart';

class _TestAuthController extends AuthController {
  @override
  AuthState build() {
    return AuthState(
      status: AuthStatus.unauthenticated,
      serverConfig: ServerConfig(ServerConfig.defaultBaseUrl()),
    );
  }

  @override
  Future<void> restoreSession() async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('OnboardingPrefs tracks seen state and reset', () async {
    expect(await OnboardingPrefs.hasSeen(), isFalse);
    await OnboardingPrefs.markSeen();
    expect(await OnboardingPrefs.hasSeen(), isTrue);
    await OnboardingPrefs.reset();
    expect(await OnboardingPrefs.hasSeen(), isFalse);
  });

  testWidgets('OnboardingWizardDialog walks 4 steps, switches Linux multi-PC branch, and marks seen',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showOnboardingWizardDialog(ctx),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Step 1: choose multi-PC
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.text('选择部署方式'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding_topo_multi')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();

    // Step 2: verify macOS unsupported note, Antigravity prereq & switch to Linux
    expect(find.text('2 / 5'), findsOneWidget);
    expect(find.text('注：暂不支持控制 macOS 宿主机。'), findsOneWidget);
    expect(find.textContaining('前置：目标机需已安装并登录 Antigravity'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding_os_linux')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();

    // Step 3: account setup step
    expect(find.text('3 / 5'), findsOneWidget);
    expect(find.text('设置网关管理员账号'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();

    // Step 4: no subtitle line, custom domain note + Linux pair_cli command shown, no Win CLI button
    expect(find.text('4 / 5'), findsOneWidget);
    expect(find.text('接入步骤'), findsOneWidget);
    expect(find.textContaining('按所选环境生成的'), findsNothing);
    expect(find.textContaining('如有自有域名，配置反代后可在登录页展开「配置网关地址」填入'), findsOneWidget);
    expect(find.textContaining('agy_hub.agent.pair_cli'), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding_win_cli_install_btn')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();

    // Step 5: finish & markSeen
    expect(find.text('5 / 5'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingWizardDialog), findsNothing);
    expect(await OnboardingPrefs.hasSeen(), isTrue);
  });

  testWidgets('OnboardingWizardDialog Windows branch populates custom user/pass and optional CLI install trigger',
      (tester) async {
    String? launchedPrompt;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showOnboardingWizardDialog(
                  ctx,
                  onLaunchCliInstallSession: (p) async {
                    launchedPrompt = p;
                  },
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Step 1 -> Step 2 -> Step 3 (defaults: single + windows)
    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();

    // Step 3: enter custom username & password
    await tester.enterText(find.byKey(const ValueKey('onboarding_account_user_field')), 'tetra');
    await tester.enterText(find.byKey(const ValueKey('onboarding_account_pass_field')), 'MyPass123!');
    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('python server.py user add --username tetra --password "MyPass123!" --role admin'),
      findsOneWidget,
    );
    final cliBtn = find.byKey(const ValueKey('onboarding_win_cli_install_btn'));
    expect(cliBtn, findsOneWidget);
    await tester.ensureVisible(cliBtn);
    await tester.pumpAndSettle();

    await tester.tap(cliBtn);
    await tester.pumpAndSettle();

    expect(launchedPrompt, contains('Antigravity CLI'));
    expect(find.byType(OnboardingWizardDialog), findsNothing);
    expect(await OnboardingPrefs.hasSeen(), isTrue);
  });

  testWidgets('LoginScreen exposes onboarding button and opens wizard', (tester) async {
    await tester.pumpWidget(
      AppRuntimeConfigScope(config: AppRuntimeConfig.testing, child: ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
        ],
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LoginScreen(),
        ),
      )),
    );
    await tester.pumpAndSettle();

    final entry = find.byKey(const ValueKey('login_onboarding_btn'));
    expect(entry, findsOneWidget);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingWizardDialog), findsOneWidget);
  });

  testWidgets('OnboardingWizardDialog hides admin creation when allowAdminBootstrap is false',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showOnboardingWizardDialog(
                  ctx,
                  allowAdminBootstrap: false,
                  initialStep: 2,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('onboarding_bootstrap_locked_notice')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding_account_user_field')), findsNothing);
    expect(find.byKey(const ValueKey('onboarding_bootstrap_submit_btn')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('--role admin'), findsNothing);
  });

  testWidgets('OnboardingWizardDialog triggers onBootstrapAdmin when allowAdminBootstrap is true',
      (tester) async {
    String? createdUser;
    String? createdPass;
    String? createdDisplay;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showOnboardingWizardDialog(
                  ctx,
                  allowAdminBootstrap: true,
                  initialStep: 2,
                  onBootstrapAdmin: ({
                    required String username,
                    required String password,
                    String displayName = '',
                  }) async {
                    createdUser = username;
                    createdPass = password;
                    createdDisplay = displayName;
                    return null;
                  },
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('onboarding_account_user_field')), 'owner');
    await tester.enterText(find.byKey(const ValueKey('onboarding_account_display_field')), 'Owner');
    await tester.enterText(find.byKey(const ValueKey('onboarding_account_pass_field')), 'StrongPass123!');
    await tester.tap(find.byKey(const ValueKey('onboarding_bootstrap_submit_btn')));
    await tester.pumpAndSettle();

    expect(createdUser, 'owner');
    expect(createdPass, 'StrongPass123!');
    expect(createdDisplay, 'Owner');
    expect(find.byType(OnboardingWizardDialog), findsNothing);
  });
}
