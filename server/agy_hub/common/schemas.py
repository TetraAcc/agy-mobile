"""Pydantic v2 schema definitions shared across Gateway, Node Agent, and tests."""

from __future__ import annotations

from typing import Any, Literal

from pydantic import BaseModel, Field, field_validator


class UserPermissionGrant(BaseModel):
    node_id: str = Field(..., min_length=1, max_length=64)
    can_write: bool = True
    can_delete: bool = False


class UserProfile(BaseModel):
    id: int
    username: str
    display_name: str
    role: Literal["admin", "member"]
    is_active: bool = True
    default_node: str = ""
    allowed_nodes: list[str] = Field(default_factory=list)
    node_permissions: dict[str, UserPermissionGrant] = Field(default_factory=dict)


class LoginRequest(BaseModel):
    username: str = Field(..., min_length=1, max_length=64)
    password: str = Field(..., min_length=1, max_length=256)
    device_info: str = Field(default="", max_length=256)


class TokenPair(BaseModel):
    access_token: str
    refresh_token: str
    expires_in: int
    token_type: str = "Bearer"


class LoginResponse(BaseModel):
    ok: bool = True
    user: UserProfile
    tokens: TokenPair


class RefreshRequest(BaseModel):
    refresh_token: str | None = None


class UserCreateRequest(BaseModel):
    username: str = Field(..., min_length=1, max_length=64, pattern=r"^[a-zA-Z0-9._-]+$")
    password: str = Field(..., min_length=8, max_length=256)
    display_name: str = Field(default="", max_length=128)
    role: Literal["admin", "member"] = "member"
    default_node: str = Field(default="", max_length=64)
    nodes: list[UserPermissionGrant] = Field(default_factory=list)


class UserPermissionsUpdateRequest(BaseModel):
    default_node: str | None = None
    nodes: list[UserPermissionGrant] = Field(default_factory=list)


class BootstrapStatusResponse(BaseModel):
    needs_bootstrap: bool


class BootstrapAdminRequest(BaseModel):
    username: str = Field(..., min_length=1, max_length=64, pattern=r"^[a-zA-Z0-9._-]+$")
    password: str = Field(..., min_length=8, max_length=256)
    display_name: str = Field(default="", max_length=128)
    device_info: str = Field(default="", max_length=256)


class NodeRenameRequest(BaseModel):
    name: str = Field(..., min_length=1, max_length=64)


class UpdateMyProfileRequest(BaseModel):
    username: str | None = Field(default=None, min_length=1, max_length=64, pattern=r"^[a-zA-Z0-9._-]+$")
    display_name: str | None = Field(default=None, max_length=128)


class ChangeMyPasswordRequest(BaseModel):
    current_password: str = Field(..., min_length=1, max_length=256)
    new_password: str = Field(..., min_length=8, max_length=256)
    revoke_other_sessions: bool = True
    device_info: str = Field(default="", max_length=256)


class AdminResetPasswordRequest(BaseModel):
    password: str = Field(..., min_length=8, max_length=256)
    revoke_sessions: bool = True


class SessionRecordResponse(BaseModel):
    id: str
    user_id: int
    device_info: str
    created_at: float
    last_used_at: float
    expires_at: float
    revoked_at: float | None = None


class NodeStatus(BaseModel):
    id: str
    name: str
    online: bool
    engine_alive: bool
    is_local: bool = False
    last_seen: float = 0.0
    version: str = ""
    terminal_elevated_available: bool = False
    can_write: bool = False
    can_delete: bool = False
    engine: str = ""
    os: str = ""
    engine_status: str = ""
    engine_message: str = ""


class NodeUpdateStatusResponse(BaseModel):
    current_version: str = ""
    git_available: bool = False
    branch: str = ""
    local_commit: str = ""
    remote_commit: str = ""
    behind_count: int = 0
    dirty: bool = False
    running_sessions: int = 0
    update_available: bool = False
    can_update: bool = False
    message: str = ""


class NodeUpdateApplyRequest(BaseModel):
    force: bool = False


