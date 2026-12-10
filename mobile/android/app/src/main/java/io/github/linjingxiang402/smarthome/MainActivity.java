package io.github.linjingxiang402.smarthome;

import android.app.AlertDialog;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.view.WindowManager;
import androidx.activity.OnBackPressedCallback;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import com.getcapacitor.BridgeActivity;

/**
 * 墙上中控屏用的安卓 App：
 * - 全屏（隐藏状态栏和导航栏，从屏幕边缘滑动可以临时呼出）
 * - 屏幕常亮（App 在前台时）
 * - 屏蔽返回键，防止老人误退出
 * - 开机自动启动见 BootReceiver
 */
public class MainActivity extends BridgeActivity {

    private static final String PREFS = "kiosk";
    private static final String KEY_ASKED_OVERLAY = "asked_overlay";

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);

        getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
            @Override
            public void handleOnBackPressed() {
                // 中控屏：忽略返回键
            }
        });

        askOverlayPermissionOnce();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) hideSystemBars();
    }

    @Override
    public void onResume() {
        super.onResume();
        hideSystemBars();
    }

    private void hideSystemBars() {
        WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
        WindowInsetsControllerCompat controller =
            WindowCompat.getInsetsController(getWindow(), getWindow().getDecorView());
        controller.hide(WindowInsetsCompat.Type.systemBars());
        controller.setSystemBarsBehavior(WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
    }

    /**
     * 安卓 10 及以上，App 要在开机后自己打开，需要「显示在其他应用的上层」权限。
     * 第一次打开时提示一次，用户可以以后在系统设置里自己开。
     */
    private void askOverlayPermissionOnce() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return;
        if (Settings.canDrawOverlays(this)) return;
        SharedPreferences prefs = getSharedPreferences(PREFS, MODE_PRIVATE);
        if (prefs.getBoolean(KEY_ASKED_OVERLAY, false)) return;
        prefs.edit().putBoolean(KEY_ASKED_OVERLAY, true).apply();

        new AlertDialog.Builder(this)
            .setTitle("开机自动打开")
            .setMessage("如果这台手机要当墙上的中控屏，请在下一个页面里打开「显示在其他应用的上层」，这样手机重启后会自动打开「我的家」。\n\n普通手机可以点「不用了」。")
            .setPositiveButton("去开启", (d, w) -> {
                Intent intent = new Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:" + getPackageName())
                );
                try {
                    startActivity(intent);
                } catch (Exception ignored) {
                    // 个别系统没有这个页面
                }
            })
            .setNegativeButton("不用了", null)
            .show();
    }
}
