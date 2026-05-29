package dev.jideguru.flutter_ebook_app

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class MainActivity : FlutterActivity() {
    private val channel = "ethio_digital_library/pdf_renderer"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel).setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            if (path.isNullOrBlank()) {
                result.error("missing_path", "PDF path is required.", null)
                return@setMethodCallHandler
            }

            try {
                when (call.method) {
                    "pageCount" -> result.success(pageCount(path))
                    "renderPage" -> {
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