class NodeUpdateApplyResponse(BaseModel):
    ok: bool = False
    updated: bool = False
    restarting: bool = False
    from_version: str = ""
    to_version: str = ""
    commit: str = ""
    message: str = ""


class GatewayUpdateStatusResponse(BaseModel):
    current_version: str = ""
    latest_version: str = ""
    tag_name: str = ""
    bundle_name: str = ""
    bundle_size: int = 0
    update_available: bool = False
    can_update: bool = False
    running_sessions: int = 0
    auto_update_enabled: bool = False
    auto_update_check_interval_seconds: int = 3600
    auto_update_idle_seconds: int = 300
    idle_seconds: int = 0
    last_checked_at: float = 0.0
    html_url: str = ""
    published_at: str = ""
    message: str = ""
    error: str = ""


class GatewayUpdateApplyRequest(BaseModel):
    force: bool = False


class GatewayUpdateApplyResponse(BaseModel):
    ok: bool = False
    updated: bool = False
    restarting: bool = False
    from_version: str = ""
    to_version: str = ""
    message: str = ""


class GatewayAutoUpdateConfigRequest(BaseModel):
    auto_update_enabled: bool
    auto_update_check_interval_seconds: int | None = Field(default=None, ge=300, le=86400)
    auto_update_idle_seconds: int | None = Field(default=None, ge=30, le=7200)


class NodePowerScheduleRequest(BaseModel):
    action: Literal["shutdown", "sleep", "reboot"] = "shutdown"
    settle_seconds: int = Field(default=20, ge=0, le=600)
    countdown_seconds: int = Field(default=60, ge=5, le=3600)


class NodePowerExecuteRequest(BaseModel):
    action: Literal["shutdown", "reboot", "sleep"] = "shutdown"


class NodePowerStatusResponse(BaseModel):
    supported: bool = True
    enabled: bool = False
    action: Literal["shutdown", "sleep", "reboot"] = "shutdown"
    state: Literal["off", "waiting_for_activity", "armed", "settling", "countdown", "executing"] = "off"
    running_sessions: int = 0
    queued_messages: int = 0
    pending_approvals: int = 0
    settle_seconds: int = 20
    countdown_seconds: int = 60
    remaining_seconds: int = 0
    armed_by: str = ""
    armed_at: float = 0.0
    trigger_at: float = 0.0
    message: str = ""


class AppReleaseResponse(BaseModel):
    latest_version: str = ""
    tag_name: str = ""
    release_name: str = ""
    release_notes: str = ""
    apk_url: str = ""
    apk_name: str = ""
    apk_size: int = 0
    apk_sha256: str = ""
    windows_url: str = ""
    windows_name: str = ""
    windows_size: int = 0
    windows_sha256: str = ""
    html_url: str = ""
    published_at: str = ""
    source: str = "github"
    error: str = ""


class NodesResponse(BaseModel):
    nodes: list[NodeStatus] = Field(default_factory=list)
    default_node: str = ""


class AdminNodeUpsertRequest(BaseModel):
    name: str = Field(..., min_length=1, max_length=64)
    base_url: str = Field(..., min_length=1)
    is_local: bool = False
    health_timeout_seconds: float | None = Field(default=None, gt=0.1, le=30.0)
    grant_to_self: bool = True

    @field_validator("base_url")
    @classmethod
    def _validate_base_url(cls, value: str) -> str:
        from agy_hub.gateway.config import normalize_node_base_url

        return normalize_node_base_url(value)


class AdminNodeMutateResponse(BaseModel):
    ok: bool
    node_id: str
    persisted: bool = False
    node: NodeStatus | None = None
    message: str = ""


class SessionSummary(BaseModel):
    id: str
    title: str
    preview: str = ""
    updated_at: str = ""
    last_modified: str = ""
    is_pinned: bool = False
    is_running: bool = False
    workspace_path: str = ""
    root_id: str = ""


class SessionTreeResponse(BaseModel):
    projects: dict[str, list[SessionSummary]] = Field(default_factory=dict)
    general_sessions: list[SessionSummary] = Field(default_factory=list)
    engine_alive: bool = False
    running_session_ids: list[str] = Field(default_factory=list)
    archived_count: int = 0


