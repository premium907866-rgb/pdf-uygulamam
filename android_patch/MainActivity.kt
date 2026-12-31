package com.pdfmaster.pdf_master

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pending: Map<String, String>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pdfmaster/open")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            if (call.method == "getInitial") {
                result.success(pending)
                pending = null
            } else if (call.method == "openUrl") {
                result.success(openUrl(call.arguments as? String))
            } else {
                result.notImplemented()
            }
        }
        pending = extract(intent)
    }

    // PDF icindeki web, e-posta ve telefon baglantilarini acar.
    private fun openUrl(url: String?): Boolean {
        if (url == null) return false
        val uri = Uri.parse(url)
        if (uri.scheme?.lowercase() !in listOf("http", "https", "mailto", "tel")) return false
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, uri))
            true
        } catch (e: Exception) {
            false
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val m = extract(intent)
        if (m != null) channel?.invokeMethod("opened", m)
    }

    private fun extract(i: Intent?): Map<String, String>? {
        if (i == null) return null
        if (i.action == "com.pdfmaster.QUICKNOTE") {
            // Ekran donunce ayni not tekrar acilmasin.
            i.action = Intent.ACTION_MAIN
            // Son uygulamalardan geri gelince eski istek tekrarlanmasin.
            if (i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
            return mapOf("action" to "quicknote")
        }
        var uri: Uri? = null
        if (i.action == Intent.ACTION_VIEW) {
            uri = i.data
        } else if (i.action == Intent.ACTION_SEND) {
            @Suppress("DEPRECATION")
            uri = i.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        }
        if (uri == null) return null
        return try {
            var name: String? = null
            if (uri.scheme == "content") {
                contentResolver.query(uri, null, null, null, null)?.use { c ->
                    val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0 && c.moveToFirst()) name = c.getString(idx)
                }
            }
            val finalName = (name ?: uri.lastPathSegment ?: "belge").replace(Regex("[\\\\/:*?\"<>|]"), "_")
            val out = File(cacheDir, "acilan_" + System.currentTimeMillis() + "_" + finalName)
            val stream = contentResolver.openInputStream(uri) ?: return null
            stream.use { input ->
                out.outputStream().use { o -> input.copyTo(o) }
            }
            mapOf("path" to out.absolutePath, "name" to finalName)
        } catch (e: Exception) {
            null
        }
    }
}
