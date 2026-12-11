package io.github.linjingxiang402.smarthome

import android.app.AlertDialog
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterActivity

/**
 * 墙上中控屏用的安卓 App：
 * - 全屏（隐藏状态栏和导航栏，从屏幕边缘滑动可以临时呼出）
 * - 屏幕常亮（App 在前台时）
 * - 返回键不退出 App（在 Flutter 里处理）
 * - 开机自动启动见 BootReceiver
 */
class MainActivity : FlutterActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        askOverlayPermissionOnce()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars()
    }

    override fun onResume() {
        super.onResume()
        hideSystemBars()
    }

    private fun hideSystemBars() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        val controller = WindowCompat.getInsetsController(window, window.decorView)
        controller.hide(WindowInsetsCompat.Type.systemBars())
        controller.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
    }

    /**
     * 安卓 10 及以上，App 要在开机后自己打开，需要「显示在其他应用的上层」权限。
     * 第一次打开时提示一次，以后可以在系统设置里自己开。
     */
    private fun askOverlayPermissionOnce() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        if (Settings.canDrawOverlays(this)) return
        val prefs = getSharedPreferences("kiosk", MODE_PRIVATE)
        if (prefs.getBoolean("asked_overlay", false)) return
        prefs.edit().putBoolean("asked_overlay", true).apply()

        AlertDialog.Builder(this)
            .setTitle("开机自动打开")
            .setMessage("如果这台手机要当墙上的中控屏，请在下一个页面里打开「显示在其他应用的上层」，这样手机重启后会自动打开「我的家」。\n\n普通手机可以点「不用了」。")
            .setPositiveButton("去开启") { _, _ ->
                try {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                } catch (_: Exception) {
                    // 个别系统没有这个页面
                }
            }
            .setNegativeButton("不用了", null)
            .show()
    }
}
