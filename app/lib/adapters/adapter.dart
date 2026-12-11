import '../models.dart';

/// 界面只和这个接口打交道。
/// 现在用 MockAdapter（模拟数据），以后换成 TuyaAdapter（通过 Cloudflare Worker 调涂鸦云），界面代码不用改。
/// 涂鸦的密钥只放在 Worker 里，App 里永远不会有。
abstract class DeviceAdapter {
  /// 适配器名称，显示在设置里
  String get label;

  /// 是否模拟模式
  bool get isMock;

  /// 登录，成功返回 token
  Future<String> login(String password);

  /// 检查 token 是否仍然有效
  Future<bool> checkToken(String token);

  void setToken(String? token);

  /// 读取全部设备状态（轮询用）
  Future<StateMap> getStates();

  /// 下发指令
  Future<void> send(Command cmd);
}

/// 登录失效
class AuthError implements Exception {
  const AuthError([this.message = '登录已失效，请重新登录']);
  final String message;
  @override
  String toString() => message;
}

/// 给用户看的错误
class AppError implements Exception {
  const AppError(this.message);
  final String message;
  @override
  String toString() => message;
}
