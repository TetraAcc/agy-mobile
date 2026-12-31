package com.tetra.agyremote.agy_remote.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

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
    private const val PREFS_NAME = "tetrasync_widget_prefs"
    private const val KEY_GATEWAY_URL = "gateway_url"
    private const val KEY_ACCESS_TOKEN = "access_token"
    private const val KEY_REFRESH_TOKEN = "refresh_token"
    private const val KEY_USERNAME = "username"
    private const val KEY_DISPLAY_NAME = "display_name"
    private const val KEY_CLOCK_FONT = "clock_font"
    private const val KEY_THEME_CONFIG = "theme_config_json"
    private const val KEY_PINNED_SESSIONS = "pinned_sessions"
    private const val KEY_SUMMARY_JSON = "summary_json"
    private const val KEY_UPDATED_AT_MS = "updated_at_ms"
    private const val KEY_LAST_SYNC_ERROR = "last_sync_error"

    const val ACTION_WIDGET_REFRESH = "com.tetra.agyremote.agy_remote.ACTION_WIDGET_REFRESH"
    const val ACTION_CLOCK_TICK = "com.tetra.agyremote.agy_remote.ACTION_CLOCK_TICK"

    private const val KEYSTORE_ALIAS = "tetrasync_widget_token_aes_key"
    private const val ENC_PREFIX = "enc_v1:"
    private val renderExecutor = Executors.newSingleThreadExecutor()

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun getOrCreateKey(): SecretKey? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        return try {
            val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            (ks.getKey(KEYSTORE_ALIAS, null) as? SecretKey) ?: run {
                val kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
                val spec = KeyGenParameterSpec.Builder(
                    KEYSTORE_ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build()
                kg.init(spec)
                kg.generateKey()
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun encryptSecret(plain: String): String {
        val cleaned = plain.trim()
        if (cleaned.isEmpty()) return ""
        val key = getOrCreateKey() ?: return cleaned
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key)
            val iv = cipher.iv
            val ct = cipher.doFinal(cleaned.toByteArray(Charsets.UTF_8))
            val combined = ByteArray(1 + iv.size + ct.size)
            combined[0] = iv.size.toByte()
            System.arraycopy(iv, 0, combined, 1, iv.size)
            System.arraycopy(ct, 0, combined, 1 + iv.size, ct.size)
            ENC_PREFIX + Base64.encodeToString(combined, Base64.NO_WRAP)
        } catch (_: Throwable) {
            cleaned
        }
    }

    private fun decryptSecret(stored: String?): String {
        val raw = (stored ?: "").trim()
        if (raw.isEmpty()) return ""
        if (!raw.startsWith(ENC_PREFIX)) return raw
        val key = getOrCreateKey() ?: return ""
        return try {
            val combined = Base64.decode(raw.removePrefix(ENC_PREFIX), Base64.NO_WRAP)
            if (combined.size < 14) return ""
            val ivLen = combined[0].toInt() and 0xFF
            if (ivLen <= 0 || 1 + ivLen >= combined.size) return ""
            val iv = combined.copyOfRange(1, 1 + ivLen)
            val ct = combined.copyOfRange(1 + ivLen, combined.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
            String(cipher.doFinal(ct), Charsets.UTF_8)
        } catch (_: Throwable) {
            ""
        }
    }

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
            .putString(KEY_ACCESS_TOKEN, encryptSecret(accessToken))
            .putString(KEY_REFRESH_TOKEN, encryptSecret(refreshToken))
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
        val rawAccess = p.getString(KEY_ACCESS_TOKEN, "") ?: ""
        val rawRefresh = p.getString(KEY_REFRESH_TOKEN, "") ?: ""
        val access = decryptSecret(rawAccess)
        val refresh = decryptSecret(rawRefresh)
        // Transparently migrate legacy plaintext tokens to Keystore AES-GCM storage.
        if ((rawAccess.isNotEmpty() && !rawAccess.startsWith(ENC_PREFIX)) ||
            (rawRefresh.isNotEmpty() && !rawRefresh.startsWith(ENC_PREFIX))
        ) {
            p.edit()
                .putString(KEY_ACCESS_TOKEN, encryptSecret(access))
                .putString(KEY_REFRESH_TOKEN, encryptSecret(refresh))
                .apply()
        }
        return WidgetAuthConfig(
            gatewayUrl = p.getString(KEY_GATEWAY_URL, "") ?: "",
            accessToken = access,
            refreshToken = refresh,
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
            "pixel", "follow_theme", "outfit", "barlow", "dmserif", "space", "quicksand" ->
                raw.trim().lowercase()
            else -> "pixel"
        }
    }

    fun saveThemeConfig(context: Context, rawJson: String) {
        if (rawJson.isBlank()) return
        prefs(context).edit().putString(KEY_THEME_CONFIG, rawJson).apply()
    }

    fun getThemeConfigJson(context: Context): JSONObject? {
        val raw = prefs(context).getString(KEY_THEME_CONFIG, null) ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            null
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
        renderExecutor.execute {
            notifyAllWidgetsBlocking(appCtx)
        }
    }

    fun notifyAllWidgetsBlocking(context: Context) {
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
            } catch (_: Throwable) {
                null
            }
            if (ids != null && ids.isNotEmpty()) {
                for (id in ids) {
                    try {
                        val opt = mgr.getAppWidgetOptions(id)
                        mgr.updateAppWidget(id, builder(appCtx, opt))
                    } catch (_: Throwable) {
                    }
                }
            }
        }
        try {
            BaseTetraWidgetProvider.scheduleNextMinuteTickIfNeeded(appCtx)
        } catch (_: Throwable) {
        }
    }
}
