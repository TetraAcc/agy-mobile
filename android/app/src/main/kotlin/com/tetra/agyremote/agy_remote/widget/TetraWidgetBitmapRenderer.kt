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
import androidx.core.content.res.ResourcesCompat
import com.tetra.agyremote.agy_remote.R
import java.util.Calendar
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Offscreen Canvas renderer for AGY Remote Android desktop widgets.
 *
 * Theme contract:
 * - Dot-matrix (`dotgothic16.ttf`) applies ONLY to clock digits when `clockFont == "pixel"`.
 * - All non-clock UI surfaces, radii, borders, typography roles, and colors strictly follow
 *   the resolved [WidgetPalette] (Slate/Warm × Light/Dark + optional accent override).
 */
object TetraWidgetBitmapRenderer {
    private val cachedFonts = ConcurrentHashMap<String, Typeface>()

    private const val MAX_TEXT_SCALE = 1.35f
    private const val MAX_CLOCK_SCALE = 1.75f

    private fun loadBundledFont(context: Context, key: String, resId: Int, fallback: Typeface): Typeface {
        cachedFonts[key]?.let { return it }
        val loaded = try {
            ResourcesCompat.getFont(context, resId)
        } catch (_: Exception) {
            null
        } ?: fallback
        cachedFonts[key] = loaded
        return loaded
    }

    fun clockTypeface(context: Context, rawFontId: String, palette: WidgetPalette): Typeface {
        val resolved = TetraWidgetTheme.resolveClockFontId(rawFontId, palette)
        return when (resolved) {
            "outfit" -> loadBundledFont(context, "outfit", R.font.outfit_light, Typeface.SANS_SERIF)
            "barlow" -> loadBundledFont(context, "barlow", R.font.barlow_condensed_semibold, Typeface.SANS_SERIF)
            "dmserif" -> loadBundledFont(context, "dmserif", R.font.dm_serif_display, Typeface.SERIF)
            "space" -> loadBundledFont(context, "space", R.font.space_grotesk_bold, Typeface.SANS_SERIF)
            "quicksand" -> loadBundledFont(context, "quicksand", R.font.quicksand_semibold, Typeface.SANS_SERIF)
            else -> loadBundledFont(context, "pixel", R.font.dotgothic16, Typeface.MONOSPACE)
        }
    }

