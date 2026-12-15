import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smarthome/adapters/mock_adapter.dart';
import 'package:smarthome/config.dart';
import 'package:smarthome/settings.dart';
import 'package:smarthome/ui/settings_dialog.dart';
import 'package:smarthome/ui/theme.dart';
import 'package:smarthome/ui/widgets/basics.dart';
import 'package:smarthome/wallpaper/wallpaper.dart';

/// 1×1 的 PNG
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// 存在内存里的「文件」
class MemStorage implements WallpaperStorage {
  Uint8List? data;
  int writes = 0;

  @override
  Future<Uint8List?> read() async => data;

  @override
  Future<void> write(Uint8List? bytes) async {
    writes++;
    data = bytes;
  }
}

/// 假相册：返回指定的图片，或者「取消」，或者报错
class FakePicker extends ImagePicker {
  FakePicker(this.result, {this.error});
  Uint8List? result;
  Object? error;
  int calls = 0;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    calls++;
    if (error != null) throw error!;
    final r = result;
    return r == null ? null : XFile.fromData(r, name: 'photo.png');
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadHome();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('从相册选图：保存下来，下次打开还在', (tester) async {
    final storage = MemStorage();
    final w = WallpaperStore(storage: storage, picker: FakePicker(png));
    final err = await tester.runAsync(w.pick);
    expect(err, isNull);
    expect(w.custom, isTrue);
    expect(storage.data, png);

    final again = WallpaperStore(storage: storage, picker: FakePicker(null));
    await tester.runAsync(again.load);
    expect(again.bytes, png);
  });

  testWidgets('取消选图什么都不变；不是图片的文件不会被存下来', (tester) async {
    final storage = MemStorage();
    final picker = FakePicker(null);
    final w = WallpaperStore(storage: storage, picker: picker);
    expect(await tester.runAsync(w.pick), isNull);
    expect(w.custom, isFalse);

    picker.result = Uint8List.fromList(utf8.encode('这不是图片'));
    final err = await tester.runAsync(w.pick);
    expect(err, contains('不是能用的图片'));
    expect(w.custom, isFalse);
    expect(storage.writes, 0);

    picker.error = Exception('denied');
    expect(await tester.runAsync(w.pick), contains('允许「我的家」访问照片'));
  });

  testWidgets('存着坏文件时启动不出错，用默认背景', (tester) async {
    final storage = MemStorage()..data = Uint8List.fromList([1, 2, 3]);
    final w = WallpaperStore(storage: storage);
    await tester.runAsync(w.load);
    expect(w.custom, isFalse);
  });

  testWidgets('亮度、模糊程度记在本机；换回默认会删掉图片', (tester) async {
    final storage = MemStorage()..data = png;
    final w = WallpaperStore(storage: storage);
    await tester.runAsync(w.load);
    await tester.runAsync(() => w.setDim(BgLevel.high));
    await tester.runAsync(() => w.setBlur(BgLevel.low));
    await tester.runAsync(w.clear);
    expect(storage.data, isNull);

    final again = WallpaperStore(storage: storage);
    await tester.runAsync(again.load);
    expect(again.dim, BgLevel.high);
    expect(again.blur, BgLevel.low);
    expect(again.custom, isFalse);
  });

  testWidgets('设置里选一张图，背景立刻换成这张；还能换回默认', (tester) async {
    final onError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) return;
      onError?.call(d);
    };
    addTearDown(() => FlutterError.onError = onError);
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final storage = MemStorage();
    final w = WallpaperStore(storage: storage, picker: FakePicker(png));
    late MockAdapter adapter;
    late SettingsStore settings;
    await tester.runAsync(() async {
      adapter = await MockAdapter.create();
      settings = await SettingsStore.load();
    });

    await tester.pumpWidget(
      WallpaperScope(
        store: w,
        child: MaterialApp(
          theme: buildTheme(),
          home: Scaffold(
            body: Stack(
              children: [
                const Positioned.fill(child: Background()),
                SingleChildScrollView(
                  child: SettingsDialog(store: settings, adapter: adapter, onResetMock: () {}, onLogout: () {}),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    Finder memoryImages() => find.byWidgetPredicate(
      (x) => x is Image && x.image is ResizeImage && (x.image as ResizeImage).imageProvider is MemoryImage,
    );
    expect(find.text('背景图'), findsOneWidget);
    expect(memoryImages(), findsNothing);

    await tester.ensureVisible(find.text('从相册选一张'));
    await tester.runAsync(() async {
      await tester.tap(find.text('从相册选一张'));
      // 等解码检查完成
      for (var i = 0; i < 50 && !w.custom; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pump();
    expect(w.custom, isTrue);
    // 背景和小预览都换成了这张图
    expect(memoryImages(), findsNWidgets(2));
    expect(find.text('换回默认背景'), findsOneWidget);

    await tester.tap(find.text('暗一点'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(w.dim, BgLevel.high);

    await tester.tap(find.text('换回默认背景'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(w.custom, isFalse);
    expect(memoryImages(), findsNothing);
    expect(storage.data, isNull);
  });
}
