import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smarthome/adapters/mock_adapter.dart';
import 'package:smarthome/config.dart';
import 'package:smarthome/main.dart';
import 'package:smarthome/settings.dart';

/// 手机上用手指左右划换楼层（不是鼠标，手指会和上下滚动抢手势）
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadHome();
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('手指左右划可以换楼层（${platform.name}）', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      // 测试环境的字体把每个汉字画成方块，比真机宽，有些行会「超出」——这里不管排版，只看手势
      final onError = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exceptionAsString().contains('overflowed')) return;
        onError?.call(d);
      };
      addTearDown(() => FlutterError.onError = onError);
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({'auth-token': 'mock'});
      late MockAdapter adapter;
      late SettingsStore settings;
      late SharedPreferences prefs;
      await tester.runAsync(() async {
        adapter = await MockAdapter.create();
        settings = await SettingsStore.load();
        prefs = await SharedPreferences.getInstance();
      });
      final token = await tester.runAsync(() => adapter.login('x'));
      adapter.setToken(token);

      await tester.pumpWidget(
        App(adapter: adapter, serverUrl: '', settings: settings, prefs: prefs, initialToken: token),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );

      Future<void> swipe(Offset from, double dx) async {
        await tester.flingFrom(from, Offset(dx, 0), 1200, deviceKind: PointerDeviceKind.touch);
        await tester.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 5),
        );
      }

      void expectFloor(String name, String where) =>
          expect(find.byKey(ValueKey(name)), findsOneWidget, reason: '从$where划之后应该在$name');

      expectFloor('一楼', '开始');
      final card = tester.getCenter(find.text('大厅灯带 1').first);
      // 跟手：手指慢慢往左拖 120 像素，卡片也往左移 120 像素；松手后弹回一楼
      final label = find.text('大厅灯带 1').first;
      final x0 = tester.getTopLeft(label).dx;
      final drag = await tester.startGesture(card, kind: PointerDeviceKind.touch);
      for (var i = 0; i < 12; i++) {
        await drag.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.getTopLeft(label).dx - x0, closeTo(-120, 1), reason: '页面应该跟着手指移动');
      await tester.pump(const Duration(milliseconds: 300));
      await drag.up();
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expectFloor('一楼', '拖一点就松手');
      expect(tester.getTopLeft(label).dx, closeTo(x0, 0.5));

      // 在灯的卡片上往左推 → 下一层（二楼）
      await swipe(card, -220);
      expectFloor('二楼', '卡片上');
      // 在二楼再往左推 → 三楼
      await swipe(card, -220);
      expectFloor('三楼', '二楼往左');
      // 最后一层再往左推 → 还是三楼（橡皮筋弹回）
      await swipe(card, -220);
      expectFloor('三楼', '最后一层往左');
      // 在卡片左边的空白处（不在任何卡片上）往右划 → 回到二楼
      await swipe(Offset(6, card.dy), 220);
      expectFloor('二楼', '空白处');
      // 在楼层标签栏上划，方向和页面相反：拖的是高亮块，手往右 = 去右边那一层
      Offset tabs() => tester.getCenter(find.text('二楼').first);
      await swipe(tabs(), 120);
      expectFloor('三楼', '标签栏往右');
      await swipe(tabs(), -120);
      expectFloor('二楼', '标签栏往左');
      await swipe(tabs(), -120);
      expectFloor('一楼', '标签栏再往左');
      // 在一楼往左推 → 二楼
      await swipe(card, -220);
      expectFloor('二楼', '一楼往左');
      // 慢慢拖一点点就松手 → 弹回原来的楼层
      final g = await tester.startGesture(card, kind: PointerDeviceKind.touch);
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expectFloor('二楼', '拖一点点');
      // 上下滑还是滚动页面，不换楼层
      await tester.flingFrom(card, const Offset(0, -300), 1500, deviceKind: PointerDeviceKind.touch);
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expectFloor('二楼', '上下滑');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
