import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../adapters/adapter.dart';
import '../config.dart';
import '../platform.dart';
import '../relay/relay.dart';
import '../settings.dart';
import '../wallpaper/wallpaper.dart';
import 'theme.dart';
import 'widgets/basics.dart';
import 'widgets/controls.dart';
import 'widgets/dialogs.dart';

/// 编译时传入的版本号（GitHub Actions 里用 --dart-define=APP_VERSION=...）
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '开发版');

class SettingsDialog extends StatelessWidget {
  const SettingsDialog({
    super.key,
    required this.store,
    required this.adapter,
    required this.onResetMock,
    required this.onLogout,
    this.relay,
  });
  final SettingsStore store;
  final DeviceAdapter adapter;
  final VoidCallback onResetMock;
  final VoidCallback onLogout;

  /// 家里中转（只在已登录真实服务器、而且是能当中转的平台时有）
  final TuyaRelay? Function()? relay;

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
                const Expanded(child: _Label('中控屏模式', '大字大按钮、屏幕常亮；打开后设置按钮要长按或连点三下才能打开')),
                const SizedBox(width: 12),
                Toggle(
                  value: s.kiosk,
                  onChanged: (v) => store.update((x) => x.copyWith(kiosk: v)),
                ),
              ],
            ),
          ),
          _Section(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Label('问候语称呼', '显示在「下午好」后面，例如「爸妈」；可以不填'),
                _NameField(
                  initial: s.name,
                  onChanged: (v) => store.update((x) => x.copyWith(name: v)),
                ),
              ],
            ),
          ),
          _Section(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Label('本机所在楼层', '打开 App 时显示这一层；中控屏模式下 2 分钟没人操作会自动回到这一层'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final f in home.floors)
                      ChoiceChipX(
                        label: f.name,
                        selected: s.homeFloor == f.id,
                        onTap: () => store.update((x) => x.copyWith(homeFloor: f.id)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const _Section(child: _WallpaperSection()),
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
          if (!adapter.isMock && TuyaRelay.supported)
            _Section(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: _Label(
                          '家里中转',
                          '涂鸦只接受从国内连过去，服务器在国外，要靠家里的一台设备转一下。'
                              '家里的中控屏请打开（一直开着 App、插着电、连着 Wi-Fi）；在国外的手机请关掉。',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Toggle(
                        value: s.relay,
                        onChanged: (v) => store.update((x) => x.copyWith(relay: v)),
                      ),
                    ],
                  ),
                  if (s.relay && relay != null) _RelayStatusLine(relay: relay!),
                ],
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
    decoration: BoxDecoration(
      border: first ? null : const Border(top: BorderSide(color: C.glassLine)),
    ),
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
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: C.glassLine),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: C.cool, width: 1.5),
  ),
);

/// 显示中转的连接状态（设置里的开关一变，HomeScreen 会重建中转，这里每秒取一次最新的）
class _RelayStatusLine extends StatefulWidget {
  const _RelayStatusLine({required this.relay});
  final TuyaRelay? Function() relay;

  @override
  State<_RelayStatusLine> createState() => _RelayStatusLineState();
}

class _RelayStatusLineState extends State<_RelayStatusLine> {
  TuyaRelay? _r;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _bind();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(_bind));
  }

  void _bind() {
    final r = widget.relay();
    if (identical(r, _r)) return;
    _r?.removeListener(_changed);
    _r = r;
    _r?.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _RelayStatusLine old) {
    super.didUpdateWidget(old);
    _bind();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _r?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final status = r?.status ?? RelayStatus.connecting;
    final color = switch (status) {
      RelayStatus.online => C.ok,
      RelayStatus.error => C.danger,
      _ => C.muted,
    };
    final lines = [
      '状态：${status.label}',
      if (r != null && r.forwarded > 0) '已转发 ${r.forwarded} 次',
      if (status != RelayStatus.online && r?.lastError != null) '原因：${r!.lastError}',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(lines.join('　'), style: TextStyle(color: color, fontSize: 14)),
    );
  }
}

/// 背景图：从相册选一张照片（比如风景照），调亮度和模糊程度；只对这台设备生效
class _WallpaperSection extends StatefulWidget {
  const _WallpaperSection();

  @override
  State<_WallpaperSection> createState() => _WallpaperSectionState();
}

class _WallpaperSectionState extends State<_WallpaperSection> {
  bool _busy = false;
  String? _error;

  Future<void> _pick(WallpaperStore w) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await w.pick();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = WallpaperScope.maybeOf(context);
    if (w == null) return const SizedBox.shrink();
    final bytes = w.bytes;
    Widget levels(String title, BgLevel value, String Function(BgLevel) label, ValueChanged<BgLevel> onTap) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, color: C.muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in BgLevel.values) ChoiceChipX(label: label(v), selected: value == v, onTap: () => onTap(v)),
            ],
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('背景图', '可以换成自己的照片，比如风景照。照片会模糊、压暗一点，保证字看得清；只对这台设备生效'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 小预览
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 64,
                height: 108,
                child: bytes != null
                    ? Image(
                        image: ResizeImage(MemoryImage(bytes), width: 256, height: 256, policy: ResizeImagePolicy.fit),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    : const Background(),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppButton(
                    label: _busy ? '正在打开相册…' : (bytes == null ? '从相册选一张' : '换一张'),
                    icon: Icons.photo_library_outlined,
                    onPressed: _busy ? null : () => _pick(w),
                  ),
                  if (bytes != null) ...[
                    const SizedBox(height: 8),
                    AppButton(label: '换回默认背景', onPressed: _busy ? null : w.clear),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!, style: const TextStyle(color: C.danger, fontSize: 13)),
                    ),
                ],
              ),
            ),
          ],
        ),
        levels('背景亮度', w.dim, (v) => v.dimLabel, w.setDim),
        levels('模糊程度', w.blur, (v) => v.blurLabel, w.setBlur),
      ],
    );
  }
}
