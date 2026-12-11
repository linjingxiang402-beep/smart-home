import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'basics.dart';

/// 弹出对话框：背景渐暗，对话框从下方一点点浮上来并放大到位；关闭时更快地淡出
Future<V?> showAppDialog<V>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context).push<V>(
    PageRouteBuilder<V>(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: '关闭',
      barrierColor: const Color(0x9E05060C),
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, _, _) => builder(context),
      transitionsBuilder: (context, animation, _, child) {
        final move = CurvedAnimation(parent: animation, curve: Motion.ease, reverseCurve: Motion.easeIn);
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Motion.std),
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.035), end: Offset.zero).animate(move),
            child: ScaleTransition(scale: Tween(begin: 0.95, end: 1.0).animate(move), child: child),
          ),
        );
      },
    ),
  );
}

class AppDialog extends StatelessWidget {
  const AppDialog({super.key, required this.title, required this.children, this.actions});
  final String title;
  final List<Widget> children;

  /// 底部按钮；不传就只有「知道了」
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + mq.viewInsets.bottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 512),
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xF0242636),
                  borderRadius: BorderRadius.circular(R.card),
                  border: Border.all(color: C.glassLine),
                  boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 60, offset: Offset(0, 20))],
                ),
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    Flexible(
                      child: SingleChildScrollView(
                        child: DefaultTextStyle.merge(
                          style: T.body,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 12,
                      runSpacing: 8,
                      children: actions ??
                          [AppButton(label: '知道了', large: true, onPressed: () => Navigator.of(context).pop())],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 一段文字（对话框正文用）
class P extends StatelessWidget {
  const P(this.text, {super.key, this.warn = false, this.muted = false});
  final String text;
  final bool warn;
  final bool muted;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: warn
              ? const TextStyle(color: C.danger, fontWeight: FontWeight.w600, height: 1.55)
              : muted
                  ? const TextStyle(color: C.muted, height: 1.55)
                  : null,
        ),
      );
}

/// 确认对话框：确认按钮可以延迟几秒才能点，防止误触。确认返回 true
class ConfirmDialog extends StatefulWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    required this.children,
    required this.confirmText,
    this.danger = false,
    this.delaySeconds = 0,
  });
  final String title;
  final List<Widget> children;
  final String confirmText;
  final bool danger;
  final int delaySeconds;

  @override
  State<ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<ConfirmDialog> {
  late int _left = widget.delaySeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (_left > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => _left--);
        if (_left <= 0) t.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.title,
        actions: [
          AppButton(label: '取消', large: true, onPressed: () => Navigator.of(context).pop(false)),
          AppButton(
            label: _left > 0 ? '${widget.confirmText}（$_left）' : widget.confirmText,
            large: true,
            kind: widget.danger ? BtnKind.danger : BtnKind.primary,
            onPressed: _left > 0 ? null : () => Navigator.of(context).pop(true),
          ),
        ],
        children: widget.children,
      );
}
