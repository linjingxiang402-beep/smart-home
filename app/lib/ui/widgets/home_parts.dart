import 'package:flutter/gestures.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../format.dart';
import '../../models.dart';
import '../theme.dart';
import 'basics.dart';
import 'pager.dart';

// ---------------------------------------------------------------- 顶栏

class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.kiosk,
    required this.isMock,
    required this.sync,
    required this.anyLightOn,
    required this.onAway,
    required this.onSettings,
    required this.onHint,
  });
  final bool kiosk;
  final bool isMock;

  /// 同步状态那一行（单独刷新）
  final Widget sync;
  final bool anyLightOn;
  final VoidCallback onAway;
  final VoidCallback onSettings;
  final ValueChanged<String> onHint;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final narrow = mq.size.width < 560;
    return Container(
      padding: EdgeInsets.fromLTRB(16 + mq.padding.left, 10 + mq.padding.top, 16 + mq.padding.right, 10),
      decoration: const BoxDecoration(
        color: Color(0xF0222224),
        border: Border(bottom: BorderSide(color: C.glassLine)),
      ),
      child: Row(
        children: [
          const Icon(Icons.home_outlined, color: C.text, size: 24),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              '家庭控制面板',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ),
          sync,
          const SizedBox(width: 8),
          _BarButton(
            onTap: anyLightOn ? onAway : null,
            accent: true,
            semantic: '离家模式：全屋关灯',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.bedtime_outlined, size: 20, color: C.warm),
                if (!narrow) ...[
                  const SizedBox(width: 6),
                  const Text('离家模式', style: TextStyle(fontSize: 15, color: C.warm)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _SettingsButton(kiosk: kiosk, onOpen: onSettings, onHint: onHint),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.child, required this.onTap, this.accent = false, this.round = false, this.semantic});
  final Widget child;
  final VoidCallback? onTap;
  final bool accent;
  final bool round;
  final String? semantic;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: onTap == null ? 0.4 : 1,
    duration: Motion.color,
    child: Pressable(
      onTap: onTap,
      enabled: onTap != null,
      scale: 0.92,
      semanticLabel: semantic,
      child: HoverBuilder(
        builder: (context, hover) => AnimatedContainer(
          duration: Motion.fade,
          height: 44,
          width: round ? 44 : null,
          padding: round ? null : const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: hover && onTap != null ? C.chipHover : C.chip,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: accent ? const Color(0x55FFC56E) : C.glassLine),
          ),
          child: child,
        ),
      ),
    ),
  );
}

/// 中控屏模式下，设置按钮要「长按 1.2 秒」或「连点三下」才打开，防止老人误触。轻点一下会提示怎么打开。
class _SettingsButton extends StatefulWidget {
  const _SettingsButton({required this.kiosk, required this.onOpen, required this.onHint});
  final bool kiosk;
  final VoidCallback onOpen;
  final ValueChanged<String> onHint;

  @override
  State<_SettingsButton> createState() => _SettingsButtonState();
}

class _SettingsButtonState extends State<_SettingsButton> {
  Timer? _hold;
  bool _opened = false;
  final List<DateTime> _taps = [];

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  void _cancel() {
    _hold?.cancel();
    _hold = null;
  }

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.settings_outlined, size: 22, color: C.text);
    if (!widget.kiosk) return _BarButton(round: true, onTap: widget.onOpen, semantic: '设置', child: icon);
    return Listener(
      onPointerDown: (_) {
        _cancel();
        _opened = false;
        _hold = Timer(const Duration(milliseconds: 1200), () {
          _opened = true;
          _taps.clear();
          widget.onOpen();
        });
      },
      onPointerUp: (_) => _cancel(),
      onPointerCancel: (_) => _cancel(),
      child: Opacity(
        opacity: 0.4,
        child: _BarButton(
          round: true,
          semantic: '设置（长按或连点三下）',
          onTap: () {
            if (_opened) return;
            final now = DateTime.now();
            _taps
              ..removeWhere((t) => now.difference(t).inMilliseconds > 1500)
              ..add(now);
            if (_taps.length >= 3) {
              _taps.clear();
              widget.onOpen();
            } else if (_taps.length == 1) {
              widget.onHint('中控屏模式：长按或连点三下打开设置');
            }
          },
          child: icon,
        ),
      ),
    );
  }
}

