package io.github.linjingxiang402.smarthome

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * 手机开机（或 App 更新）后自动打开 App。
 * 注意：
 * - 安装后要先手动打开一次 App，系统才会把开机广播发给它
 * - 安卓 10 及以上还需要「显示在其他应用的上层」权限（MainActivity 第一次启动时会提示）
 * - 小米、华为、OPPO、vivo 等系统还要在手机管家里允许「自启动」
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            "android.intent.action.QUICKBOOT_POWERON",
            "com.htc.intent.action.QUICKBOOT_POWERON" -> {
                val launch = Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                try {
                    context.startActivity(launch)
                } catch (_: Exception) {
                    // 没有权限时系统会拒绝，忽略即可
                }
            }
        }
    }
}
