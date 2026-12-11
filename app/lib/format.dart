String _pad(int n) => n.toString().padLeft(2, '0');

String clock(DateTime d) => '${_pad(d.hour)}:${_pad(d.minute)}';

String clockWithSeconds(DateTime d) => '${clock(d)}:${_pad(d.second)}';

const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

/// 例如「12月11日 · 星期五」
String dateLabel(DateTime d) => '${d.month}月${d.day}日 · 星期${_weekdays[d.weekday - 1]}';

String ago(int ts, DateTime now) {
  final s = ((now.millisecondsSinceEpoch - ts) / 1000).round().clamp(0, 1 << 31);
  if (s < 60) return '刚刚';
  final m = s ~/ 60;
  if (m < 60) return '$m 分钟前';
  final h = m ~/ 60;
  if (h < 24) return '$h 小时前';
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${d.month}月${d.day}日 ${clock(d)}';
}

/// 按时间段问候
({String text, String emoji}) greeting(DateTime d) {
  final h = d.hour;
  if (h < 5) return (text: '夜深了', emoji: '🌙');
  if (h < 9) return (text: '早上好', emoji: '🌅');
  if (h < 12) return (text: '上午好', emoji: '☀️');
  if (h < 14) return (text: '中午好', emoji: '🌤️');
  if (h < 18) return (text: '下午好', emoji: '⛅');
  if (h < 22) return (text: '晚上好', emoji: '🌆');
  return (text: '夜深了', emoji: '🌙');
}
