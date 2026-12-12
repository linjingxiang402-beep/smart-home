import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smarthome/models.dart';
import 'package:smarthome/ui/widgets/controls.dart';
import 'package:smarthome/ui/widgets/device_cards.dart';

/// 开关、风速、温度条、滑动开机：都能用手指拖
void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    // 测试环境的字体比真机宽，有些行会「超出」——这里只看手势
    final onError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) return;
      onError?.call(d);
    };
    addTearDown(() => FlutterError.onError = onError);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 360, child: child)),
        ),
      ),
    );
  }

  Future<void> drag(WidgetTester tester, Finder f, double dx, {Offset? from}) async {
    final g = await tester.startGesture(from ?? tester.getCenter(f), kind: PointerDeviceKind.touch);
    // 慢慢拖（不是甩），每次 10 像素
    final steps = (dx.abs() / 10).ceil();
    for (var i = 0; i < steps; i++) {
      await g.moveBy(Offset(dx / steps, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    await g.up();
    await tester.pumpAndSettle();
  }

  testWidgets('灯的开关：往右拖 = 开，往左拖 = 关，拖一点点弹回，点也可以', (tester) async {
    bool? on = false;
    final changes = <bool>[];
    await pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => OnOffSwitch(
          on: on,
          onChanged: (v) => setState(() {
            on = v;
            changes.add(v);
          }),
        ),
      ),
    );
    final sw = find.byType(OnOffSwitch);
    final left = tester.getRect(sw).centerLeft + const Offset(60, 6);

    await drag(tester, sw, 200, from: left);
    expect(changes, [true]);
    await drag(tester, sw, -40, from: tester.getRect(sw).centerRight - const Offset(60, -6));
    expect(changes, [true], reason: '只拖一点点应该弹回去，不改变');
    await drag(tester, sw, -200, from: tester.getRect(sw).centerRight - const Offset(60, -6));
    expect(changes, [true, false]);
    await tester.tap(find.text('开'));
    await tester.pumpAndSettle();
    expect(changes, [true, false, true]);
  });

  testWidgets('房间「全部」部分开着时也能拖', (tester) async {
    final changes = <bool>[];
    await pump(tester, OnOffSwitch(on: null, offText: '全关', onText: '全开', onChanged: changes.add));
    final sw = find.byType(OnOffSwitch);
    await drag(tester, sw, 120);
    expect(changes, [true]);
  });

  testWidgets('风速：拖过去选中', (tester) async {
    var fan = AcFan.auto;
    await pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Segmented<AcFan>(
          values: AcFan.values,
          selected: fan,
          label: (f) => f.label,
          onChanged: (f) => setState(() => fan = f),
        ),
      ),
    );
    final seg = find.byType(Segmented<AcFan>);
    final step = tester.getSize(seg).width / AcFan.values.length;
    final start = tester.getRect(seg).centerLeft + Offset(step / 2, 0);
    await drag(tester, seg, step * 2, from: start);
    expect(fan, AcFan.values[2]);
    await drag(tester, seg, -step, from: start + Offset(step * 2, 0));
    expect(fan, AcFan.values[1]);
  });

  testWidgets('空调温度条：往右拖升温，往左拖降温', (tester) async {
    final sent = <AcSetting>[];
    var state = const AcState(
      online: true,
      last: AcSetting(power: true, mode: AcMode.cool, temp: 24, fan: AcFan.auto),
      lastAt: null,
    );
    await pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => AcCard(
          state: state,
          now: DateTime(2026),
          onSend: (s) => setState(() {
            sent.add(s);
            state = AcState(online: true, last: s, lastAt: null);
          }),
        ),
      ),
    );
    final bar = find.text('24 ℃');
    expect(bar, findsOneWidget);
    // 温度条宽度 ÷ 14 度 = 每度多少像素
    final barBox = find.ancestor(of: bar, matching: find.byType(GestureDetector)).first;
    final perDegree = tester.getSize(barBox).width / (acTempMax - acTempMin);
    final center = tester.getCenter(barBox);
    await drag(tester, barBox, perDegree * 3, from: center);
    await tester.pump(const Duration(seconds: 1));
    expect(sent.last.temp, 27);
    expect(find.text('27 ℃'), findsOneWidget);
    await drag(tester, barBox, -perDegree * 5, from: center);
    await tester.pump(const Duration(seconds: 1));
    expect(sent.last.temp, 22);
    // 拖到底也不会超出 16～30
    await drag(tester, barBox, perDegree * 30, from: center);
    await tester.pump(const Duration(seconds: 1));
    expect(sent.last.temp, acTempMax);
  });

  testWidgets('滑动开机：拖到头才算，中途松手弹回', (tester) async {
    var count = 0;
    await pump(
      tester,
      SlideToConfirm(label: '向右滑动开机', icon: Icons.power_settings_new_rounded, onConfirmed: () async => count++),
    );
    final slider = find.byType(SlideToConfirm);
    final knob = tester.getRect(slider).centerLeft + const Offset(30, 0);
    await drag(tester, slider, 120, from: knob);
    expect(count, 0, reason: '没拖到头不应该开机');
    await tester.tap(slider);
    await tester.pumpAndSettle();
    expect(count, 0, reason: '点一下不应该开机');
    await drag(tester, slider, 340, from: knob);
    expect(count, 1);
  });
}
