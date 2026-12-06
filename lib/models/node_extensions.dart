class McpServerItem {
  final String name;
  final String status; // ready | error | disabled | starting | unknown
  final bool enabled;
  final int toolCount;
  final String error;
  final bool authRequired;

  const McpServerItem({
    required this.name,
    this.status = 'unknown',
    this.enabled = true,
    this.toolCount = 0,
    this.error = '',
    this.authRequired = false,
  });

  factory McpServerItem.fromJson(Map<String, dynamic> json) {
    return McpServerItem(
      name: json['name']?.toString() ?? '',
      status: json['status']?.toString() ?? 'unknown',
      enabled: json['enabled'] != false,
      toolCount: (json['tool_count'] as num?)?.toInt() ?? 0,
      error: json['error']?.toString() ?? '',
      authRequired: json['auth_required'] == true,
    );
  }
}

class NodePluginItem {
  final String name;
  final String displayName;
  final String description;
  final String version;
  final String logoUrl;
  final int skillCount;
  final String scope;

  const NodePluginItem({
    required this.name,
    this.displayName = '',
    this.description = '',
    this.version = '',
    this.logoUrl = '',
    this.skillCount = 0,
    this.scope = 'global',
  });

  factory NodePluginItem.fromJson(Map<String, dynamic> json) {
    final rawName = json['name']?.toString() ?? '';
    final disp = json['display_name']?.toString() ?? '';
    return NodePluginItem(
      name: rawName,
      displayName: disp.isNotEmpty ? disp : rawName,
      description: json['description']?.toString() ?? '',
      version: json['version']?.toString() ?? '',
      logoUrl: json['logo_url']?.toString() ?? '',
      skillCount: (json['skill_count'] as num?)?.toInt() ?? 0,
      scope: json['scope']?.toString() ?? 'global',
    );
  }
}

class NodeSkillItem {
  final String name;
  final String description;
  final String source; // custom | plugin | builtin
  final String path;

  const NodeSkillItem({
    required this.name,
    this.description = '',
    this.source = 'custom',
    this.path = '',
  });

  factory NodeSkillItem.fromJson(Map<String, dynamic> json) {
    return NodeSkillItem(
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      source: json['source']?.toString() ?? 'custom',
      path: json['path']?.toString() ?? '',
    );
  }
}

class NodeExtensionsData {
  final String engine;
  final bool supportsMcpControl;
  final List<McpServerItem> mcpServers;
  final List<NodePluginItem> plugins;
  final List<NodeSkillItem> skills;

  const NodeExtensionsData({
    this.engine = '',
    this.supportsMcpControl = false,
    this.mcpServers = const [],
    this.plugins = const [],
    this.skills = const [],
  });

  factory NodeExtensionsData.fromJson(Map<String, dynamic> json) {
    final rawMcps = json['mcp_servers'] as List<dynamic>? ?? const [];
    final rawPlugins = json['plugins'] as List<dynamic>? ?? const [];
    final rawSkills = json['skills'] as List<dynamic>? ?? const [];
    return NodeExtensionsData(
      engine: json['engine']?.toString() ?? '',
      supportsMcpControl: json['supports_mcp_control'] == true,
      mcpServers: rawMcps
          .whereType<Map>()
          .map((e) => McpServerItem.fromJson(Map<String, dynamic>.from(e)))
          .where((m) => m.name.isNotEmpty)
          .toList(),
      plugins: rawPlugins
          .whereType<Map>()
          .map((e) => NodePluginItem.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => p.name.isNotEmpty)
          .toList(),
      skills: rawSkills
          .whereType<Map>()
          .map((e) => NodeSkillItem.fromJson(Map<String, dynamic>.from(e)))
          .where((s) => s.name.isNotEmpty)
          .toList(),
    );
  }
}

class RemoteOAuthStartData {
  final bool ok;
  final String authUrl;
  final String mode; // paste | localhost_callback
  final String resolvedTargetType; // mcp | plugin
  final String resolvedName;
  final String message;

  const RemoteOAuthStartData({
    this.ok = false,
    this.authUrl = '',
    this.mode = 'paste',
    this.resolvedTargetType = 'mcp',
    this.resolvedName = '',
    this.message = '',
  });

  factory RemoteOAuthStartData.fromJson(Map<String, dynamic> json) {
    return RemoteOAuthStartData(
      ok: json['ok'] == true,
      authUrl: json['auth_url']?.toString() ?? '',
      mode: json['mode']?.toString() ?? 'paste',
      resolvedTargetType: json['resolved_target_type']?.toString() ?? 'mcp',
      resolvedName: json['resolved_name']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
    );
  }
}