    private fun bodyTypeface(bold: Boolean = false): Typeface =
        if (bold) Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD) else Typeface.SANS_SERIF

    private fun metaTypeface(palette: WidgetPalette, bold: Boolean = false): Typeface {
        val base = if (palette.useMonoMeta) Typeface.MONOSPACE else Typeface.SANS_SERIF
        return if (bold) Typeface.create(base, Typeface.BOLD) else base
    }

    private fun headingTypeface(context: Context, palette: WidgetPalette, latinDigitsOnly: Boolean = false): Typeface {
        return when {
            palette.useSerifHeadings && latinDigitsOnly ->
                loadBundledFont(context, "dmserif", R.font.dm_serif_display, Typeface.SERIF)
            palette.useSerifHeadings -> Typeface.create(Typeface.SERIF, Typeface.BOLD)
            palette.useMonoMeta -> Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
            else -> Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
        }
    }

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
        val fontFactor = (dm.scaledDensity / dm.density).coerceIn(0.88f, 1.18f)
        return value * renderScale(context, maxScale) * fontFactor
    }

    private fun newTextPaint(
        context: Context,
        sizeSp: Float,
        colorInt: Int,
        typeface: Typeface,
        fakeBold: Boolean = false,
        maxScale: Float = MAX_TEXT_SCALE,
    ): TextPaint {
        return TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            this.typeface = typeface
            textSize = sp(context, sizeSp, maxScale)
            color = colorInt
            isFakeBoldText = fakeBold
        }
    }

    private fun drawSurfaceRect(
        context: Context,
        canvas: Canvas,
        w: Float,
        h: Float,
        fillColor: Int,
        radiusDp: Float,
        borderColor: Int = 0,
        drawBorder: Boolean = false,
    ) {
        val scale = renderScale(context)
        val strokeW = if (drawBorder && borderColor != 0) max(1f, 0.9f * scale) else 0f
        val inset = strokeW / 2f
        val radius = min(dp(context, radiusDp), min(w, h) / 2f)
        val rect = RectF(inset, inset, w - inset, h - inset)

        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = fillColor
            style = Paint.Style.FILL
        }
        canvas.drawRoundRect(rect, radius, radius, fillPaint)

        if (strokeW > 0f) {
            val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = borderColor
                style = Paint.Style.STROKE
                strokeWidth = strokeW
            }
            canvas.drawRoundRect(rect, radius, radius, borderPaint)
        }
    }

    fun renderDot(context: Context, colorInt: Int, sizeDp: Float = 8f): Bitmap {
        val scale = renderScale(context)
        val px = max(dp(context, sizeDp).roundToInt(), 6)
        val bmp = createScaledBitmap(px, px, scale)
        val canvas = Canvas(bmp)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = colorInt
            style = Paint.Style.FILL
        }
        val r = px / 2f - 0.5f
        canvas.drawCircle(px / 2f, px / 2f, max(r, 1f), paint)
        return bmp
    }

    fun renderClock(
        context: Context,
        timeText: String,
        sizeSp: Float,
        palette: WidgetPalette,
        fontId: String = "pixel",
    ): Bitmap {
        val safe = timeText.ifEmpty { "00:00" }
        val scale = renderScale(context, MAX_CLOCK_SCALE)
        val tf = clockTypeface(context, fontId, palette)
        val paint = newTextPaint(
            context = context,
            sizeSp = sizeSp,
            colorInt = palette.textPrimary,
            typeface = tf,
            maxScale = MAX_CLOCK_SCALE,
        )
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
        palette: WidgetPalette,
        fontId: String = "pixel",
    ): Bitmap {
        val scale = renderScale(context, MAX_CLOCK_SCALE)
        val tf = clockTypeface(context, fontId, palette)
        val paint = newTextPaint(
            context = context,
            sizeSp = sizeSp,
            colorInt = palette.textPrimary,
            typeface = tf,
            maxScale = MAX_CLOCK_SCALE,
        )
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
        colorInt: Int,
        maxWidthDp: Float,
        palette: WidgetPalette,
        maxLines: Int = 1,
        bold: Boolean = false,
        useMetaFont: Boolean = false,
        useHeadingFont: Boolean = false,
        alignEnd: Boolean = false,
        fullWidth: Boolean = false,
    ): Bitmap {
        val safeText = text.ifEmpty { " " }
        val scale = renderScale(context)
        val tf = when {
            useHeadingFont -> headingTypeface(context, palette)
            useMetaFont -> metaTypeface(palette, bold = bold)
            else -> bodyTypeface(bold = bold)
        }
        val paint = newTextPaint(context, sizeSp, colorInt, tf)
        val maxPx = max(dp(context, maxWidthDp).roundToInt(), 16)
        val alignment = if (alignEnd) Layout.Alignment.ALIGN_OPPOSITE else Layout.Alignment.ALIGN_NORMAL
        val layout = StaticLayout.Builder
            .obtain(safeText, 0, safeText.length, paint, maxPx)
            .setAlignment(alignment)
            .setMaxLines(maxLines)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()

        var contentWidth = 0f
        for (i in 0 until layout.lineCount) {
            contentWidth = max(contentWidth, layout.getLineWidth(i))
        }
        val bmpW = if (fullWidth || alignEnd) {
            maxPx
        } else {
            max(ceil(contentWidth).toInt() + 2, 4).coerceAtMost(maxPx)
        }
        val bmpH = max(layout.height + 2, 4)
        val bmp = createScaledBitmap(bmpW, bmpH, scale)
        val canvas = Canvas(bmp)
        layout.draw(canvas)
        return bmp
    }

    fun renderEnterPill(
        context: Context,
        palette: WidgetPalette,
        label: String = "进入 ›",
    ): Bitmap {
        val scale = renderScale(context)
        val textPaint = newTextPaint(context, 11.5f, palette.textPrimary, bodyTypeface(bold = true))
        val markSize = dp(context, 15f)
        val padH = dp(context, 9f)
        val gap = dp(context, 5.5f)
        val textW = textPaint.measureText(label)
        val w = ceil(padH * 2f + markSize + gap + textW).toInt().coerceAtLeast(64)
        val h = dp(context, 26f).roundToInt()

        val bmp = createScaledBitmap(w, h, scale)
        val canvas = Canvas(bmp)
        drawSurfaceRect(
            context = context,
            canvas = canvas,
            w = w.toFloat(),
            h = h.toFloat(),
            fillColor = palette.cardBg,
            radiusDp = palette.pillRadiusDp,
            borderColor = palette.structuralBorder,
            drawBorder = palette.showBorders,
        )

        // Small T emblem badge in theme accent
        val markTop = (h - markSize) / 2f
        val markRect = RectF(padH, markTop, padH + markSize, markTop + markSize)
        val markPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = palette.accent
            style = Paint.Style.FILL
        }
        val markR = dp(context, if (palette.isWarm) 4.5f else 3.5f)
        canvas.drawRoundRect(markRect, markR, markR, markPaint)

        val tPaint = newTextPaint(context, 9.5f, palette.onAccent, bodyTypeface(bold = true))
        val tfm = tPaint.fontMetrics
        val tw = tPaint.measureText("T")
        canvas.drawText(
            "T",
            markRect.centerX() - tw / 2f,
            markRect.centerY() - (tfm.ascent + tfm.descent) / 2f,
            tPaint,
        )

        val fm = textPaint.fontMetrics
        val baseline = h / 2f - (fm.ascent + fm.descent) / 2f
        canvas.drawText(label, padH + markSize + gap, baseline, textPaint)
        return bmp
    }

    fun renderOnlineBadge(
        context: Context,
        palette: WidgetPalette,
        text: String,
        hasOnline: Boolean,
    ): Bitmap {
        val scale = renderScale(context)
        val fgColor = if (hasOnline) palette.accent else palette.textSecondary
        val bgColor = if (hasOnline) palette.accentSoft else palette.fillBg
        val dotColor = if (hasOnline) palette.accent else palette.offlineDot
        val textPaint = newTextPaint(context, 11f, fgColor, metaTypeface(palette, bold = true))
        val dotR = dp(context, 3.2f)
        val padH = dp(context, 9f)
        val gap = dp(context, 5f)
        val textW = textPaint.measureText(text)
        val w = ceil(padH * 2f + dotR * 2f + gap + textW).toInt().coerceAtLeast(64)
        val h = dp(context, 25f).roundToInt()

        val bmp = createScaledBitmap(w, h, scale)
        val canvas = Canvas(bmp)
        drawSurfaceRect(
            context = context,
            canvas = canvas,
            w = w.toFloat(),
            h = h.toFloat(),
            fillColor = bgColor,
            radiusDp = palette.pillRadiusDp,
            drawBorder = false,
        )
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = dotColor
            style = Paint.Style.FILL
        }
        canvas.drawCircle(padH + dotR, h / 2f, dotR, dotPaint)

        val fm = textPaint.fontMetrics
        val baseline = h / 2f - (fm.ascent + fm.descent) / 2f
        canvas.drawText(text, padH + dotR * 2f + gap, baseline, textPaint)
        return bmp
    }

    fun renderRefreshButton(
        context: Context,
        palette: WidgetPalette,
        sizeDp: Float = 26f,
    ): Bitmap {
        val scale = renderScale(context)
        val px = dp(context, sizeDp).roundToInt().coerceAtLeast(24)
        val bmp = createScaledBitmap(px, px, scale)
        val canvas = Canvas(bmp)
        drawSurfaceRect(
            context = context,
            canvas = canvas,
            w = px.toFloat(),
            h = px.toFloat(),
            fillColor = palette.fillBg,
            radiusDp = palette.pillRadiusDp,
            borderColor = palette.structuralBorder,
            drawBorder = palette.showBorders,
        )
        val iconPaint = newTextPaint(context, 13f, palette.textSecondary, bodyTypeface(bold = true))
        val sym = "↻"
        val sw = iconPaint.measureText(sym)
        val fm = iconPaint.fontMetrics
        canvas.drawText(sym, (px - sw) / 2f, px / 2f - (fm.ascent + fm.descent) / 2f, iconPaint)
        return bmp
    }

    fun renderProgressBar(
        context: Context,
        palette: WidgetPalette,
        pct: Int,
        fillColor: Int,
        widthDp: Float,
        heightDp: Float = 5f,
    ): Bitmap {
        val scale = renderScale(context)
        val w = max(dp(context, widthDp).roundToInt(), 48)
        val h = max(dp(context, heightDp).roundToInt(), 4)
        val bmp = createScaledBitmap(w, h, scale)
        val canvas = Canvas(bmp)
        val r = dp(context, if (palette.isWarm) 999f else 2f).coerceAtMost(h / 2f)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = palette.fillBg
            style = Paint.Style.FILL
        }
        canvas.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), r, r, trackPaint)

        val clamped = pct.coerceIn(0, 100)
        if (clamped > 0) {
            val fillW = (w * (clamped / 100f)).coerceAtLeast(h.toFloat())
            val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = fillColor
                style = Paint.Style.FILL
            }
            canvas.drawRoundRect(RectF(0f, 0f, fillW, h.toFloat()), r, r, fillPaint)
        }
        return bmp
    }

    fun renderEmptySubcard(
        context: Context,
        palette: WidgetPalette,
        text: String,
        widthDp: Float,
        maxLines: Int = 2,
    ): Bitmap {
        val scale = renderScale(context)
        val w = max(dp(context, widthDp).roundToInt(), 100)
        val padH = dp(context, 10f)
        val padV = dp(context, 10f)
        val paint = newTextPaint(context, 11.5f, palette.textTertiary, bodyTypeface())
        val textMaxW = max((w - padH * 2f).roundToInt(), 40)
        val layout = StaticLayout.Builder
            .obtain(text, 0, text.length, paint, textMaxW)
            .setAlignment(Layout.Alignment.ALIGN_CENTER)
            .setMaxLines(maxLines)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()
        val h = max((layout.height + padV * 2f).roundToInt(), dp(context, 38f).roundToInt())
        val bmp = createScaledBitmap(w, h, scale)
        val canvas = Canvas(bmp)
        drawSurfaceRect(
            context = context,
            canvas = canvas,
            w = w.toFloat(),
            h = h.toFloat(),
            fillColor = palette.cardBg,
            radiusDp = palette.cardRadiusDp,
            borderColor = palette.structuralBorder,
            drawBorder = palette.showBorders,
        )
        canvas.save()
        canvas.translate(padH, (h - layout.height) / 2f)
        layout.draw(canvas)
        canvas.restore()
        return bmp
    }

    fun renderMonthCalendar(
        context: Context,
        palette: WidgetPalette,
        year: Int,
        month0: Int,
        today: Int,
        eventDays: Set<Int>,
        widthDp: Float,
        compactRowHeightDp: Float = 20.5f,
    ): Bitmap {
        val scale = renderScale(context)
        val w = max(dp(context, widthDp).roundToInt(), 110)
        val padH = dp(context, 7f)
        val padTop = dp(context, 8f)
        val padBottom = dp(context, 7f)

        val ymTf = headingTypeface(context, palette, latinDigitsOnly = true)
        val metaTf = metaTypeface(palette)
        val metaBoldTf = metaTypeface(palette, bold = true)

        val headerPaint = newTextPaint(context, 12f, palette.textPrimary, ymTf, fakeBold = !palette.useSerifHeadings)
        val countPaint = newTextPaint(context, 10f, palette.accent, metaBoldTf)
        val dowPaint = newTextPaint(context, 9.5f, palette.textTertiary, metaTf)
        val dayPrimaryPaint = newTextPaint(context, 10.5f, palette.textSecondary, metaTf)
        val dayMutedColor = (palette.textTertiary and 0x00FFFFFF) or 0x73000000
        val dayMutedPaint = newTextPaint(context, 10.5f, dayMutedColor, metaTf)
        val todayTextPaint = newTextPaint(context, 10.5f, palette.onAccent, metaBoldTf)

        val todayBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = palette.accent
            style = Paint.Style.FILL
        }
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = palette.link
            style = Paint.Style.FILL
        }

        val headerH = dp(context, 17f)
        val dowH = dp(context, 14f)
        val rowH = dp(context, compactRowHeightDp)
        val totalH = (padTop + headerH + dowH + rowH * 5f + padBottom).roundToInt()

        val bmp = createScaledBitmap(w, totalH, scale)
        val canvas = Canvas(bmp)
        drawSurfaceRect(
            context = context,
            canvas = canvas,
            w = w.toFloat(),
            h = totalH.toFloat(),
            fillColor = palette.cardBg,
            radiusDp = palette.cardRadiusDp,
            borderColor = palette.structuralBorder,
            drawBorder = palette.showBorders,
        )

        val ymLabel = "$year / ${month0 + 1}"
        val cntLabel = "${eventDays.size} 日程"
        val hBaseline = padTop + dp(context, 11.5f)
        canvas.drawText(ymLabel, padH + dp(context, 1f), hBaseline, headerPaint)
        val cntW = countPaint.measureText(cntLabel)
        canvas.drawText(cntLabel, w - padH - cntW - dp(context, 1f), hBaseline, countPaint)

        val colW = (w - padH * 2f) / 7f
        val dows = arrayOf("日", "一", "二", "三", "四", "五", "六")
        val dowBaseline = padTop + headerH + dp(context, 9.5f)
        for (c in 0 until 7) {
            val dw = dowPaint.measureText(dows[c])
            val cx = padH + colW * c + (colW - dw) / 2f
            canvas.drawText(dows[c], cx, dowBaseline, dowPaint)
        }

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

        val gridTop = padTop + headerH + dowH
        val badgeSize = dp(context, if (compactRowHeightDp < 18f) 14.5f else 17f)
        val todayRadius = if (palette.isWarm) badgeSize / 2f else dp(context, 4.5f)
        val dotR = dp(context, 1.5f)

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
                val half = badgeSize / 2f
                canvas.drawRoundRect(
                    RectF(cellCenterX - half, textCenterY - half, cellCenterX + half, textCenterY + half),
                    todayRadius,
                    todayRadius,
                    todayBgPaint,
                )
            }
            val fm = paint.fontMetrics
            val baseline = textCenterY - (fm.ascent + fm.descent) / 2f
            val tw = paint.measureText(label)
            canvas.drawText(label, cellCenterX - tw / 2f, baseline, paint)

            if (hasEvent) {
                canvas.drawCircle(cellCenterX, cellTop + rowH - dp(context, 2f), dotR, dotPaint)
            }
        }
        return bmp
    }

    fun renderAgendaCard(
        context: Context,
        palette: WidgetPalette,
        title: String,
        timeLabel: String,
        subtitle: String,
        colorKind: String,
        widthDp: Float,
        maxTitleLines: Int = 2,
        compact: Boolean = false,
    ): Bitmap {
        val scale = renderScale(context)
        val w = max(dp(context, widthDp).roundToInt(), 100)
        val padH = dp(context, 8f)
        val padV = dp(context, if (compact) 5.5f else 7f)
        val barW = dp(context, if (palette.isWarm) 3f else 2f)
        val barGap = dp(context, 7f)
        val textMaxW = max((w - padH * 2f - barW - barGap).roundToInt(), 40)

        val metaText = listOf(timeLabel.trim(), subtitle.trim())
            .filter { it.isNotEmpty() }
            .joinToString(" · ")
        val metaPaint = newTextPaint(
            context = context,
            sizeSp = if (compact) 9.8f else 10.5f,
            colorInt = palette.textTertiary,
            typeface = metaTypeface(palette),
        )
        val titlePaint = newTextPaint(
            context = context,
            sizeSp = if (compact) 11.2f else 12f,
            colorInt = palette.textPrimary,
            typeface = bodyTypeface(bold = true),
        )

        val metaLayout = if (metaText.isNotEmpty()) {
            StaticLayout.Builder
                .obtain(metaText, 0, metaText.length, metaPaint, textMaxW)
                .setMaxLines(1)
                .setEllipsize(TextUtils.TruncateAt.END)
                .setIncludePad(false)
                .build()
        } else {
            null
        }

        val safeTitle = title.ifEmpty { "无标题日程" }
        val titleLayout = StaticLayout.Builder
            .obtain(safeTitle, 0, safeTitle.length, titlePaint, textMaxW)
            .setMaxLines(maxTitleLines.coerceIn(1, 2))
            .setEllipsize(TextUtils.TruncateAt.END)
            .setLineSpacing(0f, 1.05f)
            .setIncludePad(false)
            .build()

        val metaGap = if (metaLayout != null) dp(context, if (compact) 2f else 3f) else 0f
        val contentH = (metaLayout?.height ?: 0) + metaGap + titleLayout.height
        val minH = dp(context, if (compact) 42f else 50f)
        val totalH = max((contentH + padV * 2f).roundToInt(), minH.roundToInt())

        val bmp = createScaledBitmap(w, totalH, scale)
        val canvas = Canvas(bmp)
        drawSurfaceRect(
            context = context,
            canvas = canvas,
            w = w.toFloat(),
            h = totalH.toFloat(),
            fillColor = palette.cardBg,
            radiusDp = palette.cardRadiusDp,
            borderColor = palette.structuralBorder,
            drawBorder = palette.showBorders,
        )

        // Theme-harmonized left indicator bar (no loud unmatched orange)
        val barColor = when (colorKind.trim().lowercase()) {
            "amber", "ddl", "warn" -> palette.warnDot
            "green", "course" -> palette.onlineDot
            else -> palette.accent
        }
        val barPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = barColor
            style = Paint.Style.FILL
        }
        val barRadius = if (palette.isWarm) barW / 2f else dp(context, 1f)
        val barRect = RectF(padH, padV, padH + barW, totalH - padV)
        canvas.drawRoundRect(barRect, barRadius, barRadius, barPaint)

        val textStartX = padH + barW + barGap
        val textStartY = (totalH - contentH) / 2f
        canvas.save()
        canvas.translate(textStartX, textStartY)
        if (metaLayout != null) {
            metaLayout.draw(canvas)
            canvas.translate(0f, metaLayout.height + metaGap)
        }
        titleLayout.draw(canvas)
        canvas.restore()
        return bmp
    }

    /**
     * Plan A node chip: colored status dot + full node name (NO redundant "空闲/离线" text).
     * Offline nodes use muted fill + reduced text contrast so state is obvious at a glance.
     */
    fun renderNodeChip(
        context: Context,
        palette: WidgetPalette,
        name: String,
        online: Boolean,
        isRunning: Boolean,
        widthDp: Float,
    ): Bitmap {
        val scale = renderScale(context)
        val w = max(dp(context, widthDp).roundToInt(), 76)
        val h = dp(context, 29f).roundToInt()
        val bmp = createScaledBitmap(w, h, scale)
        val canvas = Canvas(bmp)

        val bgColor = if (online) palette.cardBg else palette.fillBg
        drawSurfaceRect(
            context = context,
            canvas = canvas,
            w = w.toFloat(),
            h = h.toFloat(),
            fillColor = bgColor,
            radiusDp = palette.cardRadiusDp,
            borderColor = palette.structuralBorder,
            drawBorder = palette.showBorders,
        )

        val dotColor = when {
            !online -> palette.offlineDot
            isRunning -> palette.runningDot
            else -> palette.onlineDot
        }
        val textColor = if (online) {
            palette.textPrimary
        } else {
            (palette.textTertiary and 0x00FFFFFF) or 0xB8000000.toInt()
        }

        val padH = dp(context, 6f)
        val dotR = dp(context, 3.2f)
        val gap = dp(context, 5f)
        val namePaint = newTextPaint(
            context = context,
            sizeSp = 11f,
            colorInt = textColor,
            typeface = metaTypeface(palette, bold = true),
        )
        val safeName = name.ifEmpty { "Node" }
        val maxNameW = max((w - padH * 2f - dotR * 2f - gap).roundToInt(), 24)
        val nameLayout = StaticLayout.Builder
            .obtain(safeName, 0, safeName.length, namePaint, maxNameW)
            .setMaxLines(1)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()

        val actualTextW = if (nameLayout.lineCount > 0) nameLayout.getLineWidth(0) else 0f
        val contentW = dotR * 2f + gap + actualTextW
        val startX = max(padH, (w - contentW) / 2f)

        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = dotColor
            style = Paint.Style.FILL
        }
        canvas.drawCircle(startX + dotR, h / 2f, dotR, dotPaint)

        canvas.save()
        canvas.translate(startX + dotR * 2f + gap, (h - nameLayout.height) / 2f)
        nameLayout.draw(canvas)
        canvas.restore()
        return bmp
    }

    fun renderSessionRow(
        context: Context,
        palette: WidgetPalette,
        title: String,
        subtitle: String,
        nodeName: String,
        status: String,
        widthDp: Float,
        compact: Boolean = false,
        dense: Boolean = false,
    ): Bitmap {
        val scale = renderScale(context)
        val w = max(dp(context, widthDp).roundToInt(), 120)
        val padH = dp(context, 9f)
        val padV = dp(context, if (compact || dense) 5.5f else 6.5f)

        val titleSize = when {
            compact -> 11.5f
            dense -> 11.8f
            else -> 12.2f
        }
        val subSize = if (compact || dense) 10f else 10.5f
        val titlePaint = newTextPaint(context, titleSize, palette.textPrimary, bodyTypeface(bold = true))
        val subPaint = newTextPaint(context, subSize, palette.textTertiary, metaTypeface(palette))
        val pillTextPaint = newTextPaint(context, 9.8f, palette.textSecondary, metaTypeface(palette))
        val arrowPaint = newTextPaint(context, 14f, palette.textTertiary, bodyTypeface(bold = true))

        val dotR = dp(context, 3.2f)
        val leftX = padH + dotR * 2f + dp(context, 7f)
        val arrowText = "›"
        val arrowW = arrowPaint.measureText(arrowText)

        val pillPadH = dp(context, 6f)
        val pillTextW = if (nodeName.isNotBlank()) pillTextPaint.measureText(nodeName) else 0f
        val pillW = if (nodeName.isNotBlank()) pillTextW + pillPadH * 2f else 0f
        val rightEdge = w - padH
        val rightReserved = arrowW + dp(context, 6f) + (if (pillW > 0f) pillW + dp(context, 6f) else 0f)
        val titleMaxW = max((rightEdge - leftX - rightReserved).roundToInt(), 40)
        val subMaxW = max((rightEdge - leftX - arrowW - dp(context, 8f)).roundToInt(), 40)

        val safeTitle = title.ifEmpty { "未命名会话" }
        val titleLayout = StaticLayout.Builder
            .obtain(safeTitle, 0, safeTitle.length, titlePaint, titleMaxW)
            .setMaxLines(1)
            .setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false)
            .build()

        val hasSub = subtitle.isNotBlank()
        val subLayout = if (hasSub) {
            StaticLayout.Builder
                .obtain(subtitle, 0, subtitle.length, subPaint, subMaxW)
                .setMaxLines(1)
                .setEllipsize(TextUtils.TruncateAt.END)
                .setIncludePad(false)
                .build()
        } else {
            null
        }

        val rowGap = if (subLayout != null) dp(context, if (compact || dense) 1.5f else 2f) else 0f
        val textBlockH = titleLayout.height + rowGap + (subLayout?.height ?: 0)
        val minH = dp(context, if (compact || dense) 36f else 42f)
        val totalH = max((textBlockH + padV * 2f).roundToInt(), minH.roundToInt())

        val bmp = createScaledBitmap(w, totalH, scale)
        val canvas = Canvas(bmp)
        drawSurfaceRect(
            context = context,
            canvas = canvas,
            w = w.toFloat(),
            h = totalH.toFloat(),
            fillColor = palette.cardBg,
            radiusDp = palette.cardRadiusDp,
            borderColor = palette.structuralBorder,
            drawBorder = palette.showBorders,
        )

        val dotColor = when (status.trim().lowercase()) {
            "running", "busy" -> palette.runningDot
            "waiting_approval" -> palette.warnDot
            "offline" -> palette.offlineDot
            else -> palette.onlineDot
        }
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = dotColor
            style = Paint.Style.FILL
        }
        canvas.drawCircle(padH + dotR, totalH / 2f, dotR, dotPaint)

        val topY = (totalH - textBlockH) / 2f
        canvas.save()
        canvas.translate(leftX, topY)
        titleLayout.draw(canvas)
        if (subLayout != null) {
            canvas.translate(0f, titleLayout.height + rowGap)
            subLayout.draw(canvas)
        }
        canvas.restore()

        if (pillW > 0f) {
            val pillH = dp(context, 16.5f)
            val pillRight = rightEdge - arrowW - dp(context, 6f)
            val pillLeft = pillRight - pillW
            val pillTop = (topY + (titleLayout.height - pillH) / 2f).coerceAtLeast(padV / 2f)
            val pillRect = RectF(pillLeft, pillTop, pillRight, pillTop + pillH)
            val pillR = min(dp(context, palette.pillRadiusDp), pillH / 2f)

            val pillBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = palette.fillBg
                style = Paint.Style.FILL
            }
            canvas.drawRoundRect(pillRect, pillR, pillR, pillBgPaint)
            if (palette.showBorders && palette.structuralBorder != 0) {
                val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = palette.structuralBorder
                    style = Paint.Style.STROKE
                    strokeWidth = max(1f, 0.8f * scale)
                }
                canvas.drawRoundRect(pillRect, pillR, pillR, borderPaint)
            }
            val pfm = pillTextPaint.fontMetrics
            val pBaseline = pillRect.centerY() - (pfm.ascent + pfm.descent) / 2f
            canvas.drawText(nodeName, pillLeft + pillPadH, pBaseline, pillTextPaint)
        }

        val afm = arrowPaint.fontMetrics
        val aBaseline = totalH / 2f - (afm.ascent + afm.descent) / 2f
        canvas.drawText(arrowText, rightEdge - arrowW, aBaseline, arrowPaint)
        return bmp
    }

    private data class Quad(
        val label: String,
        val paint: TextPaint,
        val isToday: Boolean,
        val hasEvent: Boolean,
    )
}
