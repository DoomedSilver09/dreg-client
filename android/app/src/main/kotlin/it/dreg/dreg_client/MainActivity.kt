package it.dreg.dreg_client

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FragmentActivity: needed by local_auth (app lock).
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Battery optimisation check and a shortcut to the app's settings
        // (lib/core/system_settings.dart). Needs no permission.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dreg/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "batteryOptimized" -> {
                        val power = getSystemService(POWER_SERVICE) as PowerManager
                        result.success(!power.isIgnoringBatteryOptimizations(packageName))
                    }
                    "openAppSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                        result.success(null)
                    }
                    "installApk" -> result.success(installApk(call.argument<String>("path")))
                    // Phone calendar sync (lib/features/calendar/phone_calendar.dart).
                    "calendarPermission" -> {
                        if (hasCalendar()) {
                            result.success(true)
                        } else {
                            pendingPermission?.success(false)
                            pendingPermission = result
                            requestPermissions(calendarPermissions, CALENDAR_REQUEST)
                        }
                    }
                    "calendarSync" -> result.success(
                        syncCalendar(
                            call.argument<List<Map<String, Any?>>>("events") ?: emptyList(),
                            call.argument<String>("name") ?: "dreg-client",
                        ),
                    )
                    "calendarRemove" -> {
                        if (hasCalendar()) {
                            findCalendar()?.let {
                                contentResolver.delete(
                                    asSyncAdapter(ContentUris.withAppendedId(Calendars.CONTENT_URI, it)),
                                    null,
                                    null,
                                )
                            }
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private var pendingPermission: MethodChannel.Result? = null
    private val calendarPermissions =
        arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)

    private fun hasCalendar() = calendarPermissions.all {
        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == CALENDAR_REQUEST) {
            pendingPermission?.success(hasCalendar())
            pendingPermission = null
        }
    }

    // The app's own local calendar: written as its "sync adapter", so it
    // needs no account and is read-only in calendar apps.
    private fun asSyncAdapter(uri: Uri): Uri = uri.buildUpon()
        .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        .appendQueryParameter(Calendars.ACCOUNT_NAME, CALENDAR_ACCOUNT)
        .appendQueryParameter(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
        .build()

    private fun findCalendar(): Long? {
        contentResolver.query(
            Calendars.CONTENT_URI,
            arrayOf(Calendars._ID),
            "${Calendars.ACCOUNT_NAME}=? AND ${Calendars.ACCOUNT_TYPE}=?",
            arrayOf(CALENDAR_ACCOUNT, CalendarContract.ACCOUNT_TYPE_LOCAL),
            null,
        )?.use { if (it.moveToFirst()) return it.getLong(0) }
        return null
    }

    private fun createCalendar(name: String): Long? {
        val values = ContentValues().apply {
            put(Calendars.ACCOUNT_NAME, CALENDAR_ACCOUNT)
            put(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(Calendars.NAME, CALENDAR_ACCOUNT)
            put(Calendars.CALENDAR_DISPLAY_NAME, name)
            put(Calendars.CALENDAR_COLOR, 0xFF2E7D6B.toInt())
            put(Calendars.CALENDAR_ACCESS_LEVEL, Calendars.CAL_ACCESS_READ)
            put(Calendars.OWNER_ACCOUNT, CALENDAR_ACCOUNT)
            put(Calendars.VISIBLE, 1)
            put(Calendars.SYNC_EVENTS, 1)
            put(Calendars.CALENDAR_TIME_ZONE, "UTC")
        }
        return contentResolver.insert(asSyncAdapter(Calendars.CONTENT_URI), values)
            ?.let { ContentUris.parseId(it) }
    }

    /** Replaces all events of the app's calendar with [events] (all-day). */
    private fun syncCalendar(events: List<Map<String, Any?>>, name: String): String {
        if (!hasCalendar()) return "needsPermission"
        return try {
            val calendar = findCalendar() ?: createCalendar(name) ?: return "failed"
            contentResolver.delete(
                asSyncAdapter(Events.CONTENT_URI),
                "${Events.CALENDAR_ID}=?",
                arrayOf(calendar.toString()),
            )
            for (e in events) {
                val start = (e["start"] as? Number)?.toLong() ?: continue
                val values = ContentValues().apply {
                    put(Events.CALENDAR_ID, calendar)
                    put(Events.TITLE, e["title"] as? String ?: "")
                    put(Events.DESCRIPTION, e["description"] as? String)
                    put(Events.DTSTART, start)
                    put(Events.DTEND, start + 86_400_000L)
                    put(Events.ALL_DAY, 1)
                    put(Events.EVENT_TIMEZONE, "UTC")
                }
                contentResolver.insert(asSyncAdapter(Events.CONTENT_URI), values)
            }
            "ok"
        } catch (e: Exception) {
            "failed"
        }
    }

    /** Opens Android's installer for a downloaded update (see ApkUpdater). */
    private fun installApk(path: String?): String {
        val file = File(path ?: return "failed")
        if (!file.exists()) return "failed"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            return "needsPermission"
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
        val apk = packageManager.getPackageArchiveInfo(file.path, flags)
        if (apk != null && apk.packageName != packageName) return "failed"
        val theirs = signers(apk)
        val mine = signers(packageManager.getPackageInfo(packageName, flags))
        // Unknown signers: let the installer decide.
        if (theirs.isNotEmpty() && mine.isNotEmpty() && theirs != mine) {
            return "signatureMismatch"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        return "started"
    }

    private fun signers(info: PackageInfo?): Set<String> {
        if (info == null) return emptySet()
        val sigs = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else {
            @Suppress("DEPRECATION")
            info.signatures
        }
        return sigs?.map { it.toCharsString() }?.toSet() ?: emptySet()
    }
}

private const val CALENDAR_REQUEST = 4201
private const val CALENDAR_ACCOUNT = "dreg-client"
