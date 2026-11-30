package br.iot2.rede_lora_exemplo

import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Copia um arquivo do aplicativo para a pasta pública Download/Rede Lora.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rede_lora/arquivos").setMethodCallHandler { chamada, resultado ->
            if (chamada.method != "salvarEmDownloads") {
                resultado.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val origem = File(chamada.argument<String>("origem")!!)
                val nome = chamada.argument<String>("nome")!!
                val mime = chamada.argument<String>("mime") ?: "application/octet-stream"
                resultado.success(salvar(origem, nome, mime))
            } catch (e: Exception) {
                resultado.error("falha", e.message ?: e.toString(), null)
            }
        }
    }

    private fun salvar(origem: File, nome: String, mime: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val valores = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, nome)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Rede Lora")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, valores)
                ?: throw IllegalStateException("o sistema não criou o arquivo")
            contentResolver.openOutputStream(uri)!!.use { saida -> origem.inputStream().use { it.copyTo(saida) } }
            valores.clear()
            valores.put(MediaStore.Downloads.IS_PENDING, 0)
            contentResolver.update(uri, valores, null, null)
        } else {
            val pasta = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "Rede Lora")
            pasta.mkdirs()
            origem.copyTo(File(pasta, nome), overwrite = true)
        }
        return "Download/Rede Lora/$nome"
    }
}
