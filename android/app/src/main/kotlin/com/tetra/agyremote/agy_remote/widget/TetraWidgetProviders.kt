package com.tetra.agyremote.agy_remote.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews
import java.util.concurrent.Executors

abstract class BaseTetraWidgetProvider : AppWidgetProvider() {
    abstract fun buildViews(context: Context, options: Bundle?): RemoteViews

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        scheduleNextMinuteTickIfNeeded(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        scheduleNextMinuteTickIfNeeded(context)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, options))
        }
        scheduleNextMinuteTickIfNeeded(context)
        // Trigger background sync when cache is stale (> 5 min)
        val ageMs = System.currentTimeMillis() - TetraWidgetStore.getUpdatedAtMs(context)
        if (!TetraWidgetSyncClient.isRefreshing && ageMs > 5 * 60 * 1000L && TetraWidgetStore.getAuth(context).isValid) {
            val pending = try {
                goAsync()
            } catch (_: Throwable) {
                null
            }
            TetraWidgetSyncClient.refreshAsync(context) {
                try {
                    pending?.finish()
                } catch (_: Throwable) {
                }
            }
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, newOptions))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            TetraWidgetStore.ACTION_WIDGET_REFRESH -> {
                val pending = goAsync()
                TetraWidgetSyncClient.refreshAsync(context) {
                    try {
                        pending.finish()
                    } catch (_: Exception) {
                    }
                }
            }
            TetraWidgetStore.ACTION_CLOCK_TICK -> {
                val appCtx = context.applicationContext
                val pending = try {
                    goAsync()
                } catch (_: Throwable) {
                    null
                }
                clockTickExecutor.execute {
                    try {
                        val mgr = AppWidgetManager.getInstance(appCtx)
                        val providers = arrayOf(
                            TetraDashboardWidgetProvider::class.java to { ctx: Context, opt: Bundle? ->
                                TetraWidgetRenderer.buildDashboardViews(ctx, opt)
                            },
                            TetraClockWidgetProvider::class.java to { ctx: Context, _: Bundle? ->
                                TetraWidgetRenderer.buildClockViews(ctx)
                            },
                            TetraCompactClockWidgetProvider::class.java to { ctx: Context, _: Bundle? ->
                                TetraWidgetRenderer.buildCompactClockViews(ctx)
                            },
                        )
                        for ((cls, builder) in providers) {
                            val ids = mgr.getAppWidgetIds(ComponentName(appCtx, cls))
                            for (id in ids) {
                                try {
                                    val opt = mgr.getAppWidgetOptions(id)
                                    mgr.updateAppWidget(id, builder(appCtx, opt))
                                } catch (_: Throwable) {
                                }
                            }
                        }
                        scheduleNextMinuteTickIfNeeded(appCtx)
                    } finally {
                        try {
                            pending?.finish()
                        } catch (_: Throwable) {
                        }
                    }
                }
            }
        }
    }

    companion object {
        private val clockTickExecutor = Executors.newSingleThreadExecutor()
        private fun tickPendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, TetraDashboardWidgetProvider::class.java).apply {
                action = TetraWidgetStore.ACTION_CLOCK_TICK
            }
            return PendingIntent.getBroadcast(
                context,
                9101,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        fun scheduleNextMinuteTickIfNeeded(context: Context) {
            val appCtx = context.applicationContext
            val alarmMgr = appCtx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val mgr = AppWidgetManager.getInstance(appCtx)
            val hasClockWidgets =
                mgr.getAppWidgetIds(ComponentName(appCtx, TetraDashboardWidgetProvider::class.java)).isNotEmpty() ||
                    mgr.getAppWidgetIds(ComponentName(appCtx, TetraClockWidgetProvider::class.java)).isNotEmpty() ||
                    mgr.getAppWidgetIds(ComponentName(appCtx, TetraCompactClockWidgetProvider::class.java)).isNotEmpty()
            val pi = tickPendingIntent(appCtx)
            if (!hasClockWidgets) {
                alarmMgr.cancel(pi)
                return
            }
            val nowMs = System.currentTimeMillis()
            val nextMinMs = ((nowMs / 60_000L) + 1L) * 60_000L + 150L
            alarmMgr.setAndAllowWhileIdle(AlarmManager.RTC, nextMinMs, pi)
        }
    }
}

class TetraDashboardWidgetProvider : BaseTetraWidgetProvider() {
    override fun buildViews(context: Context, options: Bundle?): RemoteViews =
        TetraWidgetRenderer.buildDashboardViews(context, options)
}

class TetraClockWidgetProvider : BaseTetraWidgetProvider() {
    override fun buildViews(context: Context, options: Bundle?): RemoteViews =
        TetraWidgetRenderer.buildClockViews(context)
}

class TetraCompactClockWidgetProvider : BaseTetraWidgetProvider() {
    override fun buildViews(context: Context, options: Bundle?): RemoteViews =
        TetraWidgetRenderer.buildCompactClockViews(context)
}

class TetraCalendarWidgetProvider : BaseTetraWidgetProvider() {
    override fun buildViews(context: Context, options: Bundle?): RemoteViews =
        TetraWidgetRenderer.buildCalendarViews(context)
}

class TetraStatusWidgetProvider : BaseTetraWidgetProvider() {
    override fun buildViews(context: Context, options: Bundle?): RemoteViews =
        TetraWidgetRenderer.buildStatusViews(context)
}
