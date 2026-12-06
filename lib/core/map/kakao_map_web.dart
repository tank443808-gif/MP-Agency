// 웹 전용: 카카오맵 JavaScript SDK를 Flutter 화면 안에 넣어 그림.
// SDK는 web/index.html이 web/kakao_config.js의 키로 불러옴.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'package:mp_agency/core/map/app_map.dart';

// ───────── 카카오맵 JavaScript API ─────────

@JS('kakao.maps.LatLng')
extension type _KLatLng._(JSObject _) implements JSObject {
  external _KLatLng(num lat, num lng);
  external num getLat();
  external num getLng();
}

@JS('kakao.maps.LatLngBounds')
extension type _KBounds._(JSObject _) implements JSObject {
  external _KBounds();
  external void extend(_KLatLng p);
}

@JS('kakao.maps.Map')
extension type _KMap._(JSObject _) implements JSObject {
  external _KMap(web.HTMLElement container, JSObject options);
  external void setLevel(int level);
  external int getLevel();
  external void setCenter(_KLatLng p);
  external void panTo(_KLatLng p);
  external void relayout();
  external void setDraggable(bool on);
  external void setZoomable(bool on);
  external void setBounds(_KBounds b, num top, num right, num bottom, num left);
}

/// CustomOverlay · Circle · Polyline 공통: 지도에 올리고 내리기
extension type _KShape._(JSObject _) implements JSObject {
  external void setMap(_KMap? map);
}

@JS('kakao.maps.event.addListener')
external void _addListener(JSObject target, String type, JSFunction handler);

@JS('damukeumKakaoKey')
external JSString? get _jsKey;

@JS('damukeumKakaoReady')
external JSPromise<JSBoolean>? get _jsReady;

JSObject _obj(Map<String, JSAny?> props) {
  final o = JSObject();
  props.forEach((k, v) => o.setProperty(k.toJS, v));
  return o;
}

_KShape _newShape(String type, JSObject options) {
  final maps = (globalContext['kakao']! as JSObject)['maps']! as JSObject;
  final ctor = maps[type]! as JSFunction;
  return _KShape._(ctor.callAsConstructor<JSObject>(options));
}

// ───────── 준비 상태 ─────────

class KakaoMaps {
  static bool get hasKey => (_jsKey?.toDart ?? '').trim().isNotEmpty;

  static Future<bool>? _ready;

  /// SDK를 다 불러왔는지 (8초 안에 못 불러오면 대체 지도)
  static Future<bool> get ready => _ready ??= () async {
    final p = _jsReady;
    if (p == null) return false;
    try {
      final ok = await p.toDart.timeout(const Duration(seconds: 8));
      return ok.toDart;
    } catch (_) {
      return false;
    }
  }();
}

// ───────── 지도 위젯 ─────────

class KakaoMapView extends StatefulWidget {
  const KakaoMapView({super.key, required this.map});

  final AppMap map;

  @override
  State<KakaoMapView> createState() => _KakaoMapViewState();
}

class _KakaoMapViewState extends State<KakaoMapView> implements AppMapDelegate {
  static var _seq = 0;
  late final String _viewType = 'damukeum-kakao-map-${_seq++}';
  late final web.HTMLDivElement _div;
  _KMap? _kmap;
  final _shapes = <_KShape>[];
  Timer? _waitTimer;
  web.ResizeObserver? _resize;

