package it.dreg.dreg_client

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/** "Today": the lessons of today, or of the next school day. */
class TodayWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) = WidgetRenderer.render(context, appWidgetManager, appWidgetIds, widgetData, "today", "calendar")
}

/** "Upcoming": open homework and tests of the next three school days. */
class UpcomingWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) = WidgetRenderer.render(context, appWidgetManager, appWidgetIds, widgetData, "upcoming", "dashboard")
}

/**
 * Draws a widget from the JSON the app saved under a key: title, rows
 * (lead, leadSub, title, subtitle, accent), the text for no rows, and a
 * footer. All texts come formatted from the app; nothing here talks to the
 * network.
 */
object WidgetRenderer {
    private const val MAX_ROWS = 10

    fun render(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
        data: SharedPreferences,
        key: String,
        page: String,
    ) {
        val json = data.getString(key, null)?.let { runCatching { JSONObject(it) }.getOrNull() }
        val fallback = context.getString(R.string.widget_open_app)
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.dreg_widget)
            views.setTextViewText(R.id.widget_title, json.text("title") ?: context.getString(R.string.app_name_short))
            views.removeAllViews(R.id.widget_rows)
            val rows = json?.optJSONArray("rows")
            val count = minOf(rows?.length() ?: 0, MAX_ROWS)
            for (i in 0 until count) {
                val r = rows?.optJSONObject(i) ?: continue
                val row = RemoteViews(context.packageName, R.layout.dreg_widget_row)
                row.setTextViewText(R.id.row_lead, r.text("lead") ?: "")
                row.setOptional(R.id.row_lead_sub, r.text("leadSub"))
                row.setTextViewText(R.id.row_title, r.text("title") ?: "")
                row.setOptional(R.id.row_subtitle, r.text("subtitle"))
                if (r.optBoolean("accent")) {
                    row.setTextColor(R.id.row_lead, context.getColor(R.color.widget_accent))
                }
                views.addView(R.id.widget_rows, row)
            }
            views.setTextViewText(R.id.widget_empty, json.text("empty") ?: fallback)
            views.setViewVisibility(R.id.widget_empty, if (count == 0) View.VISIBLE else View.GONE)
            views.setOptional(R.id.widget_footer, json.text("footer"))
            views.setOnClickPendingIntent(
                R.id.widget_root,
                HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("dregclient://open/$page"),
                ),
            )
            manager.updateAppWidget(id, views)
        }
    }

    /** A string field, or null when missing, JSON null or empty. */
    private fun JSONObject?.text(name: String): String? =
        this?.takeIf { it.has(name) && !it.isNull(name) }?.optString(name)?.takeIf { it.isNotEmpty() }

    private fun RemoteViews.setOptional(viewId: Int, text: String?) {
        setTextViewText(viewId, text ?: "")
        setViewVisibility(viewId, if (text == null) View.GONE else View.VISIBLE)
    }
}
