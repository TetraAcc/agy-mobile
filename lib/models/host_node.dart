class HostNode {
  final String id;
  final String name;
  final bool isOnline;
  final bool engineAlive;
  final bool isLocal;
  final double lastSeen;
  final String version;
  final String engine;
  final bool canWrite;
  final bool canDelete;
  final bool terminalElevatedAvailable;

  const HostNode({
    required this.id,
    required this.name,
    this.isOnline = false,
    this.engineAlive = false,
    this.isLocal = false,
    this.lastSeen = 0.0,
    this.version = '',
    this.engine = '',
    this.canWrite = false,
    this.canDelete = false,
    this.terminalElevatedAvailable = false,
  });

  factory HostNode.fromJson(Map<String, dynamic> json) {
    return HostNode(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isOnline: json['online'] == true,
      engineAlive: json['engine_alive'] == true,
      isLocal: json['is_local'] == true,
      lastSeen: (json['last_seen'] as num?)?.toDouble() ?? 0.0,
      version: json['version']?.toString() ?? '',
      engine: json['engine']?.toString() ?? '',
      canWrite: json['can_write'] == true,
      canDelete: json['can_delete'] == true,
      terminalElevatedAvailable: json['terminal_elevated_available'] == true,
    );
  }

  HostNode copyWith({
    String? id,
    String? name,
    bool? isOnline,
    bool? engineAlive,
    bool? isLocal,
    double? lastSeen,
    String? version,
    String? engine,
    bool? canWrite,
    bool? canDelete,
    bool? terminalElevatedAvailable,
  }) {
    return HostNode(
      id: id ?? this.id,
      name: name ?? this.name,
      isOnline: isOnline ?? this.isOnline,
      engineAlive: engineAlive ?? this.engineAlive,
      isLocal: isLocal ?? this.isLocal,
      lastSeen: lastSeen ?? this.lastSeen,
      version: version ?? this.version,
      engine: engine ?? this.engine,
      canWrite: canWrite ?? this.canWrite,
      canDelete: canDelete ?? this.canDelete,
      terminalElevatedAvailable:
          terminalElevatedAvailable ?? this.terminalElevatedAvailable,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'online': isOnline,
        'engine_alive': engineAlive,
        'is_local': isLocal,
        'last_seen': lastSeen,
        'version': version,
        'engine': engine,
        'can_write': canWrite,
        'can_delete': canDelete,
        'terminal_elevated_available': terminalElevatedAvailable,
      };
}

class NodeUpdateStatus {
  final String currentVersion;
  final bool gitAvailable;
  final String branch;
  final String localCommit;
  final String remoteCommit;
  final int behindCount;
  final bool dirty;
  final int runningSessions;
  final bool updateAvailable;
  final bool canUpdate;
  final String message;

  const NodeUpdateStatus({
    this.currentVersion = '',
    this.gitAvailable = false,
    this.branch = '',
    this.localCommit = '',
    this.remoteCommit = '',
    this.behindCount = 0,
    this.dirty = false,
    this.runningSessions = 0,
    this.updateAvailable = false,
    this.canUpdate = false,
    this.message = '',
  });

  factory NodeUpdateStatus.fromJson(Map<String, dynamic> json) {
    return NodeUpdateStatus(
      currentVersion: json['current_version']?.toString() ?? '',
      gitAvailable: json['git_available'] == true,
      branch: json['branch']?.toString() ?? '',
      localCommit: json['local_commit']?.toString() ?? '',
      remoteCommit: json['remote_commit']?.toString() ?? '',
      behindCount: (json['behind_count'] as num?)?.toInt() ?? 0,
      dirty: json['dirty'] == true,
      runningSessions: (json['running_sessions'] as num?)?.toInt() ?? 0,
      updateAvailable: json['update_available'] == true,
      canUpdate: json['can_update'] == true,
      message: json['message']?.toString() ?? '',
    );
  }
}

class NodeUpdateApplyResult {
  final bool ok;
  final bool updated;
  final bool restarting;
  final String fromVersion;
  final String toVersion;
  final String commit;
  final String message;

  const NodeUpdateApplyResult({
    this.ok = false,
    this.updated = false,
    this.restarting = false,
    this.fromVersion = '',
    this.toVersion = '',
    this.commit = '',
    this.message = '',
  });

  factory NodeUpdateApplyResult.fromJson(Map<String, dynamic> json) {
    return NodeUpdateApplyResult(
      ok: json['ok'] == true,
      updated: json['updated'] == true,
      restarting: json['restarting'] == true,
      fromVersion: json['from_version']?.toString() ?? '',
      toVersion: json['to_version']?.toString() ?? '',
      commit: json['commit']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
    );
  }
}

class GatewayUpdateStatus {
  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String bundleName;
  final int bundleSize;
  final bool updateAvailable;
  final bool canUpdate;
  final int runningSessions;
  final bool autoUpdateEnabled;
  final int autoUpdateCheckIntervalSeconds;
  final int autoUpdateIdleSeconds;
  final int idleSeconds;
  final double lastCheckedAt;
  final String htmlUrl;
  final String publishedAt;
  final String message;
  final String error;

  const GatewayUpdateStatus({
    this.currentVersion = '',
    this.latestVersion = '',
    this.tagName = '',
    this.bundleName = '',
    this.bundleSize = 0,
    this.updateAvailable = false,
    this.canUpdate = false,
    this.runningSessions = 0,
    this.autoUpdateEnabled = false,
    this.autoUpdateCheckIntervalSeconds = 3600,
    this.autoUpdateIdleSeconds = 300,
    this.idleSeconds = 0,
    this.lastCheckedAt = 0.0,
    this.htmlUrl = '',
    this.publishedAt = '',
    this.message = '',
    this.error = '',
  });

  factory GatewayUpdateStatus.fromJson(Map<String, dynamic> json) {
    return GatewayUpdateStatus(
      currentVersion: json['current_version']?.toString() ?? '',
      latestVersion: json['latest_version']?.toString() ?? '',
      tagName: json['tag_name']?.toString() ?? '',
      bundleName: json['bundle_name']?.toString() ?? '',
      bundleSize: (json['bundle_size'] as num?)?.toInt() ?? 0,
      updateAvailable: json['update_available'] == true,
      canUpdate: json['can_update'] == true,
      runningSessions: (json['running_sessions'] as num?)?.toInt() ?? 0,
      autoUpdateEnabled: json['auto_update_enabled'] == true,
      autoUpdateCheckIntervalSeconds:
          (json['auto_update_check_interval_seconds'] as num?)?.toInt() ?? 3600,
      autoUpdateIdleSeconds:
          (json['auto_update_idle_seconds'] as num?)?.toInt() ?? 300,
      idleSeconds: (json['idle_seconds'] as num?)?.toInt() ?? 0,
      lastCheckedAt: (json['last_checked_at'] as num?)?.toDouble() ?? 0.0,
      htmlUrl: json['html_url']?.toString() ?? '',
      publishedAt: json['published_at']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      error: json['error']?.toString() ?? '',
    );
  }
}

class GatewayUpdateApplyResult {
  final bool ok;
  final bool updated;
  final bool restarting;
  final String fromVersion;
  final String toVersion;
  final String message;

  const GatewayUpdateApplyResult({
    this.ok = false,
    this.updated = false,
    this.restarting = false,
    this.fromVersion = '',
    this.toVersion = '',
    this.message = '',
  });

  factory GatewayUpdateApplyResult.fromJson(Map<String, dynamic> json) {
    return GatewayUpdateApplyResult(
      ok: json['ok'] == true,
      updated: json['updated'] == true,
      restarting: json['restarting'] == true,
      fromVersion: json['from_version']?.toString() ?? '',
      toVersion: json['to_version']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
    );
  }
}

class NodePowerStatus {
  final bool supported;
  final bool enabled;
  final String action; // "shutdown" | "sleep" | "reboot"
  final String state; // "off" | "waiting_for_activity" | "armed" | "settling" | "countdown" | "executing"
  final int runningSessions;
  final int queuedMessages;
  final int pendingApprovals;
  final int settleSeconds;
  final int countdownSeconds;
  final int remainingSeconds;
  final String armedBy;
  final double armedAt;
  final double triggerAt;
  final String message;

  const NodePowerStatus({
    this.supported = true,
    this.enabled = false,
    this.action = 'shutdown',
    this.state = 'off',
    this.runningSessions = 0,
    this.queuedMessages = 0,
    this.pendingApprovals = 0,
    this.settleSeconds = 20,
    this.countdownSeconds = 60,
    this.remainingSeconds = 0,
    this.armedBy = '',
    this.armedAt = 0.0,
    this.triggerAt = 0.0,
    this.message = '',
  });

  String get actionLabel => switch (action) {
        'sleep' => '睡眠',
        'reboot' => '重启',
        _ => '关机',
      };
  bool get isWaitingForActivity => state == 'waiting_for_activity';
  bool get isArmed => state == 'armed';
  bool get isSettling => state == 'settling';
  bool get isCountdown => state == 'countdown';
  bool get isExecuting => state == 'executing';

  factory NodePowerStatus.fromJson(Map<String, dynamic> json) {
    final rawAct = json['action']?.toString() ?? '';
    final normalizedAct = switch (rawAct) {
      'sleep' => 'sleep',
      'reboot' => 'reboot',
      _ => 'shutdown',
    };
    return NodePowerStatus(
      supported: json['supported'] != false,
      enabled: json['enabled'] == true,
      action: normalizedAct,
      state: json['state']?.toString() ?? 'off',
      runningSessions: (json['running_sessions'] as num?)?.toInt() ?? 0,
      queuedMessages: (json['queued_messages'] as num?)?.toInt() ?? 0,
      pendingApprovals: (json['pending_approvals'] as num?)?.toInt() ?? 0,
      settleSeconds: (json['settle_seconds'] as num?)?.toInt() ?? 20,
      countdownSeconds: (json['countdown_seconds'] as num?)?.toInt() ?? 60,
      remainingSeconds: (json['remaining_seconds'] as num?)?.toInt() ?? 0,
      armedBy: json['armed_by']?.toString() ?? '',
      armedAt: (json['armed_at'] as num?)?.toDouble() ?? 0.0,
      triggerAt: (json['trigger_at'] as num?)?.toDouble() ?? 0.0,
      message: json['message']?.toString() ?? '',
    );
  }
}

class NodePairBootstrapResult {
  final bool ok;
  final String nodeId;
  final String name;
  final String baseUrl;
  final String internalSecret;
  final String gatewayUrl;
  final String message;

  const NodePairBootstrapResult({
    this.ok = true,
    required this.nodeId,
    required this.name,
    required this.baseUrl,
    required this.internalSecret,
    this.gatewayUrl = '',
    this.message = '',
  });

  factory NodePairBootstrapResult.fromJson(Map<String, dynamic> json) {
    return NodePairBootstrapResult(
      ok: json['ok'] == true,
      nodeId: json['node_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      baseUrl: json['base_url']?.toString() ?? '',
      internalSecret: json['internal_secret']?.toString() ?? '',
      gatewayUrl: json['gateway_url']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
    );
  }
}

class AdminPairCodeResult {
  final String code;
  final int expiresIn;
  final double expiresAt;

  const AdminPairCodeResult({
    required this.code,
    required this.expiresIn,
    required this.expiresAt,
  });

  factory AdminPairCodeResult.fromJson(Map<String, dynamic> json) {
    return AdminPairCodeResult(
      code: json['code']?.toString() ?? '',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 300,
      expiresAt: (json['expires_at'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
