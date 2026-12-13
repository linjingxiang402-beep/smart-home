import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../adapters/adapter.dart';
import '../adapters/mock_adapter.dart';
import '../adapters/remote_adapter.dart';
import '../config.dart';
import '../home_controller.dart';
import '../models.dart';
import '../platform.dart';
import '../relay/relay.dart';
import '../settings.dart';
import 'settings_dialog.dart';
import 'theme.dart';
import 'widgets/basics.dart';
import 'widgets/device_cards.dart';
import 'widgets/dialogs.dart';
import 'widgets/home_parts.dart';
import 'widgets/pager.dart';
import 'widgets/toasts.dart';

/// 中控屏模式下多久没人碰屏幕就回到本层
const _idle = Duration(minutes: 2);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.adapter, required this.settings, required this.onLogout});
  final DeviceAdapter adapter;
  final SettingsStore settings;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  final _toasts = ToastController();
  final _scroll = ScrollController();
  late final HomeController _home;
  late final FloorPagerController _pager;
  late final List<FloorId> _order = [for (final f in home.floors) f.id];

  /// 「x 分钟前」用的时间，15 秒更新一次
  DateTime _now = DateTime.now();
  Timer? _nowTimer;
  Timer? _idleTimer;

  /// 家里中转（只在连真实服务器、设置里打开时运行）
  TuyaRelay? _relay;
  String? _relayKey;

  Settings get s => widget.settings.value;

  @override
  void initState() {
    super.initState();
    _home = HomeController(widget.adapter, onError: (m) => _toasts.show(m, error: true), onAuthLost: widget.onLogout);
    _pager = FloorPagerController(
      vsync: this,
      count: _order.length,
      initial: _order.indexOf(s.homeFloor).clamp(0, _order.length - 1),
    );
    _nowTimer = Timer.periodic(const Duration(seconds: 15), (_) => setState(() => _now = DateTime.now()));
    widget.settings.addListener(_onSettings);
    _onSettings();
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettings);
    _nowTimer?.cancel();
    _idleTimer?.cancel();
    _relay?.dispose();
    _home.dispose();
    _pager.dispose();
    _toasts.dispose();
    _scroll.dispose();
    if (!isAndroid) WakelockPlus.disable();
    super.dispose();
  }

  /// 按设置开 / 关家里中转；换了楼层（中转的名字）就重新连
  void _syncRelay() {
    final a = widget.adapter;
    final token = a is RemoteAdapter ? a.token : null;
    final floorName = home.floors.firstWhere((f) => f.id == s.homeFloor, orElse: () => home.floors.first).name;
    final name = '$floorName · $platformLabel';
    final key = TuyaRelay.supported && s.relay && a is RemoteAdapter && token != null
        ? '${a.baseUrl}|$token|$name'
        : null;
    if (key == _relayKey) return;
    _relayKey = key;
    _relay?.dispose();
    _relay = null;
    if (key != null && a is RemoteAdapter) {
      _relay = TuyaRelay(serverUrl: a.baseUrl, token: token!, name: name)..start();
    }
  }

  void _onSettings() {
    _syncRelay();
    // 屏幕常亮：安卓 App 原生代码一直保持常亮；iOS / Windows 在中控屏模式下保持常亮
    if (!isAndroid) {
      (s.kiosk ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {});
    }
    _resetIdle();
    if (mounted) setState(() {});
  }

  void _resetIdle() {
    _idleTimer?.cancel();
    if (!s.kiosk) return;
    _idleTimer = Timer(_idle, () {
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      _pager.animateTo(_order.indexOf(s.homeFloor));
    });
  }

  // ---------------- 操作

  FloorId get _floor => _order[_pager.index];

  void _toggle(SwitchDevice d, String code, bool on) =>
      _home.send(SwitchCommand(d.id, code, on), (st) => setSwitches(st, (id, c) => id == d.id && c == code, on));

  void _setGangs(List<SwitchItem> items) {
    if (items.isEmpty) return;
    _home.send(
      SwitchesCommand(items),
      (st) => setSwitches(st, (id, c) => items.any((i) => i.deviceId == id && i.code == c), items.first.on),
    );
  }

  Future<void> _floorOff() async {
    final f = _floor;
    if (await _home.send(LightsOffCommand(f), (st) => setSwitches(st, (id, _) => _floorOf(id) == f, false))) {
      _toasts.show('${floorName(f)}的灯已全部关闭');
    }
  }

  FloorId? _floorOf(String id) => home.devices.where((d) => d.id == id).firstOrNull?.floor;

  Future<void> _away(int totalOn) async {
    final ok = await showAppDialog<bool>(
      context,
      (context) => ConfirmDialog(
        title: '离家模式',
        confirmText: '全部关灯',
        children: [const P('关掉一楼到三楼所有的灯？'), P('现在一共有 $totalOn 路灯亮着。空调、电视、电脑不受影响。', muted: true)],
      ),
    );
    if (ok != true) return;
    if (await _home.send(const LightsOffCommand(), (st) => setSwitches(st, (_, _) => true, false))) {
      _toasts.show('全屋的灯已全部关闭');
    }
  }

  void _openSettings() => showAppDialog<void>(
    context,
    (context) => SettingsDialog(
      store: widget.settings,
      adapter: widget.adapter,
      relay: () => _relay,
      onResetMock: () async {
        final a = widget.adapter;
        if (a is MockAdapter) {
          await a.reset();
          await _home.refresh();
          _toasts.show('模拟数据已重置');
        }
      },
      onLogout: () {
        Navigator.of(context).pop();
        widget.onLogout();
      },
    ),
  );

  // ---------------- 统计

  int _lightsOn(StateMap st, [FloorId? floor]) {
    var n = 0;
    for (final p in switchesOn(floor)) {
      final x = st[p.id];
      if (x is SwitchState) n += x.gangs.values.where((v) => v).length;
    }
    return n;
  }

  // ---------------- 界面

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 安卓返回键：不退出 App（中控屏防误触）
      canPop: false,
      child: Listener(
        onPointerDown: (_) => _resetIdle(),
        child: Scaffold(
          backgroundColor: C.bg1,
          body: Stack(
            children: [
              const Positioned.fill(child: Background()),
              ListenableBuilder(listenable: _home, builder: (context, _) => _body(context)),
              ToastLayer(controller: _toasts),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final st = _home.states;
    final lightsOn = {for (final f in home.floors) f.id: _lightsOn(st, f.id)};
    final totalOn = lightsOn.values.fold(0, (a, b) => a + b);
    final acOn = home.devices.whereType<AcDevice>().where((d) => (st[d.id] as AcState?)?.last?.power ?? false).length;
    final summary = [totalOn > 0 ? '$totalOn 路灯亮着' : '全屋灯都关着', if (acOn > 0) '$acOn 台空调上次是开着的'].join(' · ');
    final mq = MediaQuery.of(context);

    return Column(
      children: [
        TopBar(
          kiosk: s.kiosk,
          isMock: widget.adapter.isMock,
          anyLightOn: totalOn > 0,
          onAway: () => _away(totalOn),
          onSettings: _openSettings,
          onHint: _toasts.show,
          sync: ValueListenableBuilder(
            valueListenable: _home.syncTick,
            builder: (context, _, _) =>
                SyncStatus(isMock: widget.adapter.isMock, updatedAt: _home.updatedAt, error: _home.error),
          ),
        ),
        Expanded(
          child: FloorSwipe(
            controller: _pager,
            child: Scrollbar(
              controller: _scroll,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(16 + mq.padding.left, 20, 16 + mq.padding.right, 32 + mq.padding.bottom),
                child: SmoothWheel(
                  controller: _scroll,
                  enabled: isDesktopWheel,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1500),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 864),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Greeting(name: s.name, summary: summary, compact: s.kiosk),
                                  const SizedBox(height: R.gap),
                                  FloorTabs(
                                    floors: home.floors,
                                    pager: _pager,
                                    homeFloor: s.homeFloor,
                                    lightsOn: lightsOn,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: R.gap),
                          ListenableBuilder(
                            listenable: _pager,
                            builder: (context, _) => _FloorBar(
                              name: floorName(_floor),
                              canTurnOff: (lightsOn[_floor] ?? 0) > 0,
                              onOff: _floorOff,
                            ),
                          ),
                          const SizedBox(height: R.gap),
                          FloorPager(controller: _pager, builder: (context, k) => _floorPage(_order[k], st)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _floorPage(FloorId floor, StateMap st) {
    final big = s.kiosk;
    final rooms = <Widget>[];
    final heights = <double>[];
    for (final g in roomsOn(floor)) {
      final gangs = <({SwitchDevice panel, Gang gang, bool on})>[];
      int? pcPower;
      String? acLast;
      for (final d in g.devices) {
        switch (d) {
          case SwitchDevice():
            final x = st[d.id] as SwitchState?;
            for (final gang in d.gangs) {
              gangs.add((panel: d, gang: gang, on: x?.gangs[gang.code] ?? false));
            }
          case PcDevice():
            pcPower = (st[d.id] as PcState?)?.powerW;
          case AcDevice():
            final last = (st[d.id] as AcState?)?.last;
            acLast = last == null ? '未操作' : (last.power ? '${last.temp}℃' : '关');
          case TvDevice():
            break;
        }
      }
      final onCount = gangs.where((x) => x.on).length;
      // 灯卡片两张一排；总数是单数时，最后一张占满整行
      final lightCards = gangs.length + (gangs.length > 1 ? 1 : 0);

      final items = <GridItem>[];
      var est = 54.0;
      if (gangs.length > 1) {
        items.add(
          GridItem(
            RoomAllCard(
              onCount: onCount,
              total: gangs.length,
              big: big,
              onChanged: (on) => _setGangs([for (final x in gangs) SwitchItem(x.panel.id, x.gang.code, on)]),
            ),
          ),
        );
      }
      for (final d in g.devices) {
        switch (d) {
          case SwitchDevice():
            final x = st[d.id] as SwitchState?;
            for (final gang in d.gangs) {
              final isLast = identical(gang, gangs.last.gang) && gangs.last.panel.id == d.id;
              items.add(
                GridItem(
                  LightCard(
                    name: gang.name,
                    on: x?.gangs[gang.code] ?? false,
                    status: x == null ? LoadStatus.loading : (x.online ? LoadStatus.ok : LoadStatus.offline),
                    big: big,
                    onChanged: (on) => _toggle(d, gang.code, on),
                  ),
                  wide: lightCards.isOdd && isLast,
                ),
              );
            }
          case AcDevice():
            est += 330;
            items.add(
              GridItem(
                AcCard(
                  state: st[d.id] as AcState?,
                  now: _now,
                  onSend: (setting) => _home.send(
                    AcCommand(d.id, setting),
                    (m) => {
                      ...m,
                      d.id: AcState(online: true, last: setting, lastAt: DateTime.now().millisecondsSinceEpoch),
                    },
                  ),
                ),
                wide: true,
              ),
            );
          case TvDevice():
            est += 320;
            items.add(
              GridItem(
                TvCard(
                  device: d,
                  state: st[d.id] as TvState?,
                  now: _now,
                  onKey: (key) => _home.send(
                    TvCommand(d.id, key),
                    (m) => {
                      ...m,
                      d.id: TvState(online: true, lastKey: key, lastAt: DateTime.now().millisecondsSinceEpoch),
                    },
                  ),
                ),
                wide: true,
              ),
            );
          case PcDevice():
            est += 250;
            items.add(
              GridItem(
                PcCard(
                  device: d,
                  state: st[d.id] as PcState?,
                  onPowerOn: () async {
                    if (await _home.send(PcPowerOnCommand(d.id))) _toasts.show('插座已断电，${d.offSeconds} 秒后自动通电开机');
                  },
                ),
                wide: true,
              ),
            );
        }
      }
      est += ((lightCards + 1) ~/ 2) * 158;

      rooms.add(
        RoomSection(
          header: GroupHeader(
            icon: roomIcon(g.room),
            title: g.room,
            info: [
              if (gangs.isNotEmpty)
                AnimatedFg(
                  color: onCount > 0 ? C.warm : C.muted,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lightbulb_outline_rounded),
                      const SizedBox(width: 3),
                      Text('$onCount/${gangs.length}'),
                    ],
                  ),
                ),
              if (acLast != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [const Icon(Icons.hvac_rounded), const SizedBox(width: 3), Text('上次 $acLast')],
                ),
              if (pcPower != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [const Icon(Icons.bolt_rounded), const SizedBox(width: 3), Text('$pcPower W')],
                ),
            ],
          ),
          items: items,
        ),
      );
      heights.add(est);
    }
    return RoomColumns(rooms: rooms, heights: heights);
  }
}

class _FloorBar extends StatelessWidget {
  const _FloorBar({required this.name, required this.canTurnOff, required this.onOff});
  final String name;
  final bool canTurnOff;
  final VoidCallback onOff;

  @override
  Widget build(BuildContext context) => Glass(
    radius: R.sm,
    padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
    child: Row(
      children: [
        const Icon(Icons.layers_outlined, size: 19),
        const SizedBox(width: 8),
        Expanded(
          child: AnimatedSwitcher(
            duration: Motion.fade,
            layoutBuilder: (current, previous) =>
                Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
            child: Text(
              name,
              key: ValueKey(name),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        AppButton(label: '关掉本层所有灯', onPressed: canTurnOff ? onOff : null),
      ],
    ),
  );
}
