package dev.jideguru.flutter_ebook_app

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.URL
import java.net.UnknownHostException

class MainActivity : FlutterActivity() {
    private val channel = "ethio_digital_library/pdf_renderer"
    private lateinit var methodChannel: MethodChannel

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
        methodChannel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "downloadPdf" -> {
                        val url = call.argument<String>("url")
                        val path = call.argument<String>("path")
                        if (url.isNullOrBlank() || path.isNullOrBlank()) {
                            result.error("missing_args", "PDF url and path are required.", null)
                            return@setMethodCallHandler
                        }
                        val downloadId = call.argument<String>("downloadId") ?: path
                        downloadPdf(url, path, downloadId, result)
                    }
                    "pageCount" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("missing_path", "PDF path is required.", null)
                            return@setMethodCallHandler
                        }
                        result.success(pageCount(path))
                    }
                    "renderPage" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("missing_path", "PDF path is required.", null)
                            return@setMethodCallHandler
                        }
                        val page = call.argument<Int>("page") ?: 0
                        val width = call.argument<Int>("width") ?: 1080
                        result.success(renderPage(path, page, width))
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("pdf_error", error.message, null)
            }
        }
    }

    private fun downloadPdf(url: String, path: String, downloadId: String, result: MethodChannel.Result) {
        val destination = File(path)
        val partial = File("$path.part")

        Thread {
            try {
                destination.parentFile?.mkdirs()
                if (destination.exists()) destination.delete()
                if (partial.exists()) partial.delete()

                val parsedUrl = URL(url)
                if (!resolveHostWithRetry(parsedUrl.host)) {
                    partial.delete()
                    runOnUiThread {
                        result.error(
                            "download_dns_error",
                            "Could not resolve ${parsedUrl.host}. Please check the device DNS/network or move the PDFs to a stable CDN/domain.",
                            url,
                        )
                    }
                    return@Thread
                }

                val connection = parsedUrl.openConnection() as HttpURLConnection
                connection.instanceFollowRedirects = true
                connection.connectTimeout = 60_000
                connection.readTimeout = 10 * 60_000
                connection.setRequestProperty("Accept", "application/pdf,*/*")
                connection.setRequestProperty("Accept-Encoding", "identity")
                connection.setRequestProperty("User-Agent", "Mozilla/5.0 FlutterEbookApp")

                val status = connection.responseCode
                if (status !in 200..299) {
                    connection.disconnect()
                    partial.delete()
                    runOnUiThread {
                        result.error("download_error", "Download failed with HTTP $status.", null)
                    }
                    return@Thread
                }

                val totalBytes = connection.contentLengthLong
                var receivedBytes = 0L
                var lastProgressAt = 0L
                sendDownloadProgress(downloadId, receivedBytes, totalBytes)

                BufferedInputStream(connection.inputStream).use { input ->
                    FileOutputStream(partial).use { output ->
                        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                        while (true) {
                            val bytes = input.read(buffer)
                            if (bytes == -1) break
                            output.write(buffer, 0, bytes)
                            receivedBytes += bytes.toLong()

                            val now = System.currentTimeMillis()
                            if (now - lastProgressAt > 250L) {
                                lastProgressAt = now
                                sendDownloadProgress(downloadId, receivedBytes, totalBytes)
                            }
                        }
                        output.fd.sync()
                    }
                }
                connection.disconnect()
                sendDownloadProgress(downloadId, receivedBytes, totalBytes)

                if (partial.length() <= 0L) {
                    partial.delete()
                    runOnUiThread {
                        result.error("download_error", "Downloaded PDF was empty.", null)
                    }
                    return@Thread
                }

                if (destination.exists()) destination.delete()
                if (!partial.renameTo(destination)) {
                    partial.copyTo(destination, overwrite = true)
                    partial.delete()
                }

                runOnUiThread {
                    result.success(destination.length())
                }
            } catch (error: Exception) {
                partial.delete()
                destination.delete()
                runOnUiThread {
                    result.error("download_error", error.message ?: "Download failed.", null)
                }
            }
        }.start()
    }

    private fun resolveHostWithRetry(host: String): Boolean {
        if (host.isBlank()) return false

        repeat(3) { attempt ->
            try {
                InetAddress.getAllByName(host)
                return true
            } catch (_: UnknownHostException) {
                if (attempt < 2) Thread.sleep(1_000)
            }
        }

        return false
    }

    private fun sendDownloadProgress(downloadId: String, received: Long, total: Long) {
        runOnUiThread {
            methodChannel.invokeMethod(
                "downloadProgress",
                mapOf(
                    "downloadId" to downloadId,
                    "received" to received,
                    "total" to total,
                ),
            )
        }
    }

    private fun pageCount(path: String): Int {
        openRenderer(path).use { renderer ->
            return renderer.pageCount
        }
    }

    private fun renderPage(path: String, pageIndex: Int, targetWidth: Int): ByteArray {
        openRenderer(path).use { renderer ->
            renderer.openPage(pageIndex).use { page ->
                val width = targetWidth.coerceAtLeast(320)
                val height = (width.toFloat() / page.width * page.height).toInt()
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                bitmap.eraseColor(Color.WHITE)
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

                val stream = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
                bitmap.recycle()
                return stream.toByteArray()
            }
        }
    }

    private fun openRenderer(path: String): PdfRenderer {
        val descriptor = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
        return PdfRenderer(descriptor)
    }
}
