// 正式版不弹出黑色命令行窗口，不要删除
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

fn main() {
    smart_home_lib::run();
}
