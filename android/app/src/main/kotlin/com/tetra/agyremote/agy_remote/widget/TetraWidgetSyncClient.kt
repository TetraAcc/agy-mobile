package com.tetra.agyremote.agy_remote.widget

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

object TetraWidgetSyncClient {
    private val executor = Executors.newSingleThreadExecutor()
    private val refreshingFlag = AtomicBoolean(false)

    val isRefreshing: Boolean
        get() = refreshingFlag.get()

    fun refreshAsync(context: Context, onComplete: (() -> Unit)? = null) {
        val appCtx = context.applicationContext
        if (!refreshingFlag.compareAndSet(false, true)) {
            onComplete?.invoke()
            return
        }
        val startedAt = System.currentTimeMillis()
        executor.execute {
            try {
                TetraWidgetStore.notifyAllWidgetsBlocking(appCtx)
                refreshBlocking(appCtx)
            } catch (_: Throwable) {
                TetraWidgetStore.saveSyncError(appCtx, "同步异常")
            } finally {
                val elapsed = System.currentTimeMillis() - startedAt
                if (elapsed < 380L) {
                    try {
                        Thread.sleep(380L - elapsed)
                    } catch (_: InterruptedException) {
                    }
                }
                refreshingFlag.set(false)
                TetraWidgetStore.notifyAllWidgetsBlocking(appCtx)
                onComplete?.invoke()
            }
        }
    }

    fun refreshBlocking(context: Context): Boolean {
        var auth = TetraWidgetStore.getAuth(context)
        if (!auth.isValid) {
            TetraWidgetStore.saveSyncError(context, "未登录")
            return false
        }

        val pinned = TetraWidgetStore.getPinnedSessions(context)
        val pinnedArr = JSONArray()
        for (p in pinned.take(5)) {
            pinnedArr.put(
                JSONObject().apply {
                    put("node_id", p.nodeId)
                    put("session_id", p.sessionId)
                    put("title", p.title)
                    put("node_name", p.nodeName)
                }
            )
        }
        val bodyStr = JSONObject().put("pinned_sessions", pinnedArr).toString()

        var res = postJson(
            urlStr = "${auth.gatewayUrl}/api/v2/widget/summary",
            token = auth.accessToken,
            bodyStr = bodyStr,
        )
        if (res.first == 401 && auth.refreshToken.isNotBlank()) {
            val refreshed = tryRefreshToken(context, auth)
            if (refreshed != null) {
                auth = refreshed
                res = postJson(
                    urlStr = "${auth.gatewayUrl}/api/v2/widget/summary",
                    token = auth.accessToken,
                    bodyStr = bodyStr,
                )
            }
        }
        if (res.first in 200..299 && res.second.isNotBlank()) {
            TetraWidgetStore.saveSummaryJson(context, res.second)
            return true
        }
        val errTag = when {
            res.first == 401 -> "登录过期"
            res.first == 0 -> "网络不通"
            else -> "HTTP ${res.first}"
        }
        TetraWidgetStore.saveSyncError(context, errTag)
        return false
    }

    private fun tryRefreshToken(context: Context, auth: WidgetAuthConfig): WidgetAuthConfig? {
        val body = JSONObject().put("refresh_token", auth.refreshToken).toString()
        val res = postJson(
            urlStr = "${auth.gatewayUrl}/api/v2/auth/refresh",
            token = "",
            bodyStr = body,
        )
        if (res.first !in 200..299 || res.second.isBlank()) return null
        return try {
            val obj = JSONObject(res.second)
            val tokens = obj.optJSONObject("tokens") ?: return null
            val nextAccess = tokens.optString("access_token", "").trim()
            val nextRefresh = tokens.optString("refresh_token", auth.refreshToken).trim()
            if (nextAccess.isEmpty()) return null
            TetraWidgetStore.saveAuth(
                context = context,
                gatewayUrl = auth.gatewayUrl,
                accessToken = nextAccess,
                refreshToken = nextRefresh,
                username = auth.username,
                displayName = auth.displayName,
            )
            auth.copy(accessToken = nextAccess, refreshToken = nextRefresh)
        } catch (_: Exception) {
            null
        }
    }

    private fun postJson(urlStr: String, token: String, bodyStr: String): Pair<Int, String> {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 5000
                readTimeout = 8000
                doOutput = true
                setRequestProperty("Content-Type", "application/json; charset=utf-8")
                setRequestProperty("Accept", "application/json")
                if (token.isNotBlank()) {
                    setRequestProperty("Authorization", "Bearer $token")
                }
            }
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { writer ->
                writer.write(bodyStr)
                writer.flush()
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = if (stream != null) {
                BufferedReader(InputStreamReader(stream, Charsets.UTF_8)).use { it.readText() }
            } else {
                ""
            }
            code to text
        } catch (_: Exception) {
            0 to ""
        } finally {
            conn?.disconnect()
        }
    }
}
