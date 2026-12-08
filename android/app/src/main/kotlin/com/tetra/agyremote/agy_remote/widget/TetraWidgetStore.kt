package com.tetra.agyremote.agy_remote.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

data class WidgetAuthConfig(
    val gatewayUrl: String,
    val accessToken: String,
    val refreshToken: String,
    val username: String,
    val displayName: String,
) {
    val isValid: Boolean
        get() = gatewayUrl.isNotBlank() && accessToken.isNotBlank()
}

data class PinnedSessionData(
    val nodeId: String,
    val nodeName: String,
    val sessionId: String,
    val title: String,
    val status: String = "idle",
    val summary: String = "",
    val updatedAt: String = "",
)

object TetraWidgetStore {
    private const val PREFS_NAME = "agy_widget_prefs"
    private const val KEY_GATEWAY_URL = "gateway_url"
    private const val KEY_ACCESS_TOKEN = "access_token"
    private const val KEY_REFRESH_TOKEN = "refresh_token"
    private const val KEY_USERNAME = "username"
    private const val KEY_DISPLAY_NAME = "display_name"
    private const val KEY_CLOCK_FONT = "clock_font"
    private const val KEY_PINNED_SESSIONS = "pinned_sessions"
    private const val KEY_SUMMARY_JSON = "summary_json"
    private const val KEY_UPDATED_AT_MS = "updated_at_ms"
    private const val KEY_LAST_SYNC_ERROR = "last_sync_error"

    const val ACTION_WIDGET_REFRESH = "com.tetra.agyremote.ACTION_WIDGET_REFRESH"
    const val ACTION_CLOCK_TICK = "com.tetra.agyremote.ACTION_CLOCK_TICK"

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun saveAuth(
        context: Context,
        gatewayUrl: String,
        accessToken: String,
        refreshToken: String,
        username: String,
        displayName: String,
    ) {
        prefs(context).edit()
            .putString(KEY_GATEWAY_URL, gatewayUrl.trim().trimEnd('/'))
            .putString(KEY_ACCESS_TOKEN, accessToken.trim())
            .putString(KEY_REFRESH_TOKEN, refreshToken.trim())
            .putString(KEY_USERNAME, username.trim())
            .putString(KEY_DISPLAY_NAME, displayName.trim())
            .apply()
    }

    fun clearAuth(context: Context) {
        prefs(context).edit()
            .remove(KEY_ACCESS_TOKEN)
            .remove(KEY_REFRESH_TOKEN)
            .remove(KEY_USERNAME)
            .remove(KEY_DISPLAY_NAME)
            .remove(KEY_SUMMARY_JSON)
            .remove(KEY_UPDATED_AT_MS)
            .apply()
        notifyAllWidgets(context)
    }

    fun getAuth(context: Context): WidgetAuthConfig {
        val p = prefs(context)
        return WidgetAuthConfig(
            gatewayUrl = p.getString(KEY_GATEWAY_URL, "") ?: "",
            accessToken = p.getString(KEY_ACCESS_TOKEN, "") ?: "",
            refreshToken = p.getString(KEY_REFRESH_TOKEN, "") ?: "",
            username = p.getString(KEY_USERNAME, "") ?: "",
            displayName = p.getString(KEY_DISPLAY_NAME, "") ?: "",
        )
    }

    fun saveClockFont(context: Context, fontId: String) {
        val clean = fontId.trim().lowercase().ifEmpty { "pixel" }
        prefs(context).edit().putString(KEY_CLOCK_FONT, clean).apply()
    }

    fun getClockFont(context: Context): String {
        val raw = prefs(context).getString(KEY_CLOCK_FONT, "pixel") ?: "pixel"
        return when (raw.trim().lowercase()) {
            "pixel", "outfit", "barlow", "dmserif", "space", "quicksand" -> raw.trim().lowercase()
            else -> "pixel"
        }
    }

    fun savePinnedSessions(context: Context, jsonArrayStr: String) {
        prefs(context).edit().putString(KEY_PINNED_SESSIONS, jsonArrayStr).apply()
    }

    fun getPinnedSessions(context: Context): List<PinnedSessionData> {
        val raw = prefs(context).getString(KEY_PINNED_SESSIONS, "[]") ?: "[]"
        val out = mutableListOf<PinnedSessionData>()
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val nid = obj.optString("node_id", "").trim()
                val sid = obj.optString("session_id", "").trim()
                if (nid.isNotEmpty() && sid.isNotEmpty()) {
                    out.add(
                        PinnedSessionData(
                            nodeId = nid,
                            nodeName = obj.optString("node_name", nid),
                            sessionId = sid,
                            title = obj.optString("title", "未命名会话"),
                            status = obj.optString("status", "idle"),
                            summary = obj.optString("summary", ""),
                            updatedAt = obj.optString("updated_at", ""),
                        )
                    )
                }
            }
        } catch (_: Exception) {
        }
        return out
    }

    fun saveSummaryJson(context: Context, rawJson: String) {
        prefs(context).edit()
            .putString(KEY_SUMMARY_JSON, rawJson)
            .putLong(KEY_UPDATED_AT_MS, System.currentTimeMillis())
            .remove(KEY_LAST_SYNC_ERROR)
            .apply()
    }

    fun saveSyncError(context: Context, errorLabel: String) {
        val editor = prefs(context).edit()
        if (errorLabel.isBlank()) {
            editor.remove(KEY_LAST_SYNC_ERROR)
        } else {
            editor.putString(KEY_LAST_SYNC_ERROR, errorLabel.take(24))
        }
        editor.apply()
    }

    fun getLastSyncError(context: Context): String {
        return prefs(context).getString(KEY_LAST_SYNC_ERROR, "") ?: ""
    }

    fun getSummaryJson(context: Context): JSONObject? {
        val raw = prefs(context).getString(KEY_SUMMARY_JSON, null) ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            null
        }
    }

    fun getUpdatedAtMs(context: Context): Long {
        return prefs(context).getLong(KEY_UPDATED_AT_MS, 0L)
    }

    fun notifyAllWidgets(context: Context) {
        val appCtx = context.applicationContext
        val mgr = AppWidgetManager.getInstance(appCtx)
        val entries: List<Pair<Class<*>, (Context, android.os.Bundle?) -> android.widget.RemoteViews>> = listOf(
            TetraDashboardWidgetProvider::class.java to { ctx, opt ->
                TetraWidgetRenderer.buildDashboardViews(ctx, opt)
            },
            TetraClockWidgetProvider::class.java to { ctx, _ ->
                TetraWidgetRenderer.buildClockViews(ctx)
            },
            TetraCompactClockWidgetProvider::class.java to { ctx, _ ->
                TetraWidgetRenderer.buildCompactClockViews(ctx)
            },
            TetraCalendarWidgetProvider::class.java to { ctx, _ ->
                TetraWidgetRenderer.buildCalendarViews(ctx)
            },
            TetraStatusWidgetProvider::class.java to { ctx, _ ->
                TetraWidgetRenderer.buildStatusViews(ctx)
            },
        )
        for ((cls, builder) in entries) {
            val ids = try {
                mgr.getAppWidgetIds(ComponentName(appCtx, cls))
            } catch (_: Exception) {
                null
            }
            if (ids != null && ids.isNotEmpty()) {
                for (id in ids) {
                    try {
                        val opt = mgr.getAppWidgetOptions(id)
                        mgr.updateAppWidget(id, builder(appCtx, opt))
                    } catch (_: Exception) {
                    }
                }
            }
        }
        BaseTetraWidgetProvider.scheduleNextMinuteTickIfNeeded(appCtx)
    }
}
