import 'package:flutter/widgets.dart';

/// Environment-level flags injected above the widget tree (e.g., disabled in
/// widget tests) so UI widgets never inspect `WidgetsBinding.instance.runtimeType`.
@immutable
class AppRuntimeConfig {
  final bool enableAmbientAnimations;
  final bool enableBackgroundProbes;

  const AppRuntimeConfig({
    this.enableAmbientAnimations = true,
    this.enableBackgroundProbes = true,
  });

  static const AppRuntimeConfig production = AppRuntimeConfig();
  static const AppRuntimeConfig testing = AppRuntimeConfig(
    enableAmbientAnimations: false,
    enableBackgroundProbes: false,
  );

  static AppRuntimeConfig of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppRuntimeConfigScope>();
    return scope?.config ?? production;
  }
}

class AppRuntimeConfigScope extends InheritedWidget {
  final AppRuntimeConfig config;

  const AppRuntimeConfigScope({
    super.key,
    required this.config,
    required super.child,
  });

  @override
  bool updateShouldNotify(AppRuntimeConfigScope oldWidget) =>
      oldWidget.config.enableAmbientAnimations != config.enableAmbientAnimations ||
      oldWidget.config.enableBackgroundProbes != config.enableBackgroundProbes;
}
