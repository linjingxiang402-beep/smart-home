/// Windows 版只是把网页界面装进一个窗口里，所有逻辑都在 web/ 里。
#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .run(tauri::generate_context!())
        .expect("启动「我的家」失败");
}
