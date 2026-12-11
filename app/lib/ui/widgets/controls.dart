import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'basics.dart';

/// 大号「关 | 开」开关：一个滑块在两边之间滑动
class OnOffSwitch extends StatelessWidget {
  const OnOffSwitch({
    super.key,
    required this.on,
    required this.onChanged,
    this.enabled = true,
    this.offText = '关',
    this.onText = '开',
    this.height = 52,
  });

  /// null = 部分开着，两边都不选中
  final bool? on;
  final ValueChanged<bool> onChanged;
  final bool enabled;
  final String offText;
  final String onText;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isOn = on == true;
    final isOff = on == false;
    Widget side(bool value, Widget label, Color color) => Expanded(
          child: Pressable(
            enabled: enabled,
            scale: 0.94,
            onTap: () => onChanged(value),
            child: SizedBox(
              height: height,
              child: Center(
                child: AnimatedFg(
                  color: color,
                  child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600), child: label),
                ),
              ),
            ),
          ),
        );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: C.well, borderRadius: BorderRadius.circular(R.sm)),
      child: Stack(
        children: [
          // 滑块：在「关」和「开」之间滑动，颜色和光晕一起渐变
          Positioned.fill(
            child: AnimatedAlign(
              alignment: isOn ? Alignment.centerRight : isOff ? Alignment.centerLeft : Alignment.center,
              duration: Motion.move,
              curve: Motion.ease,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: AnimatedScale(
                  scale: on == null ? 0.6 : 1,
                  duration: Motion.move,
                  curve: Motion.ease,
                  child: AnimatedOpacity(
                    opacity: on == null ? 0 : 1,
                    duration: Motion.color,
                    curve: Motion.std,
                    child: AnimatedContainer(
                      duration: Motion.color,
                      curve: Motion.std,
                      decoration: BoxDecoration(
                        color: isOn ? C.warm : const Color(0x29FFFFFF),
                        borderRadius: BorderRadius.circular(13),
                        boxShadow: [
                          BoxShadow(
                            color: isOn ? const Color(0xB3F7C59F) : const Color(0x00F7C59F),
                            blurRadius: 18,
                            spreadRadius: -4,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              side(false, Text(offText), isOff ? C.text : C.muted),
              side(
                true,
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lightbulb_outline_rounded, size: 19),
                  const SizedBox(width: 4),
                  Text(onText),
                ]),
                isOn ? C.warmInk : C.muted,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 分段选择（风速）：选中的底色滑过去
class Segmented<V> extends StatelessWidget {
  const Segmented({super.key, required this.values, required this.selected, required this.label, required this.onChanged, this.enabled = true});
  final List<V> values;
  final V selected;
  final String Function(V) label;
  final ValueChanged<V> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final n = values.length;
    final i = values.indexOf(selected).clamp(0, n - 1);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: C.well, borderRadius: BorderRadius.circular(14)),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(n == 1 ? 0 : -1 + 2 * i / (n - 1), 0),
              duration: Motion.move,
              curve: Motion.ease,
              child: FractionallySizedBox(
                widthFactor: 1 / n,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(11)),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final v in values)
                Expanded(
                  child: Pressable(
                    enabled: enabled,
                    scale: 0.94,
                    onTap: () => onChanged(v),
                    child: SizedBox(
                      height: 40,
                      child: Center(
                        child: AnimatedFg(
                          color: v == selected ? C.text : C.muted,
                          child: Text(label(v),
                              style: TextStyle(fontSize: 15, fontWeight: v == selected ? FontWeight.w600 : FontWeight.w400)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 卡片头部：左边圆形图标（开着时亮起带光晕），右边标题和状态
class CardHead extends StatelessWidget {
  const CardHead({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    this.color = C.warm,
    this.active = false,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? sub;
  final Color color;
  final bool active;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final head = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: Motion.std,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? const Color(0x1FFFFFFF) : const Color(0x14FFFFFF),
              boxShadow: [
                BoxShadow(color: active ? color.withValues(alpha: 0.85) : color.withValues(alpha: 0), blurRadius: 18, spreadRadius: -4),
              ],
            ),
            child: AnimatedFg(color: active ? color : C.muted, child: Icon(icon, size: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: T.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  AnimatedSwitcher(
                    duration: Motion.fade,
                    switchInCurve: Motion.std,
                    switchOutCurve: Motion.std,
                    layoutBuilder: (current, previous) =>
                        Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                    child: Text(sub!, key: ValueKey(sub), style: T.sub),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
    if (onTap == null) return head;
    return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: head));
  }
}

/// − / + 按钮
class StepButton extends StatelessWidget {
  const StepButton({super.key, required this.label, required this.onTap, required this.semantic});
  final String label;
  final VoidCallback? onTap;
  final String semantic;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: onTap == null ? 0.3 : 1,
        duration: Motion.color,
        child: Pressable(
          onTap: onTap,
          enabled: onTap != null,
          scale: 0.9,
          semanticLabel: semantic,
          child: HoverBuilder(
            builder: (context, hover) => AnimatedContainer(
              duration: Motion.fade,
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: hover && onTap != null ? C.chip : Colors.transparent, borderRadius: BorderRadius.circular(R.sm)),
              child: Text(label, style: const TextStyle(fontSize: 28, height: 1, color: C.text)),
            ),
          ),
        ),
      );
}

/// 设置里的开关（iOS 风格的拨动开关）
class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Pressable(
        scale: 0.94,
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: Motion.color,
          curve: Motion.std,
          width: 52,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: value ? C.cool : C.chip,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: value ? C.cool : C.glassLine),
          ),
          child: AnimatedAlign(
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            duration: Motion.move,
            curve: Motion.ease,
            child: AnimatedContainer(
              duration: Motion.color,
              width: 22,
              height: 22,
              decoration: BoxDecoration(shape: BoxShape.circle, color: value ? Colors.white : C.muted),
            ),
          ),
        ),
      );
}

/// 设置里的选项片（楼层）
class ChoiceChipX extends StatelessWidget {
  const ChoiceChipX({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.color,
          curve: Motion.std,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? const Color(0x336CB8FF) : C.chip,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: selected ? C.cool : C.glassLine),
          ),
          child: AnimatedFg(
            color: selected ? C.cool : C.text,
            child: Text(label, style: TextStyle(fontSize: 15, fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
          ),
        ),
      );
}
