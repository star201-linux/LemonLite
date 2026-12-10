package xyz.star201.lemonlite

import java.util.concurrent.ConcurrentHashMap

/**
 * 从宿主递给「已经在运行的小程序窗口」的分享批次。
 *
 * 两个引擎在同一个进程里，所以一份进程内静态表就够：宿主写入 token，
 * 窗口回到前台时自己来取。token 指向 `<appId>/.share/<token>/`。
 */
object MiniappShareInbox {

    private val pending = ConcurrentHashMap<String, String>()

    fun put(appId: String, token: String) {
        if (appId.isEmpty() || token.isEmpty()) return
        pending[appId] = token
    }

    fun has(appId: String): Boolean = appId.isNotEmpty() && pending.containsKey(appId)

    /** 取走（一次性）；没有就返回 null。 */
    fun take(appId: String): String? {
        if (appId.isEmpty()) return null
        return pending.remove(appId)
    }
}
