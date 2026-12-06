package xyz.star201.lemonlite

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * 系统分享面板里的「用小程序打开」。
 *
 * 无界面：收下文本 / 文件后把内容交给 [ShareInbox]，再把宿主拉到前台，
 * 由 Flutter 侧弹出「选择哪个小程序」。
 */
class ShareTargetActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            val inbox = File(filesDir, INBOX_DIR)
            ShareInbox.cleanup(inbox)
            buildPayload(intent)?.let { ShareInbox.put(it.toString()) }
        } catch (e: Throwable) {
            android.util.Log.w("LemonLite", "解析分享内容失败", e)
        }
        startHost()
        finish()
    }

    private fun startHost() {
        try {
            val host = Intent(this, MainActivity::class.java).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                )
            }
            startActivity(host)
        } catch (e: Throwable) {
            android.util.Log.w("LemonLite", "回到宿主失败", e)
        }
    }

    private fun buildPayload(intent: Intent?): JSONObject? {
        if (intent == null) return null
        val action = intent.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return null

        val type = intent.type?.takeIf { it.isNotBlank() } ?: "*/*"
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty()
        val subject = intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString().orEmpty()

        val uris = ArrayList<Uri>()
        if (action == Intent.ACTION_SEND_MULTIPLE) {
            @Suppress("DEPRECATION")
            val raw = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
            if (raw != null) {
                for (item in raw) {
                    if (item != null) uris.add(item)
                }
            }
        } else {
            @Suppress("DEPRECATION")
            val single = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            if (single != null) uris.add(single)
        }

        val files = JSONArray()
        for (uri in uris) {
            val copied = copyToInbox(uri) ?: continue
            files.put(
                JSONObject().apply {
                    put("name", copied.first)
                    put("path", copied.second.absolutePath)
                    put("size", copied.second.length())
                    put("mimeType", contentResolver.getType(uri) ?: type)
                }
            )
        }
        if (text.isBlank() && files.length() == 0) return null

        // 很多应用分享时 type 是 */*，用文件自己的类型补上，否则下游按类型筛不到
        var effectiveType = type
        if (effectiveType == "*/*" || effectiveType.isBlank()) {
            val first = files.optJSONObject(0)?.optString("mimeType").orEmpty()
            if (first.isNotBlank() && first != "*/*") effectiveType = first
        }

        return JSONObject().apply {
            put("mimeType", effectiveType)
            if (text.isNotEmpty()) put("text", text)
            if (subject.isNotEmpty()) put("subject", subject)
            if (files.length() > 0) put("files", files)
        }
    }

    private fun copyToInbox(uri: Uri): Pair<String, File>? {
        return try {
            val name = safeName(displayName(uri))
            val dir = File(filesDir, "$INBOX_DIR/${UUID.randomUUID()}").apply { mkdirs() }
            val target = File(dir, name)
            val input = contentResolver.openInputStream(uri) ?: return null
            input.use { source ->
                target.outputStream().use { sink -> source.copyTo(sink) }
            }
            Pair(name, target)
        } catch (e: Throwable) {
            android.util.Log.w("LemonLite", "复制分享文件失败：$uri", e)
            null
        }
    }

    private fun displayName(uri: Uri): String? {
        return try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (e: Throwable) {
            null
        }
    }

    private fun safeName(raw: String?): String {
        val base = (raw ?: "shared")
            .substringAfterLast('/')
            .substringAfterLast('\\')
            .replace(Regex("""[\\/:*?"<>|\u0000-\u001f]"""), "_")
            .trim()
        if (base.isEmpty() || base == "." || base == "..") return "shared"
        return if (base.length <= 80) base else base.takeLast(80)
    }

    companion object {
        const val INBOX_DIR = "share-inbox"
    }
}
