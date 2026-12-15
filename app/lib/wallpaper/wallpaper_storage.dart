// 背景图存在哪：手机和电脑上存成 App 自己目录里的一个文件；网页版没有文件，存在浏览器里。
export 'wallpaper_storage_web.dart' if (dart.library.io) 'wallpaper_storage_io.dart';
