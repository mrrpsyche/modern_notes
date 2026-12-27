package com.example.modern_notes

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var backup = ""

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "modern_notes/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "share" -> {
                        val send = Intent(Intent.ACTION_SEND)
                            .setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                        startActivity(Intent.createChooser(send, "Share note"))
                        result.success(null)
                    }
                    "save" -> {
                        backup = call.arguments as String
                        pending = result
                        val create = Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("application/json")
                            .putExtra(Intent.EXTRA_TITLE, "notes-backup.json")
                        startActivityForResult(create, 1)
                    }
                    "open" -> {
                        pending = result
                        val open = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("*/*")
                        startActivityForResult(open, 2)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 1 && requestCode != 2) return
        val result = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            if (requestCode == 1) {
                contentResolver.openOutputStream(uri, "wt")!!.use {
                    it.write(backup.toByteArray())
                }
                result.success("saved")
            } else {
                val text = contentResolver.openInputStream(uri)!!
                    .bufferedReader()
                    .use { it.readText() }
                result.success(text)
            }
        } catch (e: Exception) {
            result.error("file", e.message, null)
        }
    }
}
