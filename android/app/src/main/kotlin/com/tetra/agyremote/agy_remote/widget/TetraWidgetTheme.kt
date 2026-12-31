package com.tetra.agyremote.agy_remote.widget

import android.content.Context
import android.content.res.Configuration
import androidx.annotation.DrawableRes
import com.tetra.agyremote.agy_remote.R
import org.json.JSONObject

/**
 * Resolved visual theme palette for all AGY Remote Android desktop widgets.
 * Mirrors `AppSurfaceTokens` from `feat/theme-redesign` (3b59867) while supporting
 * dynamic manual accent overrides synced from Flutter.
 */
data class WidgetPalette(
    val visualStyle: String, // "slate" or "warm"
    val isDark: Boolean,
    val canvasBg: Int,
    val cardBg: Int,
    val fillBg: Int,
    val hairline: Int,
    val structuralBorder: Int,
    val borderStrong: Int,
    val textPrimary: Int,
    val textSecondary: Int,
    val textTertiary: Int,
    val accent: Int,
    val accentSoft: Int,
    val onAccent: Int,
    val link: Int,
    val onlineDot: Int,
    val runningDot: Int,
    val warnDot: Int,
    val offlineDot: Int,
    val outerRadiusDp: Float,
    val cardRadiusDp: Float,
    val pillRadiusDp: Float,
    val showBorders: Boolean,
    val useMonoMeta: Boolean,
    val useSerifHeadings: Boolean,
) {
    val isWarm: Boolean get() = visualStyle == "warm"

    @get:DrawableRes
    val shellDrawableRes: Int
        get() = when {
            isWarm && isDark -> R.drawable.widget_bg_shell_warm_dark
            isWarm -> R.drawable.widget_bg_shell_warm_light
            isDark -> R.drawable.widget_bg_shell_slate_dark
            else -> R.drawable.widget_bg_shell_slate_light
        }
}

object TetraWidgetTheme {
    val slateLight = WidgetPalette(
        visualStyle = "slate",
        isDark = false,
        canvasBg = 0xFFF7F9FC.toInt(),
        cardBg = 0xFFFFFFFF.toInt(),
        fillBg = 0xFFF0F4F9.toInt(),
        hairline = 0xFFD5DEE9.toInt(),
        structuralBorder = 0xFFD5DEE9.toInt(),
        borderStrong = 0xFFBAC7D8.toInt(),
        textPrimary = 0xFF17212F.toInt(),
        textSecondary = 0xFF4B596C.toInt(),
        textTertiary = 0xFF526074.toInt(),
        accent = 0xFF2F6FEB.toInt(),
        accentSoft = 0xFFDEE9FC.toInt(),
        onAccent = 0xFFFFFFFF.toInt(),
        link = 0xFF1F5BCF.toInt(),
        onlineDot = 0xFF087C70.toInt(),
        runningDot = 0xFF2F6FEB.toInt(),
        warnDot = 0xFFB45309.toInt(),
        offlineDot = 0xFF94A3B8.toInt(),
        outerRadiusDp = 12f,
        cardRadiusDp = 6f,
        pillRadiusDp = 6f,
        showBorders = true,
        useMonoMeta = true,
        useSerifHeadings = false,
    )

    val slateDark = WidgetPalette(
        visualStyle = "slate",
        isDark = true,
        canvasBg = 0xFF0F1620.toInt(),
        cardBg = 0xFF1A2330.toInt(),
        fillBg = 0xFF202C3B.toInt(),
        hairline = 0xFF2B394B.toInt(),
        structuralBorder = 0xFF2B394B.toInt(),
        borderStrong = 0xFF3A4C63.toInt(),
        textPrimary = 0xFFE6EDF6.toInt(),
        textSecondary = 0xFFAAB8C9.toInt(),
        textTertiary = 0xFF8D9DB2.toInt(),
        accent = 0xFF4C8DFF.toInt(),
        accentSoft = 0xFF1D3454.toInt(),
        onAccent = 0xFF071322.toInt(),
        link = 0xFF75AEFF.toInt(),
        onlineDot = 0xFF53CDBB.toInt(),
        runningDot = 0xFF4C8DFF.toInt(),
        warnDot = 0xFFFBBF24.toInt(),
        offlineDot = 0xFF64748B.toInt(),
        outerRadiusDp = 12f,
        cardRadiusDp = 6f,
        pillRadiusDp = 6f,
        showBorders = true,
        useMonoMeta = true,
        useSerifHeadings = false,
    )

    val warmLight = WidgetPalette(
        visualStyle = "warm",
        isDark = false,
        canvasBg = 0xFFF6F1EA.toInt(),
        cardBg = 0xFFFBF8F3.toInt(),
        fillBg = 0xFFEFE7DC.toInt(),
        hairline = 0x17392B22,
        structuralBorder = 0x00000000,
        borderStrong = 0x29392B22,
        textPrimary = 0xFF392B22.toInt(),
        textSecondary = 0xFF6B584A.toInt(),
        textTertiary = 0xFF625144.toInt(),
        accent = 0xFFB95025.toInt(),
        accentSoft = 0xFFF0D9C8.toInt(),
        onAccent = 0xFFFFFFFF.toInt(),
        link = 0xFF923815.toInt(),
        onlineDot = 0xFF2E8B47.toInt(), // Vivid grass green per user preference
        runningDot = 0xFFB95025.toInt(),
        warnDot = 0xFFB45309.toInt(),
        offlineDot = 0xFF9D8E80.toInt(),
        outerRadiusDp = 20f,
        cardRadiusDp = 12f,
        pillRadiusDp = 999f,
        showBorders = false,
        useMonoMeta = false,
        useSerifHeadings = true,
    )

