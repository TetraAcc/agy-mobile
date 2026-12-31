/// User-scoped pluggable extension capabilities returned by `GET /api/v2/extensions`.
class GatewayExtensionsStatus {
  final bool assistantEnabled;
  final List<String> assistantPlugins;
  final bool canManageAssistantSettings;

  final bool widgetCalendarEnabled;

  const GatewayExtensionsStatus({
    this.assistantEnabled = false,
    this.assistantPlugins = const [],
    this.canManageAssistantSettings = false,
    this.widgetCalendarEnabled = false,
  });

  static const GatewayExtensionsStatus disabled = GatewayExtensionsStatus();

  bool get hasAssistantEntry => assistantEnabled && assistantPlugins.isNotEmpty;

  factory GatewayExtensionsStatus.fromJson(Map<String, dynamic> json) {
    final ext = json['extensions'] is Map
        ? Map<String, dynamic>.from(json['extensions'] as Map)
        : json;
    final asst = ext['assistant'] is Map
        ? Map<String, dynamic>.from(ext['assistant'] as Map)
        : const <String, dynamic>{};
    final cal = ext['widget_calendar'] is Map
        ? Map<String, dynamic>.from(ext['widget_calendar'] as Map)
        : const <String, dynamic>{};

    List<String> parseStrings(dynamic raw) {
      if (raw is! List) return const <String>[];
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }

    return GatewayExtensionsStatus(
      assistantEnabled: asst['enabled'] == true,
      assistantPlugins: parseStrings(asst['plugins']),
      canManageAssistantSettings: asst['can_manage_settings'] == true,
      widgetCalendarEnabled: cal['enabled'] == true,
    );
  }
}
