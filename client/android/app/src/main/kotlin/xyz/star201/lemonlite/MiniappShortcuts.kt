package xyz.star201.lemonlite

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import java.io.File
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat

/**
 * 桌面快捷方式：一个小程序一条，点开就进它自己的任务。
 *
 * 名字与图标在创建时定下，宿主每次打开这个小程序会顺手刷新一次，
 * 所以小程序更新之后，桌面上的名字和图标也会跟着变。
 */
object MiniappShortcuts {

    /** 快捷方式 id 前缀；后面接 appId，同时作为「这条快捷方式属于谁」的唯一凭据。 */
    private const val ID_PREFIX = "miniapp:"

    const val STATE_AVAILABLE = "available"
    const val STATE_PINNED = "pinned"
    const val STATE_REQUESTED = "requested"
    const val STATE_UPDATED = "updated"
    const val STATE_UNSUPPORTED = "unsupported"
    const val STATE_FAILED = "failed"

    fun idOf(appId: String): String = ID_PREFIX + appId

    fun isSupported(context: Context): Boolean =
        try {
            ShortcutManagerCompat.isRequestPinShortcutSupported(context)
        } catch (e: Throwable) {
            false
        }

    fun isPinned(context: Context, appId: String): Boolean =
        try {
            ShortcutManagerCompat
                .getShortcuts(context, ShortcutManagerCompat.FLAG_MATCH_PINNED)
                .any { it.id == idOf(appId) }
        } catch (e: Throwable) {
            false
        }

    /**
     * 本机装着这个小程序吗。
     *
     * 桌面快捷方式的入口对外 exported，靠它把「随便构造一个 Intent 就能拉起来」
     * 收窄成「只能是本机真装着的那个」。有些桌面不会把已固定的快捷方式回报给
     * `getShortcuts`，所以入口处两个条件取「或」，不能只认 pinned。
     */
    fun isInstalled(context: Context, appId: String): Boolean {
        if (!appId.matches(Regex("^[\\w.\\-+]+$"))) return false
        val dir = File(context.applicationInfo.dataDir, "app/$appId")
        return File(dir, ".install.json").isFile || dir.isDirectory
    }

    fun state(context: Context, appId: String): String = when {
        !isSupported(context) -> STATE_UNSUPPORTED
        isPinned(context, appId) -> STATE_PINNED
        else -> STATE_AVAILABLE
    }

    /** 请求固定到桌面；已经固定过的改成原地更新。 */
    fun pin(
        context: Context,
        appId: String,
        title: String,
        icon: Bitmap,
        iconPath: String?,
    ): String {
        if (!isSupported(context)) return STATE_UNSUPPORTED
        if (isPinned(context, appId)) {
            return if (update(context, appId, title, icon, iconPath)) STATE_UPDATED else STATE_PINNED
        }
        return try {
            val sent =
                ShortcutManagerCompat.requestPinShortcut(
                    context,
                    build(context, appId, title, icon, iconPath),
                    null,
                )
            if (sent) STATE_REQUESTED else STATE_FAILED
        } catch (e: Throwable) {
            android.util.Log.w("LemonLite", "请求创建桌面快捷方式失败：$appId", e)
            STATE_FAILED
        }
    }

    fun update(
        context: Context,
        appId: String,
        title: String,
        icon: Bitmap,
        iconPath: String?,
    ): Boolean =
        try {
            ShortcutManagerCompat
                .updateShortcuts(context, listOf(build(context, appId, title, icon, iconPath)))
                .isNotEmpty()
        } catch (e: Throwable) {
            android.util.Log.w("LemonLite", "更新桌面快捷方式失败：$appId", e)
            false
        }

    private fun build(
        context: Context,
        appId: String,
        title: String,
        icon: Bitmap,
        iconPath: String?,
    ): ShortcutInfoCompat {
        val label = title.trim().take(40).ifBlank { appId }
        val intent =
            Intent(context, ShortcutLaunchActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = MiniappTaskActivity.documentUri(appId)
                putExtra(MiniappTaskActivity.EXTRA_APP_ID, appId)
                putExtra(MiniappTaskActivity.EXTRA_TITLE, label)
                // 带上图标路径：窗口第一帧就能把卡片画成小程序的样子
                putExtra(MiniappTaskActivity.EXTRA_ICON, iconPath)
            }
        return ShortcutInfoCompat.Builder(context, idOf(appId))
            // 桌面图标下面那行字放不下长名字，短标签单独收一次
            .setShortLabel(label.take(10))
            .setLongLabel(label)
            .setIcon(IconCompat.createWithBitmap(icon))
            .setIntent(intent)
            // 长期有效：桌面上的那条不该因为动态快捷方式被清理而消失
            .setLongLived(true)
            .build()
    }
}
