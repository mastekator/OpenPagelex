package io.github.mastekator.openpagelex

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voice: SystemVoice? = null
    private var pdf: Pdf? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        voice = SystemVoice(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        pdf = Pdf(this, flutterEngine.dartExecutor.binaryMessenger)
        Haptics(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "openpagelex/open_url")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") return@setMethodCallHandler result.notImplemented()
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "openpagelex/screen")
            .setMethodCallHandler { call, result ->
                if (call.method != "keepOn") return@setMethodCallHandler result.notImplemented()
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.arguments as Boolean) window.addFlags(flag) else window.clearFlags(flag)
                result.success(null)
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voice?.close()
        pdf?.close()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    // The other results belong to the camera, the gallery and the backup.
    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == Pdf.REQUEST) pdf?.onPicked(data?.data)
        else super.onActivityResult(requestCode, resultCode, data)
    }

    // Back on a tab minimizes the app; the default finishes the activity on Android 11 and older.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)
}
