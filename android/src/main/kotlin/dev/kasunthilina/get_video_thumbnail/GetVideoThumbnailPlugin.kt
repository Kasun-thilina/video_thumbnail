package dev.kasunthilina.get_video_thumbnail

import android.content.ContentResolver
import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.media.ThumbnailUtils
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.Size
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileDescriptor
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.util.LinkedList
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/** GetVideoThumbnailPlugin */
class GetVideoThumbnailPlugin : FlutterPlugin, MethodCallHandler {
    /// The MethodChannel that will the communication between Flutter and native Android
    ///
    /// This local reference serves to register the plugin with the Flutter Engine and unregister it
    /// when the Flutter Engine is detached from the Activity
    private lateinit var channel: MethodChannel
    private val TAG = "ThumbnailPlugin"

    private var context: Context? = null

    // Each running request holds a video decoder, so the others wait for their turn.
    private val executor = ThreadPoolExecutor(
        MAX_PARALLEL_REQUESTS,
        MAX_PARALLEL_REQUESTS,
        30L,
        TimeUnit.SECONDS,
        LinkedBlockingQueue()
    ).apply { allowCoreThreadTimeOut(true) }

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        channel = MethodChannel(
            flutterPluginBinding.binaryMessenger,
            "plugins.kasunthilina.dev/get_video_thumbnail"
        )
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        val method = call.method
        val args = call.arguments<Map<String, Any>>()
        val callId = args?.get("callId") as Int

