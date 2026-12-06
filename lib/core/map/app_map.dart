import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'package:mp_agency/core/map/app_map_fallback.dart';
import 'package:mp_agency/core/map/kakao_map_stub.dart'
    if (dart.library.js_interop) 'package:mp_agency/core/map/kakao_map_web.dart';

export 'package:latlong2/latlong.dart' show LatLng;

/// 지도 위 표시 모양
enum AppMapMarkerKind {
  /// 내 주변 매장 핀: 말풍선(그림 + 판매 개수), 선택되면 크게 + 매장 이름
  storeBubble,

  /// 매장 상세 핀: 동그란 매장 그림 + 꼬리
  storeRound,

  /// 내 위치 파란 점
  myLocation,

  /// 위치 고르기용 빨간 핀 (사장님 매장 위치 설정)
  pick,
}

/// 지도 위 표시 1개
class AppMapMarker {
  const AppMapMarker({
    required this.point,
    required this.kind,
    this.emoji,
    this.label,
    this.selected = false,
    this.dimmed = false,
    this.onTap,
  });

  final LatLng point;
  final AppMapMarkerKind kind;
  final String? emoji;

  /// 말풍선 핀의 글자 (판매 개수, 선택되면 매장 이름)
  final String? label;
  final bool selected;

  /// 다른 매장이 선택돼서 흐리게
  final bool dimmed;
  final VoidCallback? onTap;
}

/// 반경 강조 원
class AppMapCircle {
  const AppMapCircle({required this.center, required this.radiusMeters});

  final LatLng center;
  final double radiusMeters;
}

/// 지도를 코드로 움직이기 (지도가 준비되기 전 요청은 준비되면 실행)
class AppMapController {
  AppMapDelegate? _delegate;
  void Function(AppMapDelegate)? _pending;

  void attach(AppMapDelegate d) {
    _delegate = d;
    final p = _pending;
    _pending = null;
    p?.call(d);
  }

  void detach(AppMapDelegate d) {
    if (identical(_delegate, d)) _delegate = null;
  }

  void _run(void Function(AppMapDelegate) action) {
    final d = _delegate;
    if (d != null) {
      action(d);
    } else {
      _pending = action;
    }
  }

  /// [center]로 이동 (zoom: OpenStreetMap 기준 확대 단계, 16 ≈ 동네)
  void move(LatLng center, double zoom) => _run((d) => d.move(center, zoom));

  /// 두 지점 이상이 모두 보이게 맞추기
  void fit(List<LatLng> points, {double maxZoom = 17}) =>
      _run((d) => d.fit(points, maxZoom: maxZoom));
}

/// 지도 구현(카카오맵 / 대체 지도)이 컨트롤러에 제공하는 동작
abstract class AppMapDelegate {
  void move(LatLng center, double zoom);
  void fit(List<LatLng> points, {double maxZoom});
}

/// 다먹음 지도
///
/// - 웹에서 카카오맵 키가 있으면 **카카오맵** (상호명·건물명이 자세한 한국 지도)
/// - 키가 없거나, 카카오맵을 불러오지 못했거나, 웹이 아닌 곳(휴대폰 앱·테스트)은
///   **OpenStreetMap**으로 같은 모양을 그려 줌
class AppMap extends StatelessWidget {
  const AppMap({
    super.key,
    required this.center,
    this.zoom = 16,
    this.markers = const [],
    this.circles = const [],
    this.dashedLine = const [],
    this.onTap,
    this.interactive = true,
    this.controller,
  });

  final LatLng center;
  final double zoom;
  final List<AppMapMarker> markers;
  final List<AppMapCircle> circles;

  /// 점선으로 이을 지점들 (예: 내 위치 → 선택한 매장)
  final List<LatLng> dashedLine;
  final ValueChanged<LatLng>? onTap;

  /// false면 끌기·확대를 막음
  final bool interactive;
  final AppMapController? controller;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => AppMapFallback(map: this);
    if (!kIsWeb || !KakaoMaps.hasKey) return fallback();
    return FutureBuilder<bool>(
      future: KakaoMaps.ready,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const ColoredBox(
            color: Color(0xFFF1EEE8),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        return snap.data! ? KakaoMapView(map: this) : fallback();
      },
    );
  }
}

/// 카카오 확대 단계(1=가장 크게 ~ 14) ↔ OpenStreetMap 확대 단계 변환
int kakaoLevelOf(double zoom) => (19 - zoom).round().clamp(1, 14);
