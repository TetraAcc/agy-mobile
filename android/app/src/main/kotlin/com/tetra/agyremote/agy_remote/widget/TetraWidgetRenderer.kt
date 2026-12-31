package com.tetra.agyremote.agy_remote.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import com.tetra.agyremote.agy_remote.MainActivity
import com.tetra.agyremote.agy_remote.R
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

object TetraWidgetRenderer {
    const val EXTRA_WIDGET_ACTION = "tetrasync_widget_action"
    const val EXTRA_WIDGET_NODE_ID = "tetrasync_widget_node_id"
    const val EXTRA_WIDGET_SESSION_ID = "tetrasync_widget_session_id"

    private fun openAppPendingIntent(
        context: Context,
        requestCode: Int,
        action: String = "open_app",
        nodeId: String = "",
        sessionId: String = "",
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            this.action = "com.tetra.agyremote.agy_remote.WIDGET_ACTION_$requestCode"
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra(EXTRA_WIDGET_ACTION, action)
            if (nodeId.isNotEmpty()) putExtra(EXTRA_WIDGET_NODE_ID, nodeId)
            if (sessionId.isNotEmpty()) putExtra(EXTRA_WIDGET_SESSION_ID, sessionId)
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun refreshPendingIntent(context: Context, providerCls: Class<*>, requestCode: Int): PendingIntent {
        val intent = Intent(context, providerCls).apply {
            action = TetraWidgetStore.ACTION_WIDGET_REFRESH
        }
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun weekdayCn(cal: Calendar): String = when (cal.get(Calendar.DAY_OF_WEEK)) {
        Calendar.SUNDAY -> "星期日"
        Calendar.MONDAY -> "星期一"
        Calendar.TUESDAY -> "星期二"
        Calendar.WEDNESDAY -> "星期三"
        Calendar.THURSDAY -> "星期四"
        Calendar.FRIDAY -> "星期五"
        Calendar.SATURDAY -> "星期六"
        else -> ""
    }

    private fun weekdayShortCn(cal: Calendar): String = when (cal.get(Calendar.DAY_OF_WEEK)) {
        Calendar.SUNDAY -> "周日"
        Calendar.MONDAY -> "周一"
        Calendar.TUESDAY -> "周二"
        Calendar.WEDNESDAY -> "周三"
        Calendar.THURSDAY -> "周四"
        Calendar.FRIDAY -> "周五"
        Calendar.SATURDAY -> "周六"
        else -> ""
    }

    private fun syncTimeLabel(context: Context): String {
        val err = TetraWidgetStore.getLastSyncError(context)
        if (err.isNotBlank()) return "同步失败($err)"
        val ts = TetraWidgetStore.getUpdatedAtMs(context)
        if (ts <= 0L) return "点击 ↻ 同步"
        val fmt = SimpleDateFormat("HH:mm", Locale.getDefault())
        return "更新于 ${fmt.format(Date(ts))}"
    }

    private fun formatShortDate(raw: String): String {
        val clean = raw.trim()
        if (clean.isEmpty()) return ""
        val m = Regex("""\d{4}-(\d{2}-\d{2})""").find(clean)
        if (m != null) return m.groupValues[1]
        return clean.take(10)
    }

    private fun normalizeCompare(s: String): String =
        s.trim().replace(Regex("""\s+"""), " ").lowercase(Locale.ROOT)

    /**
     * Prevents duplicate session subtitle (e.g. "职业规划 / 职业规划") even when cached or legacy
     * summaries repeat the title verbatim.
     */
    internal fun deduplicateSessionSubtitle(
        title: String,
        rawSummary: String,
        status: String,
        updatedAt: String,
    ): String {
        val cleanSum = rawSummary.trim()
        val normTitle = normalizeCompare(title)
        val normSum = normalizeCompare(cleanSum)
        val isDup = cleanSum.isEmpty() || (normTitle.isNotEmpty() && normSum == normTitle)
        if (!isDup) return cleanSum

        val statusLabel = when (status.trim().lowercase(Locale.ROOT)) {
            "running", "busy" -> "运行中"
            "waiting_approval" -> "待审批"
            "offline" -> "节点离线"
            else -> "已就绪"
        }
        val dateTag = formatShortDate(updatedAt)
        return if (dateTag.isNotEmpty()) "$statusLabel · $dateTag" else "$statusLabel · 点击进入会话"
    }

    private fun applyShellAndDividers(
        views: RemoteViews,
        palette: WidgetPalette,
        dividerIds: IntArray = intArrayOf(),
    ) {
        views.setInt(R.id.widget_root, "setBackgroundResource", palette.shellDrawableRes)
        for (divId in dividerIds) {
            views.setInt(divId, "setBackgroundColor", palette.hairline)
        }
    }

    private fun applyNodesAndQuotas(
        context: Context,
        views: RemoteViews,
        palette: WidgetPalette,
        summary: JSONObject?,
        contentWidthDp: Float = 300f,
        includeQuotas: Boolean = false,
    ) {
        val auth = TetraWidgetStore.getAuth(context)
        val nodesArr = summary?.optJSONArray("nodes") ?: JSONArray()
        var onlineCount = 0
        val totalCount = nodesArr.length()

        val chipIds = intArrayOf(R.id.node_chip_0, R.id.node_chip_1, R.id.node_chip_2)
        val imgIds = intArrayOf(R.id.node_img_0, R.id.node_img_1, R.id.node_img_2)

        val visibleNodes = totalCount.coerceIn(1, 3)
        val chipWidthDp = ((contentWidthDp - 6f * (visibleNodes - 1)) / visibleNodes).coerceAtLeast(78f)

        for (i in 0 until 3) {
            if (i < totalCount) {
                val n = nodesArr.optJSONObject(i) ?: continue
                val online = n.optBoolean("online", false)
                val engineStatus = n.optString("engine_status", "")
                val isRunning = online && (engineStatus == "busy" || engineStatus == "running")
                if (online) onlineCount++

                val nodeId = n.optString("id", "")
                val name = n.optString("name", nodeId.ifEmpty { "节点" })

                views.setViewVisibility(chipIds[i], View.VISIBLE)
                if (nodeId.isNotEmpty()) {
                    views.setOnClickPendingIntent(
                        chipIds[i],
                        openAppPendingIntent(
                            context = context,
                            requestCode = 1200 + i,
                            action = "open_node",
                            nodeId = nodeId,
                        ),
                    )
                }
                views.setImageViewBitmap(
                    imgIds[i],
                    TetraWidgetBitmapRenderer.renderNodeChip(
                        context = context,
                        palette = palette,
                        name = name,
                        online = online,
                        isRunning = isRunning,
                        widthDp = chipWidthDp,
                    ),
                )
            } else {
                views.setViewVisibility(chipIds[i], View.GONE)
            }
        }

        val onlineText = when {
            !auth.isValid && totalCount == 0 -> "未登录"
            totalCount == 0 -> "无可见节点"
            else -> "$onlineCount/$totalCount 在线"
        }
        views.setImageViewBitmap(
            R.id.widget_online_badge_img,
            TetraWidgetBitmapRenderer.renderOnlineBadge(
                context = context,
                palette = palette,
                text = onlineText,
                hasOnline = onlineCount > 0,
            ),
        )

        if (!includeQuotas) return

        val quotasArr = summary?.optJSONArray("quotas") ?: JSONArray()
        val qItemIds = intArrayOf(R.id.quota_item_0, R.id.quota_item_1)
        val qImgIds = intArrayOf(R.id.quota_header_img_0, R.id.quota_header_img_1)
        val qBarImgIds = intArrayOf(R.id.quota_bar_img_0, R.id.quota_bar_img_1)
        if (quotasArr.length() == 0) {
            views.setViewVisibility(R.id.quota_container, View.GONE)
        } else {
            views.setViewVisibility(R.id.quota_container, View.VISIBLE)
            val barWidthDp = ((contentWidthDp - 12f) / 2f).coerceAtLeast(80f)
            for (i in 0 until 2) {
                if (i < quotasArr.length()) {
                    val q = quotasArr.optJSONObject(i) ?: continue
                    val pct = q.optInt("remaining_pct", 0).coerceIn(0, 100)
                    val label = q.optString("label", "Model")
                    views.setViewVisibility(qItemIds[i], View.VISIBLE)
                    views.setImageViewBitmap(
                        qImgIds[i],
                        TetraWidgetBitmapRenderer.renderText(
                            context = context,
                            text = "$label  $pct%",
                            sizeSp = 11f,
                            colorInt = palette.textSecondary,
                            maxWidthDp = barWidthDp,
                            palette = palette,
                            useMetaFont = true,
                        ),
                    )
                    views.setImageViewBitmap(
                        qBarImgIds[i],
                        TetraWidgetBitmapRenderer.renderProgressBar(
                            context = context,
                            palette = palette,
                            pct = pct,
                            fillColor = if (i == 0) palette.accent else palette.onlineDot,
                            widthDp = barWidthDp,
                        ),
                    )
                } else {
                    views.setViewVisibility(qItemIds[i], View.GONE)
                }
            }
        }
    }

    private fun applyAgendaRows(
        context: Context,
        views: RemoteViews,
        palette: WidgetPalette,
        eventsArr: JSONArray,
        agendaWidthDp: Float,
        maxTitleLines: Int = 2,
        compact: Boolean = false,
        maxRows: Int = 3,
    ) {
        val rowIds = intArrayOf(R.id.agenda_row_0, R.id.agenda_row_1, R.id.agenda_row_2)
        val imgIds = intArrayOf(R.id.agenda_img_0, R.id.agenda_img_1, R.id.agenda_img_2)

        val count = eventsArr.length().coerceAtMost(maxRows.coerceIn(1, 3))
        if (count == 0) {
            for (i in 0 until 3) views.setViewVisibility(rowIds[i], View.GONE)
            views.setViewVisibility(R.id.agenda_empty, View.VISIBLE)
            views.setImageViewBitmap(
                R.id.agenda_empty_img,
                TetraWidgetBitmapRenderer.renderEmptySubcard(
                    context = context,
                    palette = palette,
                    text = "近期暂无待办日程",
                    widthDp = agendaWidthDp,
                ),
            )
            return
        }
        views.setViewVisibility(R.id.agenda_empty, View.GONE)
        val effectiveCompact = compact || count >= 3
        val effectiveTitleLines = if (maxTitleLines == 1) 1 else if (count >= 3) 2 else 2
        for (i in 0 until 3) {
            if (i < count) {
                val ev = eventsArr.optJSONObject(i) ?: continue
                val title = ev.optString("title", "")
                val sub = ev.optString("subtitle", "")
                val timeLabel = ev.optString("time_label", "")
                val colorKind = ev.optString("color", "accent")
                views.setViewVisibility(rowIds[i], View.VISIBLE)
                views.setImageViewBitmap(
                    imgIds[i],
                    TetraWidgetBitmapRenderer.renderAgendaCard(
                        context = context,
                        palette = palette,
                        title = title,
                        timeLabel = timeLabel,
                        subtitle = sub,
                        colorKind = colorKind,
                        widthDp = agendaWidthDp,
                        maxTitleLines = effectiveTitleLines,
                        compact = effectiveCompact,
                    ),
                )
            } else {
                views.setViewVisibility(rowIds[i], View.GONE)
            }
        }
    }

    @Suppress("DEPRECATION")
    fun buildDashboardViews(
        context: Context,
        options: Bundle? = null,
        paletteOverride: WidgetPalette? = null,
    ): RemoteViews {
        val optMinW = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) ?: 0
        val optMaxW = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 0) ?: 0
        val optMinH = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0) ?: 0
        val optMaxH = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0) ?: 0

        if (paletteOverride != null) {
            val w = (if (optMinW > 0) optMinW else 340).toFloat()
            val h = (if (optMaxH > 0) optMaxH else 540).toFloat()
            return buildSingleDashboardViews(context, w, h, paletteOverride)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val sizes: List<SizeF>? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                options?.getParcelableArrayList(AppWidgetManager.OPTION_APPWIDGET_SIZES, SizeF::class.java)
            } else {
                options?.getParcelableArrayList(AppWidgetManager.OPTION_APPWIDGET_SIZES)
            }
            if (!sizes.isNullOrEmpty()) {
                val map = LinkedHashMap<SizeF, RemoteViews>()
                for (sz in sizes) {
                    if (sz.width > 0f && sz.height > 0f) {
                        map[sz] = buildSingleDashboardViews(context, sz.width, sz.height)
                    }
                }
                if (map.isNotEmpty()) {
                    return RemoteViews(map)
                }
            }
            val landW = (if (optMaxW > 0) optMaxW else optMinW).toFloat()
            val landH = (if (optMinH > 0) optMinH else optMaxH).toFloat()
            val portW = (if (optMinW > 0) optMinW else optMaxW).toFloat()
            val portH = (if (optMaxH > 0) optMaxH else optMinH).toFloat()
            if (landW > 0f && landH > 0f && portW > 0f && portH > 0f) {
                val map = LinkedHashMap<SizeF, RemoteViews>()
                val landSize = SizeF(landW, landH)
                val portSize = SizeF(portW, portH)
                map[landSize] = buildSingleDashboardViews(context, landW, landH)
                if (portSize != landSize) {
                    map[portSize] = buildSingleDashboardViews(context, portW, portH)
                }
                return RemoteViews(map)
            }
        }

        val landW = (if (optMaxW > 0) optMaxW else optMinW).let { if (it > 0) it else 520 }.toFloat()
        val landH = (if (optMinH > 0) optMinH else optMaxH).let { if (it > 0) it else 240 }.toFloat()
        val portW = (if (optMinW > 0) optMinW else optMaxW).let { if (it > 0) it else 340 }.toFloat()
        val portH = (if (optMaxH > 0) optMaxH else optMinH).let { if (it > 0) it else 520 }.toFloat()
        if (optMinW > 0 && optMaxW > 0 && optMinH > 0 && optMaxH > 0 && (landW != portW || landH != portH)) {
            return RemoteViews(
                buildSingleDashboardViews(context, landW, landH),
                buildSingleDashboardViews(context, portW, portH),
            )
        }

        val isLandscape =
            context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val rawWidthDp = if (isLandscape) landW else portW
        val rawHeightDp = if (isLandscape) landH else portH
        return buildSingleDashboardViews(context, rawWidthDp, rawHeightDp)
    }

    fun buildSingleDashboardViews(
        context: Context,
        rawWidthDp: Float,
        rawHeightDp: Float,
        paletteOverride: WidgetPalette? = null,
    ): RemoteViews {
        val palette = TetraWidgetTheme.resolve(context, paletteOverride)
        val isWide = rawWidthDp >= 420f && rawWidthDp > rawHeightDp * 1.15f
        val isUltraShortWide = isWide && rawHeightDp < 195f
        val layoutId = if (isWide) R.layout.widget_dashboard_wide_pixel else R.layout.widget_dashboard_pixel
        val views = RemoteViews(context.packageName, layoutId)

        applyShellAndDividers(
            views = views,
            palette = palette,
            dividerIds = intArrayOf(R.id.widget_div_0, R.id.widget_div_1, R.id.widget_div_2),
        )

        val clockFontId = TetraWidgetStore.getClockFont(context)
        val now = Calendar.getInstance()
        val timeFmt = SimpleDateFormat("HH:mm", Locale.getDefault())

        views.setImageViewBitmap(
            R.id.widget_breath_dot,
            TetraWidgetBitmapRenderer.renderDot(context, palette.accent, sizeDp = 8.5f),
        )

        val clockSizeSp = when {
            isWide && rawHeightDp < 260f -> 30f
            isWide -> 36f
            else -> 40f
        }
        views.setImageViewBitmap(
            R.id.widget_clock_img,
            TetraWidgetBitmapRenderer.renderClock(
                context = context,
                timeText = timeFmt.format(now.time),
                sizeSp = clockSizeSp,
                palette = palette,
                fontId = clockFontId,
            ),
        )

        val effectiveWidthDp = if (isWide) {
            rawWidthDp.coerceIn(420f, 1100f)
        } else {
            rawWidthDp.coerceIn(260f, 640f)
        }
        val contentWidthDp = (effectiveWidthDp - 24f).coerceAtLeast(236f)
        val calBoxWidthDp: Float
        val agendaBoxWidthDp: Float
        val nodesAreaWidthDp: Float
        val sessionsAreaWidthDp: Float
        if (isWide) {
            val wideInner = (contentWidthDp - 42f).coerceAtLeast(420f)
            val col1W = wideInner * (0.95f / 3.0f)
            val col2W = wideInner * (1.05f / 3.0f)
            val col3W = wideInner * (1.0f / 3.0f)
            calBoxWidthDp = col1W.coerceAtLeast(115f)
            agendaBoxWidthDp = col2W.coerceAtLeast(125f)
            nodesAreaWidthDp = col2W.coerceAtLeast(140f)
            sessionsAreaWidthDp = col3W.coerceAtLeast(140f)
        } else {
            // 0.88 : 1.12 split gives agenda cards more breathing room for multi-line titles
            val usableB = (contentWidthDp - 8f).coerceAtLeast(220f)
            calBoxWidthDp = usableB * (0.88f / 2.0f)
            agendaBoxWidthDp = usableB * (1.12f / 2.0f)
            nodesAreaWidthDp = contentWidthDp
            sessionsAreaWidthDp = contentWidthDp
        }

        val dateMetaText = "${now.get(Calendar.MONTH) + 1}月${now.get(Calendar.DAY_OF_MONTH)}日 · ${weekdayCn(now)}"
        views.setImageViewBitmap(
            R.id.widget_date_meta_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = dateMetaText,
                sizeSp = 11.8f,
                colorInt = palette.textSecondary,
                maxWidthDp = 165f,
                palette = palette,
                useMetaFont = true,
            ),
        )
        views.setImageViewBitmap(
            R.id.widget_enter_pill_img,
            TetraWidgetBitmapRenderer.renderEnterPill(context, palette, label = "进入 ›"),
        )
        views.setOnClickPendingIntent(
            R.id.widget_enter_app,
            openAppPendingIntent(context, 1001, "open_app"),
        )

        val refreshing = TetraWidgetSyncClient.isRefreshing
        val refreshPi = refreshPendingIntent(context, TetraDashboardWidgetProvider::class.java, 1002)
        views.setImageViewBitmap(
            R.id.widget_refresh_btn_img,
            TetraWidgetBitmapRenderer.renderRefreshButton(context, palette, sizeDp = 26f),
        )
        views.setViewVisibility(R.id.widget_refresh_btn_img, if (refreshing) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.widget_refresh_spinner, if (refreshing) View.VISIBLE else View.GONE)
        views.setOnClickPendingIntent(R.id.widget_refresh_box, refreshPi)
        views.setOnClickPendingIntent(
            R.id.widget_manage_btn,
            openAppPendingIntent(context, 1003, "manage_widgets"),
        )

        val summary = TetraWidgetStore.getSummaryJson(context)
        val auth = TetraWidgetStore.getAuth(context)
        val acctTag = if (auth.username.isNotBlank()) "当前账号节点 (@${auth.username})" else "当前账号节点"
        val syncLabel = if (refreshing) "同步中..." else syncTimeLabel(context)

        views.setImageViewBitmap(
            R.id.nodes_account_label_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = acctTag,
                sizeSp = 11.2f,
                colorInt = palette.textSecondary,
                maxWidthDp = (nodesAreaWidthDp - 80f).coerceAtLeast(90f),
                palette = palette,
                bold = true,
                useMetaFont = true,
                fullWidth = true,
            ),
        )
        views.setImageViewBitmap(
            R.id.nodes_sync_time_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = syncLabel,
                sizeSp = 10.5f,
                colorInt = palette.textTertiary,
                maxWidthDp = 90f,
                palette = palette,
                useMetaFont = true,
                alignEnd = true,
            ),
        )

        val calObj = summary?.optJSONObject("calendar")
        val eventDays = mutableSetOf<Int>()
        val daysArr = calObj?.optJSONArray("event_days") ?: JSONArray()
        for (i in 0 until daysArr.length()) {
            eventDays.add(daysArr.optInt(i))
        }
        if (isWide) {
            views.setViewVisibility(
                R.id.cal_grid_container,
                if (isUltraShortWide) View.GONE else View.VISIBLE,
            )
        }
        if (!isUltraShortWide) {
            val calRowHeightDp = when {
                isWide && rawHeightDp < 250f -> 15f
                isWide && rawHeightDp < 310f -> 17.5f
                isWide -> 19.5f
                else -> 21f
            }
            views.setImageViewBitmap(
                R.id.cal_grid_img,
                TetraWidgetBitmapRenderer.renderMonthCalendar(
                    context = context,
                    palette = palette,
                    year = now.get(Calendar.YEAR),
                    month0 = now.get(Calendar.MONTH),
                    today = now.get(Calendar.DAY_OF_MONTH),
                    eventDays = eventDays,
                    widthDp = calBoxWidthDp.coerceAtLeast(110f),
                    compactRowHeightDp = calRowHeightDp,
                ),
            )
        }

        // Default up to 3 compact agenda rows (drops to 2 only on very short widgets)
        val maxAgendaRows = when {
            isWide && rawHeightDp < 245f -> 2
            !isWide && rawHeightDp < 260f -> 2
            else -> 3
        }
        applyAgendaRows(
            context = context,
            views = views,
            palette = palette,
            eventsArr = calObj?.optJSONArray("upcoming_events") ?: JSONArray(),
            agendaWidthDp = agendaBoxWidthDp.coerceAtLeast(115f),
            maxTitleLines = if (isWide) 1 else 2,
            compact = true,
            maxRows = maxAgendaRows,
        )
        applyNodesAndQuotas(
            context = context,
            views = views,
            palette = palette,
            summary = summary,
            contentWidthDp = nodesAreaWidthDp,
        )

        val maxSessions = if (isWide) {
            when {
                rawHeightDp < 210f -> 2
                rawHeightDp < 280f -> 3
                rawHeightDp < 350f -> 4
                else -> 5
            }
        } else {
            when {
                rawHeightDp < 310f -> 2
                rawHeightDp < 400f -> 4
                else -> 5
            }
        }

        val localPinned = TetraWidgetStore.getPinnedSessions(context)
        val summarySessions = mutableMapOf<String, JSONObject>()
        val sumArr = summary?.optJSONArray("pinned_sessions") ?: JSONArray()
        for (i in 0 until sumArr.length()) {
            val sObj = sumArr.optJSONObject(i) ?: continue
            val key = "${sObj.optString("node_id")}::${sObj.optString("session_id")}"
            summarySessions[key] = sObj
        }

        val headerTitle = "关注会话 (${localPinned.size}/5)"
        views.setImageViewBitmap(
            R.id.sessions_header_title_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = headerTitle,
                sizeSp = 12f,
                colorInt = palette.textPrimary,
                maxWidthDp = (sessionsAreaWidthDp - 82f).coerceAtLeast(80f),
                palette = palette,
                bold = true,
                useHeadingFont = true,
                fullWidth = true,
            ),
        )
        views.setImageViewBitmap(
            R.id.widget_manage_btn_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = "+ 管理关注",
                sizeSp = 11.2f,
                colorInt = palette.accent,
                maxWidthDp = 88f,
                palette = palette,
                bold = true,
                useMetaFont = true,
                alignEnd = true,
            ),
        )

        val rowIds = intArrayOf(
            R.id.session_row_0, R.id.session_row_1, R.id.session_row_2, R.id.session_row_3, R.id.session_row_4,
        )
        val sessionImgIds = intArrayOf(
            R.id.session_img_0, R.id.session_img_1, R.id.session_img_2, R.id.session_img_3, R.id.session_img_4,
        )

        if (localPinned.isEmpty()) {
            for (i in 0 until 5) views.setViewVisibility(rowIds[i], View.GONE)
            views.setViewVisibility(R.id.sessions_empty_card, View.VISIBLE)
            views.setImageViewBitmap(
                R.id.sessions_empty_img,
                TetraWidgetBitmapRenderer.renderEmptySubcard(
                    context = context,
                    palette = palette,
                    text = "暂未固定关注会话 · 点击此处或会话列表「⋮」固定",
                    widthDp = sessionsAreaWidthDp.coerceAtLeast(120f),
                ),
            )
            views.setOnClickPendingIntent(
                R.id.sessions_empty_card,
                openAppPendingIntent(context, 1004, "manage_widgets"),
            )
        } else {
            views.setViewVisibility(R.id.sessions_empty_card, View.GONE)
            val showCount = localPinned.size.coerceAtMost(maxSessions)
            for (i in 0 until 5) {
                if (i < showCount) {
                    val p = localPinned[i]
                    val fresh = summarySessions["${p.nodeId}::${p.sessionId}"]
                    val title = fresh?.optString("title", p.title)?.ifBlank { p.title } ?: p.title
                    val nodeName = fresh?.optString("node_name", p.nodeName)?.ifBlank { p.nodeName } ?: p.nodeName
                    val status = fresh?.optString("status", p.status)?.ifBlank { p.status } ?: p.status
                    val updatedAt = fresh?.optString("updated_at", p.updatedAt)?.ifBlank { p.updatedAt } ?: p.updatedAt
                    val rawSummary = fresh?.optString("summary", p.summary)?.ifBlank { p.summary } ?: p.summary
                    val cleanSub = deduplicateSessionSubtitle(title, rawSummary, status, updatedAt)

                    views.setViewVisibility(rowIds[i], View.VISIBLE)
                    views.setImageViewBitmap(
                        sessionImgIds[i],
                        TetraWidgetBitmapRenderer.renderSessionRow(
                            context = context,
                            palette = palette,
                            title = title,
                            subtitle = cleanSub,
                            nodeName = nodeName,
                            status = status,
                            widthDp = sessionsAreaWidthDp.coerceAtLeast(120f),
                            compact = isWide,
                            dense = showCount >= 5,
                        ),
                    )
                    views.setOnClickPendingIntent(
                        rowIds[i],
                        openAppPendingIntent(
                            context = context,
                            requestCode = 1100 + i,
                            action = "open_session",
                            nodeId = p.nodeId,
                            sessionId = p.sessionId,
                        ),
                    )
                } else {
                    views.setViewVisibility(rowIds[i], View.GONE)
                }
            }
        }
        return views
    }

    fun buildClockViews(context: Context, paletteOverride: WidgetPalette? = null): RemoteViews {
        val palette = TetraWidgetTheme.resolve(context, paletteOverride)
        val views = RemoteViews(context.packageName, R.layout.widget_clock_pixel)
        applyShellAndDividers(views, palette)

        val now = Calendar.getInstance()
        val timeFmt = SimpleDateFormat("HH:mm", Locale.getDefault())
        views.setImageViewBitmap(
            R.id.widget_breath_dot,
            TetraWidgetBitmapRenderer.renderDot(context, palette.accent, sizeDp = 8.5f),
        )
        views.setImageViewBitmap(
            R.id.widget_clock_img,
            TetraWidgetBitmapRenderer.renderClock(
                context = context,
                timeText = timeFmt.format(now.time),
                sizeSp = 42f,
                palette = palette,
                fontId = TetraWidgetStore.getClockFont(context),
            ),
        )

        val dateText = "${now.get(Calendar.MONTH) + 1}月${now.get(Calendar.DAY_OF_MONTH)}日 · ${weekdayShortCn(now)}"
        val summary = TetraWidgetStore.getSummaryJson(context)
        val events = summary?.optJSONObject("calendar")?.optJSONArray("upcoming_events") ?: JSONArray()

        views.setImageViewBitmap(
            R.id.widget_date_meta_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = dateText,
                sizeSp = 12.5f,
                colorInt = palette.textPrimary,
                maxWidthDp = 125f,
                palette = palette,
                bold = true,
                useMetaFont = true,
                alignEnd = true,
            ),
        )
        views.setImageViewBitmap(
            R.id.widget_clock_sub_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = "AGY Remote",
                sizeSp = 11f,
                colorInt = palette.textTertiary,
                maxWidthDp = 100f,
                palette = palette,
                useMetaFont = true,
                alignEnd = true,
            ),
        )
        if (events.length() > 0) {
            val ev = events.optJSONObject(0)
            views.setImageViewBitmap(
                R.id.clock_next_event_img,
                TetraWidgetBitmapRenderer.renderAgendaCard(
                    context = context,
                    palette = palette,
                    title = "下一项：${ev?.optString("title", "") ?: ""}",
                    timeLabel = ev?.optString("time_label", "") ?: "",
                    subtitle = ev?.optString("subtitle", "") ?: "",
                    colorKind = ev?.optString("color", "accent") ?: "accent",
                    widthDp = 260f,
                    maxTitleLines = 1,
                    compact = true,
                ),
            )
        } else {
            views.setImageViewBitmap(
                R.id.clock_next_event_img,
                TetraWidgetBitmapRenderer.renderEmptySubcard(
                    context = context,
                    palette = palette,
                    text = "近期暂无待办日程",
                    widthDp = 260f,
                    maxLines = 1,
                ),
            )
        }
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context, 2001, "open_app"))
        return views
    }

    fun buildCompactClockViews(context: Context, paletteOverride: WidgetPalette? = null): RemoteViews {
        val palette = TetraWidgetTheme.resolve(context, paletteOverride)
        val views = RemoteViews(context.packageName, R.layout.widget_compact_clock_pixel)
        applyShellAndDividers(views, palette)

        val now = Calendar.getInstance()
        val hourFmt = SimpleDateFormat("HH", Locale.getDefault())
        val minFmt = SimpleDateFormat("mm", Locale.getDefault())
        views.setImageViewBitmap(
            R.id.widget_breath_dot,
            TetraWidgetBitmapRenderer.renderDot(context, palette.accent, sizeDp = 7f),
        )
        views.setImageViewBitmap(
            R.id.widget_clock_img,
            TetraWidgetBitmapRenderer.renderStackedClock(
                context = context,
                hourText = hourFmt.format(now.time),
                minText = minFmt.format(now.time),
                sizeSp = 36f,
                palette = palette,
                fontId = TetraWidgetStore.getClockFont(context),
            ),
        )

        val dateText = "${now.get(Calendar.MONTH) + 1}/${now.get(Calendar.DAY_OF_MONTH)} ${weekdayShortCn(now)}"
        val summary = TetraWidgetStore.getSummaryJson(context)
        val events = summary?.optJSONObject("calendar")?.optJSONArray("upcoming_events") ?: JSONArray()
        val hintText = if (events.length() > 0) {
            val ev = events.optJSONObject(0)
            "${ev?.optString("time_label", "")} ${ev?.optString("title", "")}".trim()
        } else {
            "AGY Remote"
        }

        views.setImageViewBitmap(
            R.id.widget_date_meta_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = dateText,
                sizeSp = 12f,
                colorInt = palette.textSecondary,
                maxWidthDp = 120f,
                palette = palette,
                bold = true,
                useMetaFont = true,
            ),
        )
        views.setImageViewBitmap(
            R.id.compact_next_hint_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = hintText,
                sizeSp = 11f,
                colorInt = palette.textTertiary,
                maxWidthDp = 130f,
                palette = palette,
                useMetaFont = true,
            ),
        )
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context, 3001, "open_app"))
        return views
    }

    fun buildCalendarViews(context: Context, paletteOverride: WidgetPalette? = null): RemoteViews {
        val palette = TetraWidgetTheme.resolve(context, paletteOverride)
        val views = RemoteViews(context.packageName, R.layout.widget_calendar_pixel)
        applyShellAndDividers(views, palette)

        val now = Calendar.getInstance()
        val monthText = "${now.get(Calendar.MONTH) + 1}月"
        val dayText = String.format(Locale.getDefault(), "%02d", now.get(Calendar.DAY_OF_MONTH))
        val weekText = weekdayCn(now)

        views.setImageViewBitmap(
            R.id.cal_month_label_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = monthText,
                sizeSp = 12.5f,
                colorInt = palette.accent,
                maxWidthDp = 76f,
                palette = palette,
                bold = true,
                useMetaFont = true,
            ),
        )
        views.setImageViewBitmap(
            R.id.cal_today_big_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = dayText,
                sizeSp = 34f,
                colorInt = palette.textPrimary,
                maxWidthDp = 76f,
                palette = palette,
                bold = true,
                useHeadingFont = true,
            ),
        )
        views.setImageViewBitmap(
            R.id.cal_weekday_label_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = weekText,
                sizeSp = 11.5f,
                colorInt = palette.textSecondary,
                maxWidthDp = 76f,
                palette = palette,
                useMetaFont = true,
            ),
        )

        val summary = TetraWidgetStore.getSummaryJson(context)
        val events = summary?.optJSONObject("calendar")?.optJSONArray("upcoming_events") ?: JSONArray()
        applyAgendaRows(
            context = context,
            views = views,
            palette = palette,
            eventsArr = events,
            agendaWidthDp = 190f,
            maxTitleLines = 1,
            compact = true,
            maxRows = 3,
        )
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context, 4001, "open_app"))
        return views
    }

    fun buildStatusViews(context: Context, paletteOverride: WidgetPalette? = null): RemoteViews {
        val palette = TetraWidgetTheme.resolve(context, paletteOverride)
        val views = RemoteViews(context.packageName, R.layout.widget_status_pixel)
        applyShellAndDividers(views, palette)

        views.setImageViewBitmap(
            R.id.widget_brand_img,
            TetraWidgetBitmapRenderer.renderText(
                context = context,
                text = "AGY Remote",
                sizeSp = 13.5f,
                colorInt = palette.textPrimary,
                maxWidthDp = 110f,
                palette = palette,
                bold = true,
                useHeadingFont = true,
            ),
        )
        applyNodesAndQuotas(
            context = context,
            views = views,
            palette = palette,
            summary = TetraWidgetStore.getSummaryJson(context),
            contentWidthDp = 290f,
            includeQuotas = true,
        )
        val refreshing = TetraWidgetSyncClient.isRefreshing
        val refreshPi = refreshPendingIntent(context, TetraStatusWidgetProvider::class.java, 5002)
        views.setImageViewBitmap(
            R.id.widget_refresh_btn_img,
            TetraWidgetBitmapRenderer.renderRefreshButton(context, palette, sizeDp = 26f),
        )
        views.setViewVisibility(R.id.widget_refresh_btn_img, if (refreshing) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.widget_refresh_spinner, if (refreshing) View.VISIBLE else View.GONE)
        views.setOnClickPendingIntent(R.id.widget_enter_app, openAppPendingIntent(context, 5001, "open_app"))
        views.setOnClickPendingIntent(R.id.widget_refresh_box, refreshPi)
        return views
    }
}
