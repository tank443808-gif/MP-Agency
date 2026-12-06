import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'package:mp_agency/core/map/app_map.dart';
import 'package:mp_agency/core/theme/app_theme.dart';

/// 대체 지도 (OpenStreetMap): 카카오맵을 쓸 수 없을 때 같은 모양으로 그림
class AppMapFallback extends StatefulWidget {
  const AppMapFallback({super.key, required this.map});

  final AppMap map;

  @override
  State<AppMapFallback> createState() => _AppMapFallbackState();
}

class _AppMapFallbackState extends State<AppMapFallback>
    implements AppMapDelegate {
  final _map = MapController();
  bool _ready = false;

  @override
  void dispose() {
    widget.map.controller?.detach(this);
    _map.dispose();
    super.dispose();
  }

  @override
  void move(LatLng center, double zoom) {
    if (_ready) _map.move(center, zoom);
  }

  @override
  void fit(List<LatLng> points, {double maxZoom = 17}) {
    if (!_ready || points.isEmpty) return;
    _map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.fromLTRB(90, 120, 90, 50),
        maxZoom: maxZoom,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.map;
    // 선택 안 된 것 먼저, 선택된 것은 맨 위에
    final markers = [
      ...m.markers.where((x) => !x.selected),
      ...m.markers.where((x) => x.selected),
    ];
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: m.center,
        initialZoom: m.zoom,
        onMapReady: () {
          _ready = true;
          m.controller?.attach(this);
        },
        onTap: m.onTap == null ? null : (_, p) => m.onTap!(p),
        interactionOptions: InteractionOptions(
          flags: m.interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.mp_agency',
        ),
        if (m.circles.isNotEmpty)
          CircleLayer(
            circles: [
              for (final c in m.circles)
                CircleMarker(
                  point: c.center,
                  radius: c.radiusMeters,
                  useRadiusInMeter: true,
                  color: AppColors.orange.withValues(alpha: 0.18),
                  borderColor: AppColors.orange,
                  borderStrokeWidth: 2,
                ),
            ],
          ),
        if (m.dashedLine.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: m.dashedLine,
                color: AppColors.orange,
                strokeWidth: 3,
                pattern: StrokePattern.dashed(segments: const [8, 6]),
              ),
            ],
          ),
        MarkerLayer(markers: [for (final x in markers) _marker(x)]),
        const RichAttributionWidget(
          attributions: [TextSourceAttribution('OpenStreetMap contributors')],
        ),
      ],
    );
  }

  Marker _marker(AppMapMarker x) {
    switch (x.kind) {
      case AppMapMarkerKind.myLocation:
        return Marker(
          point: x.point,
          width: 22,
          height: 22,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.myLocation,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [
                BoxShadow(color: Colors.black26, blurRadius: 4),
              ],
            ),
          ),
        );
      case AppMapMarkerKind.pick:
        return Marker(
          point: x.point,
          width: 48,
          height: 48,
          alignment: Alignment.topCenter,
          child: const Icon(
            Icons.location_on_rounded,
            color: AppColors.urgent,
            size: 48,
          ),
        );
      case AppMapMarkerKind.storeRound:
        return Marker(
          point: x.point,
          width: 56,
          height: 64,
          alignment: Alignment.topCenter,
          child: GestureDetector(
            onTap: x.onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.orange, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.orange.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Text(
                    x.emoji ?? '🏪',
                    style: const TextStyle(fontSize: 24),
                  ),
                ),
                const Icon(
                  Icons.arrow_drop_down_rounded,
                  color: AppColors.orange,
                  size: 16,
                ),
              ],
            ),
          ),
        );
      case AppMapMarkerKind.storeBubble:
        final sel = x.selected;
        return Marker(
          point: x.point,
          width: sel ? 150 : 64,
          height: sel ? 78 : 56,
          alignment: Alignment.topCenter,
          child: GestureDetector(
            onTap: x.onTap,
            child: Opacity(
              opacity: x.dimmed ? 0.45 : 1,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: sel ? 10 : 6,
                      vertical: sel ? 6 : 4,
                    ),
                    decoration: BoxDecoration(
                      color: sel ? AppColors.orange : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: sel ? Colors.white : AppColors.orange,
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: sel
                              ? AppColors.orange.withValues(alpha: 0.5)
                              : Colors.black26,
                          blurRadius: sel ? 12 : 4,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          x.emoji ?? '🏪',
                          style: TextStyle(fontSize: sel ? 22 : 16),
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            x.label ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.display(
                              size: 13,
                              color: sel ? Colors.white : AppColors.orange,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    color: AppColors.orange,
                    size: sel ? 28 : 20,
                  ),
                ],
              ),
            ),
          ),
        );
    }
  }
}
