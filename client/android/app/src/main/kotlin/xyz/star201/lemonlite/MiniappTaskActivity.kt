package xyz.star201.lemonlite

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.net.Uri

/** 小程序独立窗口：独占一条任务，卡片使用小程序自己的名字与图标。 */
class MiniappTaskActivity : MainActivity() {

    companion object {
        /** Intent 里带的三个参数；与 MainActivity.openMiniappWindow 逐字一致。 */
        const val EXTRA_APP_ID = "lemonlite.miniapp.appId"
        const val EXTRA_TITLE = "lemonlite.miniapp.title"
        const val EXTRA_ICON = "lemonlite.miniapp.iconPath"

        private const val ROUTE_PREFIX = "/miniapp-window"
        private const val DOCUMENT_PREFIX = "lemonlite://miniapp/"

        fun documentUri(appId: String): Uri = Uri.parse(DOCUMENT_PREFIX + Uri.encode(appId))

        /**
         * 打开某个小程序的独立任务；已经有这张卡就把它提到前台。
         *
         * 这两种情况都不能新起一条任务：`MULTIPLE_TASK` 每次都会造一张新卡，
         * 同一个小程序就会在切换器里出现两张一模一样的卡片。
         */
        fun launch(
            context: Context,
            appId: String,
            title: String,
            iconPath: String?,
        ): Boolean {
            if (appId.isBlank()) return false
            if (focusExisting(context, appId)) return true

            return try {
                val intent =
                    Intent(context, MiniappTaskActivity::class.java).apply {
                        data = documentUri(appId)
                        putExtra(EXTRA_APP_ID, appId)
                        putExtra(EXTRA_TITLE, title)
                        putExtra(EXTRA_ICON, iconPath)
                        // MULTIPLE_TASK 保证新任务；NEW_TASK 是它的前提条件。
                        // 两个都是 API 1 就有的行为，不依赖任何厂商扩展。
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_MULTIPLE_TASK)
                    }
                context.startActivity(intent)
                true
            } catch (e: Throwable) {
                android.util.Log.w("LemonLite", "打开小程序窗口失败：$appId", e)
                false
            }
        }

        fun focusExisting(context: Context, appId: String): Boolean {
            return try {
                val manager = context.getSystemService(ActivityManager::class.java) ?: return false
                val uri = documentUri(appId)
                val existing =
                    manager.appTasks.firstOrNull { task ->
                        val base = task.taskInfo.baseIntent
                        base != null &&
                            base.component?.className == MiniappTaskActivity::class.java.name &&
                            base.data == uri
                    } ?: return false
                existing.moveToFront()
                true
            } catch (e: Throwable) {
                android.util.Log.w("LemonLite", "复用已有小程序任务失败：$appId", e)
                false
            }
        }
    }

    private val extraAppId: String
        get() = intent?.getStringExtra(EXTRA_APP_ID)?.trim().orEmpty()

    private val extraTitle: String
        get() = intent?.getStringExtra(EXTRA_TITLE)?.trim().takeUnless { it.isNullOrEmpty() }
            ?: extraAppId

    /** 只对窗口为 true：`finishTask` 通道方法靠它决定要不要真的结束任务。 */
    override val isTaskWindow: Boolean
        get() = true

    override fun getInitialRoute(): String? {
        val appId = extraAppId
        if (appId.isEmpty()) return null
        return Uri.parse(ROUTE_PREFIX)
            .buildUpon()
            .appendQueryParameter("appId", appId)
            .appendQueryParameter("title", extraTitle)
            .build()
            .toString()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        setTitle(extraTitle)
        applyTaskDescription(extraTitle, intent?.getStringExtra(EXTRA_ICON), force = true)

        android.util.Log.i(
            "LemonLite",
            "小程序窗口启动：appId=$extraAppId taskId=$taskId isTaskRoot=${isTaskRoot()} 标题=$extraTitle",
        )
    }

    override fun onPostResume() {
        super.onPostResume()
        val icon = intent?.getStringExtra(EXTRA_ICON)
        setTitle(extraTitle)
        applyTaskDescription(extraTitle, icon, force = true)
        // 部分 ROM 在窗口可见后会用 ActivityInfo 重建卡片，延迟再补一次
        window?.decorView?.postDelayed({
            if (!isFinishing && !isDestroyed) {
                applyTaskDescription(extraTitle, icon, force = true)
            }
        }, 300L)
        // 窗口被提到前台：可能有新的分享内容在收件箱里等着它
        if (MiniappShareInbox.has(extraAppId)) {
            nativeChannel?.invokeMethod("shareAvailable", null)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) applyTaskDescription(extraTitle, intent?.getStringExtra(EXTRA_ICON), force = true)
    }

    override fun onPause() {
        super.onPause()
        // 用户按 Home 离开时再写一次，此时卡片即将被 Recents 取用
        applyTaskDescription(extraTitle, intent?.getStringExtra(EXTRA_ICON), force = true)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun takePendingShareToken(): String? = MiniappShareInbox.take(extraAppId)
}
