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
            "files" -> {
                result.success(true)
                executor.execute {
                    try {
                        processFiles(args, result)
                    } catch (e: Exception) {
                        try {
                            onResult("result#error", callId, Log.getStackTraceString(e))
                        } catch (e2: Exception) {
                            onResult("result#error", callId, e2.toString())
                        }
                    }
                }
            }

            "file" -> {
                result.success(true)
                executor.execute {
                    try {
                        processFile(args, result)
                    } catch (e: Exception) {
                        try {
                            onResult("result#error", callId, Log.getStackTraceString(e))
                        } catch (e2: Exception) {
                            onResult("result#error", callId, e2.toString())
                        }
                    }
                }
            }

            "data" -> {
                result.success(true)
                executor.execute {
                    try {
                        processData(args, result)
                    } catch (e: Exception) {
                        try {
                            onResult("result#error", callId, Log.getStackTraceString(e))
                        } catch (e2: Exception) {
                            onResult("result#error", callId, e2.toString())
                        }
                    }
                }
            }

            "getPlatformVersion" -> {
                result.success("Android ${android.os.Build.VERSION.RELEASE}")
            }

            else -> result.notImplemented()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        executor.queue.clear()
        executor.shutdown()
    }

    private fun processFiles(args: Map<String, Any>, result: Result) {
        val callId = args["callId"] as Int
        val videos: List<String> = if (args["videos"] is List<*>) {
            (args["videos"] as? List<*>)
                ?.filterIsInstance<String>()
                ?: emptyList()
        } else {
            emptyList()
        }
        val headers: HashMap<String, String> = if (args["headers"] is HashMap<*, *>) {
            (args["headers"] as? HashMap<*, *>)
                ?.filter { (key, value) -> key is String && value is String }
                ?.map { (key, value) -> key as String to value as String }
                ?.toMap(HashMap())
                ?: HashMap()
        } else {
            HashMap()
        }
        val format = args["format"] as Int
        val maxh = args["maxh"] as Int
        val maxw = args["maxw"] as Int
        val timeMs = args["timeMs"] as Int
        val quality = args["quality"] as Int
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
                        quality
                    )
                )
            } catch (e: IOException) {
                // A missing local file is skipped, the other thumbnails are still returned.
                continue
            }
        }
        onResult("result#files", callId, results)
    }

    private fun processFile(args: Map<String, Any>, result: Result) {
        val callId = args["callId"] as Int
        val video = args["video"] as String
        val headers: HashMap<String, String> = if (args["headers"] is HashMap<*, *>) {
            (args["headers"] as? HashMap<*, *>)
                ?.filter { (key, value) -> key is String && value is String }
                ?.map { (key, value) -> key as String to value as String }
                ?.toMap(HashMap())
                ?: HashMap()
        } else {
            HashMap()
        }
        val format = args["format"] as Int
        val maxh = args["maxh"] as Int
        val maxw = args["maxw"] as Int
        val timeMs = args["timeMs"] as Int
        val quality = args["quality"] as Int
        val path = args["path"] as String?

        val thumbnail =
            buildThumbnailFile(video, headers, path, format, maxh, maxw, timeMs, quality)
        onResult("result#file", callId, thumbnail)
    }

    private fun processData(args: Map<String, Any>, result: Result) {
        val callId = args["callId"] as Int
        val video = args["video"] as String
        val headers: HashMap<String, String> = if (args["headers"] is HashMap<*, *>) {
            (args["headers"] as? HashMap<*, *>)
                ?.filter { (key, value) -> key is String && value is String }
                ?.map { (key, value) -> key as String to value as String }
                ?.toMap(HashMap())
                ?: HashMap()
        } else {
            HashMap()
        }
        val format = args["format"] as Int
        val maxh = args["maxh"] as Int
        val maxw = args["maxw"] as Int
        val timeMs = args["timeMs"] as Int
        val quality = args["quality"] as Int

        val thumbnail = buildThumbnailData(video, headers, format, maxh, maxw, timeMs, quality)
        onResult("result#data", callId, thumbnail)
    }

    private fun buildThumbnailData(
        vidPath: String,
        headers: HashMap<String, String>,
        format: Int,
        maxh: Int,
        maxw: Int,
        timeMs: Int,
        quality: Int
    ): ByteArray {
        val bitmap = createVideoThumbnail(vidPath, headers, maxh, maxw, timeMs)
            ?: throw NullPointerException()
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
        quality: Int
    ): String {
        val bytes = buildThumbnailData(vidPath, headers, format, maxh, maxw, timeMs, quality)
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
        timeMs: Int
    ): Bitmap? {
        var bitmap: Bitmap?
        var retriever: MediaMetadataRetriever? = null

        try {
            // ThumbnailUtils rejects a size of 0, which stands for "keep the source size or ratio".
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && video.startsWith("/") &&
                timeMs == -1 && targetW > 0 && targetH > 0
            ) {
                bitmap =
                    ThumbnailUtils.createVideoThumbnail(File(video), Size(targetW, targetH), null)
            } else {
                retriever = MediaMetadataRetriever()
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

                if (targetH != 0 || targetW != 0) {
                    if (Build.VERSION.SDK_INT >= 27 && targetH != 0 && targetW != 0) {
                        bitmap = retriever.getScaledFrameAtTime(
                            timeMs * 1000L,
                            MediaMetadataRetriever.OPTION_CLOSEST,
                            targetW,
                            targetH
                        )
                        if (bitmap == null) {
                            bitmap = retriever.getScaledFrameAtTime(
                                timeMs * 1000L,
                                MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                                targetW,
                                targetH
                            )
                        }
                    } else {
                        bitmap = retriever.getFrameAtTime(
                            timeMs * 1000L,
                            MediaMetadataRetriever.OPTION_CLOSEST
                        )
                        if (bitmap == null) {
                            bitmap = retriever.getFrameAtTime(
                                timeMs * 1000L,
                                MediaMetadataRetriever.OPTION_CLOSEST_SYNC
                            )
                        }
                        if (bitmap != null) {
                            val width = bitmap.width
                            val height = bitmap.height
                            val scaledW = targetW.takeIf { it != 0 }
                                ?: ((targetH.toFloat() / height) * width).toInt()
                            val scaledH = targetH.takeIf { it != 0 }
                                ?: ((targetW.toFloat() / width) * height).toInt()
                            bitmap = Bitmap.createScaledBitmap(bitmap, scaledW, scaledH, true)
                        }
                    }
                } else {
                    bitmap = retriever.getFrameAtTime(
                        timeMs * 1000L,
                        MediaMetadataRetriever.OPTION_CLOSEST
                    )
                    if (bitmap == null) {
                        bitmap = retriever.getFrameAtTime(
                            timeMs * 1000L,
                            MediaMetadataRetriever.OPTION_CLOSEST_SYNC
                        )
                    }
                }
            }
        } finally {
            retriever?.release()
        }

        return bitmap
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
