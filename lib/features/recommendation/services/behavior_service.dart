import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/core/data/app_data.dart';
import 'package:mp_agency/features/product/models/product.dart';
import 'package:mp_agency/features/recommendation/models/recommendation_weights.dart';
import 'package:mp_agency/features/recommendation/services/recommendation_service.dart';

/// 행동 유형 (데이터 테이블 기술서 user_behavior_events.event_type)
enum BehaviorType {
  viewProduct('VIEW_PRODUCT', 1, 1),
  search('SEARCH', 1, 0),
  filterCategory('FILTER_CATEGORY', 1, 0),
  clickRecommendation('CLICK_RECOMMENDATION', 2, 2),
  favoriteStore('FAVORITE_STORE', 2, 2),
  reserve('RESERVE', 3, 3),
  pickup('PICKUP', 4, 4);

  const BehaviorType(this.code, this.weight, this.feedbackScore);
  final String code;

  /// 가중치 보정에서 이 행동의 기여도 점수 (기본값. Firestore 설정 actionScores로 바꿀 수 있음)
  /// 검색·카테고리 선택은 특정 상품에 대한 반응이 아니라서 0
  final double feedbackScore;

  static BehaviorType fromCode(String? code) => BehaviorType.values.firstWhere(
    (t) => t.code == code,
    orElse: () => BehaviorType.viewProduct,
  );

  /// 취향 분석에서 이 행동을 얼마나 중요하게 볼지
  final int weight;
}

/// 사용자 행동 기록 1건
class BehaviorEvent {
  const BehaviorEvent({
    required this.userId,
    required this.type,
    required this.occurredAt,
    this.productId,
    this.category,
    this.price,
    this.searchQuery,
    this.reservationId,
    this.features,
  });

  final String userId;
  final BehaviorType type;
  final String? productId;
  final ProductCategory? category;

  /// 그때 본·예약한 상품의 할인가 (가격대 분석용)
  final int? price;
  final String? searchQuery;
  final DateTime occurredAt;

  /// 수령 기록이 어느 예약 것인지 (중복 기록 방지)
  final String? reservationId;

  /// 반응한 순간 그 상품의 추천 요소 점수 (0~1, 값을 알 수 있었던 요소만).
  /// 가중치 보정(AI-005)의 재료. 예전 기록에는 없음.
  final Map<RecFactor, double>? features;

  factory BehaviorEvent.fromMap(Map<String, dynamic> d) => BehaviorEvent(
    userId: d['userId'] as String? ?? '',
    type: BehaviorType.fromCode(d['eventType'] as String?),
    productId: d['productId'] as String?,
    category: d['categoryCode'] == null
        ? null
        : ProductCategory.fromCode(d['categoryCode'] as String?),
    price: d['price'] == null ? null : AppData.toInt(d['price']),
    searchQuery: d['searchQuery'] as String?,
    occurredAt: AppData.date(d['occurredAt']) ?? DateTime.now(),
    reservationId: d['reservationId'] as String?,
    features: _featuresFrom(d['features']),
  );

  static Map<RecFactor, double>? _featuresFrom(Object? raw) {
    if (raw is! Map) return null;
    final out = <RecFactor, double>{};
    for (final e in raw.entries) {
      final f = RecFactor.fromCode(e.key as String?);
      final v = e.value;
      if (f != null && v is num && v.isFinite) {
        out[f] = v.toDouble().clamp(0.0, 1.0);
      }
    }
    return out.isEmpty ? null : out;
  }

  Map<String, dynamic> toMap() => {
    'userId': userId,
    'eventType': type.code,
    'productId': productId,
    'categoryCode': category?.code,
    'price': price,
    'searchQuery': searchQuery,
    'occurredAt': AppData.ts(occurredAt),
    if (reservationId != null) 'reservationId': reservationId,
    if (features != null)
      'features': {for (final e in features!.entries) e.key.code: e.value},
  };
}

