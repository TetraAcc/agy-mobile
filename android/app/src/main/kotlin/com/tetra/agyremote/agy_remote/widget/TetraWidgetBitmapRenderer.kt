package com.tetra.agyremote.agy_remote.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import android.util.DisplayMetrics
import androidx.annotation.ColorRes
import androidx.core.content.ContextCompat
import androidx.core.content.res.ResourcesCompat
import com.tetra.agyremote.agy_remote.R
import java.util.Calendar
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Offscreen Canvas renderer for AGY Remote Android widgets.
 * Renders Fusion Pixel 12px + 6 clock fonts into crisp 1:1 Bitmaps so custom
 * typography displays reliably on third-party launchers (realme UI / ColorOS).
 */
object TetraWidgetBitmapRenderer {
    @Volatile
    private var cachedPixelFont: Typeface? = null
    private val cachedClockFonts = ConcurrentHashMap<String, Typeface>()

    private fun pixelTypeface(context: Context): Typeface {
        cachedPixelFont?.let { return it }
        val loaded = try {
            ResourcesCompat.getFont(context, R.font.fusion_pixel_12px)
        } catch (_: Exception) {
            null
        } ?: Typeface.MONOSPACE
        cachedPixelFont = loaded
        return loaded
    }

    private fun clockTypeface(context: Context, fontId: String): Typeface {
        val clean = fontId.trim().lowercase().ifEmpty { "pixel" }
        cachedClockFonts[clean]?.let { return it }
        val resId = when (clean) {
            "outfit" -> R.font.outfit_light
            "barlow" -> R.font.barlow_condensed_semibold
            "dmserif" -> R.font.dm_serif_display
            "space" -> R.font.space_grotesk_bold
            "quicksand" -> R.font.quicksand_semibold
            else -> R.font.dotgothic16
        }
        val loaded = try {
            ResourcesCompat.getFont(context, resId)
        } catch (_: Exception) {
            null
        } ?: pixelTypeface(context)
        cachedClockFonts[clean] = loaded
        return loaded
    }

    private const val MAX_TEXT_SCALE = 1.25f
    private const val MAX_CLOCK_SCALE = 1.65f

    private fun renderScale(context: Context, maxScale: Float = MAX_TEXT_SCALE): Float =
        context.resources.displayMetrics.density.coerceIn(1.0f, maxScale)

    private fun createScaledBitmap(w: Int, h: Int, scale: Float): Bitmap {
        val bmp = Bitmap.createBitmap(max(w, 2), max(h, 2), Bitmap.Config.ARGB_8888)
        bmp.density = (scale * DisplayMetrics.DENSITY_DEFAULT)
            .roundToInt()
            .coerceAtLeast(DisplayMetrics.DENSITY_MEDIUM)
        return bmp
    }

    private fun dp(context: Context, value: Float, maxScale: Float = MAX_TEXT_SCALE): Float =
        value * renderScale(context, maxScale)

    private fun sp(context: Context, value: Float, maxScale: Float = MAX_TEXT_SCALE): Float {
        val dm = context.resources.displayMetrics
        val fontFactor = (dm.scaledDensity / dm.density).coerceIn(0.85f, 1.25f)
        return value * renderScale(context, maxScale) * fontFactor
    }