class ArchivedSessionItem(BaseModel):
    id: str
    title: str
    preview: str = ""
    project_name: str = ""
    updated_at: str = ""
    last_modified: str = ""
    workspace_path: str = ""
    root_id: str = ""


class ArchivedSessionsResponse(BaseModel):
    items: list[ArchivedSessionItem] = Field(default_factory=list)


class RestoreSessionResponse(BaseModel):
    ok: bool = True
    session_id: str
    archived: bool = False
    message: str = ""


class ToolCallItem(BaseModel):
    name: str
    args: dict[str, Any] = Field(default_factory=dict)


class TranscriptMediaItem(BaseModel):
    mime_type: str = ""
    uri: str
    filename: str = ""


class TranscriptStep(BaseModel):
    step_index: int
    source: str
    msg_type: str
    status: str
    content: str
    thinking: str = ""
    tool_calls: list[ToolCallItem] = Field(default_factory=list)
    media: list[TranscriptMediaItem] = Field(default_factory=list)
    timestamp: str = ""
    model: str = ""


class ToolApprovalItem(BaseModel):
    approval_id: str
    session_id: str
    trajectory_id: str
    step_index: int
    step_type: str = ""
    interaction_kind: str
    raw_interaction_field: str
    category: Literal["command", "file", "mcp", "network", "browser", "approval", "other"] = "other"
    title: str
    action_label: str = ""
    target: str = ""
    cwd: str = ""
    reason: str = ""
    shell_name: str = ""
    can_remember: bool = False
    allowed_scopes: list[str] = Field(default_factory=lambda: ["once"])
    suggested_persist_pattern: str = ""
    editable_command: bool = False
    detail: dict[str, Any] = Field(default_factory=dict)
    created_at: str = ""


class ContextTokenGroup(BaseModel):
    name: str
    tokens: int = 0
    token_type: str = ""


class ContextLastTurnUsage(BaseModel):
    input_tokens: int = 0
    output_tokens: int = 0
    cache_read_tokens: int = 0
    thinking_tokens: int = 0


class ContextWindowUsage(BaseModel):
    used_tokens: int = 0
    max_tokens: int = 0
    percent: float = 0.0
    groups: list[ContextTokenGroup] = Field(default_factory=list)
    last_turn: ContextLastTurnUsage | None = None


class SessionMessagesResponse(BaseModel):
    session_id: str
    messages: list[TranscriptStep] = Field(default_factory=list)
    has_more: bool = False
    next_before_step: int | None = None
    is_running: bool = False
    active_model: str = ""
    pending_approvals: list[ToolApprovalItem] = Field(default_factory=list)
    supports_tool_approval: bool = True
    supports_rewind: bool = False
    context_window: ContextWindowUsage | None = None


class SessionSearchHit(BaseModel):
    session_id: str
    session_title: str
    project_name: str = ""
    is_archived: bool = False
    step_index: int | None = None
    source: str = ""
    match_field: str = "content"
    snippet: str = ""
    timestamp: str = ""
    updated_at: str = ""
    workspace_path: str = ""
    root_id: str = "scratch"


class SessionSearchResponse(BaseModel):
    query: str
    hits: list[SessionSearchHit] = Field(default_factory=list)
    searched_sessions: int = 0
    truncated: bool = False


class RevertPreviewFile(BaseModel):
    file_path: str
    action: Literal["modify", "create", "delete"] = "modify"


class RevertPreviewResponse(BaseModel):
    ok: bool = True
    supported: bool = True
    session_id: str
    step_index: int
    files: list[RevertPreviewFile] = Field(default_factory=list)
    message: str = ""


class RevertSessionRequest(BaseModel):
    step_index: int = Field(..., ge=0)
    conversation_only: bool = True


class RevertSessionResponse(BaseModel):
    ok: bool
    session_id: str
    step_index: int
    conversation_only: bool = True
    message: str = ""


