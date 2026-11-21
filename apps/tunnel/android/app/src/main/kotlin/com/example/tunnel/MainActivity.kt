package com.example.tunnel

import android.app.Activity
import android.Manifest
import android.content.pm.PackageManager
import android.content.Intent
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.net.Uri
import android.os.Bundle
import android.os.Build
import android.provider.OpenableColumns
import android.provider.Settings
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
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
    private var installPermissionResult: MethodChannel.Result? = null
    private var installLaunchResult: MethodChannel.Result? = null
    private var mixPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tunnel/mix")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "prepare" -> {
                            if (mixPermissionResult != null) {
                                result.error("mix_busy", "Autorizzazione audio già in corso", null)
                            } else if (Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                                PackageManager.PERMISSION_GRANTED) {
                                mixPermissionResult = result
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4103)
                            } else prepareMix(result)
                        }
                        "configure" -> {
                            MixPlaybackService.configure(
                                requireNotNull(call.argument<String>("host")),
                                requireNotNull(call.argument<Int>("port")),
                                requireNotNull(call.argument<ByteArray>("session")),
                                requireNotNull(call.argument<ByteArray>("key")))
                            result.success(null)
                        }
                        "status" -> result.success(MixPlaybackService.status())
                        "stop" -> {
                            mixPermissionResult?.error("mix_cancelled", "Preparazione annullata", null)
                            mixPermissionResult = null
                            MixPlaybackService.stop()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("mix_audio", error.message ?:
                        "Operazione audio non riuscita (${call.method}: ${error.javaClass.simpleName}).", null)
                }
            }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tunnel/files")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "canInstallApk" -> result.success(canInstallApk())
                "requestInstallPermission" -> requestInstallPermission(result)
                "installApk" -> installApk(
                    call.argument<String>("path"),
                    call.argument<String>("name"), result)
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

    private fun prepareMix(result: MethodChannel.Result) {
        MixPlaybackService.prepare(this) { prepared ->
            prepared.fold(
                onSuccess = { result.success(it) },
                onFailure = { result.error("mix_prepare", it.message, null) }
            )
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int,
        permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4103) {
            val result = mixPermissionResult
            mixPermissionResult = null
            // Denial does not forbid a user-started media foreground service.
            // Android controls whether its notification is shown in the drawer.
            if (result != null) prepareMix(result)
        }
    }

    private fun canInstallApk(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()

    @Suppress("DEPRECATION")
    private fun requestInstallPermission(result: MethodChannel.Result) {
        if (canInstallApk()) {
            result.success(true)
            return
        }
        if (installPermissionResult != null || installLaunchResult != null) {
            result.error("install_busy", "Un’installazione è già in preparazione", null)
            return
        }
        installPermissionResult = result
        try {
            startActivityForResult(Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            ), 4102)
        } catch (error: Exception) {
            installPermissionResult = null
            result.error("install_settings",
                "Impossibile aprire le autorizzazioni. Usa Impostazioni Android > " +
                "Accesso speciale > Installa app sconosciute > Tunnel, oppure salva l’APK.",
                null)
        }
    }

    private fun installApk(path: String?, name: String?, result: MethodChannel.Result) {
        if (installPermissionResult != null || installLaunchResult != null) {
            result.error("install_busy", "Un’installazione è già in preparazione", null)
            return
        }
        if (!canInstallApk()) {
            result.error("install_permission",
                "Tunnel non è autorizzato a richiedere installazioni da questa origine", null)
            return
        }
        if (path == null || name == null || !name.endsWith(".apk", ignoreCase = true)) {
            result.error("invalid_apk", "Il file selezionato non è un APK", null)
            return
        }
        val source: File
        try {
            source = File(path).canonicalFile
            val inbox = File(filesDir, "tunnel-v1/inbox").canonicalFile
            require(source.isFile && source.parentFile == inbox) {
                "Il file non è disponibile nella vaschetta di Tunnel"
            }
        } catch (error: Exception) {
            result.error("missing_apk", error.message, null)
            return
        }
        installLaunchResult = result
        worker.execute {
            val directory = File(cacheDir, "apk-install/${UUID.randomUUID()}")
            try {
                require(directory.mkdirs()) { "Impossibile preparare il file temporaneo" }
                // Fixed internal filename: untrusted names never become paths.
                val copy = File(directory, "pacchetto.apk")
                source.inputStream().use { input ->
                    copy.outputStream().use { output -> input.copyTo(output, 65536) }
                }
                runOnUiThread {
                    if (installLaunchResult !== result || isFinishing || isDestroyed) {
                        directory.deleteRecursively()
                        return@runOnUiThread
                    }
                    try {
                        if (!canInstallApk()) {
                            throw SecurityException("Autorizzazione revocata. Riprova dalla vaschetta.")
                        }
                        val uri = FileProvider.getUriForFile(
                            this, "$packageName.apkInstaller", copy)
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            clipData = ClipData.newRawUri("APK da Tunnel", uri)
                        }
                        startActivity(intent)
                        // Reports only the launch, never a successful installation.
                        result.success(null)
                    } catch (error: ActivityNotFoundException) {
                        directory.deleteRecursively()
                        result.error("installer_missing",
                            "Nessun installer disponibile. Salva l’APK e aprilo dal gestore file.",
                            null)
                    } catch (error: SecurityException) {
                        directory.deleteRecursively()
                        result.error("install_blocked",
                            "Android ha bloccato la richiesta: controlla autorizzazioni o " +
                            "restrizioni del dispositivo. Puoi anche salvare l’APK.", null)
                    } catch (error: Exception) {
                        directory.deleteRecursively()
                        result.error("install_failed",
                            "Impossibile aprire l’installer. Il file potrebbe non essere " +
                            "compatibile o disponibile. Prova a salvarlo.", null)
                    } finally {
                        installLaunchResult = null
                    }
                }
            } catch (error: Exception) {
                directory.deleteRecursively()
                runOnUiThread {
                    if (installLaunchResult === result) {
                        installLaunchResult = null
                        result.error("install_prepare",
                            "Preparazione APK non riuscita: controlla spazio libero e disponibilità del file.",
                            null)
                    }
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Old install copies are cache only. Keep recent files because another
        // activity may still be reading them; never clean on an onResume event.
        worker.execute {
            val cutoff = System.currentTimeMillis() - 7L * 24 * 60 * 60 * 1000
            File(cacheDir, "apk-install").listFiles()?.forEach { directory ->
                if (directory.isDirectory && directory.lastModified() < cutoff) {
                    directory.deleteRecursively()
                }
            }
        }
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
        if (requestCode == 4102) {
            val pendingResult = installPermissionResult
            installPermissionResult = null
            pendingResult?.success(canInstallApk())
            return
        }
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
        mixPermissionResult?.error("mix_closed", "Preparazione ascolto annullata", null)
        mixPermissionResult = null
        installPermissionResult?.error("install_closed",
            "Autorizzazione interrotta. Torna alla vaschetta e premi di nuovo Installa.", null)
        installPermissionResult = null
        installLaunchResult?.error("install_closed",
            "Preparazione interrotta. Torna alla vaschetta e premi di nuovo Installa.", null)
        installLaunchResult = null
        exportResult?.error("closed", "Attività chiusa durante il salvataggio", null)
        exportResult = null
        worker.shutdown()
        super.onDestroy()
    }
}
