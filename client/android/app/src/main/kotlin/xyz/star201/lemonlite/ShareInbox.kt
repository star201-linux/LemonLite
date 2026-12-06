package xyz.star201.lemonlite

import java.io.File

/**
 * 系统分享进来的内容暂存区。
 *
 * [ShareTargetActivity] 收下分享后写进来，宿主 Flutter 起来后用
 * `takeShareIntent` 取走；热启动时由 MainActivity 主动发信号。
 */
object ShareInbox {

    private var pending: String? = null

    @Synchronized
    fun put(json: String) {
        pending = json
    }

    @Synchronized
    fun consume(): String? {
        val value = pending
        pending = null
        return value
    }

    @Synchronized
    fun hasPending(): Boolean = pending != null

    /** 清掉一天前的收件箱目录，避免分享后没打开小程序时一直堆着。 */
    fun cleanup(root: File) {
        val cutoff = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
        val children = try {
            root.listFiles()
        } catch (e: Throwable) {
            null
        } ?: return
        for (child in children) {
            if (child.lastModified() < cutoff) {
                try {
                    child.deleteRecursively()
                } catch (_: Throwable) {
                }
            }
        }
    }
}