class CreateSessionRequest(BaseModel):
    content: str = Field(..., min_length=1)
    model: str | None = None
    execution_model: str | None = None
    mode: Literal["auto", "accept-edits", "plan", "turbo"] = "auto"
    effort: Literal["default", "low", "medium", "high", "xhigh", "max"] | None = None
    workspace_path: str | None = None
    root_id: str | None = None


class CreateSessionResponse(BaseModel):
    ok: bool
    session_id: str = ""
    message: str = ""


class SendMessageRequest(BaseModel):
    content: str = Field(..., min_length=1)
    model: str | None = None
    execution_model: str | None = None
    mode: Literal["auto", "accept-edits", "plan", "turbo"] | None = None
    effort: Literal["default", "low", "medium", "high", "xhigh", "max"] | None = None
    delivery_mode: Literal["queue", "immediate"] = "immediate"
    interrupt: bool = False
    client_msg_id: str | None = Field(default=None, max_length=128)


class ActionAckResponse(BaseModel):
    ok: bool
    message: str = ""
    session_id: str | None = None
    queued: bool = False
    queue_position: int = 0


class QueuedMessageItem(BaseModel):
    id: str
    content: str
    model: str | None = None
    execution_model: str | None = None
    mode: Literal["auto", "accept-edits", "plan", "turbo"] | None = None
    effort: Literal["default", "low", "medium", "high", "xhigh", "max"] | None = None
    created_at: float


class SessionQueueResponse(BaseModel):
    session_id: str
    paused: bool = False
    last_error: str = ""
    items: list[QueuedMessageItem] = Field(default_factory=list)


class UpdateQueuedMessageRequest(BaseModel):
    content: str = Field(..., min_length=1)


class QueuePauseRequest(BaseModel):
    paused: bool


class DeleteSessionResponse(BaseModel):
    ok: bool
    session_id: str
    archived: bool = True
    message: str = ""


class ForkSessionResponse(BaseModel):
    ok: bool
    session_id: str
    new_session_id: str = ""
    message: str = ""


class PinSessionRequest(BaseModel):
    pinned: bool


class PinSessionResponse(BaseModel):
    ok: bool = True
    session_id: str
    is_pinned: bool
    message: str = ""


class RenameSessionRequest(BaseModel):
    title: str = Field(..., min_length=1, max_length=200)


class RenameSessionResponse(BaseModel):
    ok: bool = True
    session_id: str
    title: str
    message: str = ""


class FileRootItem(BaseModel):
    id: str
    name: str
    path: str
    readonly: bool = False


class FileEntry(BaseModel):
    name: str
    is_dir: bool
    path: str
    size: int = 0


class FileTreeResponse(BaseModel):
    root_id: str
    root_name: str
    current_path: str
    items: list[FileEntry] = Field(default_factory=list)


class FileContentResponse(BaseModel):
    root_id: str
    path: str
    name: str
    content: str
    total_lines: int
    truncated: bool
    size: int
    mtime: float = 0.0
    editable: bool = True
    readonly_reason: str = ""
    encoding: str = "utf-8"
    newline: str = "lf"
    bom: bool = False
    sha256: str = ""


class WriteFileContentRequest(BaseModel):
    root_id: str = Field(..., min_length=1)
    path: str = Field(..., min_length=1)
    content: str
    expected_mtime: float | None = None
    expected_sha256: str | None = None
    newline: Literal["lf", "crlf"] | None = None
    bom: bool | None = None


class WriteFileContentResponse(BaseModel):
    ok: bool = True
    root_id: str
    path: str
    name: str
    size: int
    total_lines: int
    mtime: float
    sha256: str = ""


class ToolCallOutputResponse(BaseModel):
    session_id: str
    step_index: int
    tool_calls: list[ToolCallItem] = Field(default_factory=list)
    result_step_index: int | None = None
    status: str = ""
    output: str = ""
    truncated: bool = False


class SessionArtifactItem(BaseModel):
    name: str
    rel_path: str
    root_id: str = "brain"
    size: int = 0
    updated_at: float = 0.0
    is_image: bool = False
    is_markdown: bool = False
    summary: str = ""
    user_facing: bool = True
    artifact_type: str = ""


