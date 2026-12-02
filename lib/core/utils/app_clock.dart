import 'dart:async';

import 'package:flutter/foundation.dart';

/// 앱 전체가 같이 쓰는 시계 (남은 시간 표시·픽업 마감 확인용)
///
/// 화면마다 타이머를 따로 두지 않고, 듣는 화면이 있을 때만 [interval]마다 한 번 울림.
/// 모든 화면이 같은 순간에 갱신되어 다시 그리는 횟수가 줄고 표시 시간도 서로 맞음.
class AppClock extends ChangeNotifier {
  AppClock._();
  static final instance = AppClock._();

  /// 지금 시각 (시계가 쉬고 있었어도 항상 현재)
  DateTime get value => DateTime.now();

  static const interval = Duration(seconds: 30);

  Timer? _timer;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _timer ??= Timer.periodic(interval, (_) => notifyListeners());
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      _timer?.cancel();
      _timer = null;
    }
  }
}
