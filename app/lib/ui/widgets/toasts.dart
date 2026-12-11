import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class _Toast {
  _Toast(this.id, this.text, this.error);
  final int id;
  final String text;
  final bool error;
}

/// 屏幕底部的提示条
class ToastController extends ChangeNotifier {
  final List<_Toast> _items = [];
  int _seq = 0;

  void show(String text, {bool error = false}) {
    _items.add(_Toast(_seq++, text, error));
    notifyListeners();
  }

  void _remove(int id) {
    _items.removeWhere((t) => t.id == id);
    notifyListeners();
  }
}

class ToastLayer extends StatelessWidget {
  const ToastLayer({super.key, required this.controller});
  final ToastController controller;

  @override
  Widget build(BuildContext context) => Positioned(
        left: 16,
        right: 16,
        bottom: 24 + MediaQuery.of(context).padding.bottom,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final t in controller._items)
                    _ToastView(key: ValueKey(t.id), toast: t, onDone: () => controller._remove(t.id)),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ToastView extends StatefulWidget {
  const _ToastView({super.key, required this.toast, required this.onDone});
  final _Toast toast;
  final VoidCallback onDone;

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 260),
  );

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    await _c.forward();
    await Future<void>.delayed(Duration(milliseconds: widget.toast.error ? 5500 : 2600));
    if (!mounted) return;
    await _c.reverse();
    if (mounted) widget.onDone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final move = CurvedAnimation(parent: _c, curve: Motion.ease, reverseCurve: Motion.easeIn);
    final err = widget.toast.error;
    return SizeTransition(
      sizeFactor: move,
      alignment: Alignment.topCenter,
      child: FadeTransition(
        opacity: CurvedAnimation(parent: _c, curve: Motion.std),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(move),
          child: ScaleTransition(
            scale: Tween(begin: 0.95, end: 1.0).animate(move),
            child: Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xF2242636),
                borderRadius: BorderRadius.circular(R.sm),
                border: Border.all(color: err ? C.danger : C.glassLine),
                boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 6))],
              ),
              child: Text(
                widget.toast.text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: err ? C.danger : C.text, height: 1.4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