class SessionArtifactsResponse(BaseModel):
    session_id: str
    items: list[SessionArtifactItem] = Field(default_factory=list)


class DownloadTicketRequest(BaseModel):
    root_id: str = Field(..., min_length=1)
    path: str = Field(..., min_length=1)


class DownloadTicketResponse(BaseModel):
    ticket: str
    expires_in: int
    filename: str


class UploadResponse(BaseModel):
    filename: str
    root_id: str
    path: str
    abs_path: str
    is_image: bool
    size: int


class GitDiffResponse(BaseModel):
    root_id: str
    workspace: str
    status: str
    diff: str


class InlineDiffSegment(BaseModel):
    kind: Literal["equal", "delete", "insert"]
    text: str


class SessionEditHunk(BaseModel):
    hunk_id: str
    step_index: int
    tool_name: str
    timestamp: str = ""
    start_line: int | None = None
    end_line: int | None = None
    added_lines: int = 0
    removed_lines: int = 0
    before_text: str = ""
    after_text: str = ""
    unified_diff: str = ""
    inline_segments: list[InlineDiffSegment] = Field(default_factory=list)


class SessionFileChangeSummary(BaseModel):
    file_path: str
    file_name: str
    directory: str = ""
    added_lines: int = 0
    removed_lines: int = 0
    edit_count: int = 0
    last_step_index: int = 0
    is_new_file: bool = False
    hunks: list[SessionEditHunk] = Field(default_factory=list)


class SessionTurnChangeSummary(BaseModel):
    turn_id: int
    turn_number: int = 1
    first_step_index: int = 0
    last_step_index: int = 0
    total_files: int = 0
    total_added: int = 0
    total_removed: int = 0
    files: list[SessionFileChangeSummary] = Field(default_factory=list)


class SessionChangesResponse(BaseModel):
    session_id: str
    total_files: int = 0
    total_added: int = 0
    total_removed: int = 0
    files: list[SessionFileChangeSummary] = Field(default_factory=list)
    turns: list[SessionTurnChangeSummary] = Field(default_factory=list)


class GitRepoItem(BaseModel):
    id: str
    root_id: str
    sub_path: str = ""
    name: str
    branch: str = ""
    change_count: int = 0


class GitReposResponse(BaseModel):
    repos: list[GitRepoItem] = Field(default_factory=list)


class QuotaBucket(BaseModel):
    bucket_id: str
    display_name: str
    window: str
    remaining_fraction: float
    disabled: bool = False
    reset_time: str = ""


class QuotaGroup(BaseModel):
    display_name: str
    description: str = ""
    buckets: list[QuotaBucket] = Field(default_factory=list)


class TokenUsageBucket(BaseModel):
    input_tokens: int = 0
    cache_read_tokens: int = 0
    output_tokens: int = 0
    thinking_tokens: int = 0
    turns: int = 0


class TokenUsageSummary(BaseModel):
    today: TokenUsageBucket | None = None
    total: TokenUsageBucket | None = None


class QuotaResponse(BaseModel):
    groups: list[QuotaGroup] = Field(default_factory=list)
    description: str = ""
    account_email: str = ""
    account_tier: str = ""
    account_mode: str = ""
    token_usage: TokenUsageSummary | None = None


class ModelOption(BaseModel):
    id: str
    label: str
    group: str = ""
    tag: str = ""
    icon_url: str = ""
    remaining_fraction: float | None = None
    reset_time: str = ""
    is_default: bool = False


class McpServerItem(BaseModel):
    name: str
    status: str = "unknown"  # ready | error | disabled | starting | unknown
    enabled: bool = True
    tool_count: int = 0
    error: str = ""
    auth_required: bool = False


class NodePluginItem(BaseModel):
    name: str
    display_name: str = ""
    description: str = ""
    version: str = ""
    logo_url: str = ""
    skill_count: int = 0
    scope: str = "user"


