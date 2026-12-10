package io.github.linjingxiang402.smarthome;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * 手机开机（或 App 更新）后自动打开 App。
 * 注意：
 * - 安装后要先手动打开一次 App，系统才会把开机广播发给它
 * - 安卓 10 及以上还需要「显示在其他应用的上层」权限（MainActivity 第一次启动时会提示）
 * - 小米、华为、OPPO、vivo 等系统还要在手机管家里允许「自启动」
 */
public class BootReceiver extends BroadcastReceiver {

    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        if (action == null) return;
        switch (action) {
            case Intent.ACTION_BOOT_COMPLETED:
            case Intent.ACTION_MY_PACKAGE_REPLACED:
            case "android.intent.action.QUICKBOOT_POWERON":
            case "com.htc.intent.action.QUICKBOOT_POWERON":
                Intent launch = new Intent(context, MainActivity.class);
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
                try {
                    context.startActivity(launch);
                } catch (Exception ignored) {
                    // 没有权限时系统会拒绝，忽略即可
                }
                break;
            default:
                break;
        }
    }
}
