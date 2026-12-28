package com.adil.fintrack

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Adds a folder picker and file writing for the automatic backup. */
class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fintrack/folder")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> pick(result)
                    "write" -> {
                        val uri = Uri.parse(call.argument<String>("uri")!!)
                        val name = call.argument<String>("name")!!
                        val content = call.argument<String>("content")!!
                        val prefix = call.argument<String>("prefix")!!
                        val keep = call.argument<Int>("keep")!!
                        thread {
                            try {
                                write(uri, name, content)
                                prune(uri, prefix, keep)
                                runOnUiThread { result.success(null) }
                            } catch (error: Exception) {
                                runOnUiThread { result.error("write", error.message, null) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun pick(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "A folder is already being chosen", null)
            return
        }
        pendingPick = result
        try {
            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), PICK_FOLDER)
        } catch (error: Exception) {
            pendingPick = null
            result.error("pick", error.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_FOLDER) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            // Keeps access after the app is closed or the phone restarts.
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
            val name = DocumentsContract.getTreeDocumentId(uri)
                .substringAfter(':')
                .ifEmpty { "Chosen folder" }
            result.success(mapOf("uri" to uri.toString(), "name" to name))
        } catch (error: Exception) {
            result.error("pick", error.message, null)
        }
    }

    private fun write(tree: Uri, name: String, content: String) {
        val folder = DocumentsContract.buildDocumentUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val file = DocumentsContract.createDocument(contentResolver, folder, "application/json", name)
            ?: throw IllegalStateException("Could not create the file")
        try {
            contentResolver.openOutputStream(file)!!.use {
                it.write(content.toByteArray(Charsets.UTF_8))
            }
        } catch (error: Exception) {
            DocumentsContract.deleteDocument(contentResolver, file)
            throw error
        }
    }

    /** Deletes all but the newest backups. Their names sort by date. */
    private fun prune(tree: Uri, prefix: String, keep: Int) {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
        )
        val backups = mutableListOf<Pair<String, String>>()
        contentResolver.query(children, columns, null, null, null)?.use {
            while (it.moveToNext()) {
                val name = it.getString(1) ?: continue
                if (name.startsWith(prefix)) backups.add(name to it.getString(0))
            }
        }
        for ((_, id) in backups.sortedByDescending { it.first }.drop(keep)) {
            try {
                val file = DocumentsContract.buildDocumentUriUsingTree(tree, id)
                DocumentsContract.deleteDocument(contentResolver, file)
            } catch (_: Exception) {
                // An old file left behind does no harm.
            }
        }
    }

    private companion object {
        const val PICK_FOLDER = 4711
    }
}