class NodeSkillItem(BaseModel):
    name: str
    description: str = ""
    source: str = "custom"  # custom | plugin | builtin
    path: str = ""


class NodeExtensionsResponse(BaseModel):
    engine: str = ""
    supports_mcp_control: bool = False
    mcp_servers: list[McpServerItem] = Field(default_factory=list)
    plugins: list[NodePluginItem] = Field(default_factory=list)
    skills: list[NodeSkillItem] = Field(default_factory=list)


class McpToggleRequest(BaseModel):
    server_name: str = Field(..., min_length=1)
    enabled: bool


class RemoteOAuthStartRequest(BaseModel):
    target_type: Literal["auto", "mcp", "plugin"] = "auto"
    name: str = Field(..., min_length=1)
    provider: str = "google"


class RemoteOAuthStartResponse(BaseModel):
    ok: bool = False
    auth_url: str = ""
    mode: str = "paste"  # paste | localhost_callback
    resolved_target_type: Literal["mcp", "plugin", "account"] = "mcp"
    resolved_name: str = ""
    message: str = ""


class RemoteOAuthCompleteRequest(BaseModel):
    target_type: Literal["mcp", "plugin"] = "mcp"
    name: str = Field(..., min_length=1)
    code_or_url: str = Field(..., min_length=1)
    state: str = ""


class AccountOAuthRelayRequest(BaseModel):
    callback_url: str = Field(..., min_length=1)


class AccountOAuthCompleteRequest(BaseModel):
    code_or_url: str = Field(..., min_length=1)
    auto_restart_engine: bool = True


class ModelsResponse(BaseModel):
    models: list[ModelOption] = Field(default_factory=list)
    default_model: str = ""
    supports_mid_session_switch: bool = True


class WsSubscribeCmd(BaseModel):
    type: Literal["subscribe"] = "subscribe"
    session_id: str
    since_step: int | None = None


class WsUnsubscribeCmd(BaseModel):
    type: Literal["unsubscribe"] = "unsubscribe"
    session_id: str


class WsPingCmd(BaseModel):
    type: Literal["ping"] = "ping"


class WsEventStepUpsert(BaseModel):
    type: Literal["step_upsert"] = "step_upsert"
    session_id: str
    step: TranscriptStep
    is_running: bool


class WsEventSessionStatus(BaseModel):
    type: Literal["session_status"] = "session_status"
    session_id: str
    is_running: bool


class WsEventSessionRewound(BaseModel):
    type: Literal["session_rewound"] = "session_rewound"
    session_id: str
    max_step_index: int


class WsEventSessionTreeChanged(BaseModel):
    type: Literal["session_tree_changed"] = "session_tree_changed"


class WsEventNodeStatus(BaseModel):
    type: Literal["node_status"] = "node_status"
    nodes: list[NodeStatus]


class WsEventPong(BaseModel):
    type: Literal["pong"] = "pong"


class WsEventApprovalsChanged(BaseModel):
    type: Literal["approvals_changed"] = "approvals_changed"
    session_id: str
    approvals: list[ToolApprovalItem] = Field(default_factory=list)
    is_running: bool = True


class WsEventError(BaseModel):
    type: Literal["error"] = "error"
    code: str
    message: str


class PendingApprovalsResponse(BaseModel):
    session_id: str
    supported: bool = True
    approvals: list[ToolApprovalItem] = Field(default_factory=list)


class ApprovalDecisionRequest(BaseModel):
    trajectory_id: str = ""
    step_index: int = Field(..., ge=0)
    interaction_field: str = ""
    decision: Literal["allow", "deny"]
    scope: Literal["once", "conversation", "workspace", "project", "global"] = "once"
    deny_reason: str = ""
    edited_target: str | None = None
    sandbox_override: bool = False


class ApprovalDecisionResponse(BaseModel):
    ok: bool = True
    session_id: str
    step_index: int
    decision: str
    message: str = ""
    remaining_approvals: list[ToolApprovalItem] = Field(default_factory=list)


class AutomationRunEvent(BaseModel):
    event_id: str
    timestamp_ms: int = 0
    started_at_ms: int = 0
    ok: bool = True
    error: str = ""
    conversation_id: str = ""


