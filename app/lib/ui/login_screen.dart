import 'package:material_ui/material_ui.dart';

import '../adapters/adapter.dart';
import 'settings_dialog.dart' show inputDecoration;
import 'theme.dart';
import 'widgets/basics.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.serverUrl, required this.onLogin});

  /// 当前的服务器地址，空的就是模拟模式
  final String serverUrl;
  final Future<void> Function(String password, bool remember, String serverUrl) onLogin;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _password = TextEditingController();
  late final _server = TextEditingController(text: widget.serverUrl);
  late bool _showServer = widget.serverUrl.isEmpty;
  bool _remember = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onLogin(_password.text, _remember, _server.text);
    } catch (e) {
      if (mounted) setState(() => _error = e is AppError ? e.message : (e is AuthError ? e.message : '登录失败'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg1,
      body: Stack(
        children: [
          const Positioned.fill(child: Background()),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 352),
                child: Glass(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        '我的家',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 24),
                      const Text('密码', style: TextStyle(fontSize: 15, color: C.muted)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        autofocus: true,
                        onSubmitted: (_) => _submit(),
                        style: const TextStyle(fontSize: 17),
                        decoration: inputDecoration(''),
                      ),
                      const SizedBox(height: 14),
                      Pressable(
                        scale: 0.98,
                        onTap: () => setState(() => _remember = !_remember),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: Motion.color,
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: _remember ? C.cool : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: _remember ? C.cool : C.muted, width: 1.5),
                              ),
                              child: AnimatedOpacity(
                                opacity: _remember ? 1 : 0,
                                duration: Motion.fade,
                                child: const Icon(Icons.check_rounded, size: 16, color: C.coolInk),
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(child: Text('在这台设备上保持登录（中控屏请勾选）', style: TextStyle(fontSize: 15))),
                          ],
                        ),
                      ),
                      AnimatedSize(
                        duration: Motion.move,
                        curve: Motion.ease,
                        child: _error == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(_error!, style: const TextStyle(color: C.danger, fontSize: 15)),
                              ),
                      ),
                      const SizedBox(height: 18),
                      AppButton(
                        label: _busy ? '登录中…' : '登录',
                        kind: BtnKind.primary,
                        large: true,
                        expand: true,
                        onPressed: _busy ? null : _submit,
                      ),
                      const SizedBox(height: 16),
                      _serverSection(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _serverSection() {
    final host = Uri.tryParse(widget.serverUrl)?.host ?? widget.serverUrl;
    return AnimatedSize(
      duration: Motion.move,
      curve: Motion.ease,
      alignment: Alignment.topCenter,
      child: _showServer
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('服务器地址', style: TextStyle(fontSize: 15, color: C.muted)),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('server'),
                  controller: _server,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit(),
                  style: const TextStyle(fontSize: 15),
                  decoration: inputDecoration('例如 smart-home-api.xxx.workers.dev'),
                ),
                const SizedBox(height: 8),
                Text(
                  _server.text.trim().isEmpty ? '不填就是模拟模式：不连接真实设备，输入任意密码即可登录。' : '连接家里的真实设备，密码是家里设好的登录密码。',
                  textAlign: TextAlign.center,
                  style: T.sub,
                ),
              ],
            )
          : Pressable(
              scale: 0.98,
              onTap: () => setState(() => _showServer = true),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('服务器：$host　更改', textAlign: TextAlign.center, style: T.sub),
              ),
            ),
    );
  }
}
