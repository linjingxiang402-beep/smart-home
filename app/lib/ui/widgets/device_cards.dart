import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../format.dart';
import '../../models.dart';
import '../theme.dart';
import 'basics.dart';
import 'controls.dart';
import 'dialogs.dart';

// ---------------------------------------------------------------- 灯

enum LoadStatus { ok, loading, offline }

class LightCard extends StatelessWidget {
  const LightCard({
    super.key,
    required this.name,
    required this.on,
    required this.status,
    required this.onChanged,
    this.big = false,
  });
  final String name;
  final bool on;
  final LoadStatus status;
  final ValueChanged<bool> onChanged;

  /// 中控屏：按钮再高一点
  final bool big;

  @override
  Widget build(BuildContext context) {
    final enabled = status == LoadStatus.ok;
    return GlassCard(
      tint: on ? C.warm : null,
      dim: !enabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHead(
            icon: Icons.lightbulb_outline_rounded,
            color: C.warm,
            active: on,
            title: name,
            sub: switch (status) {
              LoadStatus.loading => '读取中…',
              LoadStatus.offline => '离线',
              LoadStatus.ok => on ? '开着' : '关着',
            },
            onTap: enabled ? () => onChanged(!on) : null,
          ),
          OnOffSwitch(on: on, enabled: enabled, onChanged: onChanged, height: big ? 56 : 52),
        ],
      ),
    );
  }
}