class AutomationItem(BaseModel):
    id: str
    display_name: str
    description: str = ""
    enabled: bool = False
    cron_expr: str = ""
    timezone: str = ""
    schedule_raw: str = ""
    prompt: str = ""
    workspace_path: str = ""
    workspace_uris: list[str] = Field(default_factory=list)
    access_grants: list[str] = Field(default_factory=list)
    next_run_text: str = ""
    last_run_at_ms: int = 0
    last_run_ok: bool | None = None
    last_run_error: str = ""
    event_count: int = 0
    recent_events: list[AutomationRunEvent] = Field(default_factory=list)


class AutomationListResponse(BaseModel):
    items: list[AutomationItem] = Field(default_factory=list)
    config_dir: str = ""


class AutomationUpsertRequest(BaseModel):
    id: str = ""
    display_name: str
    description: str = ""
    cron_expr: str
    timezone: str = "Asia/Tokyo"
    prompt: str
    workspace_path: str = ""
    enabled: bool | None = None
    preserve_permissions: bool = True


class AutomationToggleRequest(BaseModel):
    enabled: bool


class AutomationLogsResponse(BaseModel):
    id: str
    log_file: str = ""
    lines: list[str] = Field(default_factory=list)


class BtwHistoryItem(BaseModel):
    role: str
    content: str


class BtwQuestionRequest(BaseModel):
    question: str = Field(..., min_length=1, max_length=16000)
    model: str | None = None
    history: list[BtwHistoryItem] = Field(default_factory=list)
    branch_id: str | None = None
    async_mode: bool = False


class BtwQuestionResponse(BaseModel):
    ok: bool
    answer: str = ""
    model: str = ""
    message: str = ""
    branch_id: str = ""
    is_native_branch: bool = False
    is_running: bool = False


class BtwBranchSummary(BaseModel):
    branch_id: str
    parent_session_id: str
    title: str = ""
    updated_at: float = 0.0
    step_count: int = 0
    is_running: bool = False


class BtwBranchListResponse(BaseModel):
    supports_native_branches: bool = False
    branches: list[BtwBranchSummary] = Field(default_factory=list)


class BtwBranchMessage(BaseModel):
    role: str
    content: str
    thinking: str = ""
    status: str = ""
    step_index: int = 0


class BtwBranchMessagesResponse(BaseModel):
    ok: bool = True
    branch_id: str = ""
    is_running: bool = False
    messages: list[BtwBranchMessage] = Field(default_factory=list)
    message: str = ""


class WidgetPinnedSessionRef(BaseModel):
    node_id: str = Field(..., min_length=1, max_length=64)
    session_id: str = Field(..., min_length=1, max_length=128)
    title: str = ""
    node_name: str = ""


class WidgetSummaryRequest(BaseModel):
    pinned_sessions: list[WidgetPinnedSessionRef] = Field(default_factory=list, max_length=5)


class WidgetQuotaItem(BaseModel):
    label: str
    remaining_pct: int = 0


class WidgetCalendarEvent(BaseModel):
    title: str
    subtitle: str = ""
    time_label: str = ""
    date_iso: str = ""
    color: Literal["green", "blue", "amber"] = "amber"


class WidgetCalendarSummary(BaseModel):
    year: int
    month: int
    today_day: int
    event_days: list[int] = Field(default_factory=list)
    upcoming_events: list[WidgetCalendarEvent] = Field(default_factory=list)


class WidgetSessionItem(BaseModel):
    node_id: str
    node_name: str = ""
    session_id: str
    title: str = "未命名会话"
    status: Literal["running", "waiting_approval", "idle", "offline"] = "idle"
    summary: str = ""
    updated_at: str = ""


class WidgetSummaryResponse(BaseModel):
    ok: bool = True
    generated_at: str = ""
    username: str = ""
    display_name: str = ""
    nodes: list[NodeStatus] = Field(default_factory=list)
    quotas: list[WidgetQuotaItem] = Field(default_factory=list)
    calendar: WidgetCalendarSummary
    pinned_sessions: list[WidgetSessionItem] = Field(default_factory=list)