  @override
  void initState() {
    super.initState();
    _div = web.document.createElement('div') as web.HTMLDivElement
      ..style.width = '100%'
      ..style.height = '100%';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => _div);
    // 화면에 붙고 크기가 생긴 뒤에 지도를 만들어야 제대로 그려짐
    _waitTimer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (_div.isConnected && _div.offsetWidth > 0) {
        t.cancel();
        _create();
      }
    });
  }

  void _create() {
    final m = widget.map;
    final c = m.center;
    final map = _KMap(
      _div,
      _obj({
        'center': _KLatLng(c.latitude, c.longitude),
        'level': kakaoLevelOf(m.zoom).toJS,
      }),
    );
    _kmap = map;
    map.setDraggable(m.interactive);
    map.setZoomable(m.interactive);
    _addListener(
      map,
      'click',
      ((JSObject e) {
        final ll = e['latLng'] as _KLatLng?;
        if (ll == null) return;
        widget.map.onTap?.call(
          LatLng(ll.getLat().toDouble(), ll.getLng().toDouble()),
        );
      }).toJS,
    );
    _resize = web.ResizeObserver(((JSAny _, JSAny _) => _kmap?.relayout()).toJS)
      ..observe(_div);
    _draw();
    m.controller?.attach(this);
  }

  @override
  void didUpdateWidget(KakaoMapView old) {
    super.didUpdateWidget(old);
    if (_kmap == null) return;
    _kmap!
      ..setDraggable(widget.map.interactive)
      ..setZoomable(widget.map.interactive);
    if (!identical(old.map.controller, widget.map.controller)) {
      old.map.controller?.detach(this);
      widget.map.controller?.attach(this);
    }
    _draw();
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    _resize?.disconnect();
    widget.map.controller?.detach(this);
    for (final s in _shapes) {
      s.setMap(null);
    }
    super.dispose();
  }

  // ── 컨트롤러 동작 ──

  @override
  void move(LatLng center, double zoom) {
    final map = _kmap;
    if (map == null) return;
    map.setLevel(kakaoLevelOf(zoom));
    map.panTo(_KLatLng(center.latitude, center.longitude));
  }

  @override
  void fit(List<LatLng> points, {double maxZoom = 17}) {
    final map = _kmap;
    if (map == null || points.isEmpty) return;
    final b = _KBounds();
    for (final p in points) {
      b.extend(_KLatLng(p.latitude, p.longitude));
    }
    map.setBounds(b, 110, 80, 40, 80);
    final minLevel = kakaoLevelOf(maxZoom);
    if (map.getLevel() < minLevel) map.setLevel(minLevel);
  }

  // ── 그리기 ──

  void _draw() {
    final map = _kmap!;
    for (final s in _shapes) {
      s.setMap(null);
    }
    _shapes.clear();
    final m = widget.map;

    for (final c in m.circles) {
      _shapes.add(
        _newShape(
          'Circle',
          _obj({
            'center': _KLatLng(c.center.latitude, c.center.longitude),
            'radius': c.radiusMeters.toJS,
            'strokeWeight': 2.toJS,
            'strokeColor': '#FF8A3D'.toJS,
            'strokeOpacity': 1.toJS,
            'fillColor': '#FF8A3D'.toJS,
            'fillOpacity': 0.18.toJS,
          }),
        )..setMap(map),
      );
    }

    if (m.dashedLine.length >= 2) {
      _shapes.add(
        _newShape(
          'Polyline',
          _obj({
            'path': [
              for (final p in m.dashedLine) _KLatLng(p.latitude, p.longitude),
            ].toJS,
            'strokeWeight': 3.toJS,
            'strokeColor': '#FF8A3D'.toJS,
            'strokeOpacity': 1.toJS,
            'strokeStyle': 'dash'.toJS,
          }),
        )..setMap(map),
      );
    }

    final markers = [
      ...m.markers.where((x) => !x.selected),
      ...m.markers.where((x) => x.selected),
    ];
    var z = 1;
    for (final x in markers) {
      final el = _markerElement(x);
      final isPin = x.kind != AppMapMarkerKind.myLocation;
      _shapes.add(
        _newShape(
          'CustomOverlay',
          _obj({
            'position': _KLatLng(x.point.latitude, x.point.longitude),
            'content': el,
            // 핀은 꼬리 끝이 그 위치, 점은 가운데가 그 위치
            'yAnchor': (isPin ? 1.0 : 0.5).toJS,
            'xAnchor': 0.5.toJS,
            'zIndex': (x.selected ? 1000 : z++).toJS,
            'clickable': true.toJS,
          }),
        )..setMap(map),
      );
    }
  }

  /// 표시 모양을 HTML로 만듦. 매장 이름 같은 글자는 HTML이 아닌 글자로만 넣음.
  web.HTMLElement _markerElement(AppMapMarker x) {
    web.HTMLElement div(String css, [String? text]) {
      final e = web.document.createElement('div') as web.HTMLElement;
      e.style.cssText = css;
      if (text != null) e.textContent = text;
      return e;
    }

    const orange = '#FF8A3D';
    final web.HTMLElement root;
    switch (x.kind) {
      case AppMapMarkerKind.myLocation:
        root = div(
          'width:16px;height:16px;border-radius:50%;background:#3D8BFF;'
          'border:3px solid #fff;box-shadow:0 1px 4px rgba(0,0,0,.3);',
        );
      case AppMapMarkerKind.pick:
        root = div('display:flex;flex-direction:column;align-items:center;')
          ..append(
            div(
              'width:30px;height:30px;border-radius:50% 50% 50% 0;'
              'background:#E8533A;transform:rotate(-45deg);'
              'box-shadow:0 2px 6px rgba(0,0,0,.3);display:flex;'
              'align-items:center;justify-content:center;',
            )..append(
              div('width:11px;height:11px;border-radius:50%;background:#fff;'),
            ),
          )
          ..append(div('height:8px;'));
      case AppMapMarkerKind.storeRound:
        root = div('display:flex;flex-direction:column;align-items:center;')
          ..append(
            div(
              'width:44px;height:44px;border-radius:50%;background:#fff;'
              'border:3px solid $orange;display:flex;align-items:center;'
              'justify-content:center;font-size:22px;'
              'box-shadow:0 3px 10px rgba(255,138,61,.35);',
              x.emoji ?? '🏪',
            ),
          )
          ..append(_tail(8));
      case AppMapMarkerKind.storeBubble:
        final sel = x.selected;
        final bubble =
            div(
                'display:flex;align-items:center;gap:3px;white-space:nowrap;'
                'max-width:150px;overflow:hidden;'
                'padding:${sel ? '6px 10px' : '4px 7px'};border-radius:20px;'
                'background:${sel ? orange : '#fff'};'
                'border:2px solid ${sel ? '#fff' : orange};'
                'box-shadow:0 2px ${sel ? 12 : 4}px '
                '${sel ? 'rgba(255,138,61,.5)' : 'rgba(0,0,0,.25)'};',
              )
              ..append(div('font-size:${sel ? 20 : 15}px;', x.emoji ?? '🏪'))
              ..append(
                div(
                  'font:800 13px sans-serif;overflow:hidden;'
                  'text-overflow:ellipsis;color:${sel ? '#fff' : orange};',
                  x.label ?? '',
                ),
              );
        root =
            div(
                'display:flex;flex-direction:column;align-items:center;'
                'cursor:pointer;opacity:${x.dimmed ? .45 : 1};',
              )
              ..append(bubble)
              ..append(_tail(sel ? 9 : 7));
    }
    final onTap = x.onTap;
    if (onTap != null) {
      root.style.cursor = 'pointer';
      // 지도 클릭으로 번지지 않게 막고 핀 누름만 처리
      for (final type in ['mousedown', 'touchstart']) {
        root.addEventListener(
          type,
          ((web.Event e) => e.stopPropagation()).toJS,
        );
      }
      root.addEventListener(
        'click',
        ((web.Event e) {
          e.stopPropagation();
          onTap();
        }).toJS,
      );
    }
    return root;
  }

  web.HTMLElement _tail(int size) {
    final e = web.document.createElement('div') as web.HTMLElement;
    e.style.cssText =
        'width:0;height:0;border-left:${size}px solid transparent;'
        'border-right:${size}px solid transparent;'
        'border-top:${size}px solid #FF8A3D;';
    return e;
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
