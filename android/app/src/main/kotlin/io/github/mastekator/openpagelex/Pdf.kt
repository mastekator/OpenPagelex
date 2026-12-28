package io.github.mastekator.openpagelex

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors
import kotlin.concurrent.thread
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Reads the PDFs that the user chooses, where they are if possible. Failures go to the app only as
 * codes: the texts of the system may have the name of the file in them.
 */
class Pdf(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val REQUEST = 185

        /** PdfRenderer keeps about 0.5 MB of every page it has drawn until it is closed. */
        private const val PAGES_PER_RENDERER = 50

        /** The storage of the phone itself. Any other provider may have to load the file. */
        private val phone = setOf(
            "com.android.externalstorage.documents",
            "com.android.providers.downloads.documents",
            "com.android.providers.media.documents",
        )
    }

    private class Problem(val code: String) : Exception()

    /** What a file is read from. [copy] is made if [descriptor] of the original cannot seek. */
    private class Source(val descriptor: ParcelFileDescriptor, val copy: File?) {
        fun release() {
            descriptor.close()
            copy?.delete()
        }
    }

    private class Opening(val signal: CancellationSignal, val result: MethodChannel.Result)

    private class PdfFile(val uri: Uri) {
        val isInCloud = uri.authority !in phone

        /** Only for the main thread. */
        var opening: Opening? = null

        // Only for the queue.
        var source: Source? = null
        var renderer: PdfRenderer? = null
        var drawn = 0

        fun release() {
            renderer?.close()
            renderer = null
            source?.release()
            source = null
        }

        fun renderer(): PdfRenderer {
            if (drawn == PAGES_PER_RENDERER) {
                renderer?.close()
                renderer = null
            }
            renderer?.let { return it }
            // The renderer closes the descriptor that it gets.
            val descriptor = (source ?: throw Problem("cannotOpen")).descriptor.dup()
            try {
                return PdfRenderer(descriptor).also {
                    renderer = it
                    drawn = 0
                }
            } catch (e: Exception) {
                descriptor.close()
                // It says so also about other protection that it does not know.
                throw if (e is SecurityException) Problem("password") else e
            }
        }
    }

    private val resolver = activity.applicationContext.contentResolver
    private val copies = File(activity.applicationContext.cacheDir, "pdf")
    private val main = Handler(Looper.getMainLooper())

    /** All the work with open files. Loading is not here: a cloud that hangs would stop everything. */
    private val queue = Executors.newSingleThreadExecutor()
    private var picking: MethodChannel.Result? = null
    private val files = mutableMapOf<Int, PdfFile>()
    private var lastId = 0

    init {
        MethodChannel(messenger, "openpagelex/pdf").setMethodCallHandler(::handle)
    }

    fun close() {
        files.keys.toList().forEach(::close)
        queue.shutdown()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "pick") return pick(result)
        val id = call.argument<Int>("id")
        val file = files[id] ?: return result.error("cannotOpen", null, null)
        when (call.method) {
            "open" -> open(file, result)
            "close" -> {
                close(id!!)
                result.success(null)
            }
            "thumbnail" -> run(result) {
                jpeg(file, call.argument("page")!!, call.argument("width")!!, call.argument("height")!!, 80)
            }
            "save" -> run(result) {
                val side = call.argument<Int>("side")!!
                val jpeg = jpeg(file, call.argument("page")!!, side, side, 95)
                FileOutputStream(call.argument<String>("path")!!).use { it.write(jpeg) }
                null
            }
            else -> result.notImplemented()
        }
    }

    private fun pick(result: MethodChannel.Result) {
        if (picking != null) return result.success(null)
        try {
            activity.startActivityForResult(
                Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("application/pdf"),
                REQUEST,
            )
            picking = result
        } catch (_: ActivityNotFoundException) {
            result.error("cannotOpen", null, null)
        }
    }

    /** [uri] is null if the user chose nothing. */
    fun onPicked(uri: Uri?) {
        val result = picking ?: return
        picking = null
        if (uri == null) return result.success(null)
        val id = ++lastId
        val file = PdfFile(uri)
        files[id] = file
        // A provider may be slow to tell even the name.
        thread {
            val name = name(uri)
            main.post {
                result.success(mapOf("id" to id, "name" to name, "isInCloud" to file.isInCloud))
            }
        }
    }

    private fun name(uri: Uri): String =
        try {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            }
        } catch (_: Exception) {
            // Whatever another app throws.
            null
        } ?: "PDF"

    private fun open(file: PdfFile, result: MethodChannel.Result) {
        if (file.opening != null) return result.error("cannotOpen", null, null)
        val opening = Opening(CancellationSignal(), result)
        file.opening = opening
        thread {
            val loaded = runCatching { load(file.uri, opening.signal) }
            main.post {
                // Closed meanwhile.
                if (file.opening != opening) {
                    loaded.getOrNull()?.release()
                    return@post
                }
                run(object : MethodChannel.Result {
                    override fun success(answer: Any?) = end { it.success(answer) }
                    override fun error(code: String, message: String?, details: Any?) =
                        end { it.error(code, null, null) }
                    override fun notImplemented() = end { it.notImplemented() }

                    private fun end(answer: (MethodChannel.Result) -> Unit) {
                        if (file.opening != opening) return
                        file.opening = null
                        answer(result)
                    }
                }) {
                    file.source = loaded.getOrElse {
                        throw if (isNoSpace(it)) it else Problem(if (file.isInCloud) "cannotLoad" else "cannotOpen")
                    }
                    try {
                        file.renderer().pageCount.also { if (it == 0) throw Problem("cannotOpen") }
                    } catch (e: Exception) {
                        file.release()
                        throw e
                    }
                }
            }
        }
    }

    private fun load(uri: Uri, signal: CancellationSignal): Source {
        val original = resolver.openFileDescriptor(uri, "r", signal) ?: throw Problem("cannotLoad")
        try {
            Os.lseek(original.fileDescriptor, 0, OsConstants.SEEK_SET)
            return Source(original, null)
        } catch (_: ErrnoException) {
            // PdfRenderer jumps over the file, and this one can only be read from start to end.
        }
        ParcelFileDescriptor.AutoCloseInputStream(original).use { from ->
            copies.mkdirs()
            // Its own name: a cancelled loading must not touch the next one.
            val copy = File.createTempFile("copy", ".pdf", copies)
            try {
                copy.outputStream().use { to ->
                    val part = ByteArray(1 shl 16)
                    while (true) {
                        val size = from.read(part)
                        signal.throwIfCanceled()
                        if (size < 0) break
                        to.write(part, 0, size)
                    }
                }
                return Source(ParcelFileDescriptor.open(copy, ParcelFileDescriptor.MODE_READ_ONLY), copy)
            } catch (e: Exception) {
                copy.delete()
                throw e
            }
        }
    }

    private fun close(id: Int) {
        val file = files.remove(id) ?: return
        val opening = file.opening
        file.opening = null
        opening?.signal?.cancel()
        opening?.result?.success(null)
        queue.execute(file::release)
    }

    /** The page as it is turned in the file, on white, as large as fits. */
    private fun jpeg(file: PdfFile, number: Int, width: Int, height: Int, quality: Int): ByteArray {
        val bitmap = file.renderer().openPage(number).use { page ->
            file.drawn++
            val scale = min(width.toFloat() / page.width, height.toFloat() / page.height)
            val bitmap = Bitmap.createBitmap(
                max(1, (page.width * scale).roundToInt()),
                max(1, (page.height * scale).roundToInt()),
                Bitmap.Config.ARGB_8888,
            )
            bitmap.eraseColor(Color.WHITE)
            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
            bitmap
        }
        // Not right into the file: it would not say that there is no space.
        val jpeg = ByteArrayOutputStream()
        val isDone = bitmap.compress(Bitmap.CompressFormat.JPEG, quality, jpeg)
        bitmap.recycle()
        if (!isDone) throw Problem("cannotOpen")
        return jpeg.toByteArray()
    }

    /** Does the work in the queue and answers on the main thread. */
    private fun run(result: MethodChannel.Result, work: () -> Any?) = queue.execute {
        val answer = runCatching(work)
        main.post {
            answer.fold(result::success) {
                val code = if (isNoSpace(it)) "noSpace" else (it as? Problem)?.code ?: "cannotOpen"
                result.error(code, null, null)
            }
        }
    }

    private fun isNoSpace(error: Throwable): Boolean =
        generateSequence(error) { it.cause }.any { it is ErrnoException && it.errno == OsConstants.ENOSPC }
}