class WorkspaceQuickPath(BaseModel):
    label: str
    path: str


class WorkspaceDirItem(BaseModel):
    name: str
    path: str
    is_registered: bool = False


class WorkspaceBrowseResponse(BaseModel):
    current_path: str
    parent_path: str = ""
    quick_paths: list[WorkspaceQuickPath] = Field(default_factory=list)
    directories: list[WorkspaceDirItem] = Field(default_factory=list)


class OpenWorkspaceRequest(BaseModel):
    path: str = Field(..., min_length=1)
    create_name: str = ""


class OpenWorkspaceResponse(BaseModel):
    ok: bool = True
    root_id: str
    name: str
    path: str
    created: bool = False


class FileTransferReceiveResponse(BaseModel):
    ok: bool = True
    root_id: str
    path: str
    name: str
    size: int


class NodeFileTransferRequest(BaseModel):
    source_node_id: str = Field(..., min_length=1)
    source_root_id: str = Field(..., min_length=1)
    source_path: str = Field(..., min_length=1)
    target_node_id: str = Field(..., min_length=1)
    target_root_id: str = Field(..., min_length=1)
    target_dir: str = ""
    overwrite: bool = False


class NodeFileTransferResponse(BaseModel):
    ok: bool = True
    source_node_id: str
    target_node_id: str
    target_root_id: str
    target_path: str
    filename: str
    size: int
    elapsed_ms: int = 0


class AdminNodePairRequest(BaseModel):
    node_id: str = Field(..., min_length=1, max_length=48)
    name: str = Field(..., min_length=1, max_length=64)
    base_url: str = Field(..., min_length=1)
    grant_to_self: bool = True


class AdminPairCodeCreateRequest(BaseModel):
    ttl_seconds: int = Field(default=300, ge=60, le=1800)


class AdminPairCodeResponse(BaseModel):
    code: str
    expires_in: int
    expires_at: float


class NodePairRedeemRequest(BaseModel):
    code: str = Field(..., min_length=4, max_length=16)
    node_id: str = Field(..., min_length=1, max_length=48)
    name: str = Field(..., min_length=1, max_length=64)
    base_url: str = Field(..., min_length=1)


class NodePairBootstrapResponse(BaseModel):
    ok: bool = True
    node_id: str
    name: str
    base_url: str
    internal_secret: str
    gateway_url: str = ""
    message: str = ""


class PortalInboxItem(BaseModel):
    id: str
    direction: Literal["received", "sent"] = "received"
    kind: Literal["file", "text"]
    from_node: str = ""
    to_node: str = ""
    title: str = ""
    content: str = ""
    file_path: str = ""
    abs_path: str = ""
    root_id: str = ""
    size: int = 0
    status: Literal["ok", "error"] = "ok"
    error: str = ""
    created_at: float
    read: bool = False


class PortalInboxSendTextRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=262144)
    from_node: str = ""
    title: str = ""


class PortalInboxReadRequest(BaseModel):
    item_id: str = ""


class PortalInboxResponse(BaseModel):
    items: list[PortalInboxItem] = Field(default_factory=list)
    unread_count: int = 0
    latest_unread_kind: Literal["none", "file", "text"] = "none"
    transfer_inbox_dir: str = ""


class PortalLogRecordRequest(BaseModel):
    direction: Literal["received", "sent"] = "sent"
    kind: Literal["file", "text"]
    from_node: str = ""
    to_node: str = ""
    title: str = ""
    content: str = ""
    file_path: str = ""
    abs_path: str = ""
    root_id: str = ""
    size: int = 0
    status: Literal["ok", "error"] = "ok"
    error: str = ""


class PortalConfigResponse(BaseModel):
    transfer_inbox_dir: str
    default_transfer_inbox_dir: str
    is_custom: bool = False
    history_file: str = ""
    log_count: int = 0


class PortalConfigUpdateRequest(BaseModel):
    transfer_inbox_dir: str = ""
