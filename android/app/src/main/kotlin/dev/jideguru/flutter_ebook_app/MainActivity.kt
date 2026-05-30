package dev.jideguru.flutter_ebook_app

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.LoadParams
import android.graphics.pdf.PdfRenderer
import android.os.Build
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
import javax.crypto.Cipher
import javax.crypto.CipherInputStream
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

class MainActivity : FlutterActivity() {
    private val channel = "ethio_digital_library/pdf_renderer"
    private val pdfPassword = "ZXCF!@#$1234"
    private val encryptedContentPassword = "vzf9+U3ka9<m1C<W"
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
                        downloadPdf(normalizeDownloadUrl(url), path, downloadId, result)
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
                    "decryptPdf" -> {
                        val path = call.argument<String>("path")
                        val originalFileName = call.argument<String>("originalFileName")
                        if (path.isNullOrBlank() || originalFileName.isNullOrBlank()) {
                            result.error(
                                "missing_args",
                                "Encrypted PDF path and original filename are required.",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        decryptPdf(path, originalFileName, result)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("pdf_error", error.message, null)
            }
        }
    }

    private fun decryptPdf(
        encryptedPath: String,
        originalFileName: String,
        result: MethodChannel.Result,
    ) {
        Thread {
            try {
                val encryptedFile = File(encryptedPath)
                if (!encryptedFile.exists()) {
                    throw IllegalArgumentException("Downloaded book file was not found.")
                }

                val tempDir = File(cacheDir, "reader_pdf")
                tempDir.mkdirs()
                val outputFile = File(tempDir, "temp.pdf")

                decryptPdfFile(
                    inputFile = encryptedFile,
                    outputFile = outputFile,
                    originalFileName = originalFileName,
                )

                runOnUiThread {
                    result.success(outputFile.absolutePath)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("decrypt_error", error.message ?: "Could not decrypt PDF.", null)
                }
            }
        }.start()
    }

    private fun decryptPdfFile(
        inputFile: File,
        outputFile: File,
        originalFileName: String,
    ) {
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        val key = deriveAesKey(encryptedContentPassword, originalFileName)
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
            throw IllegalStateException("Decrypted PDF was empty.")
        }
    }

    private fun deriveAesKey(password: String, originalFileName: String): ByteArray {
        val salt = byteArrayOf(
            69, 121, 101, 45, 62, 118, 101, 114,
            69, 121, 101, 45, 62, 118, 101, 114,
        )
        val fullPassword = "$password$originalFileName"
        val spec = PBEKeySpec(fullPassword.toCharArray(), salt, 65_536, 256)
        return SecretKeyFactory
            .getInstance("PBKDF2WithHmacSHA1")
            .generateSecret(spec)
            .encoded
    }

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
            throw IllegalArgumentException("Drive file ID is not configured for this book.")
        }
        return "https://drive.usercontent.google.com/download?id=$ref&export=download&confirm=t"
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

            if (status in 200..299 && isGoogleDriveHtml(currentUrl, connection)) {
                val html = readResponseText(connection)
                connection.disconnect()
                val confirmedUrl = extractGoogleDriveDownloadUrl(html)
                if (confirmedUrl.isNullOrBlank()) {
                    throw IllegalStateException(
                        "Google Drive did not return a downloadable file. Make sure the file is shared with anyone who has the link.",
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

    private fun isGoogleDriveHtml(url: URL, connection: HttpURLConnection): Boolean {
        val host = url.host.lowercase()
        val contentType = connection.contentType?.lowercase() ?: ""
        return (host.contains("google.com") || host.contains("googleusercontent.com")) &&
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

    private fun extractGoogleDriveDownloadUrl(html: String): String? {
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
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            val params = LoadParams.Builder()
                .setPassword(pdfPassword)
                .build()
            PdfRenderer(descriptor, params)
        } else {
            PdfRenderer(descriptor)
        }
    }
}
