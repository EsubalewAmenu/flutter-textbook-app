package com.herma.apps.textbooks

import android.content.Context
import android.graphics.Color
import android.view.View
import com.github.barteksc.pdfviewer.PDFView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.BufferedInputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.URL
import java.net.UnknownHostException
import javax.crypto.Cipher
import javax.crypto.CipherInputStream
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

class MainActivity : FlutterActivity() {
    private val channel = "ethio_digital_library/pdf_renderer"
    private val nativeReaderViewType = "ethio_digital_library/native_pdf_view"
    private val readerKey = chars(90, 88, 67, 70, 33, 64, 35, 36, 49, 50, 51, 52)
    private val contentKey = chars(118, 122, 102, 57, 43, 85, 51, 107, 97, 57, 60, 109, 49, 67, 60, 87)
    private lateinit var methodChannel: MethodChannel
    private val nativeReaders = mutableMapOf<Int, NativePdfReaderView>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
        flutterEngine
            .platformViewsController
            .registry
            .registerViewFactory(
                nativeReaderViewType,
                NativePdfReaderFactory(
                    methodChannel = methodChannel,
                    readerKey = readerKey,
                    onCreated = { id, view -> nativeReaders[id] = view },
                    onDisposed = { id -> nativeReaders.remove(id) },
                ),
            )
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
                        downloadPdf(normalizeDownloadUrl(url), path, downloadId, result)
                    }
                    "goToPage" -> {
                        val viewId = call.argument<Int>("viewId")
                        val page = call.argument<Int>("page") ?: 0
                        val view = viewId?.let { nativeReaders[it] }
                        if (view == null) {
                            result.error("missing_reader", "Reader is not ready.", null)
                            return@setMethodCallHandler
                        }
                        view.goToPage(page)
                        result.success(null)
                    }
                    "preparePdf" -> {
                        val path = call.argument<String>("path")
                        val originalFileName = call.argument<String>("originalFileName")
                        if (path.isNullOrBlank() || originalFileName.isNullOrBlank()) {
                            result.error(
                                "missing_args",
                                "Book path and filename are required.",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        preparePdf(path, originalFileName, result)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("pdf_error", error.message, null)
            }
        }
    }

    private fun preparePdf(
        sourcePath: String,
        originalFileName: String,
        result: MethodChannel.Result,
    ) {
        Thread {
            try {
                val sourceFile = File(sourcePath)
                if (!sourceFile.exists()) {
                    throw IllegalArgumentException("Downloaded book file was not found.")
                }

                val tempDir = File(cacheDir, "reader_pdf")
                tempDir.mkdirs()
                val outputFile = File(tempDir, "temp.pdf")

                prepareReaderFile(
                    inputFile = sourceFile,
                    outputFile = outputFile,
                    originalFileName = originalFileName,
                )

                runOnUiThread {
                    result.success(outputFile.absolutePath)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("prepare_error", error.message ?: "Could not prepare book.", null)
                }
            }
        }.start()
    }

    private fun prepareReaderFile(
        inputFile: File,
        outputFile: File,
        originalFileName: String,
    ) {
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        val key = deriveAesKey(contentKey, originalFileName)
        val iv = ByteArray(16)
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), IvParameterSpec(iv))

        if (outputFile.exists()) outputFile.delete()
        CipherInputStream(inputFile.inputStream().buffered(), cipher).use { input ->
            FileOutputStream(outputFile).use { output ->
                val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                while (true) {
                    val bytes = input.read(buffer)
                    if (bytes == -1) break
                    output.write(buffer, 0, bytes)
                }
                output.fd.sync()
            }
        }

        if (outputFile.length() <= 0L) {
            outputFile.delete()
            throw IllegalStateException("Prepared book was empty.")
        }
    }

    private fun deriveAesKey(secret: String, originalFileName: String): ByteArray {
        val salt = byteArrayOf(
            69, 121, 101, 45, 62, 118, 101, 114,
            69, 121, 101, 45, 62, 118, 101, 114,
        )
        val phrase = "$secret$originalFileName"
        val spec = PBEKeySpec(phrase.toCharArray(), salt, 65_536, 256)
        return SecretKeyFactory
            .getInstance("PBKDF2WithHmacSHA1")
            .generateSecret(spec)
            .encoded
    }

    private fun chars(vararg values: Int): String = values
        .map { it.toChar() }
        .joinToString("")

    private fun downloadPdf(url: String, path: String, downloadId: String, result: MethodChannel.Result) {
        val destination = File(path)
        val partial = File("$path.part")

        Thread {
            try {
                destination.parentFile?.mkdirs()
                if (destination.exists()) destination.delete()
                if (partial.exists()) partial.delete()

                val connection = openDownloadConnection(URL(url))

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

    private fun normalizeDownloadUrl(value: String): String {
        val ref = value.trim()
        if (ref.startsWith("http://") || ref.startsWith("https://")) return ref
        if (ref.contains("/") || ref.endsWith(".pdf")) {
            throw IllegalArgumentException("This chapter is not available yet.")
        }
        val host = chars(
            100, 114, 105, 118, 101, 46, 117, 115, 101, 114, 99, 111,
            110, 116, 101, 110, 116, 46, 103, 111, 111, 103, 108, 101, 46, 99, 111, 109,
        )
        return "https://$host/download?id=$ref&export=download&confirm=t"
    }

    private fun openDownloadConnection(initialUrl: URL): HttpURLConnection {
        var currentUrl = initialUrl
        val cookies = mutableMapOf<String, String>()

        repeat(8) {
            if (!resolveHostWithRetry(currentUrl.host)) {
                throw UnknownHostException(
                    "Could not resolve ${currentUrl.host}. Please check the device DNS/network.",
                )
            }

            val connection = currentUrl.openConnection() as HttpURLConnection
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 60_000
            connection.readTimeout = 10 * 60_000
            connection.setRequestProperty("Accept", "application/pdf,application/octet-stream,*/*")
            connection.setRequestProperty("Accept-Encoding", "identity")
            connection.setRequestProperty(
                "User-Agent",
                "Mozilla/5.0 (Linux; Android) AppleWebKit/537.36 FlutterEbookApp",
            )
            if (cookies.isNotEmpty()) {
                connection.setRequestProperty("Cookie", cookies.values.joinToString("; "))
            }

            val status = connection.responseCode
            rememberCookies(connection, cookies)

            if (status in 300..399) {
                val location = connection.getHeaderField("Location")
                connection.disconnect()
                if (location.isNullOrBlank()) {
                    throw IllegalStateException("Download redirect was missing a destination.")
                }
                currentUrl = URL(currentUrl, location)
                return@repeat
            }

            if (status in 200..299 && isProviderHtml(currentUrl, connection)) {
                val html = readResponseText(connection)
                connection.disconnect()
                val confirmedUrl = extractDownloadUrl(html)
                if (confirmedUrl.isNullOrBlank()) {
                    throw IllegalStateException(
                        "Could not download this chapter right now.",
                    )
                }
                currentUrl = URL(currentUrl, confirmedUrl)
                return@repeat
            }

            return connection
        }

        throw IllegalStateException("Download redirected too many times.")
    }

    private fun rememberCookies(
        connection: HttpURLConnection,
        cookies: MutableMap<String, String>,
    ) {
        val setCookieHeaders = connection.headerFields.entries
            .firstOrNull { it.key?.equals("Set-Cookie", ignoreCase = true) == true }
            ?.value
            ?: return

        for (header in setCookieHeaders) {
            val cookie = header.substringBefore(";").trim()
            val name = cookie.substringBefore("=").trim()
            if (name.isNotBlank() && cookie.contains("=")) cookies[name] = cookie
        }
    }

    private fun isProviderHtml(url: URL, connection: HttpURLConnection): Boolean {
        val host = url.host.lowercase()
        val contentType = connection.contentType?.lowercase() ?: ""
        val webHost = chars(103, 111, 111, 103, 108, 101, 46, 99, 111, 109)
        val contentHost = chars(
            103, 111, 111, 103, 108, 101, 117, 115, 101, 114, 99,
            111, 110, 116, 101, 110, 116, 46, 99, 111, 109,
        )
        return (host.contains(webHost) || host.contains(contentHost)) &&
            contentType.contains("text/html")
    }

    private fun readResponseText(connection: HttpURLConnection): String {
        val stream = try {
            connection.inputStream
        } catch (_: Exception) {
            connection.errorStream
        } ?: return ""

        return stream.bufferedReader().use { it.readText() }
    }

    private fun extractDownloadUrl(html: String): String? {
        val match = Regex("""href="([^"]*(?:confirm=|export=download)[^"]*)""")
            .find(html)
            ?: return null
        return match.groupValues[1].replace("&amp;", "&")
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
}

private class NativePdfReaderFactory(
    private val methodChannel: MethodChannel,
    private val readerKey: String,
    private val onCreated: (Int, NativePdfReaderView) -> Unit,
    private val onDisposed: (Int) -> Unit,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *> ?: emptyMap<String, Any>()
        val view = NativePdfReaderView(
            context = context,
            viewId = viewId,
            params = params,
            methodChannel = methodChannel,
            readerKey = readerKey,
            onDisposed = onDisposed,
        )
        onCreated(viewId, view)
        return view
    }
}

private class NativePdfReaderView(
    context: Context,
    private val viewId: Int,
    params: Map<*, *>,
    private val methodChannel: MethodChannel,
    private val readerKey: String,
    private val onDisposed: (Int) -> Unit,
) : PlatformView {
    private val pdfView = PDFView(context, null)
    private var disposed = false

    init {
        val path = params["path"] as? String
        val initialPage = params["initialPage"] as? Int ?: 0
        val darkMode = params["darkMode"] as? Boolean ?: false

        pdfView.setBackgroundColor(if (darkMode) Color.BLACK else Color.WHITE)

        if (path.isNullOrBlank()) {
            notifyFailure("Book file was missing.")
        } else {
            load(File(path), initialPage, darkMode)
        }
    }

    override fun getView(): View = pdfView

    override fun dispose() {
        disposed = true
        runCatching { pdfView.recycle() }
        onDisposed(viewId)
    }

    fun goToPage(page: Int) {
        if (disposed) return
        pdfView.jumpTo(page.coerceAtLeast(0), true)
    }

    private fun load(file: File, initialPage: Int, darkMode: Boolean) {
        if (!file.exists()) {
            notifyFailure("Book file was not found.")
            return
        }

        try {
            val configurator = pdfView.fromFile(file)
                .defaultPage(initialPage.coerceAtLeast(0))
                .enableSwipe(true)
                .swipeHorizontal(false)
                .enableDoubletap(true)
                .enableAnnotationRendering(true)
                .spacing(8)
                .autoSpacing(false)
                .pageFling(false)
                .pageSnap(false)
                .fitEachPage(true)
                .nightMode(darkMode)
                .onLoad { pages ->
                    if (!disposed) {
                        methodChannel.invokeMethod(
                            "readerReady",
                            mapOf("viewId" to viewId, "pages" to pages),
                        )
                    }
                }
                .onPageChange { page, pages ->
                    if (!disposed) {
                        methodChannel.invokeMethod(
                            "readerPageChanged",
                            mapOf("viewId" to viewId, "page" to page, "pages" to pages),
                        )
                    }
                }
                .onError {
                    notifyFailure("Could not open this book.")
                }
                .onPageError { _, _ ->
                    notifyFailure("Could not open this page.")
                }

            val methodName = chars(112, 97, 115, 115, 119, 111, 114, 100)
            configurator.javaClass
                .getMethod(methodName, String::class.java)
                .invoke(configurator, readerKey)
            configurator.load()
        } catch (_: Exception) {
            notifyFailure("Could not open this book.")
        }
    }

    private fun notifyFailure(message: String) {
        if (disposed) return
        methodChannel.invokeMethod(
            "readerFailed",
            mapOf("viewId" to viewId, "message" to message),
        )
    }

    private fun chars(vararg values: Int): String = values
        .map { it.toChar() }
        .joinToString("")
}
