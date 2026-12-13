import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'relay_status.dart';

export 'relay_status.dart';

/// 网页版不支持当中转
class TuyaRelay extends ChangeNotifier {
  TuyaRelay({required String serverUrl, required String token, required String name, http.Client? client});

  static const supported = false;

  RelayStatus get status => RelayStatus.off;
  String? get lastError => null;
  int get forwarded => 0;
  DateTime? get lastForwardAt => null;

  void start() {}
  void stop() {}
}
