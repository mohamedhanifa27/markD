package com.autobunk.seventyfive

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class AutoBunkWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val overallPct = widgetData.getString("overall_percentage", "--.-%") ?: "--.-%"
        val isAboveTarget = widgetData.getBoolean("is_above_target", true)
        val pctTier = widgetData.getString(
            "pct_status",
            if (isAboveTarget) "safe" else "danger",
        ) ?: "safe"
        val safeBunksLeft = widgetData.getString(
            "safe_bunks_left",
            "Setup semester in markD",
        ) ?: "Setup semester in markD"
        val activeSlot = widgetData.getString(
            "active_slot_label",
            "IDLE • NO TIMETABLE",
        ) ?: "IDLE • NO TIMETABLE"
        val nextDeadline = widgetData.getString(
            "next_deadline_label",
            "Open markD",
        ) ?: "Open markD"

        val pctColor = when (pctTier) {
            "danger" -> Color.parseColor("#FF453A")
            "warn" -> Color.parseColor("#FF9F0A")
            else -> Color.parseColor("#30D158")
        }

        val launchIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
        )
        val bunkIntent = HomeWidgetBackgroundIntent.getBroadcast(
            context,
            Uri.parse("markd://bunk_now"),
        )

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.autobunk_widget).apply {
                setTextViewText(R.id.tv_overall_percentage, overallPct)
                setTextColor(R.id.tv_overall_percentage, pctColor)
                setTextViewText(R.id.tv_safe_bunks_left, safeBunksLeft)
                setTextViewText(R.id.tv_active_slot, activeSlot)
                setTextViewText(R.id.tv_next_deadline, nextDeadline)
                setOnClickPendingIntent(R.id.widget_root, launchIntent)
                setOnClickPendingIntent(R.id.btn_bunk_now, bunkIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
