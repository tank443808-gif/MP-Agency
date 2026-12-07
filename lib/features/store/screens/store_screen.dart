import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:mp_agency/core/map/app_map.dart';
import 'package:mp_agency/core/utils/app_clock.dart';
import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/core/utils/formatters.dart';
import 'package:mp_agency/features/favorite/widgets/favorite_button.dart';
import 'package:mp_agency/features/location/services/location_service.dart';
import 'package:mp_agency/features/product/models/product.dart';
import 'package:mp_agency/features/product/screens/product_detail_screen.dart';
import 'package:mp_agency/features/product/services/product_service.dart';
import 'package:mp_agency/features/product/widgets/product_card.dart';
import 'package:mp_agency/features/review/widgets/store_reviews_section.dart';
import 'package:mp_agency/features/store/models/store.dart';
import 'package:mp_agency/features/store/services/store_service.dart';

/// 매장 상세: 매장 위치 지도 · 매장 정보 · 찜 · 지금 판매 중인 상품
class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key, required this.storeId, required this.userId});

  final String storeId;
  final String userId;

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  late final Stream<List<Product>> _products = ProductService.instance
      .watchOnSale();
  DateTime _now = AppClock.instance.value;

  void _onTick() => setState(() => _now = AppClock.instance.value);

  @override
  void initState() {
    super.initState();
    AppClock.instance.addListener(_onTick);
  }

  @override
  void dispose() {
    AppClock.instance.removeListener(_onTick);
    super.dispose();
  }

  int? _distanceTo(double lat, double lng) {
    final loc = LocationService.instance.last;
    if (loc == null) return null;
    return LocationService.instance.distanceMeters(
      loc.latitude,
      loc.longitude,
      lat,
      lng,
    );
  }

  Future<void> _openMap(Store s) async {
    final uri = Uri.parse(
      'https://map.kakao.com/link/to/'
      '${Uri.encodeComponent(s.name)},${s.latitude},${s.longitude}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreService.instance.findById(widget.storeId);
    if (store == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('매장을 찾을 수 없어요.')),
      );
    }
    final distance = _distanceTo(store.latitude, store.longitude);

    return Scaffold(
      appBar: AppBar(
        title: Text(store.name),
        actions: [
          FavoriteButton(
            userId: widget.userId,
            storeId: store.id,
            background: null,
          ),
        ],
      ),
      body: StreamBuilder<List<Product>>(
        stream: _products,
        builder: (context, snap) {
          final items = (snap.data ?? const <Product>[])
              .where((p) => p.storeId == store.id)
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              _StoreMap(store: store, onDirections: () => _openMap(store)),
              const SizedBox(height: 14),
              _StoreHeader(store: store, distance: distance),
              const SizedBox(height: 16),
              _InfoCard(store: store, onMap: () => _openMap(store)),
              const SizedBox(height: 20),
              Row(
                children: [
                  Text('지금 구할 수 있는 음식', style: AppFonts.display(size: 18)),
                  const SizedBox(width: 6),
                  Text(
                    '${items.length}',
                    style: AppFonts.display(size: 18, color: AppColors.orange),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!store.isOpen)
                const _Notice(text: '지금은 영업 준비 중이에요. 조금 뒤에 다시 들러 주세요!')
              else if (items.isEmpty)
                const _Notice(text: '오늘은 남은 음식을 모두 구했어요. 내일 또 만나요! 🌱')
              else
                for (final p in items)
                  ProductCard(
                    product: p,
                    now: _now,
                    distanceMeters: distance,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProductDetailScreen(
                          product: p,
                          userId: widget.userId,
                          distanceMeters: distance,
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: 24),
              StoreReviewsSection(storeId: store.id),
            ],
          );
        },
      ),
    );
  }
}

/// 상단 매장 위치 지도: 매장 핀이 가운데, 내 위치를 알면 파란 점도 표시
/// 손가락으로 끌고 확대·축소할 수 있고, 「매장으로」를 누르면 매장 위치로 돌아옴
class _StoreMap extends StatefulWidget {
  const _StoreMap({required this.store, required this.onDirections});

  final Store store;
  final VoidCallback onDirections;

  @override
  State<_StoreMap> createState() => _StoreMapState();
}

class _StoreMapState extends State<_StoreMap> {
  static const _zoom = 16.0;
  final _map = AppMapController();

  void _recenter() =>
      _map.move(LatLng(widget.store.latitude, widget.store.longitude), _zoom);

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final point = LatLng(store.latitude, store.longitude);
    final me = LocationService.instance.last;
    final showMe = me != null && !me.isFallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 230,
        child: Stack(
          children: [
            AppMap(
              controller: _map,
              center: point,
              zoom: _zoom,
              markers: [
                if (showMe)
                  AppMapMarker(
                    point: LatLng(me.latitude, me.longitude),
                    kind: AppMapMarkerKind.myLocation,
                  ),
                AppMapMarker(
                  point: point,
                  kind: AppMapMarkerKind.storeRound,
                  emoji: store.displayEmoji,
                ),
              ],
            ),
            Positioned(
              right: 10,
              top: 10,
              child: Material(
                color: Colors.white,
                shape: const StadiumBorder(),
                elevation: 3,
                child: TextButton.icon(
                  onPressed: widget.onDirections,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.orange,
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.near_me_outlined, size: 16),
                  label: const Text('길찾기'),
                ),
              ),
            ),
            // 지도를 움직인 뒤 매장 위치로 돌아가기
            Positioned(
              right: 10,
              bottom: 28,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 3,
                child: IconButton(
                  tooltip: '매장 위치로',
                  onPressed: _recenter,
                  icon: const Icon(
                    Icons.storefront_rounded,
                    color: AppColors.orange,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoreHeader extends StatelessWidget {
  const _StoreHeader({required this.store, this.distance});

  final Store store;
  final int? distance;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            store.category.color,
            Color.lerp(store.category.color, Colors.white, 0.6)!,
          ],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.7),
              shape: BoxShape.circle,
            ),
            child: Text(
              store.displayEmoji,
              style: const TextStyle(fontSize: 38),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _OpenBadge(isOpen: store.isOpen),
                const SizedBox(height: 6),
                Text(store.name, style: AppFonts.display(size: 22)),
                StoreRatingBadge(storeId: store.id),
                const SizedBox(height: 2),
                Text(
                  [
                    store.category.label,
                    if (distance != null) formatDistance(distance!),
                  ].join(' · '),
                  style: const TextStyle(fontSize: 13, color: AppColors.text),
                ),
                if (store.description != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    store.description!,
                    style: const TextStyle(fontSize: 12, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OpenBadge extends StatelessWidget {
  const _OpenBadge({required this.isOpen});

  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isOpen ? AppColors.deepGreen : AppColors.subText,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isOpen ? '영업 중' : '준비 중',
        style: AppFonts.display(size: 12, color: Colors.white),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.store, required this.onMap});

  final Store store;
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context) {
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.subText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                line(Icons.place_outlined, store.address),
                line(Icons.schedule, '영업시간 ${store.hours}'),
                if (store.pickupGuide != null)
                  line(Icons.info_outline_rounded, store.pickupGuide!),
                if (store.contactPhone != null)
                  line(Icons.call_outlined, store.contactPhone!),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: onMap,
            style: TextButton.styleFrom(foregroundColor: AppColors.orange),
            icon: const Icon(Icons.near_me_outlined, size: 16),
            label: const Text('길찾기'),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.paleGreen,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(text, style: const TextStyle(fontSize: 13)),
    );
  }
}
