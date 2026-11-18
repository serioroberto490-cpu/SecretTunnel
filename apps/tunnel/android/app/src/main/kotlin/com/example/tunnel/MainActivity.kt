package com.example.tunnel

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private lateinit var channel: MethodChannel
    private val worker = Executors.newSingleThreadExecutor()
    private val pending = mutableListOf<Map<String, String>>()
    private var dartReady = false
    private var exportResult: MethodChannel.Result? = null
    private var exportSource: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tunnel/files")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "version" -> {
                    @Suppress("DEPRECATION")
                    val info = packageManager.getPackageInfo(packageName, 0)
                    @Suppress("DEPRECATION")
                    val code = info.versionCode
                    result.success("${info.versionName}+$code")
                }
                "takeShared" -> {
                    dartReady = true
                    result.success(pending.toList())
                    pending.clear()
                }
                "exportFile" -> {
                    if (exportResult != null) {
                        result.error("busy", "Un salvataggio è già in corso", null)
                    } else {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("name")
                        if (path == null || name == null || !File(path).isFile) {
                            result.error("missing", "File non disponibile", null)
                        } else {
                            exportResult = result
                            exportSource = path
                            val extension = name.substringAfterLast('.', "").lowercase()
                            val mime = MimeTypeMap.getSingleton()
                                .getMimeTypeFromExtension(extension) ?: "application/octet-stream"
                            try {
                                startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = mime
                                    putExtra(Intent.EXTRA_TITLE, name)
                                }, 4101)
                            } catch (error: Exception) {
                                exportResult = null
                                exportSource = null
                                result.error("export", error.message, null)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) acceptShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        acceptShare(intent)
    }

    @Suppress("DEPRECATION")
    private fun acceptShare(intent: Intent?) {
        val uris = when (intent?.action) {
            Intent.ACTION_SEND ->
                listOfNotNull(intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
            Intent.ACTION_SEND_MULTIPLE ->
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.toList() ?: emptyList()
            else -> emptyList()
        }
        if (uris.isEmpty()) return
        worker.execute {
            val files = mutableListOf<Map<String, String>>()
            try {
                require(uris.size <= 100) { "Condividi al massimo 100 file alla volta" }
                for (uri in uris) {
                    require(uri.scheme == "content") { "URI di condivisione non supportato" }
                    var name = "documento"
                    contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME),
                        null, null, null)?.use { cursor ->
                        if (cursor.moveToFirst()) name = cursor.getString(0) ?: name
                    }
                    val target = File(cacheDir, "shared-${UUID.randomUUID()}.bin")
                    try {
                        contentResolver.openInputStream(uri).use { input ->
                            requireNotNull(input) { "File non leggibile" }
                            target.outputStream().use { output ->
                                val buffer = ByteArray(65536)
                                var total = 0L
                                while (true) {
                                    val count = input.read(buffer)
                                    if (count < 0) break
                                    total += count
                                    require(total <= 10L * 1024 * 1024 * 1024) { "File oltre 10 GB" }
                                    output.write(buffer, 0, count)
                                }
                            }
                        }
                        files.add(mapOf("path" to target.absolutePath, "name" to name))
                    } catch (error: Exception) {
                        target.delete()
                        throw error
                    }
                }
                runOnUiThread {
                    if (dartReady) channel.invokeMethod("sharedFiles", files)
                    else pending.addAll(files)
                }
            } catch (error: Exception) {
                files.forEach { File(it.getValue("path")).delete() }
                runOnUiThread {
                    if (dartReady) channel.invokeMethod("shareError", error.message)
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4101) return
        val result = exportResult ?: return
        val source = exportSource
        val uri = data?.data
        // Keep the busy guard until the stream copy completes.
        if (resultCode != Activity.RESULT_OK || uri == null || source == null) {
            exportResult = null
            exportSource = null
            result.success(false)
            return
        }
        worker.execute {
            try {
                contentResolver.openOutputStream(uri, "w").use { output ->
                    requireNotNull(output) { "Destinazione non disponibile" }
                    File(source).inputStream().use { input -> input.copyTo(output, 65536) }
                }
                runOnUiThread {
                    exportResult = null
                    exportSource = null
                    result.success(true)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    exportResult = null
                    exportSource = null
                    result.error("export", error.message, null)
                }
            }
        }
    }

    override fun onDestroy() {
        exportResult?.error("closed", "Attività chiusa durante il salvataggio", null)
        exportResult = null
        worker.shutdown()
        super.onDestroy()
    }
}
