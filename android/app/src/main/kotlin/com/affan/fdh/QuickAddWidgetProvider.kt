package com.affan.fdh

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/// Home screen widget for Quick Add.
///
/// A single tap opens the app straight into the Quick Add measurement
/// screen through the `fdh://quick-add` deep link. The label under the
/// button shows how many orders are still waiting to sync, or a plain
/// hint when there is nothing pending.
///
/// The widget only exists while the app is installed, because Android
/// removes widgets of uninstalled apps. So the "app not installed" case
/// needs no runtime fallback here: the PendingIntent below always targets
/// this app's own MainActivity. A tap that cannot be delivered is handled
/// on the Dart side, where an unrecognised link shows a visible message
/// instead of failing silently.
class QuickAddWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.quick_add_widget).apply {
                // Whole widget tap opens Quick Add in the app.
                val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("fdh://quick-add"),
                )
                setOnClickPendingIntent(R.id.widget_container, pendingIntent)

                // Pending orders label, pushed from Dart after each save.
                val pending = readPendingCount(widgetData)
                val label = if (pending > 0) {
                    "$pending order${if (pending == 1) "" else "s"} waiting to sync"
                } else {
                    "Tap to add an order"
                }
                setTextViewText(R.id.widget_label, label)
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun readPendingCount(widgetData: SharedPreferences): Int {
        // saveWidgetData stores ints as ints, but read defensively in case
        // an older build wrote the value as a string.
        if (widgetData.contains("pending_orders")) {
            try {
                return widgetData.getInt("pending_orders", 0)
            } catch (_: ClassCastException) {
                return widgetData.getString("pending_orders", null)?.toIntOrNull() ?: 0
            }
        }
        return 0
    }
}
