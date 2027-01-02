package app.rooklab

import android.app.Activity
import android.app.ActivityManager
import android.app.ActivityManager.RunningAppProcessInfo
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.InputStream
import kotlin.concurrent.thread

/** Says how the app has crashed before this start of it. The other side is in lib/app/past_run.dart. */
class Crashes(private val activity: Activity) {
    fun listen(messenger: BinaryMessenger) {
        MethodChannel(messenger, "app.rooklab/crashes").setMethodCallHandler { call, result ->
            if (call.method != "read") return@setMethodCallHandler result.notImplemented()
            val since = call.argument<Number>("since")!!.toLong()
            thread {
                val answer = runCatching {
                    mapOf("system" to Build.VERSION.RELEASE, "crashes" to read(since))
                }
                activity.runOnUiThread {
                    answer.fold(
                        { result.success(it) },
                        { result.error("failed", it.message, null) },
                    )
                }
            }
        }
    }

    private fun read(since: Long): List<Map<String, Any?>> {
        val ours = readNote(activity).filter { it["time"] as Long > since }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return ours
        val manager = activity.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val ends = manager.getHistoricalProcessExitReasons(null, 0, MOST_ENDS)
            .filter { it.timestamp > since }
        return ours + ends.mapNotNull { end ->
            val kind = when (end.reason) {
                // Android does not say more about this one, but the note does.
                ApplicationExitInfo.REASON_CRASH -> if (ours.isEmpty()) "unknown" else null
                ApplicationExitInfo.REASON_CRASH_NATIVE -> "native"
                ApplicationExitInfo.REASON_ANR -> "no_answer"
                ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "start"
                ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "greedy"
                // In the background, that is how Android works.
                ApplicationExitInfo.REASON_LOW_MEMORY ->
                    if (end.importance == RunningAppProcessInfo.IMPORTANCE_FOREGROUND) "no_memory" else null
                // The user has closed it, there is a new version, and so on.
                else -> null
            } ?: return@mapNotNull null
            mapOf(
                "kind" to kind,
                "time" to end.timestamp,
                "status" to end.status,
                "trace" to runCatching { end.traceInputStream?.use { readSome(it) } }.getOrNull(),
            )
        }
    }

    /** All of it, or nothing if that is too much. */
    private fun readSome(stream: InputStream): ByteArray? {
        val bytes = stream.readBytes()
        return if (bytes.size <= LONGEST_TRACE) bytes else null
    }

    companion object {
        private const val MOST_ENDS = 10
        private const val LONGEST_TRACE = 8 * 1024 * 1024
        private const val MOST_FRAMES = 50
        private var isWatching = false

        private fun noteIn(context: Context) = File(context.noBackupFilesDir, "crash.json")

        /**
         * Notes what crashes the app, before it does. Android shows it in its own list only from version 11 on, and
         * never says where it was. The text of the error is left out, because it can have anything in it.
         */
        fun watch(context: Context) {
            if (isWatching) return
            isWatching = true
            val app = context.applicationContext
            val before = Thread.getDefaultUncaughtExceptionHandler()
            Thread.setDefaultUncaughtExceptionHandler { thread, error ->
                runCatching { noteIn(app).writeText(describe(error).toString()) }
                before?.uncaughtException(thread, error)
            }
        }

        private fun describe(error: Throwable): JSONObject {
            // The first cause is what matters. An error can also be the cause of itself.
            val cause = generateSequence(error) { it.cause }.take(20).last()
            val frames = cause.stackTrace.take(MOST_FRAMES).map {
                JSONArray(listOf("${it.className}.${it.methodName}", it.fileName, it.lineNumber))
            }
            return JSONObject()
                .put("time", System.currentTimeMillis())
                .put("type", cause.javaClass.name)
                .put("frames", JSONArray(frames))
        }

        /** What was noted, which is then forgotten. */
        private fun readNote(context: Context): List<Map<String, Any?>> {
            val file = noteIn(context)
            if (!file.exists()) return emptyList()
            val text = file.readText()
            file.delete()
            return runCatching {
                val note = JSONObject(text)
                val frames = note.getJSONArray("frames")
                listOf(
                    mapOf(
                        "kind" to "kotlin",
                        "time" to note.getLong("time"),
                        "type" to note.getString("type"),
                        "frames" to List(frames.length()) { index ->
                            val frame = frames.getJSONArray(index)
                            val name = if (frame.isNull(1)) null else frame.getString(1)
                            listOf(frame.getString(0), name, frame.getInt(2))
                        },
                    ),
                )
            }.getOrDefault(emptyList())
        }
    }
}