/// 사용자 행동 기록 (기능명세 AI-001 취향 분석의 기초 데이터, user_behavior_events 컬렉션)
///
/// Firestore 모드: 내 기록만 구독해 추천 계산에 씀 ([bindRemote]).
class BehaviorService {
  BehaviorService._();
  static final instance = BehaviorService._();

  final _events = <BehaviorEvent>[];

  /// 기록이 바뀔 때마다 1씩 오름 (추천 계산 결과를 다시 쓸 수 있는지 판단용)
  int get version => _version;
  int _version = 0;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  CollectionReference<Map<String, dynamic>> get _col =>
      AppData.db.collection('user_behavior_events');

  Future<void> bindRemote(String userId) {
    final ready = Completer<void>();
    _sub?.cancel();
    _sub = _col
        .where('userId', isEqualTo: userId)
        .snapshots()
        .listen(
          (snap) {
            _events
              ..clear()
              ..addAll(snap.docs.map((d) => BehaviorEvent.fromMap(d.data())));
            _version++;
            if (!ready.isCompleted) ready.complete();
          },
          onError: (Object e) {
            debugPrint('행동 기록 구독 실패: $e');
            if (!ready.isCompleted) ready.complete();
          },
        );
    return ready.future;
  }

  void unbind() {
    _sub?.cancel();
    _sub = null;
    _events.clear();
    _version++;
  }

  List<BehaviorEvent> of(String userId) =>
      _events.where((e) => e.userId == userId).toList();

  /// 행동 기록 남기기.
  /// 상품에 대한 반응이면, 기록하기 *전* 취향 기준으로 그 상품의 요소 점수를 함께 저장.
  void record({
    required String userId,
    required BehaviorType type,
    Product? product,
    ProductCategory? category,
    String? searchQuery,
    int? distanceMeters,
    String? reservationId,
    DateTime? at,
  }) {
    if (AppUser.isGuestId(userId)) return; // 손님은 기록하지 않음
    final now = at ?? DateTime.now();
    final event = BehaviorEvent(
      userId: userId,
      type: type,
      productId: product?.id,
      category: product?.category ?? category,
      price: product?.discountPrice,
      searchQuery: searchQuery,
      occurredAt: now,
      reservationId: reservationId,
      features: product == null || type.feedbackScore <= 0
          ? null
          : RecommendationService.instance.featuresFor(
              userId: userId,
              product: product,
              now: now,
              distanceMeters: distanceMeters,
            ),
    );
    if (AppData.useFirestore) {
      // 구독으로 바로 들어옴. 수령은 예약당 한 번만 (문서 ID 고정 + 보안 규칙이 덮어쓰기 막음)
      AppData.write('행동 기록', () async {
        if (reservationId != null && type == BehaviorType.pickup) {
          await _col.doc('pickup_$reservationId').set(event.toMap());
        } else {
          await _col.add(event.toMap());
        }
      });
    } else {
      _events.add(event);
      _version++;
    }
  }

  /// 매장 찜 기록 (선호 음식·거리 보정에 반영)
  void recordFavoriteStore({
    required String userId,
    required ProductCategory category,
    required double latitude,
    required double longitude,
  }) {
    if (AppUser.isGuestId(userId)) return;
    final features = RecommendationService.instance.storeFeaturesFor(
      userId: userId,
      category: category,
      latitude: latitude,
      longitude: longitude,
    );
    final event = BehaviorEvent(
      userId: userId,
      type: BehaviorType.favoriteStore,
      category: category,
      occurredAt: DateTime.now(),
      features: features.isEmpty ? null : features,
    );
    if (AppData.useFirestore) {
      AppData.write('행동 기록', () => _col.add(event.toMap()));
    } else {
      _events.add(event);
      _version++;
    }
  }

  /// 이 예약의 수령 기록이 이미 있는지
  bool hasPickup(String reservationId) => _events.any(
    (e) => e.type == BehaviorType.pickup && e.reservationId == reservationId,
  );

  /// 테스트에서 기록을 직접 넣을 때
  @visibleForTesting
  void debugAdd(BehaviorEvent e) {
    _events.add(e);
    _version++;
  }
}
