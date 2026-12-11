import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'adapters/adapter.dart';
import 'adapters/mock_adapter.dart';
import 'config.dart';
import 'settings.dart';
import 'ui/home_screen.dart';
import 'ui/login_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/basics.dart';

const _tokenKey = 'auth-token';

/// 中控屏模式整体放大的比例（和网页版 16px → 19px 一样）
const _kioskScale = 19 / 16;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: C.bg1,
  ));

  try {
    await loadHome();
  } catch (e) {
    runApp(_ErrorApp('设备清单 devices.json 读取失败：\n$e'));
    return;
  }
  final settings = await SettingsStore.load();
  // 第二阶段：这里换成 TuyaAdapter（通过 Worker 连接涂鸦云）
  final DeviceAdapter adapter = await MockAdapter.create();
  final prefs = await SharedPreferences.getInstance();
  var token = prefs.getString(_tokenKey);
  if (token != null && !await adapter.checkToken(token)) token = null;
  adapter.setToken(token);

  runApp(App(adapter: adapter, settings: settings, prefs: prefs, initialToken: token));
}

class App extends StatefulWidget {
  const App({super.key, required this.adapter, required this.settings, required this.prefs, this.initialToken});
  final DeviceAdapter adapter;
  final SettingsStore settings;
  final SharedPreferences prefs;
  final String? initialToken;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late String? _token = widget.initialToken;

  Future<void> _login(String password, bool remember) async {
    final t = await widget.adapter.login(password);
    widget.adapter.setToken(t);
    if (remember) {
      await widget.prefs.setString(_tokenKey, t);
    } else {
      await widget.prefs.remove(_tokenKey);
    }
    setState(() => _token = t);
  }

  void _logout() {
    widget.adapter.setToken(null);
    widget.prefs.remove(_tokenKey);
    setState(() => _token = null);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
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
              ? LoginScreen(key: const ValueKey('login'), isMock: widget.adapter.isMock, onLogin: _login)
              : HomeScreen(key: const ValueKey('home'), adapter: widget.adapter, settings: widget.settings, onLogout: _logout),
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
          body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(message, style: const TextStyle(fontSize: 16)))),
        ),
      );
}
