package xyz.star201.lemonlite

import android.app.Activity
import android.os.Bundle

/**
 * 桌面快捷方式的入口。
 *
 * 只有它会对外 exported：桌面是别的应用，得有个能被拉起的落点。
 * 拉起之后先确认这个 appId 是本机真装着的，再把小程序作为独立任务打开。
 */
class ShortcutLaunchActivity : Activity() {

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val appId = intent?.getStringExtra(MiniappTaskActivity.EXTRA_APP_ID)?.trim().orEmpty()
        val known =
            appId.isNotEmpty() &&
                (MiniappShortcuts.isPinned(this, appId) || MiniappShortcuts.isInstalled(this, appId))
        if (known) {
            val title =
                intent?.getStringExtra(MiniappTaskActivity.EXTRA_TITLE)?.trim()
                    .takeUnless { it.isNullOrEmpty() } ?: appId
            MiniappTaskActivity.launch(
                this,
                appId,
                title,
                intent?.getStringExtra(MiniappTaskActivity.EXTRA_ICON),
            )
        }
        finish()
        overridePendingTransition(0, 0)
    }
}