/// 顶栏里的同步状态：小圆点 +「模拟」+「已同步 12:00:05」
class SyncStatus extends StatelessWidget {
  const SyncStatus({super.key, required this.isMock, required this.updatedAt, required this.error});
  final bool isMock;
  final DateTime? updatedAt;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.of(context).size.width < 560;
    final good = error == null && updatedAt != null;
    final color = error != null ? C.danger : (good ? C.ok : C.faint);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: Motion.color,
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [if (good) const BoxShadow(color: C.ok, blurRadius: 6)],
          ),
        ),
        const SizedBox(width: 6),
        if (isMock)
          Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: const Color(0x24FFC56E), borderRadius: BorderRadius.circular(6)),
            child: const Text(
              '模拟',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.warm),
            ),
          ),
        if (!narrow)
          Text(
            error != null ? '连接失败' : (updatedAt != null ? '已同步 ${clockWithSeconds(updatedAt!)}' : '连接中…'),
            style: TextStyle(
              fontSize: 13,
              color: error != null ? C.danger : C.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- 问候

class Greeting extends StatefulWidget {
  const Greeting({super.key, required this.name, required this.summary, required this.compact});
  final String name;
  final String summary;

  /// 中控屏：紧凑一些，不显示概况
  final bool compact;

  @override
  State<Greeting> createState() => _GreetingState();
}

class _GreetingState extends State<Greeting> {
  late Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    // 只有这一块每秒刷新（时钟），别的地方不跟着重画
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final n = DateTime.now();
      if (n.minute != _now.minute) setState(() => _now = n);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.of(context).size.width < 560;
    final g = greeting(_now);
    return Glass(
      padding: widget.compact
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
          : (narrow ? const EdgeInsets.fromLTRB(12, 20, 12, 16) : const EdgeInsets.fromLTRB(16, 24, 16, 20)),
      child: Column(
        children: [
          Text(
            '${g.text} ${g.emoji} ${widget.name}'.trim(),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: narrow ? 30 : 36, fontWeight: FontWeight.w700, letterSpacing: 0.7),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.calendar_today_outlined, size: 17, color: C.cool),
              const SizedBox(width: 6),
              Text(
                '${dateLabel(_now)} · ${clock(_now)}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (!widget.compact) ...[
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: Motion.fade,
              child: Text(
                widget.summary,
                key: ValueKey(widget.summary),
                textAlign: TextAlign.center,
                style: T.sub.copyWith(fontSize: 14),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 楼层标签

class FloorTabs extends StatelessWidget {
  const FloorTabs({
    super.key,
    required this.floors,
    required this.pager,
    required this.homeFloor,
    required this.lightsOn,
  });
  final List<FloorConfig> floors;
  final FloorPagerController pager;
  final FloorId homeFloor;
  final Map<FloorId, int> lightsOn;

  @override
  Widget build(BuildContext context) {
    final n = floors.length;
    return Glass(
      padding: const EdgeInsets.all(6),
      child: LayoutBuilder(
        builder: (context, c) {
          final tabW = c.maxWidth / n;
          // 在标签栏上划：拖的是高亮块，手往右 = 去右边那一层（和下面页面的划法分开）
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: (_) => pager.dragStart(),
            onHorizontalDragUpdate: (d) => pager.dragUpdate(d.delta.dx / tabW),
            onHorizontalDragEnd: (d) => pager.dragEnd(d.velocity.pixelsPerSecond.dx / tabW),
            onHorizontalDragCancel: pager.dragCancel,
            child: Stack(
              children: [
                // 高亮块跟着翻页的位置走（手指划的时候也跟着动）
                AnimatedBuilder(
                  animation: pager.position,
                  builder: (context, child) => Positioned(
                    top: 0,
                    bottom: 0,
                    left: pager.position.value.clamp(-0.15, n - 0.85) * tabW,
                    width: tabW,
                    child: child!,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: C.glassStrong,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0x2EFFFFFF)),
                      boxShadow: const [
                        BoxShadow(color: Color(0x80000000), blurRadius: 20, spreadRadius: -8, offset: Offset(0, 6)),
                      ],
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: pager,
                  builder: (context, _) => Row(
                    children: [
                      for (var i = 0; i < n; i++)
                        Expanded(
                          child: Pressable(
                            scale: 0.96,
                            onTap: () => pager.animateTo(i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                              child: AnimatedFg(
                                color: i == pager.index ? C.text : C.muted,
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            floors[i].name,
                                            maxLines: 1,
                                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                        if (floors[i].id == homeFloor)
                                          Container(
                                            margin: const EdgeInsets.only(left: 6),
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: const Color(0x2E4FA3E3),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              '本层',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: C.cool,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      (lightsOn[floors[i].id] ?? 0) > 0 ? '${lightsOn[floors[i].id]} 路灯亮着' : '灯全关',
                                      maxLines: 1,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- 房间

/// 房间标题：左边图标和名字，右边一行小信息
class GroupHeader extends StatelessWidget {
  const GroupHeader({super.key, required this.icon, required this.title, required this.info});
  final IconData icon;
  final String title;
  final List<Widget> info;

  @override
  Widget build(BuildContext context) => Glass(
    radius: R.sm,
    shadow: false,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    child: Row(
      children: [
        Icon(icon, size: 19, color: C.text),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ),
        DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 13, color: C.muted),
          child: IconTheme.merge(
            data: const IconThemeData(size: 14, color: C.muted),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [for (final w in info) Padding(padding: const EdgeInsets.only(left: 12), child: w)],
            ),
          ),
        ),
      ],
    ),
  );
}

IconData roomIcon(String room) {
  bool has(String pattern) => RegExp(pattern).hasMatch(room);
  if (has('卫生间|浴|洗手')) return Icons.bathtub_outlined;
  if (has('洗衣')) return Icons.local_laundry_service_outlined;
  if (has('阳光|露台|阳台')) return Icons.wb_sunny_outlined;
  if (has('走廊|过道|楼梯')) return Icons.door_front_door_outlined;
  if (has('大厅|客厅')) return Icons.weekend_outlined;
  if (has('书房|电脑')) return Icons.desk_outlined;
  if (has('房间|卧室|主卧|次卧')) return Icons.bed_outlined;
  return Icons.home_outlined;
}

/// 房间里的一张卡片；wide = 占满整行
class GridItem {
  const GridItem(this.child, {this.wide = false});
  final Widget child;
  final bool wide;
}

/// 房间：标题 + 两列卡片
class RoomSection extends StatelessWidget {
  const RoomSection({super.key, required this.header, required this.items});
  final Widget header;
  final List<GridItem> items;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final a = items[i];
      if (a.wide || i + 1 >= items.length || items[i + 1].wide) {
        rows.add(a.child);
      } else {
        final b = items[++i];
        rows.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a.child),
              const SizedBox(width: 10),
              Expanded(child: b.child),
            ],
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        for (final r in rows) Padding(padding: const EdgeInsets.only(top: 10), child: r),
      ],
    );
  }
}

/// 一层楼：电脑上自动排成多栏（每个房间放进当前最短的那一栏），手机上单栏
class RoomColumns extends StatelessWidget {
  const RoomColumns({super.key, required this.rooms, required this.heights});
  final List<Widget> rooms;

  /// 每个房间的大致高度，用来决定放哪一栏
  final List<double> heights;

  static const minColumn = 368.0;
  static const gap = 20.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth;
      final cols = w < 560 ? 1 : ((w + gap) / (minColumn + gap)).floor().clamp(1, 6);
      final columns = List.generate(cols, (_) => <Widget>[]);
      final h = List.filled(cols, 0.0);
      for (var i = 0; i < rooms.length; i++) {
        var best = 0;
        for (var k = 1; k < cols; k++) {
          if (h[k] < h[best] - 1) best = k;
        }
        columns[best].add(
          Padding(
            padding: const EdgeInsets.only(bottom: gap),
            child: rooms[i],
          ),
        );
        h[best] += heights[i] + gap;
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var k = 0; k < cols; k++) ...[
            if (k > 0) const SizedBox(width: gap),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: columns[k]),
            ),
          ],
        ],
      );
    },
  );
}
