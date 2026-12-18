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
import androidx.core.content.ContextCompat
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

    private fun isPixelMode(context: Context): Boolean {
        return TetraWidgetStore.getClockFont(context) == "pixel"
    }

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

    private fun weekdayCn(cal: Calendar): String {
        return when (cal.get(Calendar.DAY_OF_WEEK)) {
            Calendar.SUNDAY -> "星期日"
            Calendar.MONDAY -> "星期一"
            Calendar.TUESDAY -> "星期二"
            Calendar.WEDNESDAY -> "星期三"
            Calendar.THURSDAY -> "星期四"
            Calendar.FRIDAY -> "星期五"
            Calendar.SATURDAY -> "星期六"
            else -> ""
        }
    }

    private fun weekdayShortCn(cal: Calendar): String {
        return when (cal.get(Calendar.DAY_OF_WEEK)) {
            Calendar.SUNDAY -> "周日"
            Calendar.MONDAY -> "周一"
            Calendar.TUESDAY -> "周二"
            Calendar.WEDNESDAY -> "周三"
            Calendar.THURSDAY -> "周四"
            Calendar.FRIDAY -> "周五"
            Calendar.SATURDAY -> "周六"
            else -> ""
        }
    }

    private fun syncTimeLabel(context: Context): String {
        val err = TetraWidgetStore.getLastSyncError(context)
        if (err.isNotBlank()) return "同步失败($err)"
        val ts = TetraWidgetStore.getUpdatedAtMs(context)
        if (ts <= 0L) return "点击 ↻ 同步"
        val fmt = SimpleDateFormat("HH:mm", Locale.getDefault())
        return "更新于 ${fmt.format(Date(ts))}"
    }

    private fun applyNodesAndQuotas(
        context: Context,
        views: RemoteViews,
        summary: JSONObject?,
        pixelMode: Boolean,
        contentWidthDp: Float = 300f,
        includeQuotas: Boolean = false,
    ) {
        val auth = TetraWidgetStore.getAuth(context)
        val nodesArr = summary?.optJSONArray("nodes") ?: JSONArray()
        var onlineCount = 0
        val totalCount = nodesArr.length()

        val chipIds = intArrayOf(R.id.node_chip_0, R.id.node_chip_1, R.id.node_chip_2)
        val dotIds = intArrayOf(R.id.node_dot_0, R.id.node_dot_1, R.id.node_dot_2)
        val nameIds = intArrayOf(R.id.node_name_0, R.id.node_name_1, R.id.node_name_2)
        val stateIds = intArrayOf(R.id.node_state_0, R.id.node_state_1, R.id.node_state_2)
        val imgIds = intArrayOf(R.id.node_img_0, R.id.node_img_1, R.id.node_img_2)

        val visibleNodes = totalCount.coerceIn(1, 3)
        val chipWidthDp = ((contentWidthDp - 6f * (visibleNodes - 1)) / visibleNodes) - 18f

        for (i in 0 until 3) {
            if (i < totalCount) {
                val n = nodesArr.optJSONObject(i) ?: continue
                val online = n.optBoolean("online", false)
                val engineStatus = n.optString("engine_status", "")
                if (online) onlineCount++

                val nodeId = n.optString("id", "")
                val name = n.optString("name", nodeId.ifEmpty { "节点" })
                val stateLabel = when {
                    !online -> "离线"
                    engineStatus == "busy" || engineStatus == "running" -> "运行中"
                    else -> "空闲"
                }
                val dotColorRes = when {
                    !online -> R.color.widget_gray
                    engineStatus == "busy" || engineStatus == "running" -> R.color.widget_blue
                    else -> R.color.widget_accent
                }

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
                if (pixelMode) {
                    views.setImageViewBitmap(
                        imgIds[i],
                        TetraWidgetBitmapRenderer.renderNodeChip(
                            context = context,
                            name = name,
                            stateLabel = stateLabel,
                            dotColorRes = dotColorRes,
                            widthDp = chipWidthDp.coerceAtLeast(80f),
                        ),
                    )
                } else {
                    views.setTextViewText(nameIds[i], name)
                    views.setTextViewText(stateIds[i], stateLabel)
                    val dotRes = when {
                        !online -> R.drawable.widget_dot_gray
                        engineStatus == "busy" || engineStatus == "running" -> R.drawable.widget_dot_blue
                        else -> R.drawable.widget_dot_green
                    }
                    views.setImageViewResource(dotIds[i], dotRes)
                }
            } else {
                views.setViewVisibility(chipIds[i], View.GONE)
            }
        }

        val onlineText = when {
            !auth.isValid -> "未登录"
            totalCount == 0 -> "无可见节点"
            else -> "$onlineCount/$totalCount 在线"
        }
        if (pixelMode) {
            views.setImageViewBitmap(
                R.id.widget_online_text_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = onlineText,
                    sizeSp = 12.5f,
                    colorRes = R.color.widget_accent,
                    maxWidthDp = 110f,
                    bold = true,
                ),
            )
        } else {
            views.setTextViewText(R.id.widget_online_text, onlineText)
        }
        views.setImageViewResource(
            R.id.widget_online_dot,
            if (onlineCount > 0) R.drawable.widget_dot_green else R.drawable.widget_dot_gray,
        )

        if (!includeQuotas) return

        if (!pixelMode) {
            val quotasArr = summary?.optJSONArray("quotas") ?: JSONArray()
            val qItemIds = intArrayOf(R.id.quota_item_0, R.id.quota_item_1)
            val qLabelIds = intArrayOf(R.id.quota_label_0, R.id.quota_label_1)
            val qPctIds = intArrayOf(R.id.quota_pct_0, R.id.quota_pct_1)
            val qBarIds = intArrayOf(R.id.quota_bar_0, R.id.quota_bar_1)
            if (quotasArr.length() == 0) {
                views.setViewVisibility(R.id.quota_container, View.GONE)
            } else {
                views.setViewVisibility(R.id.quota_container, View.VISIBLE)
                for (i in 0 until 2) {
                    if (i < quotasArr.length()) {
                        val q = quotasArr.optJSONObject(i) ?: continue
                        val pct = q.optInt("remaining_pct", 0).coerceIn(0, 100)
                        views.setViewVisibility(qItemIds[i], View.VISIBLE)
                        views.setTextViewText(qLabelIds[i], q.optString("label", "Model"))
                        views.setTextViewText(qPctIds[i], "$pct%")
                        views.setProgressBar(qBarIds[i], 100, pct, false)
                    } else {
                        views.setViewVisibility(qItemIds[i], View.GONE)
                    }
                }
            }
        } else {
            // Status widget quotas in pixel mode (guarded: dashboard_pixel doesn't contain quota_container)
            val quotasArr = summary?.optJSONArray("quotas") ?: JSONArray()
            val qItemIds = intArrayOf(R.id.quota_item_0, R.id.quota_item_1)
            val qImgIds = intArrayOf(R.id.quota_header_img_0, R.id.quota_header_img_1)
            val qBarIds = intArrayOf(R.id.quota_bar_0, R.id.quota_bar_1)
            if (quotasArr.length() == 0) {
                views.setViewVisibility(R.id.quota_container, View.GONE)
            } else {
                views.setViewVisibility(R.id.quota_container, View.VISIBLE)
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
                                sizeSp = 12f,
                                colorRes = R.color.widget_text_secondary,
                                maxWidthDp = (contentWidthDp - 12f) / 2f,
                            ),
                        )
                        views.setProgressBar(qBarIds[i], 100, pct, false)
                    } else {
                        views.setViewVisibility(qItemIds[i], View.GONE)
                    }
                }
            }
        }
    }

    private fun applyAgendaRows(
        context: Context,
        views: RemoteViews,
        eventsArr: JSONArray,
        pixelMode: Boolean,
        agendaWidthDp: Float,
        singleLineTitle: Boolean = false,
        compact: Boolean = false,
        maxRows: Int = 3,
    ) {
        val rowIds = intArrayOf(R.id.agenda_row_0, R.id.agenda_row_1, R.id.agenda_row_2)
        val barIds = intArrayOf(R.id.agenda_bar_0, R.id.agenda_bar_1, R.id.agenda_bar_2)
        val titleIds = intArrayOf(R.id.agenda_title_0, R.id.agenda_title_1, R.id.agenda_title_2)
        val subIds = intArrayOf(R.id.agenda_sub_0, R.id.agenda_sub_1, R.id.agenda_sub_2)
        val timeIds = intArrayOf(R.id.agenda_time_0, R.id.agenda_time_1, R.id.agenda_time_2)
        val imgIds = intArrayOf(R.id.agenda_img_0, R.id.agenda_img_1, R.id.agenda_img_2)

        val count = eventsArr.length().coerceAtMost(maxRows.coerceIn(1, 3))
        if (count == 0) {
            for (i in 0 until 3) views.setViewVisibility(rowIds[i], View.GONE)
            views.setViewVisibility(R.id.agenda_empty, View.VISIBLE)
            if (pixelMode) {
                views.setImageViewBitmap(
                    R.id.agenda_empty_img,
                    TetraWidgetBitmapRenderer.renderText(
                        context = context,
                        text = "近期暂无待办日程",
                        sizeSp = 13.5f,
                        colorRes = R.color.widget_text_tertiary,
                        maxWidthDp = agendaWidthDp,
                    ),
                )
            }
            return
        }
        views.setViewVisibility(R.id.agenda_empty, View.GONE)
        for (i in 0 until 3) {
            if (i < count) {
                val ev = eventsArr.optJSONObject(i) ?: continue
                val title = ev.optString("title", "")
                val sub = ev.optString("subtitle", "")
                val timeLabel = ev.optString("time_label", "")
                views.setViewVisibility(rowIds[i], View.VISIBLE)
                if (pixelMode) {
                    val barColorRes = when (ev.optString("color", "amber")) {
                        "green" -> R.color.widget_accent
                        "blue" -> R.color.widget_blue
                        else -> R.color.widget_amber
                    }
                    views.setImageViewBitmap(
                        imgIds[i],
                        TetraWidgetBitmapRenderer.renderAgendaCard(
                            context = context,
                            title = title,
                            timeLabel = timeLabel,
                            subtitle = sub,
                            barColorRes = barColorRes,
                            widthDp = agendaWidthDp,
                            singleLineTitle = singleLineTitle,
                            compact = compact,
                        ),
                    )
                } else {
                    views.setTextViewText(titleIds[i], title)
                    views.setTextViewText(subIds[i], sub)
                    views.setTextViewText(timeIds[i], timeLabel)
                    val barRes = when (ev.optString("color", "amber")) {
                        "green" -> R.drawable.widget_bar_green
                        "blue" -> R.drawable.widget_bar_blue
                        else -> R.drawable.widget_bar_amber
                    }
                    views.setImageViewResource(barIds[i], barRes)
                }
            } else {
                views.setViewVisibility(rowIds[i], View.GONE)
            }
        }
    }

    private fun applyMonthGrid(context: Context, views: RemoteViews, eventDays: Set<Int>) {
        val now = Calendar.getInstance()
        val year = now.get(Calendar.YEAR)
        val month0 = now.get(Calendar.MONTH)
        val today = now.get(Calendar.DAY_OF_MONTH)

        views.setTextViewText(R.id.cal_month_label, "${year}年 ${month0 + 1}月")
        views.setTextViewText(R.id.cal_event_count, "${eventDays.size} 日有日程")

        val first = Calendar.getInstance().apply {
            set(Calendar.YEAR, year)
            set(Calendar.MONTH, month0)
            set(Calendar.DAY_OF_MONTH, 1)
        }
        val firstDow = first.get(Calendar.DAY_OF_WEEK) - Calendar.SUNDAY
        val daysInMonth = first.getActualMaximum(Calendar.DAY_OF_MONTH)
        val prevMonth = (first.clone() as Calendar).apply { add(Calendar.MONTH, -1) }
        val daysInPrev = prevMonth.getActualMaximum(Calendar.DAY_OF_MONTH)

        val todayCell = firstDow + today - 1
        val startOffset = if (todayCell >= 35) 7 else 0

        val dayIds = intArrayOf(
            R.id.cal_day_0, R.id.cal_day_1, R.id.cal_day_2, R.id.cal_day_3, R.id.cal_day_4, R.id.cal_day_5, R.id.cal_day_6,
            R.id.cal_day_7, R.id.cal_day_8, R.id.cal_day_9, R.id.cal_day_10, R.id.cal_day_11, R.id.cal_day_12, R.id.cal_day_13,
            R.id.cal_day_14, R.id.cal_day_15, R.id.cal_day_16, R.id.cal_day_17, R.id.cal_day_18, R.id.cal_day_19, R.id.cal_day_20,
            R.id.cal_day_21, R.id.cal_day_22, R.id.cal_day_23, R.id.cal_day_24, R.id.cal_day_25, R.id.cal_day_26, R.id.cal_day_27,
            R.id.cal_day_28, R.id.cal_day_29, R.id.cal_day_30, R.id.cal_day_31, R.id.cal_day_32, R.id.cal_day_33, R.id.cal_day_34,
        )
        val dotIds = intArrayOf(
            R.id.cal_dot_0, R.id.cal_dot_1, R.id.cal_dot_2, R.id.cal_dot_3, R.id.cal_dot_4, R.id.cal_dot_5, R.id.cal_dot_6,
            R.id.cal_dot_7, R.id.cal_dot_8, R.id.cal_dot_9, R.id.cal_dot_10, R.id.cal_dot_11, R.id.cal_dot_12, R.id.cal_dot_13,
            R.id.cal_dot_14, R.id.cal_dot_15, R.id.cal_dot_16, R.id.cal_dot_17, R.id.cal_dot_18, R.id.cal_dot_19, R.id.cal_dot_20,
            R.id.cal_dot_21, R.id.cal_dot_22, R.id.cal_dot_23, R.id.cal_dot_24, R.id.cal_dot_25, R.id.cal_dot_26, R.id.cal_dot_27,
            R.id.cal_dot_28, R.id.cal_dot_29, R.id.cal_dot_30, R.id.cal_dot_31, R.id.cal_dot_32, R.id.cal_dot_33, R.id.cal_dot_34,
        )

        val primaryText = ContextCompat.getColor(context, R.color.widget_text_secondary)
        val mutedText = ContextCompat.getColor(context, R.color.widget_text_tertiary)
        val todayText = ContextCompat.getColor(context, R.color.widget_today_text)

        for (i in 0 until 35) {
            val logical = i + startOffset
            val dayOffset = logical - firstDow + 1
            if (dayOffset < 1) {
                views.setTextViewText(dayIds[i], "${daysInPrev + dayOffset}")
                views.setTextColor(dayIds[i], mutedText)
                views.setInt(dayIds[i], "setBackgroundResource", 0)
                views.setViewVisibility(dotIds[i], View.GONE)
            } else if (dayOffset > daysInMonth) {
                views.setTextViewText(dayIds[i], "${dayOffset - daysInMonth}")
                views.setTextColor(dayIds[i], mutedText)
                views.setInt(dayIds[i], "setBackgroundResource", 0)
                views.setViewVisibility(dotIds[i], View.GONE)
            } else {
                views.setTextViewText(dayIds[i], "$dayOffset")
                val isToday = (dayOffset == today)
                if (isToday) {
                    views.setTextColor(dayIds[i], todayText)
                    views.setInt(dayIds[i], "setBackgroundResource", R.drawable.widget_bg_today)
                    views.setViewVisibility(dotIds[i], View.GONE)
                } else {
                    views.setTextColor(dayIds[i], primaryText)
                    views.setInt(dayIds[i], "setBackgroundResource", 0)
                    views.setViewVisibility(
                        dotIds[i],
                        if (eventDays.contains(dayOffset)) View.VISIBLE else View.GONE,
                    )
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    fun buildDashboardViews(
        context: Context,
        options: Bundle? = null,
    ): RemoteViews {
        val optMinW = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) ?: 0
        val optMaxW = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 0) ?: 0
        val optMinH = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0) ?: 0
        val optMaxH = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0) ?: 0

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
        val portW = (if (optMinW > 0) optMinW else optMaxW).let { if (it > 0) it else 280 }.toFloat()
        val portH = (if (optMaxH > 0) optMaxH else optMinH).let { if (it > 0) it else 400 }.toFloat()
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

    private fun buildSingleDashboardViews(
        context: Context,
        rawWidthDp: Float,
        rawHeightDp: Float,
    ): RemoteViews {
        val pixelMode = isPixelMode(context)
        val isWide = rawWidthDp >= 420f && rawWidthDp > rawHeightDp * 1.15f
        val isUltraShortWide = isWide && rawHeightDp < 195f
        val layoutId = when {
            isWide && pixelMode -> R.layout.widget_dashboard_wide_pixel
            isWide -> R.layout.widget_dashboard_wide_modern
            pixelMode -> R.layout.widget_dashboard_pixel
            else -> R.layout.widget_dashboard_modern
        }
        val views = RemoteViews(context.packageName, layoutId)
        val clockFontId = TetraWidgetStore.getClockFont(context)
        val now = Calendar.getInstance()
        val timeFmt = SimpleDateFormat("HH:mm", Locale.getDefault())

        val clockSizeSp = when {
            isWide && rawHeightDp < 260f -> 30f
            isWide -> 36f
            else -> 44f
        }
        views.setImageViewBitmap(
            R.id.widget_clock_img,
            TetraWidgetBitmapRenderer.renderClock(
                context = context,
                timeText = timeFmt.format(now.time),
                sizeSp = clockSizeSp,
                colorRes = R.color.widget_text_primary,
                fontId = clockFontId,
            ),
        )

        val effectiveWidthDp = if (isWide) {
            rawWidthDp.coerceIn(420f, 1100f)
        } else {
            rawWidthDp.coerceIn(240f, 640f)
        }
        val contentWidthDp = (effectiveWidthDp - 24f).coerceAtLeast(220f)
        val calBoxWidthDp: Float
        val agendaBoxWidthDp: Float
        val nodesAreaWidthDp: Float
        val sessionsAreaWidthDp: Float
        if (isWide) {
            val wideInner = (contentWidthDp - 42f).coerceAtLeast(420f)
            val col1W = wideInner * (0.95f / 3.0f)
            val col2W = wideInner * (1.05f / 3.0f)
            val col3W = wideInner * (1.0f / 3.0f)
            calBoxWidthDp = (col1W - 14f).coerceAtLeast(110f)
            agendaBoxWidthDp = (col2W - 16f).coerceAtLeast(120f)
            nodesAreaWidthDp = col2W.coerceAtLeast(140f)
            sessionsAreaWidthDp = col3W.coerceAtLeast(140f)
        } else {
            calBoxWidthDp = (contentWidthDp - 7f) * (1.0f / 2.05f) - 14f
            agendaBoxWidthDp = (contentWidthDp - 7f) * (1.05f / 2.05f) - 16f
            nodesAreaWidthDp = contentWidthDp
            sessionsAreaWidthDp = contentWidthDp
        }

        val dateMetaText = "${now.get(Calendar.MONTH) + 1}月${now.get(Calendar.DAY_OF_MONTH)}日 · ${weekdayCn(now)}"

        if (pixelMode) {
            views.setImageViewBitmap(
                R.id.widget_date_meta_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = dateMetaText,
                    sizeSp = 13f,
                    colorRes = R.color.widget_text_secondary,
                    maxWidthDp = 160f,
                ),
            )
            views.setImageViewBitmap(
                R.id.widget_enter_label_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = "进入 ›",
                    sizeSp = 12.5f,
                    colorRes = R.color.widget_text_primary,
                    maxWidthDp = 90f,
                    bold = true,
                ),
            )
        } else {
            views.setTextViewText(R.id.widget_date_meta, dateMetaText)
        }

        views.setOnClickPendingIntent(
            R.id.widget_enter_app,
            openAppPendingIntent(context, 1001, "open_app"),
        )
        val refreshing = TetraWidgetSyncClient.isRefreshing
        val refreshPi = refreshPendingIntent(context, TetraDashboardWidgetProvider::class.java, 1002)
        views.setViewVisibility(R.id.widget_refresh_btn, if (refreshing) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.widget_refresh_spinner, if (refreshing) View.VISIBLE else View.GONE)
        views.setOnClickPendingIntent(R.id.widget_refresh_box, refreshPi)
        views.setOnClickPendingIntent(R.id.widget_refresh_btn, refreshPi)
        views.setOnClickPendingIntent(
            R.id.widget_manage_btn,
            openAppPendingIntent(context, 1003, "manage_widgets"),
        )

        val summary = TetraWidgetStore.getSummaryJson(context)
        val auth = TetraWidgetStore.getAuth(context)
        val acctTag = if (auth.username.isNotBlank()) "当前账号节点 (@${auth.username})" else "未登录账号"
        val syncLabel = if (refreshing) "同步中..." else syncTimeLabel(context)

        if (pixelMode) {
            views.setImageViewBitmap(
                R.id.nodes_account_label_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = acctTag,
                    sizeSp = 12.5f,
                    colorRes = R.color.widget_text_tertiary,
                    maxWidthDp = (nodesAreaWidthDp - 75f).coerceAtLeast(80f),
                    bold = true,
                    fullWidth = true,
                ),
            )
            views.setImageViewBitmap(
                R.id.nodes_sync_time_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = syncLabel,
                    sizeSp = 11.5f,
                    colorRes = R.color.widget_text_tertiary,
                    maxWidthDp = 90f,
                    alignEnd = true,
                ),
            )
        } else {
            views.setTextViewText(R.id.nodes_account_label, acctTag)
            views.setTextViewText(R.id.nodes_sync_time, syncLabel)
        }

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
            if (pixelMode || isWide) {
                val calRowHeightDp = when {
                    isWide && rawHeightDp < 250f -> 14.5f
                    isWide && rawHeightDp < 310f -> 17f
                    isWide -> 19f
                    else -> 22f
                }
                views.setImageViewBitmap(
                    R.id.cal_grid_img,
                    TetraWidgetBitmapRenderer.renderMonthCalendar(
                        context = context,
                        year = now.get(Calendar.YEAR),
                        month0 = now.get(Calendar.MONTH),
                        today = now.get(Calendar.DAY_OF_MONTH),
                        eventDays = eventDays,
                        widthDp = calBoxWidthDp.coerceAtLeast(110f),
                        usePixelFont = pixelMode,
                        compactRowHeightDp = calRowHeightDp,
                    ),
                )
            } else {
                applyMonthGrid(context, views, eventDays)
            }
        }

        val maxAgendaRows = when {
            isWide && rawHeightDp < 260f -> 2
            !isWide && rawHeightDp < 340f -> 2
            else -> 3
        }
        applyAgendaRows(
            context = context,
            views = views,
            eventsArr = calObj?.optJSONArray("upcoming_events") ?: JSONArray(),
            pixelMode = pixelMode,
            agendaWidthDp = agendaBoxWidthDp.coerceAtLeast(110f),
            singleLineTitle = isWide,
            compact = isWide,
            maxRows = maxAgendaRows,
        )
        applyNodesAndQuotas(
            context = context,
            views = views,
            summary = summary,
            pixelMode = pixelMode,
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
                rawHeightDp < 320f -> 2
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
        if (pixelMode) {
            views.setImageViewBitmap(
                R.id.sessions_header_title_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = headerTitle,
                    sizeSp = 13f,
                    colorRes = R.color.widget_text_primary,
                    maxWidthDp = (sessionsAreaWidthDp - 80f).coerceAtLeast(80f),
                    bold = true,
                    fullWidth = true,
                ),
            )
            views.setImageViewBitmap(
                R.id.widget_manage_btn_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = "+ 管理关注",
                    sizeSp = 12.5f,
                    colorRes = R.color.widget_accent,
                    maxWidthDp = 90f,
                    bold = true,
                    alignEnd = true,
                ),
            )
        } else {
            views.setTextViewText(R.id.sessions_header_title, headerTitle)
        }

        val rowIds = intArrayOf(
            R.id.session_row_0, R.id.session_row_1, R.id.session_row_2, R.id.session_row_3, R.id.session_row_4,
        )
        val dotIds = intArrayOf(
            R.id.session_dot_0, R.id.session_dot_1, R.id.session_dot_2, R.id.session_dot_3, R.id.session_dot_4,
        )
        val titleIds = intArrayOf(
            R.id.session_title_0, R.id.session_title_1, R.id.session_title_2, R.id.session_title_3, R.id.session_title_4,
        )
        val nodeIds = intArrayOf(
            R.id.session_node_0, R.id.session_node_1, R.id.session_node_2, R.id.session_node_3, R.id.session_node_4,
        )
        val summaryIds = intArrayOf(
            R.id.session_summary_0, R.id.session_summary_1, R.id.session_summary_2, R.id.session_summary_3, R.id.session_summary_4,
        )
        val sessionImgIds = intArrayOf(
            R.id.session_img_0, R.id.session_img_1, R.id.session_img_2, R.id.session_img_3, R.id.session_img_4,
        )

        if (localPinned.isEmpty()) {
            for (i in 0 until 5) views.setViewVisibility(rowIds[i], View.GONE)
            views.setViewVisibility(R.id.sessions_empty_card, View.VISIBLE)
            if (pixelMode) {
                views.setImageViewBitmap(
                    R.id.sessions_empty_img,
                    TetraWidgetBitmapRenderer.renderText(
                        context = context,
                        text = "暂未固定关注会话 · 点击此处或会话列表「⋮」固定",
                        sizeSp = 13.5f,
                        colorRes = R.color.widget_text_secondary,
                        maxWidthDp = (sessionsAreaWidthDp - 20f).coerceAtLeast(100f),
                        maxLines = 2,
                    ),
                )
            }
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
                    val sumText = fresh?.optString("summary", p.summary)?.ifBlank { "点击进入会话" }
                        ?: p.summary.ifBlank { "点击进入会话" }

                    views.setViewVisibility(rowIds[i], View.VISIBLE)
                    if (pixelMode) {
                        val dotColorRes = when (status) {
                            "running" -> R.color.widget_blue
                            "waiting_approval" -> R.color.widget_amber
                            "offline" -> R.color.widget_gray
                            else -> R.color.widget_accent
                        }
                        views.setImageViewBitmap(
                            sessionImgIds[i],
                            TetraWidgetBitmapRenderer.renderSessionRow(
                                context = context,
                                title = title,
                                summary = sumText,
                                nodeName = nodeName,
                                dotColorRes = dotColorRes,
                                widthDp = (sessionsAreaWidthDp - 16f).coerceAtLeast(120f),
                                compact = isWide,
                                dense = showCount >= 5,
                            ),
                        )
                    } else {
                        views.setTextViewText(titleIds[i], title)
                        views.setTextViewText(nodeIds[i], nodeName)
                        views.setTextViewText(summaryIds[i], sumText)
                        val dotRes = when (status) {
                            "running" -> R.drawable.widget_dot_blue
                            "waiting_approval" -> R.drawable.widget_dot_amber
                            "offline" -> R.drawable.widget_dot_gray
                            else -> R.drawable.widget_dot_green
                        }
                        views.setImageViewResource(dotIds[i], dotRes)
                    }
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

    fun buildClockViews(context: Context): RemoteViews {
        val pixelMode = isPixelMode(context)
        val layoutId = if (pixelMode) R.layout.widget_clock_pixel else R.layout.widget_clock_modern
        val views = RemoteViews(context.packageName, layoutId)
        val now = Calendar.getInstance()
        val timeFmt = SimpleDateFormat("HH:mm", Locale.getDefault())
        views.setImageViewBitmap(
            R.id.widget_clock_img,
            TetraWidgetBitmapRenderer.renderClock(
                context = context,
                timeText = timeFmt.format(now.time),
                sizeSp = 44f,
                colorRes = R.color.widget_text_primary,
                fontId = TetraWidgetStore.getClockFont(context),
            ),
        )

        val dateText = "${now.get(Calendar.MONTH) + 1}月${now.get(Calendar.DAY_OF_MONTH)}日 · ${weekdayShortCn(now)}"
        val summary = TetraWidgetStore.getSummaryJson(context)
        val events = summary?.optJSONObject("calendar")?.optJSONArray("upcoming_events") ?: JSONArray()

        if (pixelMode) {
            views.setImageViewBitmap(
                R.id.widget_date_meta_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = dateText,
                    sizeSp = 14f,
                    colorRes = R.color.widget_text_primary,
                    maxWidthDp = 120f,
                    bold = true,
                    alignEnd = true,
                ),
            )
            views.setImageViewBitmap(
                R.id.widget_clock_sub_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = "TetraSync",
                    sizeSp = 12f,
                    colorRes = R.color.widget_text_tertiary,
                    maxWidthDp = 100f,
                    alignEnd = true,
                ),
            )
            if (events.length() > 0) {
                val ev = events.optJSONObject(0)
                views.setImageViewBitmap(
                    R.id.clock_next_event_img,
                    TetraWidgetBitmapRenderer.renderAgendaCard(
                        context = context,
                        title = "下一项：${ev?.optString("title", "") ?: ""}",
                        timeLabel = ev?.optString("time_label", "") ?: "",
                        subtitle = "",
                        barColorRes = R.color.widget_accent,
                        widthDp = 240f,
                        singleLineTitle = true,
                    ),
                )
            } else {
                views.setImageViewBitmap(
                    R.id.clock_next_event_img,
                    TetraWidgetBitmapRenderer.renderText(
                        context = context,
                        text = "近期暂无待办日程",
                        sizeSp = 13.5f,
                        colorRes = R.color.widget_text_secondary,
                        maxWidthDp = 240f,
                    ),
                )
            }
        } else {
            views.setTextViewText(R.id.widget_date_meta, dateText)
            if (events.length() > 0) {
                val ev = events.optJSONObject(0)
                views.setTextViewText(R.id.clock_next_event_title, "下一项：${ev?.optString("title", "") ?: ""}")
                views.setTextViewText(R.id.clock_next_event_time, ev?.optString("time_label", "") ?: "")
            } else {
                views.setTextViewText(R.id.clock_next_event_title, "近期暂无待办日程")
                views.setTextViewText(R.id.clock_next_event_time, "")
            }
        }
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context, 2001, "open_app"))
        return views
    }

    fun buildCompactClockViews(context: Context): RemoteViews {
        val pixelMode = isPixelMode(context)
        val layoutId = if (pixelMode) R.layout.widget_compact_clock_pixel else R.layout.widget_compact_clock_modern
        val views = RemoteViews(context.packageName, layoutId)
        val now = Calendar.getInstance()
        val hourFmt = SimpleDateFormat("HH", Locale.getDefault())
        val minFmt = SimpleDateFormat("mm", Locale.getDefault())
        views.setImageViewBitmap(
            R.id.widget_clock_img,
            TetraWidgetBitmapRenderer.renderStackedClock(
                context = context,
                hourText = hourFmt.format(now.time),
                minText = minFmt.format(now.time),
                sizeSp = 38f,
                colorRes = R.color.widget_text_primary,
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
            "TetraSync"
        }

        if (pixelMode) {
            views.setImageViewBitmap(
                R.id.widget_date_meta_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = dateText,
                    sizeSp = 13f,
                    colorRes = R.color.widget_text_secondary,
                    maxWidthDp = 120f,
                    bold = true,
                ),
            )
            views.setImageViewBitmap(
                R.id.compact_next_hint_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = hintText,
                    sizeSp = 12.5f,
                    colorRes = R.color.widget_text_tertiary,
                    maxWidthDp = 130f,
                ),
            )
        } else {
            views.setTextViewText(R.id.widget_date_meta, dateText)
            views.setTextViewText(R.id.compact_next_hint, hintText)
        }
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context, 3001, "open_app"))
        return views
    }

    fun buildCalendarViews(context: Context): RemoteViews {
        val pixelMode = isPixelMode(context)
        val layoutId = if (pixelMode) R.layout.widget_calendar_pixel else R.layout.widget_calendar_modern
        val views = RemoteViews(context.packageName, layoutId)
        val now = Calendar.getInstance()
        val monthText = "${now.get(Calendar.MONTH) + 1}月"
        val dayText = String.format(Locale.getDefault(), "%02d", now.get(Calendar.DAY_OF_MONTH))
        val weekText = weekdayCn(now)

        if (pixelMode) {
            views.setImageViewBitmap(
                R.id.cal_month_label_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = monthText,
                    sizeSp = 13.5f,
                    colorRes = R.color.widget_accent,
                    maxWidthDp = 76f,
                    bold = true,
                ),
            )
            views.setImageViewBitmap(
                R.id.cal_today_big_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = dayText,
                    sizeSp = 36f,
                    colorRes = R.color.widget_text_primary,
                    maxWidthDp = 76f,
                    bold = true,
                ),
            )
            views.setImageViewBitmap(
                R.id.cal_weekday_label_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = weekText,
                    sizeSp = 13f,
                    colorRes = R.color.widget_text_secondary,
                    maxWidthDp = 76f,
                ),
            )
        } else {
            views.setTextViewText(R.id.cal_month_label, monthText)
            views.setTextViewText(R.id.cal_today_big, dayText)
            views.setTextViewText(R.id.cal_weekday_label, weekText)
        }

        val summary = TetraWidgetStore.getSummaryJson(context)
        val events = summary?.optJSONObject("calendar")?.optJSONArray("upcoming_events") ?: JSONArray()
        applyAgendaRows(
            context = context,
            views = views,
            eventsArr = events,
            pixelMode = pixelMode,
            agendaWidthDp = 180f,
            singleLineTitle = true,
        )
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context, 4001, "open_app"))
        return views
    }

    fun buildStatusViews(context: Context): RemoteViews {
        val pixelMode = isPixelMode(context)
        val layoutId = if (pixelMode) R.layout.widget_status_pixel else R.layout.widget_status_modern
        val views = RemoteViews(context.packageName, layoutId)
        if (pixelMode) {
            views.setImageViewBitmap(
                R.id.widget_brand_img,
                TetraWidgetBitmapRenderer.renderText(
                    context = context,
                    text = "TetraSync",
                    sizeSp = 14.5f,
                    colorRes = R.color.widget_text_primary,
                    maxWidthDp = 110f,
                    bold = true,
                ),
            )
        }
        applyNodesAndQuotas(
            context = context,
            views = views,
            summary = TetraWidgetStore.getSummaryJson(context),
            pixelMode = pixelMode,
            contentWidthDp = 280f,
            includeQuotas = true,
        )
        val refreshing = TetraWidgetSyncClient.isRefreshing
        val refreshPi = refreshPendingIntent(context, TetraStatusWidgetProvider::class.java, 5002)
        views.setViewVisibility(R.id.widget_refresh_btn, if (refreshing) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.widget_refresh_spinner, if (refreshing) View.VISIBLE else View.GONE)
        views.setOnClickPendingIntent(R.id.widget_enter_app, openAppPendingIntent(context, 5001, "open_app"))
        views.setOnClickPendingIntent(R.id.widget_refresh_box, refreshPi)
        views.setOnClickPendingIntent(R.id.widget_refresh_btn, refreshPi)
        return views
    }
}
