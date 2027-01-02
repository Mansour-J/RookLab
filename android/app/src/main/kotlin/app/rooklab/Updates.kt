package app.rooklab

import android.app.Activity
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.zip.ZipFile
import kotlin.concurrent.thread

/**
 * Hands a new version of the app to Android, which asks the user and installs it. The other side is in
 * lib/updates/android_installer.dart.
 */
class Updates(private val activity: Activity) {
    /** Android's question that is open, and whom to tell the answer. */
    private var session = NO_SESSION
    private var waiting: MethodChannel.Result? = null

    fun listen(messenger: BinaryMessenger) {
        MethodChannel(messenger, "app.rooklab/updates").setMethodCallHandler { call, result ->
            when (call.method) {
                "describe" -> inBackground(result) {
                    mapOf("installer" to installer(), "processors" to processors())
                }
                "check" -> inBackground(result) {
                    isNewVersion(call.argument("path")!!, call.argument("version")!!)
                }
                "install" -> install(File(call.argument<String>("path")!!), result)
                "open" -> result.success(open(call.argument("address")!!))
                else -> result.notImplemented()
            }
        }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        thread {
            val answer = runCatching(work)
            activity.runOnUiThread {
                answer.fold(
                    { result.success(it) },
                    { result.error("failed", it.message, null) },
                )
            }
        }
    }

    /** The app that has installed this one. */
    private fun installer(): String? {
        val packages = activity.packageManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            return packages.getInstallSourceInfo(activity.packageName).installingPackageName
        }
        @Suppress("DEPRECATION")
        return packages.getInstallerPackageName(activity.packageName)
    }

    /** The kinds of processors that this app has code for, by the folders in its package. */
    private fun processors(): List<String> =
        ZipFile(activity.applicationInfo.sourceDir).use { zip ->
            zip.entries().asSequence()
                .map { it.name.split('/') }
                .filter { it.size == 3 && it[0] == "lib" }
                .map { it[1] }
                .distinct()
                .toList()
        }

    /** Whether the file is this app, in that [version], and newer. Android checks who has signed it. */
    private fun isNewVersion(path: String, version: String): Boolean {
        val packages = activity.packageManager
        val next = packages.getPackageArchiveInfo(path, 0) ?: return false
        return next.packageName == activity.packageName &&
            next.versionName == version &&
            numberOf(next) > numberOf(packages.getPackageInfo(activity.packageName, 0))
    }

    private fun numberOf(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }

    private fun install(file: File, result: MethodChannel.Result) {
        val installer = activity.packageManager.packageInstaller
        // The user has turned away from the last question.
        if (session != NO_SESSION) runCatching { installer.abandonSession(session) }
        session = NO_SESSION
        finish { it.success(false) }
        waiting = result
        current = this
        thread {
            val failure = runCatching {
                val parameters =
                    PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                parameters.setAppPackageName(activity.packageName)
                parameters.setSize(file.length())
                val id = installer.createSession(parameters)
                installer.openSession(id).use { session ->
                    session.openWrite("RookLab.apk", 0, file.length()).use { out ->
                        file.inputStream().use { it.copyTo(out) }
                        session.fsync(out)
                    }
                    activity.runOnUiThread { this.session = id }
                    session.commit(answerTo(id).intentSender)
                }
            }.exceptionOrNull() ?: return@thread
            activity.runOnUiThread { finish { it.error("failed", failure.message, null) } }
        }
    }

    /** Android adds its answer to this, so it must be possible to change it. It can only reach this app. */
    private fun answerTo(id: Int): PendingIntent {
        val mutable =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        return PendingIntent.getBroadcast(
            activity,
            id,
            Intent(activity, InstallReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        )
    }

    fun onAnswer(answer: Intent) {
        // The answer to a question that was replaced by another one.
        if (answer.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, NO_SESSION) != session) return
        val status = answer.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val question = answer.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                try {
                    activity.startActivity(question!!)
                } catch (error: RuntimeException) {
                    finish { it.error("failed", error.message, null) }
                }
            }
            // Usually this app has ended by then.
            PackageInstaller.STATUS_SUCCESS -> finish { it.success(true) }
            PackageInstaller.STATUS_FAILURE_ABORTED -> finish { it.success(false) }
            else -> {
                val reason = answer.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                finish { it.error(nameOf(status), reason, null) }
            }
        }
    }

    /** The other side has a problem for each. */
    private fun nameOf(status: Int): String = when (status) {
        PackageInstaller.STATUS_FAILURE_BLOCKED -> "blocked"
        PackageInstaller.STATUS_FAILURE_CONFLICT -> "conflict"
        PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "incompatible"
        PackageInstaller.STATUS_FAILURE_INVALID -> "invalid"
        PackageInstaller.STATUS_FAILURE_STORAGE -> "storage"
        else -> "refused"
    }

    private fun finish(tell: (MethodChannel.Result) -> Unit) {
        val result = waiting ?: return
        waiting = null
        tell(result)
    }

    private fun open(address: String): Boolean =
        try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(address)))
            true
        } catch (error: ActivityNotFoundException) {
            false
        }

    companion object {
        private const val NO_SESSION = -1

        /** The one that has asked Android last. */
        var current: Updates? = null
            private set
    }
}

/** Gets the answers of Android. Android may start the new version only for this, and then nobody waits. */
class InstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Updates.current?.onAnswer(intent)
    }
}
