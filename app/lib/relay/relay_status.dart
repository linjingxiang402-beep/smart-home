enum RelayStatus {
  off('未开启'),
  connecting('正在连接服务器…'),
  online('已连接，正在帮服务器连接涂鸦'),
  error('连接断开，稍后自动重连');

  const RelayStatus(this.label);
  final String label;
}