/// 一个房间有多路灯时，放一张「全部」卡片
class RoomAllCard extends StatelessWidget {
  const RoomAllCard({super.key, required this.onCount, required this.total, required this.onChanged, this.big = false});
  final int onCount;
  final int total;
  final ValueChanged<bool> onChanged;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final anyOn = onCount > 0;
    return GlassCard(
      tint: anyOn ? C.warm : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHead(
            icon: Icons.apps_rounded,
            color: C.warm,
            active: anyOn,
            title: '全部',
            sub: anyOn ? '$onCount/$total 路开着' : '全部关着',
          ),
          OnOffSwitch(
            on: onCount == total ? true : (onCount == 0 ? false : null),
            offText: '全关',
            onText: '全开',
            onChanged: onChanged,
            height: big ? 56 : 52,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 空调

Color acModeColor(AcMode m) => switch (m) {
  AcMode.cool => C.cool,
  AcMode.heat => C.heat,
  AcMode.dry => C.dry,
  AcMode.fan => C.fan,
  AcMode.auto => C.auto,
};

IconData acModeIcon(AcMode m) => switch (m) {
  AcMode.cool => Icons.ac_unit_rounded,
  AcMode.heat => Icons.local_fire_department_outlined,
  AcMode.dry => Icons.water_drop_outlined,
  AcMode.fan => Icons.air_rounded,
  AcMode.auto => Icons.hdr_auto_outlined,
};

/// 空调用红外控制：只能发指令，读不到空调真实状态。
/// 每次都把电源、模式、温度、风速一起发出去，界面显示的是「上次设置」。
class AcCard extends StatefulWidget {
  const AcCard({super.key, required this.state, required this.now, required this.onSend});
  final AcState? state;
  final DateTime now;
  final ValueChanged<AcSetting> onSend;

  @override
  State<AcCard> createState() => _AcCardState();
}

class _AcCardState extends State<AcCard> {
  /// 连续点 +/− 时先只改界面，停手 0.7 秒后再发一次指令
  int? _draftTemp;
  Timer? _timer;

  /// 正在拖温度条：手指位置对应的温度（带小数，温度条跟着手指走）
  double? _dragTemp;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = widget.state?.last;
    final current = last ?? AcSetting.initial;
    final temp = _draftTemp ?? current.temp;
    final on = current.power;
    final offline = widget.state == null || !widget.state!.online;
    final color = acModeColor(current.mode);

    void send(AcSetting s) => widget.onSend(s.copyWith(temp: temp));

    void commit(int next, Duration delay) {
      _timer?.cancel();
      _timer = Timer(delay, () {
        if (next != current.temp) widget.onSend(current.copyWith(temp: next));
        if (mounted) setState(() => _draftTemp = null);
      });
    }

    void bump(int delta) {
      final next = (temp + delta).clamp(acTempMin, acTempMax);
      if (next == temp) return;
      HapticFeedback.selectionClick();
      setState(() => _draftTemp = next);
      commit(next, const Duration(milliseconds: 700));
    }

    final canAdjust = on && !offline;
    const range = acTempMax - acTempMin;

    final lastAt = widget.state?.lastAt;
    final sub = last == null
        ? '上次设置：还没有操作过'
        : '上次设置：${last.power ? '${last.mode.label} · ${last.temp}℃ · ${last.fan.label}风' : '关闭'}'
              '${lastAt != null ? ' · ${ago(lastAt, widget.now)}' : ''}';
    final pct = ((_dragTemp ?? temp.toDouble()) - acTempMin) / range;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHead(icon: Icons.hvac_rounded, color: color, active: on, title: '空调', sub: sub),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final showLabels = c.maxWidth > 300;
              return Row(
                children: [
                  _ModeButton(
                    icon: Icons.power_settings_new_rounded,
                    label: on ? '关闭' : '打开',
                    showLabel: showLabels,
                    power: true,
                    active: on,
                    color: C.text,
                    onTap: offline ? null : () => send(current.copyWith(power: !on)),
                  ),
                  for (final m in AcMode.values)
                    _ModeButton(
                      icon: acModeIcon(m),
                      label: m.label,
                      showLabel: showLabels,
                      active: on && current.mode == m,
                      color: acModeColor(m),
                      // 关着的时候点模式 = 用这个模式开机
                      onTap: offline ? null : () => send(current.copyWith(power: true, mode: m)),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              StepButton(label: '−', semantic: '降低温度', onTap: !canAdjust || temp <= acTempMin ? null : () => bump(-1)),
              const SizedBox(width: 4),
              Expanded(
                // 温度条：手指左右拖就能调温度（往右 = 升温），每过 1 度轻轻震一下
                child: LayoutBuilder(
                  builder: (context, c) {
                    final perDegree = c.maxWidth / range;
                    return GestureDetector(
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragStart: !canAdjust
                          ? null
                          : (_) {
                              _timer?.cancel();
                              setState(() => _dragTemp = temp.toDouble());
                            },
                      onHorizontalDragUpdate: !canAdjust
                          ? null
                          : (d) {
                              final t = (_dragTemp! + d.delta.dx / perDegree).clamp(acTempMin - 0.4, acTempMax + 0.4);
                              final next = t.round().clamp(acTempMin, acTempMax);
                              if (next != (_draftTemp ?? current.temp)) HapticFeedback.selectionClick();
                              setState(() {
                                _dragTemp = t;
                                _draftTemp = next;
                              });
                            },
                      onHorizontalDragEnd: !canAdjust
                          ? null
                          : (_) {
                              setState(() => _dragTemp = null);
                              commit(_draftTemp ?? current.temp, const Duration(milliseconds: 250));
                            },
                      onHorizontalDragCancel: () => setState(() => _dragTemp = null),
                      child: Container(
                        height: 52,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: const Color(0x33000000),
                          borderRadius: BorderRadius.circular(R.sm),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(end: on ? (pct < 0.08 ? 0.08 : pct.clamp(0.0, 1.0)) : 0),
                                // 拖的时候直接跟手，松手 / 点按钮时再用动画
                                duration: _dragTemp != null ? Duration.zero : const Duration(milliseconds: 500),
                                curve: Motion.ease,
                                builder: (context, f, _) => FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: f,
                                  child: AnimatedContainer(
                                    duration: Motion.color,
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 7),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(R.sm),
                                    ),
                                    // 右边缘的小把手：提示可以拖
                                    child: AnimatedOpacity(
                                      opacity: canAdjust ? 1 : 0,
                                      duration: Motion.color,
                                      child: Container(
                                        width: 4,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: const Color(0xB3FFFFFF),
                                          borderRadius: BorderRadius.circular(2),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            AnimatedFg(
                              color: on ? C.text : C.faint,
                              child: Text(
                                '$temp ℃',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 4),
              StepButton(label: '+', semantic: '升高温度', onTap: !canAdjust || temp >= acTempMax ? null : () => bump(1)),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedOpacity(
            opacity: on ? 1 : 0.4,
            duration: Motion.color,
            child: Row(
              children: [
                const Icon(Icons.air_rounded, size: 16, color: C.muted),
                const SizedBox(width: 4),
                const Text('风速', style: TextStyle(fontSize: 14, color: C.muted)),
                const SizedBox(width: 12),
                Expanded(
                  child: Segmented<AcFan>(
                    values: AcFan.values,
                    selected: current.fan,
                    label: (f) => f.label,
                    enabled: on && !offline,
                    onChanged: (f) => send(current.copyWith(fan: f)),
                  ),
                ),
              ],
            ),
          ),
          const Note('红外遥控只能发指令，看不到空调实际状态；用过墙上面板或遥控器后，这里不会变。'),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.icon,
    required this.label,
    required this.showLabel,
    required this.active,
    required this.color,
    required this.onTap,
    this.power = false,
  });
  final IconData icon;
  final String label;
  final bool showLabel;
  final bool active;
  final Color color;
  final VoidCallback? onTap;
  final bool power;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final Color border;
    if (power) {
      bg = active ? const Color(0xD9FFFFFF) : C.chip;
      fg = active ? C.bg2 : C.text;
      border = Colors.transparent;
    } else {
      bg = active ? const Color(0x1FFFFFFF) : Colors.transparent;
      fg = active ? color : C.muted;
      border = active ? color : Colors.transparent;
    }
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: AnimatedOpacity(
          opacity: onTap == null ? 0.4 : 1,
          duration: Motion.color,
          child: Pressable(
            onTap: onTap,
            enabled: onTap != null,
            scale: 0.92,
            child: HoverBuilder(
              builder: (context, hover) => AnimatedContainer(
                duration: Motion.color,
                curve: Motion.std,
                height: 60,
                decoration: BoxDecoration(
                  color: !active && hover && onTap != null ? (power ? C.chipHover : C.chip) : bg,
                  borderRadius: BorderRadius.circular(R.sm),
                  border: Border.all(color: border),
                ),
                child: AnimatedFg(
                  color: !active && hover && onTap != null && !power ? C.text : fg,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 22),
                      if (showLabel) ...[const SizedBox(height: 3), Text(label, style: const TextStyle(fontSize: 12))],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 电视

class TvCard extends StatelessWidget {
  const TvCard({super.key, required this.device, required this.state, required this.now, required this.onKey});
  final TvDevice device;
  final TvState? state;
  final DateTime now;
  final ValueChanged<TvKey> onKey;

  @override
  Widget build(BuildContext context) {
    final offline = state == null || !state!.online;
    final lastKey = state?.lastKey;
    final lastAt = state?.lastAt;
    final sub = lastKey == null
        ? '上次指令：还没有操作过'
        : '上次指令：${lastKey.label}${lastAt != null ? ' · ${ago(lastAt, now)}' : ''}';

    Widget stepper(String label, TvKey down, TvKey up) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          StepButton(label: '−', semantic: '$label减', onTap: offline ? null : () => onKey(down)),
          const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.chip, borderRadius: BorderRadius.circular(R.sm)),
              child: Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(width: 4),
          StepButton(label: '+', semantic: '$label加', onTap: offline ? null : () => onKey(up)),
        ],
      ),
    );

    Widget big(IconData icon, String label, TvKey key) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: AnimatedOpacity(
          opacity: offline ? 0.4 : 1,
          duration: Motion.color,
          child: Pressable(
            enabled: !offline,
            scale: 0.94,
            onTap: () => onKey(key),
            child: HoverBuilder(
              builder: (context, hover) => AnimatedContainer(
                duration: Motion.fade,
                height: 52,
                decoration: BoxDecoration(
                  color: hover ? C.chipHover : C.chip,
                  borderRadius: BorderRadius.circular(R.sm),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 22, color: C.text),
                    const SizedBox(width: 8),
                    Text(label, style: const TextStyle(fontSize: 16)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHead(icon: Icons.tv_rounded, color: C.cool, title: device.name, sub: sub),
          const SizedBox(height: 14),
          Row(
            children: [
              big(Icons.power_settings_new_rounded, '开 / 关', TvKey.power),
              big(Icons.volume_off_outlined, '静音', TvKey.mute),
            ],
          ),
          stepper('音量', TvKey.volDown, TvKey.volUp),
          stepper('频道', TvKey.chDown, TvKey.chUp),
          const Note('电视也是红外遥控，电源键是「开 / 关切换」，看不到电视现在开着还是关着。'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 电脑

/// 根据插座功率推测电脑是否在运行（插座支持计量时才有）
({String text, bool? running}) _guess(PcState? s) {
  if (s == null) return (text: '读取中…', running: null);
  if (!s.online) return (text: '插座离线', running: null);
  if (s.cycling) return (text: '正在断电，马上自动通电开机…', running: null);
  if (!s.plugOn) return (text: '插座断电中', running: false);
  if (s.powerW == null) return (text: '插座通电（无法判断电脑是否开着）', running: null);
  if (s.powerW! >= 30) return (text: '电脑应该开着', running: true);
  return (text: '电脑应该关着（待机功率）', running: false);
}

class PcCard extends StatelessWidget {
  const PcCard({super.key, required this.device, required this.state, required this.onPowerOn});
  final PcDevice device;
  final PcState? state;
  final VoidCallback onPowerOn;

  Future<void> _confirm(BuildContext context, bool? running) async {
    // 滑动开机之后仍然要在对话框里确认一次（断电有风险）
    final ok = await showAppDialog<bool>(
      context,
      (context) => ConfirmDialog(
        title: '确定要给电脑开机吗？',
        confirmText: '确认开机',
        danger: running != false,
        delaySeconds: running == true ? 5 : 2,
        children: [
          P('插座会断电 ${device.offSeconds} 秒再重新通电，电脑会自动开机。'),
          if (running == true)
            const P('⚠️ 电脑现在好像是开着的！继续操作会直接断电，没保存的文件会丢失，还可能损坏系统。', warn: true)
          else if (running == null)
            const P('⚠️ 无法确定电脑现在是否开着。如果开着，断电会丢失没保存的文件。', warn: true)
          else
            const P('电脑现在应该是关着的，可以放心开机。'),
        ],
      ),
    );
    if (ok == true) onPowerOn();
  }

  void _shutdownHelp(BuildContext context) => showAppDialog<void>(
    context,
    (context) => const AppDialog(
      title: '怎么关电脑',
      children: [
        P('请用远程桌面连上电脑，在电脑里点「开始 → 电源 → 关机」。'),
        P('不要用这个 App 直接给插座断电，那样相当于拔电源，可能丢失文件、损坏系统。'),
        P('关机后插座会保持通电，下次开机时 App 会先断电再通电。', muted: true),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = state;
    final g = _guess(s);
    final busy = s == null || !s.online || s.cycling;
    final plug = s == null
        ? '读取中…'
        : !s.online
        ? '插座离线'
        : s.cycling
        ? '插座重启中'
        : s.plugOn
        ? '插座通电'
        : '插座断电';
    final plugOn = s?.plugOn ?? false;

    return GlassCard(
      tint: g.running == true ? C.ok : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHead(
            icon: Icons.desktop_windows_outlined,
            color: C.ok,
            active: g.running == true,
            title: device.name,
            sub: g.text,
            trailing: AnimatedContainer(
              duration: Motion.color,
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: plugOn ? const Color(0x295FD39A) : C.chip,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(plug, style: TextStyle(fontSize: 12, color: plugOn ? C.ok : C.muted)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(Icons.bolt_rounded, size: 20, color: C.warm),
                const SizedBox(width: 4),
                const Text('插座功率', style: TextStyle(fontSize: 14, color: C.muted)),
                const SizedBox(width: 8),
                // 数字变化时上下滚动切换
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  switchInCurve: Motion.ease,
                  switchOutCurve: Motion.easeIn,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(a),
                      child: child,
                    ),
                  ),
                  child: Text(
                    '${s?.powerW ?? '—'}',
                    key: ValueKey(s?.powerW),
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const Text(' W', style: TextStyle(fontSize: 16, color: C.muted)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SlideToConfirm(
            label: '向右滑动开机',
            icon: Icons.power_settings_new_rounded,
            enabled: !busy,
            onConfirmed: () => _confirm(context, g.running),
          ),
          const SizedBox(height: 8),
          AppButton(label: '怎么关机', large: true, expand: true, onPressed: () => _shutdownHelp(context)),
          Note('开机原理：插座先断电 ${device.offSeconds} 秒再通电，电脑在 BIOS 里设置了「来电自动开机」。'),
        ],
      ),
    );
  }
}
