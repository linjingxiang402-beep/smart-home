import 'package:material_ui/material_ui.dart';

import '../adapters/adapter.dart';
import '../config.dart';
import '../platform.dart';
import '../settings.dart';
import 'theme.dart';
import 'widgets/basics.dart';
import 'widgets/controls.dart';
import 'widgets/dialogs.dart';

/// 编译时传入的版本号（GitHub Actions 里用 --dart-define=APP_VERSION=...）
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '开发版');

class SettingsDialog extends StatelessWidget {
  const SettingsDialog({super.key, required this.store, required this.adapter, required this.onResetMock, required this.onLogout});
  final SettingsStore store;
  final DeviceAdapter adapter;
  final VoidCallback onResetMock;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final s = store.value;
          return AppDialog(
            title: '设置（仅对这台设备生效）',
            children: [
              _Section(
                first: true,
                child: Row(
                  children: [
                    const Expanded(
                      child: _Label(
                        '中控屏模式',
                        '大字大按钮、屏幕常亮；打开后设置按钮要长按或连点三下才能打开',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Toggle(value: s.kiosk, onChanged: (v) => store.update((x) => x.copyWith(kiosk: v))),
                  ],
                ),
              ),
              _Section(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Label('问候语称呼', '显示在「下午好」后面，例如「爸妈」；可以不填'),
                    _NameField(initial: s.name, onChanged: (v) => store.update((x) => x.copyWith(name: v))),
                  ],
                ),
              ),
              _Section(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Label('本机所在楼层', '打开 App 时显示这一层；中控屏模式下 2 分钟没人操作会自动回到这一层'),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final f in home.floors)
                        ChoiceChipX(
                          label: f.name,
                          selected: s.homeFloor == f.id,
                          onTap: () => store.update((x) => x.copyWith(homeFloor: f.id)),
                        ),
                    ]),
                  ],
                ),
              ),
              _Section(
                child: _Label(
                  '屏幕常亮',
                  isAndroid
                      ? '✅ 已开启：App 在前台时屏幕一直亮着。最稳妥的做法：再在安卓「开发者选项」里打开「充电时保持唤醒」。'
                      : s.kiosk
                          ? '✅ 已开启：中控屏模式下 App 在前台时屏幕一直亮着。'
                          : '打开中控屏模式后生效。',
                ),
              ),
              _Section(child: _Label('版本', '$platformLabel · $appVersion')),
              _Section(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Label('数据来源', adapter.label),
                    if (adapter.isMock) AppButton(label: '重置模拟数据', onPressed: onResetMock),
                  ],
                ),
              ),
              _Section(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AppButton(label: '退出登录', kind: BtnKind.dangerOutline, onPressed: onLogout),
                ),
              ),
            ],
          );
        },
      );
}

class _Section extends StatelessWidget {
  const _Section({required this.child, this.first = false});
  final Widget child;
  final bool first;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.only(top: first ? 0 : 12, bottom: 12),
        decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: C.glassLine))),
        child: child,
      );
}

class _Label extends StatelessWidget {
  const _Label(this.title, this.desc);
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(desc, style: const TextStyle(fontSize: 13, color: C.muted, height: 1.5)),
          ],
        ),
      );
}

class _NameField extends StatefulWidget {
  const _NameField({required this.initial, required this.onChanged});
  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        maxLength: 12,
        onChanged: widget.onChanged,
        style: const TextStyle(fontSize: 16),
        decoration: inputDecoration('不填就只显示问候语').copyWith(counterText: ''),
      );
}

InputDecoration inputDecoration(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: C.faint),
      filled: true,
      fillColor: const Color(0x40000000),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.glassLine)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.cool, width: 1.5)),
    );
