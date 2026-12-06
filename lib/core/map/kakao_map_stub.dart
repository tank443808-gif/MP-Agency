import 'package:flutter/widgets.dart';

import 'package:mp_agency/core/map/app_map.dart';

/// 웹이 아닌 곳(휴대폰 앱·테스트)에서는 카카오맵을 쓰지 않음 → 대체 지도 사용
class KakaoMaps {
  static bool get hasKey => false;
  static Future<bool> get ready => Future.value(false);
}

class KakaoMapView extends StatelessWidget {
  const KakaoMapView({super.key, required this.map});

  final AppMap map;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
