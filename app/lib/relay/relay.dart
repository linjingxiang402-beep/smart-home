// 家里中转：让这台设备替服务器把请求转给涂鸦（见 relay_io.dart）。
// 网页版没有 dart:io，用一个什么都不做的版本。
export 'relay_stub.dart' if (dart.library.io) 'relay_io.dart';