    val warmDark = WidgetPalette(
        visualStyle = "warm",
        isDark = true,
        canvasBg = 0xFF1C1814.toInt(),
        cardBg = 0xFF2A241E.toInt(),
        fillBg = 0xFF342C24.toInt(),
        hairline = 0x1AE8D5BE,
        structuralBorder = 0x00000000,
        borderStrong = 0x2EE8D5BE,
        textPrimary = 0xFFF2E8DA.toInt(),
        textSecondary = 0xFFC6B5A2.toInt(),
        textTertiary = 0xFFA99884.toInt(),
        accent = 0xFFE0894F.toInt(),
        accentSoft = 0xFF4A3224.toInt(),
        onAccent = 0xFF26170D.toInt(),
        link = 0xFFEEA16E.toInt(),
        onlineDot = 0xFFD9C886.toInt(),
        runningDot = 0xFFE0894F.toInt(),
        warnDot = 0xFFE5B454.toInt(),
        offlineDot = 0xFF7E6F61.toInt(),
        outerRadiusDp = 20f,
        cardRadiusDp = 12f,
        pillRadiusDp = 999f,
        showBorders = false,
        useMonoMeta = false,
        useSerifHeadings = true,
    )

    fun defaultPalette(visualStyle: String, isDark: Boolean): WidgetPalette {
        val warm = visualStyle.equals("warm", ignoreCase = true) ||
            visualStyle.equals("warmEditorial", ignoreCase = true)
        return when {
            warm && isDark -> warmDark
            warm -> warmLight
            isDark -> slateDark
            else -> slateLight
        }
    }

    fun isSystemDark(context: Context): Boolean {
        val mode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return mode == Configuration.UI_MODE_NIGHT_YES
    }

    private fun optColorInt(obj: JSONObject?, key: String, fallback: Int): Int {
        if (obj == null || !obj.has(key) || obj.isNull(key)) return fallback
        return try {
            obj.getLong(key).toInt()
        } catch (_: Throwable) {
            fallback
        }
    }

    fun resolve(context: Context, overridePalette: WidgetPalette? = null): WidgetPalette {
        if (overridePalette != null) return overridePalette
        val raw = TetraWidgetStore.getThemeConfigJson(context)
        val styleRaw = raw?.optString("visual_style", "slate")?.trim()?.lowercase() ?: "slate"
        val style = if (styleRaw == "warm" || styleRaw == "warmeditorial") "warm" else "slate"
        val themeMode = raw?.optString("theme_mode", "system")?.trim()?.lowercase() ?: "system"
        val isDark = when (themeMode) {
            "dark" -> true
            "light" -> false
            else -> isSystemDark(context)
        }
        val base = defaultPalette(style, isDark)
        if (raw == null) return base

        val sub = raw.optJSONObject(if (isDark) "dark" else "light")
        return base.copy(
            canvasBg = optColorInt(sub, "canvas_bg", base.canvasBg),
            cardBg = optColorInt(sub, "card_bg", base.cardBg),
            fillBg = optColorInt(sub, "fill_bg", base.fillBg),
            hairline = optColorInt(sub, "hairline", base.hairline),
            structuralBorder = optColorInt(sub, "structural_border", base.structuralBorder),
            borderStrong = optColorInt(sub, "border_strong", base.borderStrong),
            textPrimary = optColorInt(sub, "text_primary", base.textPrimary),
            textSecondary = optColorInt(sub, "text_secondary", base.textSecondary),
            textTertiary = optColorInt(sub, "text_tertiary", base.textTertiary),
            accent = optColorInt(sub, "accent", base.accent),
            accentSoft = optColorInt(sub, "accent_soft", base.accentSoft),
            onAccent = optColorInt(sub, "on_accent", base.onAccent),
            link = optColorInt(sub, "link", base.link),
            onlineDot = optColorInt(sub, "online_dot", base.onlineDot),
            runningDot = optColorInt(sub, "running_dot", base.runningDot),
            warnDot = optColorInt(sub, "warn_dot", base.warnDot),
            offlineDot = optColorInt(sub, "offline_dot", base.offlineDot),
            outerRadiusDp = raw.optDouble("outer_radius_dp", base.outerRadiusDp.toDouble()).toFloat(),
            cardRadiusDp = raw.optDouble("card_radius_dp", base.cardRadiusDp.toDouble()).toFloat(),
            pillRadiusDp = raw.optDouble("pill_radius_dp", base.pillRadiusDp.toDouble()).toFloat(),
            showBorders = raw.optBoolean("show_borders", base.showBorders),
            useMonoMeta = raw.optBoolean("use_mono_meta", base.useMonoMeta),
            useSerifHeadings = raw.optBoolean("use_serif_headings", base.useSerifHeadings),
        )
    }

    /**
     * Resolves the effective clock font ID for clock digits ONLY.
     * - `"pixel"` (default) -> `"pixel"` (DotGothic16 dot-matrix on clock digits only)
     * - `"follow_theme"` -> `"dmserif"` in Warm, `"space"` in Slate
     * - explicit font IDs -> passed through verbatim
     */
    fun resolveClockFontId(rawClockFont: String, palette: WidgetPalette): String {
        val clean = rawClockFont.trim().lowercase().ifEmpty { "pixel" }
        return when (clean) {
            "follow_theme" -> if (palette.isWarm) "dmserif" else "space"
            "pixel", "outfit", "barlow", "dmserif", "space", "quicksand" -> clean
            else -> "pixel"
        }
    }
}
