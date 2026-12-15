import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'adapters/adapter.dart';
import 'adapters/mock_adapter.dart';
import 'adapters/remote_adapter.dart';
import 'config.dart';
import 'settings.dart';
import 'ui/home_screen.dart';
import 'ui/login_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/basics.dart';
import 'wallpaper/wallpaper.dart';

const _tokenKey = 'auth-token';
const _serverKey = 'server-url';

/// 编译时写进 App 的服务器地址（GitHub 仓库变量 SERVER_URL）；空的就是模拟模式
const defaultServerUrl = String.fromEnvironment('SERVER_URL');

/// 有服务器地址就连真实设备，没有就用模拟数据
Future<DeviceAdapter> createAdapter(String serverUrl) async =>
    serverUrl.isEmpty ? await MockAdapter.create() : RemoteAdapter(serverUrl);

/// 中控屏模式整体放大的比例（和网页版 16px → 19px 一样）
const _kioskScale = 19 / 16;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: C.bg1,
    ),
  );

  try {
    await loadHome();
  } catch (e) {
    runApp(_ErrorApp('设备清单 devices.json 读取失败：\n$e'));
    return;
  }
  final settings = await SettingsStore.load();
  final wallpaper = WallpaperStore();
  await wallpaper.load();
  final prefs = await SharedPreferences.getInstance();
  final serverUrl = normalizeServerUrl(prefs.getString(_serverKey) ?? defaultServerUrl);
  final adapter = await createAdapter(serverUrl);
  var token = prefs.getString(_tokenKey);
  if (token != null && !await adapter.checkToken(token)) token = null;
  adapter.setToken(token);

  runApp(
    App(
      adapter: adapter,
      serverUrl: serverUrl,
      settings: settings,
      prefs: prefs,
      initialToken: token,
      wallpaper: wallpaper,
    ),
  );
}

class App extends StatefulWidget {
  const App({
    super.key,
    required this.adapter,
    required this.serverUrl,
    required this.settings,
    required this.prefs,
    this.initialToken,
    this.wallpaper,
  });
  final DeviceAdapter adapter;
  final String serverUrl;
  final SettingsStore settings;
  final SharedPreferences prefs;
  final String? initialToken;

  /// 自定义背景图；不传就用默认背景（测试里）
  final WallpaperStore? wallpaper;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late String? _token = widget.initialToken;
  late DeviceAdapter _adapter = widget.adapter;
  late String _server = widget.serverUrl;
  late final WallpaperStore _wallpaper = widget.wallpaper ?? WallpaperStore();

  Future<void> _login(String password, bool remember, String server) async {
    server = normalizeServerUrl(server);
    if (server != _server) {
      // 换了服务器地址：换数据来源，并记在本机
      final next = await createAdapter(server);
      await widget.prefs.setString(_serverKey, server);
      setState(() {
        _adapter = next;
        _server = server;
      });
    }
    final t = await _adapter.login(password);
    _adapter.setToken(t);
    if (remember) {
      await widget.prefs.setString(_tokenKey, t);
    } else {
      await widget.prefs.remove(_tokenKey);
    }
    setState(() => _token = t);
  }

  void _logout() {
    _adapter.setToken(null);
    widget.prefs.remove(_tokenKey);
    setState(() => _token = null);
  }

  @override
  Widget build(BuildContext context) {
    return WallpaperScope(
      store: _wallpaper,
      child: ListenableBuilder(
        listenable: widget.settings,
        builder: (context, _) => MaterialApp(
          title: '我的家',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          // 中控屏模式：整个界面（包括对话框）放大一号
          builder: (context, child) => UiScale(scale: widget.settings.value.kiosk ? _kioskScale : 1, child: child!),
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            switchInCurve: Motion.ease,
            switchOutCurve: Motion.std,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(a), child: child),
            ),
            child: _token == null
                ? LoginScreen(key: const ValueKey('login'), serverUrl: _server, onLogin: _login)
                : HomeScreen(
                    key: ValueKey('home:$_server'),
                    adapter: _adapter,
                    settings: widget.settings,
                    onLogout: _logout,
                  ),
          ),
        ),
      ),
    );
  }
}

class _ErrorApp extends StatelessWidget {
  const _ErrorApp(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, style: const TextStyle(fontSize: 16)),
        ),
      ),
    ),
  );
}