        when (method) {
            "files" -> execute(callId, result) { processFiles(args) }

            "file" -> execute(callId, result) { processFile(args) }

            "data" -> execute(callId, result) { processData(args) }

            "frames" -> execute(callId, result) { processFrames(args) }

            "info" -> execute(callId, result) { processInfo(args) }

            "getPlatformVersion" -> {
                result.success("Android ${android.os.Build.VERSION.RELEASE}")
            }

            else -> result.notImplemented()
        }
    }

    /** Acknowledges the call, and runs [action], which sends the actual result later. */
    private fun execute(callId: Int, result: Result, action: () -> Unit) {
        result.success(true)
        executor.execute {
            try {
                action()
            } catch (e: Exception) {
                try {
                    onResult("result#error", callId, Log.getStackTraceString(e))
                } catch (e2: Exception) {
                    onResult("result#error", callId, e2.toString())
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        executor.queue.clear()
        executor.shutdown()
    }

    private fun processFiles(args: Map<String, Any>) {
        val callId = args["callId"] as Int
        val videos: List<String> = if (args["videos"] is List<*>) {
            (args["videos"] as? List<*>)
                ?.filterIsInstance<String>()
                ?: emptyList()
        } else {
            emptyList()
        }
        val headers = headersOf(args)
        val format = args["format"] as Int
        val maxh = args["maxh"] as Int
        val maxw = args["maxw"] as Int
        val timeMs = args["timeMs"] as Int
        val quality = args["quality"] as Int
        val fast = args["fast"] as Boolean
        val path = args["path"] as String?

        val results = LinkedList<Any>()
        for (video in videos) {
            try {
                results.add(
                    buildThumbnailFile(
                        video,
                        headers,
                        path,
                        format,
                        maxh,
                        maxw,
                        timeMs,
                        quality,
                        fast
                    )
                )
            } catch (e: IOException) {
                // A missing local file is skipped, the other thumbnails are still returned.
                continue
            }
        }
        onResult("result#files", callId, results)
    }

    private fun processFile(args: Map<String, Any>) {
        val callId = args["callId"] as Int
        val video = args["video"] as String
        val headers = headersOf(args)
        val format = args["format"] as Int
        val maxh = args["maxh"] as Int
        val maxw = args["maxw"] as Int
        val timeMs = args["timeMs"] as Int
        val quality = args["quality"] as Int
        val fast = args["fast"] as Boolean
        val path = args["path"] as String?

        val thumbnail =
            buildThumbnailFile(video, headers, path, format, maxh, maxw, timeMs, quality, fast)
        onResult("result#file", callId, thumbnail)
    }

    private fun processData(args: Map<String, Any>) {
        val callId = args["callId"] as Int
        val video = args["video"] as String
        val headers = headersOf(args)
        val format = args["format"] as Int
        val maxh = args["maxh"] as Int
        val maxw = args["maxw"] as Int
        val timeMs = args["timeMs"] as Int
        val quality = args["quality"] as Int
        val fast = args["fast"] as Boolean

        val thumbnail = buildThumbnailData(video, headers, format, maxh, maxw, timeMs, quality, fast)
        onResult("result#data", callId, thumbnail)
    }

    private fun processFrames(args: Map<String, Any>) {
        val format = args["format"] as Int
        val maxh = args["maxh"] as Int
        val maxw = args["maxw"] as Int
        val quality = args["quality"] as Int
        val fast = args["fast"] as Boolean

        val frames = withRetriever(args["video"] as String, headersOf(args)) { retriever ->
            (args["timesMs"] as List<*>).map { timeMs ->
                val bitmap = getFrame(retriever, maxh, maxw, timeMs as Int, fast)
                    ?: throw IOException("No frame found at $timeMs ms")
                compress(bitmap, format, quality)
            }
        }
        onResult("result#frames", args["callId"] as Int, frames)
    }

    private fun processInfo(args: Map<String, Any>) {
        val info = withRetriever(args["video"] as String, headersOf(args)) { retriever ->
            fun read(key: Int) = retriever.extractMetadata(key)?.toIntOrNull()

            val width = read(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
            val height = read(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
            if (width == null || height == null) throw IOException("No video track found")
            val rotation = read(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION) ?: 0
            val sideways = rotation % 180 != 0

            mapOf(
                "durationMs" to (read(MediaMetadataRetriever.METADATA_KEY_DURATION) ?: 0),
                "width" to if (sideways) height else width,
                "height" to if (sideways) width else height,
                "rotation" to rotation
            )
        }
        onResult("result#info", args["callId"] as Int, info)
    }

    private fun headersOf(args: Map<String, Any>): HashMap<String, String> {
        val headers = HashMap<String, String>()
        (args["headers"] as? Map<*, *>)?.forEach { (key, value) ->
            if (key is String && value is String) headers[key] = value
        }
        return headers
    }

    private fun buildThumbnailData(
        vidPath: String,
        headers: HashMap<String, String>,
        format: Int,
        maxh: Int,
        maxw: Int,
        timeMs: Int,
        quality: Int,
        fast: Boolean
    ): ByteArray {
        val bitmap = createVideoThumbnail(vidPath, headers, maxh, maxw, timeMs, fast)
            ?: throw NullPointerException()
        return compress(bitmap, format, quality)
    }

    private fun compress(bitmap: Bitmap, format: Int, quality: Int): ByteArray {
        val stream = ByteArrayOutputStream()
        bitmap.compress(intToFormat(format), quality, stream)
        bitmap.recycle()
        return stream.toByteArray()
    }

    private fun buildThumbnailFile(
        vidPath: String,
        headers: HashMap<String, String>,
        path: String?,
        format: Int,
        maxh: Int,
        maxw: Int,
        timeMs: Int,
        quality: Int,
        fast: Boolean
    ): String {
        val bytes = buildThumbnailData(vidPath, headers, format, maxh, maxw, timeMs, quality, fast)
        val ext = formatExt(format)
        val isLocalFile = vidPath.startsWith("/") || vidPath.startsWith("file://")
        var fullpath = replaceExtension(vidPath.removePrefix("file://"), isLocalFile, ext)

        var savePath = path
        if (path == null && !isLocalFile) {
            savePath = context?.cacheDir?.absolutePath
        }

        if (savePath != null) {
            if (savePath.endsWith(ext)) {
                fullpath = savePath
            } else {
                // Videos can share a name, and a video can have thumbnails at several times.
                val name = fullpath.substringAfterLast("/").removeSuffix(".$ext")
                val id = String.format("%08x", "$vidPath|$timeMs".hashCode())
                fullpath = "${savePath.removeSuffix("/")}/${name}_$id.$ext"
            }
        }

        FileOutputStream(fullpath).use { f ->
            f.write(bytes)
            f.close()
            Log.d(TAG, String.format("buildThumbnailFile( written:%d )", bytes.size))
        }
        return fullpath
    }

    /** Replaces the extension of [source] with [ext], or appends [ext] if there is none. */
    private fun replaceExtension(source: String, isLocalFile: Boolean, ext: String): String {
        // A dot in a folder name, a host or a content authority doesn't start an extension.
        val extensionSearchStart = if (isLocalFile) {
            source.lastIndexOf("/")
        } else {
            source.indexOf("/", source.indexOf("://") + 3)
        }
        val dot = source.lastIndexOf(".")
        return if (dot > extensionSearchStart) {
            source.substring(0, dot + 1) + ext
        } else {
            "$source.$ext"
        }
    }

    private fun onResult(methodName: String, callId: Int, result: Any) {
        runOnUiThread {
            val resultMap = HashMap<String, Any>()
            resultMap["callId"] = callId
            resultMap["result"] = result
            channel.invokeMethod(methodName, resultMap)
        }
    }

    private fun runOnUiThread(runnable: Runnable) {
        Handler(Looper.getMainLooper()).post(runnable)
    }

    /**
     * Create a video thumbnail for a video. May return null if the video is corrupt
     * or the format is not supported.
     *
     * @param video   the URI of video
     * @param targetH the max height of the thumbnail
     * @param targetW the max width of the thumbnail
     */
    @Throws(IOException::class)
    fun createVideoThumbnail(
        video: String,
        headers: HashMap<String, String>,
        targetH: Int,
        targetW: Int,
        timeMs: Int,
        fast: Boolean
    ): Bitmap? {
        // ThumbnailUtils rejects a size of 0, which stands for "keep the source size or ratio".
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && video.startsWith("/") &&
            timeMs == -1 && targetW > 0 && targetH > 0
        ) {
            return ThumbnailUtils.createVideoThumbnail(File(video), Size(targetW, targetH), null)
        }
        return withRetriever(video, headers) { getFrame(it, targetH, targetW, timeMs, fast) }
    }

    private fun <T> withRetriever(
        video: String,
        headers: HashMap<String, String>,
        action: (MediaMetadataRetriever) -> T
    ): T {
        val retriever = MediaMetadataRetriever()
        try {
            if (video.startsWith("/")) {
                setDataSource(video, retriever)
            } else if (video.startsWith("file://")) {
                setDataSource(video.substring(7), retriever)
            } else if (video.startsWith("content://")) {
                val contentResolver: ContentResolver = context!!.contentResolver
                val assetFileDescriptor =
                    contentResolver.openAssetFileDescriptor(Uri.parse(video), "r")
                if (assetFileDescriptor != null) {
                    val fileDescriptor: FileDescriptor = assetFileDescriptor.fileDescriptor
                    retriever.setDataSource(fileDescriptor)
                    assetFileDescriptor.close()
                }
            } else {
                retriever.setDataSource(video, headers)
            }
            return action(retriever)
        } finally {
            retriever.release()
        }
    }

    private fun getFrame(
        retriever: MediaMetadataRetriever,
        targetH: Int,
        targetW: Int,
        timeMs: Int,
        fast: Boolean
    ): Bitmap? {
        val scaledByRetriever = Build.VERSION.SDK_INT >= 27 && targetH != 0 && targetW != 0

        fun read(option: Int): Bitmap? = if (Build.VERSION.SDK_INT >= 27 && scaledByRetriever) {
            retriever.getScaledFrameAtTime(timeMs * 1000L, option, targetW, targetH)
        } else {
            retriever.getFrameAtTime(timeMs * 1000L, option)
        }

        val exact = if (fast) null else read(MediaMetadataRetriever.OPTION_CLOSEST)
        val bitmap = exact ?: read(MediaMetadataRetriever.OPTION_CLOSEST_SYNC) ?: return null
        if (scaledByRetriever || (targetH == 0 && targetW == 0)) return bitmap

        val width = bitmap.width
        val height = bitmap.height
        val scaledW = targetW.takeIf { it != 0 }
            ?: ((targetH.toFloat() / height) * width).toInt()
        val scaledH = targetH.takeIf { it != 0 }
            ?: ((targetW.toFloat() / width) * height).toInt()
        val scaled = Bitmap.createScaledBitmap(bitmap, scaledW, scaledH, true)
        if (scaled !== bitmap) bitmap.recycle()
        return scaled
    }

    private fun setDataSource(video: String, retriever: MediaMetadataRetriever) {
        val videoFile = File(video)
        FileInputStream(videoFile.absolutePath).use { inputStream ->
            retriever.setDataSource(inputStream.fd)
        }
    }

    private fun intToFormat(format: Int): Bitmap.CompressFormat {
        return when (format) {
            0 -> Bitmap.CompressFormat.JPEG
            1 -> Bitmap.CompressFormat.PNG
            2 -> Bitmap.CompressFormat.WEBP
            else -> Bitmap.CompressFormat.JPEG
        }
    }

    private fun formatExt(format: Int): String {
        return when (format) {
            0 -> "jpg"
            1 -> "png"
            2 -> "webp"
            else -> "jpg"
        }
    }

    private companion object {
        const val MAX_PARALLEL_REQUESTS = 4
    }
}