    private fun newTextPaint(
        context: Context,
        sizeSp: Float,
        @ColorRes colorRes: Int,
        bold: Boolean = false,
        customTypeface: Typeface? = null,
        maxScale: Float = MAX_TEXT_SCALE,
    ): TextPaint {
        return TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = customTypeface ?: pixelTypeface(context)
            textSize = sp(context, sizeSp, maxScale)
            color = ContextCompat.getColor(context, colorRes)
            isFakeBoldText = bold
        }
    }

    fun renderClock(
        context: Context,
        timeText: String,
        sizeSp: Float,
        @ColorRes colorRes: Int,
        fontId: String = "pixel",
    ): Bitmap {
        val safe = timeText.ifEmpty { "00:00" }
        val scale = renderScale(context, MAX_CLOCK_SCALE)
        val tf = clockTypeface(context, fontId)
        val paint = newTextPaint(context, sizeSp, colorRes, bold = false, customTypeface = tf, maxScale = MAX_CLOCK_SCALE)
        val fm = paint.fontMetrics
        val tw = ceil(paint.measureText(safe)).toInt().coerceAtLeast(16)
        val th = ceil(fm.descent - fm.ascent).toInt().coerceAtLeast(16)
        val bmp = createScaledBitmap(tw + 4, th + 2, scale)
        val canvas = Canvas(bmp)
        canvas.drawText(safe, 2f, -fm.ascent + 1f, paint)
        return bmp
    }

    fun renderStackedClock(
        context: Context,
        hourText: String,
        minText: String,
        sizeSp: Float,
        @ColorRes colorRes: Int,
        fontId: String = "pixel",
    ): Bitmap {
        val scale = renderScale(context, MAX_CLOCK_SCALE)
        val tf = clockTypeface(context, fontId)
        val paint = newTextPaint(context, sizeSp, colorRes, bold = false, customTypeface = tf, maxScale = MAX_CLOCK_SCALE)
        val fm = paint.fontMetrics
        val lineH = ceil(fm.descent - fm.ascent).toInt().coerceAtLeast(16)
        val gap = dp(context, -4f, MAX_CLOCK_SCALE)
        val w = ceil(max(paint.measureText(hourText), paint.measureText(minText))).toInt().coerceAtLeast(24) + 4
        val totalH = (lineH * 2 + gap).roundToInt().coerceAtLeast(32)
        val bmp = createScaledBitmap(w, totalH, scale)
        val canvas = Canvas(bmp)
        canvas.drawText(hourText, 2f, -fm.ascent, paint)
        canvas.drawText(minText, 2f, lineH + gap - fm.ascent, paint)
        return bmp
    }

    fun renderText(
        context: Context,
        text: String,
        sizeSp: Float,
        @ColorRes colorRes: Int,
        maxWidthDp: Float,
        maxLines: Int = 1,
        bold: Boolean = false,
        alignEnd: Boolean = false,
        fullWidth: Boolean = false,
    ): Bitmap {
        val safeText = text.ifEmpty { " " }
        val scale = renderScale(context)
        val paint = newTextPaint(context, sizeSp, colorRes, bold)
        val maxPx = max(dp(context, maxWidthDp).roundToInt(), 16)
        val layout = StaticLayout.Builder
            .obtain(safeText, 0, safeText.length, paint, maxPx)
            .setAlignment(Layout.Alignment.ALIGN_NORMAL)
            .setMaxLines(maxLines)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()

        var contentWidth = 0f
        for (i in 0 until layout.lineCount) {
            contentWidth = max(contentWidth, layout.getLineWidth(i))
        }
        val bmpW = max(ceil(contentWidth).toInt() + 2, 4).coerceAtMost(maxPx)
        val bmpH = max(layout.height + 2, 4)
        val bmp = createScaledBitmap(bmpW, bmpH, scale)
        val canvas = Canvas(bmp)
        layout.draw(canvas)
        return bmp
    }

    fun renderMonthCalendar(
        context: Context,
        year: Int,
        month0: Int,
        today: Int,
        eventDays: Set<Int>,
        widthDp: Float,
        usePixelFont: Boolean = true,
        compactRowHeightDp: Float = 22f,
    ): Bitmap {
        val w = max(dp(context, widthDp).roundToInt(), 110)
        val padH = dp(context, 2f)
        val customTf = if (usePixelFont) null else Typeface.SANS_SERIF
        val headerPaint = newTextPaint(context, 12.5f, R.color.widget_text_primary, bold = true, customTypeface = customTf)
        val countPaint = newTextPaint(context, 11.5f, R.color.widget_accent, bold = true, customTypeface = customTf)
        val dowPaint = newTextPaint(context, 11f, R.color.widget_text_tertiary, customTypeface = customTf)
        val dayPrimaryPaint = newTextPaint(context, 12f, R.color.widget_text_secondary, customTypeface = customTf)
        val dayMutedPaint = newTextPaint(context, 12f, R.color.widget_text_tertiary, customTypeface = customTf)
        val todayTextPaint = newTextPaint(context, 12f, R.color.widget_today_text, bold = true, customTypeface = customTf)
        val todayCirclePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = ContextCompat.getColor(context, R.color.widget_accent)
            style = Paint.Style.FILL
        }
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = ContextCompat.getColor(context, R.color.widget_blue)
            style = Paint.Style.FILL
        }

        val headerH = dp(context, 19f)
        val dowH = dp(context, 16f)
        val rowH = dp(context, compactRowHeightDp)
        val totalH = (headerH + dowH + rowH * 5 + dp(context, 3f)).roundToInt()

        val bmp = createScaledBitmap(w, totalH, renderScale(context))
        val canvas = Canvas(bmp)

        // Top header row: "2026/12" on left, "10日程" on right with generous spacing
        val ymLabel = "${year}/${month0 + 1}"
        val cntLabel = "${eventDays.size}日程"
        val hBaseline = dp(context, 13f)
        canvas.drawText(ymLabel, padH, hBaseline, headerPaint)
        val cntW = countPaint.measureText(cntLabel)
        canvas.drawText(cntLabel, w - padH - cntW, hBaseline, countPaint)

        // Weekday row
        val colW = (w - padH * 2f) / 7f
        val dows = arrayOf("日", "一", "二", "三", "四", "五", "六")
        val dowBaseline = headerH + dp(context, 11f)
        for (c in 0 until 7) {
            val dw = dowPaint.measureText(dows[c])
            val cx = padH + colW * c + (colW - dw) / 2f
            canvas.drawText(dows[c], cx, dowBaseline, dowPaint)
        }

        // 35-cell grid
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

        val gridTop = headerH + dowH
        val circleR = dp(context, if (compactRowHeightDp < 21f) 8.2f else 9.5f)
        val dotR = dp(context, 1.8f)

        for (i in 0 until 35) {
            val row = i / 7
            val col = i % 7
            val cellCenterX = padH + colW * col + colW / 2f
            val cellTop = gridTop + rowH * row
            val logical = i + startOffset
            val dayOffset = logical - firstDow + 1

            val (label, paint, isToday, hasEvent) = when {
                dayOffset < 1 -> Quad("${daysInPrev + dayOffset}", dayMutedPaint, false, false)
                dayOffset > daysInMonth -> Quad("${dayOffset - daysInMonth}", dayMutedPaint, false, false)
                dayOffset == today -> Quad("$dayOffset", todayTextPaint, true, false)
                else -> Quad("$dayOffset", dayPrimaryPaint, false, eventDays.contains(dayOffset))
            }

            val textCenterY = cellTop + rowH * 0.44f
            if (isToday) {
                canvas.drawCircle(cellCenterX, textCenterY, circleR, todayCirclePaint)
            }
            val fm = paint.fontMetrics
            val baseline = textCenterY - (fm.ascent + fm.descent) / 2f
            val tw = paint.measureText(label)
            canvas.drawText(label, cellCenterX - tw / 2f, baseline, paint)

            if (hasEvent) {
                canvas.drawCircle(cellCenterX, cellTop + rowH - dp(context, 2.5f), dotR, dotPaint)
            }
        }
        return bmp
    }

    fun renderAgendaCard(
        context: Context,
        title: String,
        timeLabel: String,
        subtitle: String,
        @ColorRes barColorRes: Int,
        widthDp: Float,
        singleLineTitle: Boolean = false,
        compact: Boolean = false,
    ): Bitmap {
        val w = max(dp(context, widthDp).roundToInt(), 100)
        val barW = dp(context, 3f)
        val gap = dp(context, 6f)
        val textMaxW = max((w - barW - gap).roundToInt(), 40)

        val titlePaint = newTextPaint(context, if (compact) 13f else 13.5f, R.color.widget_text_primary, bold = true)
        val metaPaint = newTextPaint(context, if (compact) 11f else 11.5f, R.color.widget_text_secondary)
        val subPaint = newTextPaint(context, if (compact) 11f else 11.5f, R.color.widget_text_tertiary)

        val safeTitle = title.ifEmpty { "无标题日程" }
        val titleLayout = StaticLayout.Builder
            .obtain(safeTitle, 0, safeTitle.length, titlePaint, textMaxW)
            .setMaxLines(if (singleLineTitle) 1 else 2)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()

        val metaGap = dp(context, 2f)
        val metaH = dp(context, 14f)
        val minH = if (compact) 28f else 32f
        val totalH = max((titleLayout.height + metaGap + metaH + dp(context, 2f)).roundToInt(), dp(context, minH).roundToInt())

        val bmp = createScaledBitmap(w, totalH, renderScale(context))
        val canvas = Canvas(bmp)

        val barPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = ContextCompat.getColor(context, barColorRes)
            style = Paint.Style.FILL
        }
        val barRect = RectF(0f, dp(context, 2f), barW, totalH - dp(context, 2f))
        canvas.drawRoundRect(barRect, barW / 2f, barW / 2f, barPaint)

        canvas.save()
        canvas.translate(barW + gap, 0f)
        titleLayout.draw(canvas)
        canvas.restore()

        val metaBaseline = titleLayout.height + metaGap + dp(context, 10.5f)
        val startX = barW + gap
        if (timeLabel.isNotBlank()) {
            canvas.drawText(timeLabel, startX, metaBaseline, metaPaint)
        }
        if (subtitle.isNotBlank()) {
            val subW = subPaint.measureText(subtitle)
            val timeEndX = if (timeLabel.isNotBlank()) startX + metaPaint.measureText(timeLabel) + dp(context, 4f) else startX
            if (w - subW >= timeEndX) {
                canvas.drawText(subtitle, w - subW, metaBaseline, subPaint)
            }
        }
        return bmp
    }

    fun renderNodeChip(
        context: Context,
        name: String,
        stateLabel: String,
        @ColorRes dotColorRes: Int,
        widthDp: Float,
    ): Bitmap {
        val w = max(dp(context, widthDp).roundToInt(), 80)
        val h = dp(context, 20f).roundToInt()
        val bmp = createScaledBitmap(w, h, renderScale(context))
        val canvas = Canvas(bmp)

        val dotR = dp(context, 3.2f)
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = ContextCompat.getColor(context, dotColorRes)
            style = Paint.Style.FILL
        }
        val cy = h / 2f
        canvas.drawCircle(dotR, cy, dotR, dotPaint)

        val statePaint = newTextPaint(context, 12f, R.color.widget_text_tertiary)
        val stateW = statePaint.measureText(stateLabel)
        val stateFm = statePaint.fontMetrics
        val stateBaseline = cy - (stateFm.ascent + stateFm.descent) / 2f
        canvas.drawText(stateLabel, w - stateW, stateBaseline, statePaint)

        val nameStartX = dotR * 2f + dp(context, 5f)
        val nameMaxW = max((w - stateW - dp(context, 5f) - nameStartX).roundToInt(), 20)
        val namePaint = newTextPaint(context, 13.5f, R.color.widget_text_primary, bold = true)
        val safeName = name.ifEmpty { "Node" }
        val nameLayout = StaticLayout.Builder
            .obtain(safeName, 0, safeName.length, namePaint, nameMaxW)
            .setMaxLines(1)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()
        canvas.save()
        canvas.translate(nameStartX, (h - nameLayout.height) / 2f)
        nameLayout.draw(canvas)
        canvas.restore()
        return bmp
    }

    fun renderSessionRow(
        context: Context,
        title: String,
        summary: String,
        nodeName: String,
        @ColorRes dotColorRes: Int,
        widthDp: Float,
        compact: Boolean = false,
        dense: Boolean = false,
    ): Bitmap {
        val w = max(dp(context, widthDp).roundToInt(), 120)
        val titleSize = when {
            compact -> 13f
            dense -> 13.5f
            else -> 14.5f
        }
        val sumSize = if (compact || dense) 11f else 12f
        val titlePaint = newTextPaint(context, titleSize, R.color.widget_text_primary, bold = true)
        val sumPaint = newTextPaint(context, sumSize, R.color.widget_text_tertiary)
        val pillTextPaint = newTextPaint(context, 11f, R.color.widget_text_secondary)
        val arrowPaint = newTextPaint(context, 15f, R.color.widget_text_tertiary, bold = true)

        val dotR = dp(context, 3.5f)
        val leftX = dotR * 2f + dp(context, 7f)
        val arrowText = "›"
        val arrowW = arrowPaint.measureText(arrowText)

        val pillPadH = dp(context, 6f)
        val pillTextW = if (nodeName.isNotBlank()) pillTextPaint.measureText(nodeName) else 0f
        val pillW = if (nodeName.isNotBlank()) pillTextW + pillPadH * 2f else 0f
        val rightReserved = arrowW + dp(context, 6f) + (if (pillW > 0f) pillW + dp(context, 6f) else 0f)
        val titleMaxW = max((w - leftX - rightReserved).roundToInt(), 40)
        val sumMaxW = max((w - leftX - arrowW - dp(context, 8f)).roundToInt(), 40)

        val safeTitle = title.ifEmpty { "未命名会话" }
        val titleLayout = StaticLayout.Builder
            .obtain(safeTitle, 0, safeTitle.length, titlePaint, titleMaxW)
            .setMaxLines(1)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()

        val safeSum = summary.ifEmpty { "点击进入会话" }
        val sumLayout = StaticLayout.Builder
            .obtain(safeSum, 0, safeSum.length, sumPaint, sumMaxW)
            .setMaxLines(1)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()

        val rowGap = dp(context, if (compact || dense) 1.5f else 2f)
        val minH = if (compact || dense) 28f else 34f
        val totalH = max((titleLayout.height + rowGap + sumLayout.height + dp(context, 2f)).roundToInt(), dp(context, minH).roundToInt())
        val bmp = createScaledBitmap(w, totalH, renderScale(context))
        val canvas = Canvas(bmp)

        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = ContextCompat.getColor(context, dotColorRes)
            style = Paint.Style.FILL
        }
        canvas.drawCircle(dotR, totalH / 2f, dotR, dotPaint)

        canvas.save()
        canvas.translate(leftX, 0f)
        titleLayout.draw(canvas)
        canvas.translate(0f, titleLayout.height + rowGap)
        sumLayout.draw(canvas)
        canvas.restore()

        if (pillW > 0f) {
            val pillH = dp(context, 17f)
            val pillRight = w - arrowW - dp(context, 6f)
            val pillLeft = pillRight - pillW
            val pillTop = (titleLayout.height - pillH) / 2f
            val pillBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = ContextCompat.getColor(context, R.color.widget_border)
                style = Paint.Style.FILL
            }
            canvas.drawRoundRect(
                RectF(pillLeft, pillTop.coerceAtLeast(0f), pillRight, (pillTop.coerceAtLeast(0f) + pillH)),
                pillH / 2f,
                pillH / 2f,
                pillBgPaint,
            )
            val pfm = pillTextPaint.fontMetrics
            val pBaseline = pillTop.coerceAtLeast(0f) + pillH / 2f - (pfm.ascent + pfm.descent) / 2f
            canvas.drawText(nodeName, pillLeft + pillPadH, pBaseline, pillTextPaint)
        }

        val afm = arrowPaint.fontMetrics
        val aBaseline = totalH / 2f - (afm.ascent + afm.descent) / 2f
        canvas.drawText(arrowText, w - arrowW, aBaseline, arrowPaint)
        return bmp
    }

    private data class Quad(
        val label: String,
        val paint: TextPaint,
        val isToday: Boolean,
        val hasEvent: Boolean,
    )
}
