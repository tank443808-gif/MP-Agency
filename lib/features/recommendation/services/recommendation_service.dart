import 'dart:math';

import 'package:mp_agency/core/utils/formatters.dart';
import 'package:mp_agency/features/location/services/location_service.dart';
import 'package:mp_agency/features/product/models/product.dart';
import 'package:mp_agency/features/recommendation/models/recommendation_weights.dart';
import 'package:mp_agency/features/recommendation/services/behavior_service.dart';
import 'package:mp_agency/features/recommendation/services/recommendation_config_service.dart';
import 'package:mp_agency/features/recommendation/services/weight_tuner.dart';

/// 추천 결과 1건
class Recommendation {
  const Recommendation({
    required this.product,
    required this.score,
    required this.reason,
    required this.topFactor,
    this.contributions = const {},
  });

  final Product product;

  /// 0~1 점수 (높을수록 추천)
  final double score;

  /// 추천 이유 (기능명세 AI-004)
  final String reason;

  /// 추천 이유가 된 요소 (가중치 × 요소 점수가 가장 큰 것)
  final RecFactor topFactor;

  /// 요소별 기여도 (가중치 × 요소 점수, 합 = [score])
  final Map<RecFactor, double> contributions;
}

/// 사용자 취향 요약 (기능명세 AI-001)
class TasteProfile {
  const TasteProfile({
    required this.categoryWeights,
    required this.averagePrice,
    required this.eventCount,
  });

  /// 카테고리별 관심도 (조회·예약·수령에 가중치를 줘서 합산)
  final Map<ProductCategory, int> categoryWeights;

  /// 관심 상품의 평균 가격 (기록이 없으면 null)
  final int? averagePrice;
  final int eventCount;

  bool get hasHistory => eventCount > 0;

  ProductCategory? get favoriteCategory {
    if (categoryWeights.isEmpty) return null;
    return categoryWeights.entries
        .reduce((a, b) => a.value >= b.value ? a : b)
        .key;
  }
}

/// 개인 맞춤 음식 추천 (기능명세 AI-001~005)
///
/// 머신러닝 모델 대신, 사용자 행동 기록으로 취향을 계산하고
/// 선호 카테고리·가격대·할인율·마감 시간·거리를 섞은 점수로 정렬합니다.
///
/// 가중치는 Firestore 설정(app_config/ai_recommendation_weights, 없으면 기본값)에서
/// 시작해, 내가 실제로 보고·찜하고·예약하고·받은 상품의 특징으로 보정됩니다 ([WeightTuner]).
class RecommendationService {
  RecommendationService._();
  static final instance = RecommendationService._();

  /// 마감 임박 점수: 남은 시간이 이 안이면 점수가 오름
  static const urgencyWindowMinutes = 180;

  /// 거리 점수: 이 거리 안이면 점수가 오름
  static const distanceWindowMeters = 2000;

  /// 계산 결과 저장: 행동 기록·설정이 그대로면 다시 계산하지 않음
  /// (홈은 30초마다 다시 그려지는데, 그때마다 기록 전체를 다시 훑지 않도록)
  final _profileCache = <String, (int, TasteProfile)>{};
  final _weightsCache =
      <String, (int, RecommendationConfig, RecommendationWeights)>{};

  TasteProfile profileOf(String userId) {
    final version = BehaviorService.instance.version;
    final hit = _profileCache[userId];
    if (hit != null && hit.$1 == version) return hit.$2;
    final profile = _buildProfile(userId);
    _profileCache[userId] = (version, profile);
    return profile;
  }

  TasteProfile _buildProfile(String userId) {
    final events = BehaviorService.instance.of(userId);
    final weights = <ProductCategory, int>{};
    var priceSum = 0;
    var priceWeight = 0;
    for (final e in events) {
      if (e.category != null) {
        weights[e.category!] = (weights[e.category!] ?? 0) + e.type.weight;
      }
      if (e.price != null) {
        priceSum += e.price! * e.type.weight;
        priceWeight += e.type.weight;
      }
    }
    return TasteProfile(
      categoryWeights: weights,
      averagePrice: priceWeight == 0 ? null : (priceSum / priceWeight).round(),
      eventCount: events.length,
    );
  }

  /// 이 사용자에게 지금 적용되는 가중치 (기본 설정 + 실사용 보정)
  RecommendationWeights weightsFor(String userId) {
    final version = BehaviorService.instance.version;
    final config = RecommendationConfigService.instance.current;
    final hit = _weightsCache[userId];
    if (hit != null && hit.$1 == version && identical(hit.$2, config)) {
      return hit.$3;
    }
    final w = WeightTuner.tune(config, BehaviorService.instance.of(userId));
    _weightsCache[userId] = (version, config, w);
    return w;
  }

  /// 상품의 요소별 점수 (0~1). 알 수 없는 요소는 null.
  /// - 선호 음식·가격대: 행동 기록이 없으면 모름
  /// - 거리: 위치를 모르면 모름
  Map<RecFactor, double?> _factors(
    TasteProfile profile,
    Product p,
    DateTime now,
    int? distance,
  ) {
    final maxCat = profile.categoryWeights.values.fold<int>(0, max);
    final avg = profile.averagePrice;
    final mins = p.remaining(now).inMinutes.clamp(0, urgencyWindowMinutes);
    return {
      RecFactor.category: maxCat == 0
          ? null
          : (profile.categoryWeights[p.category] ?? 0) / maxCat,
      RecFactor.price: avg == null
          ? null
          : (1 - (p.discountPrice - avg).abs() / max(avg, 1)).clamp(0.0, 1.0),
      RecFactor.discount: (p.discountRate / 100).clamp(0.0, 1.0),
      RecFactor.urgency: 1 - mins / urgencyWindowMinutes,
      RecFactor.distance: distance == null
          ? null
          : 1 - distance.clamp(0, distanceWindowMeters) / distanceWindowMeters,
    };
  }

  /// 행동 기록에 함께 저장할 요소 점수 (알 수 있는 것만)
  Map<RecFactor, double> featuresFor({
    required String userId,
    required Product product,
    required DateTime now,
    int? distanceMeters,
  }) {
    final f = _factors(
      profileOf(userId),
      product,
      now,
      distanceMeters ?? _distanceFromHere(product),
    );
    return {
      for (final e in f.entries)
        if (e.value != null) e.key: e.value!,
    };
  }

  /// 매장 찜할 때 저장할 요소 점수: 그 매장이 선호 음식 가게인지, 가까운지
  /// (특정 상품이 아니라서 할인율·마감·가격대는 모름)
  Map<RecFactor, double> storeFeaturesFor({
    required String userId,
    required ProductCategory category,
    required double latitude,
    required double longitude,
  }) {
    final profile = profileOf(userId);
    final maxCat = profile.categoryWeights.values.fold<int>(0, max);
    final loc = LocationService.instance.location.value;
    final d = loc == null || loc.isFallback
        ? null
        : LocationService.instance.distanceMeters(
            loc.latitude,
            loc.longitude,
            latitude,
            longitude,
          );
    return {
      if (maxCat > 0)
        RecFactor.category: (profile.categoryWeights[category] ?? 0) / maxCat,
      if (d != null)
        RecFactor.distance:
            1 - d.clamp(0, distanceWindowMeters) / distanceWindowMeters,
    };
  }

  /// 지금 내 위치에서 매장까지 거리 (위치를 못 찾았으면 null)
  int? _distanceFromHere(Product p) {
    final loc = LocationService.instance.location.value;
    if (loc == null || loc.isFallback) return null;
    return LocationService.instance.distanceMeters(
      loc.latitude,
      loc.longitude,
      p.storeLatitude,
      p.storeLongitude,
    );
  }

  /// 판매 중인 [products] 중에서 추천 순위대로 [limit]개
  List<Recommendation> recommend({
    required String userId,
    required List<Product> products,
    required DateTime now,
    int? Function(Product)? distanceOf,
    Set<String> excludeProductIds = const {},
    int limit = 5,
  }) {
    final profile = profileOf(userId);
    final weights = weightsFor(userId);

    final results = <Recommendation>[];
    for (final p in products) {
      if (!p.isAvailable(now) || excludeProductIds.contains(p.id)) continue;

      final d = distanceOf?.call(p);
      final factors = _factors(profile, p, now, d);
      // 모르는 요소는 기존처럼 0 (선호 음식) 또는 중간값 0.5 (가격대·거리)
      final parts = <RecFactor, double>{
        for (final f in RecFactor.values)
          f: weights[f] * (factors[f] ?? (f == RecFactor.category ? 0.0 : 0.5)),
      };
      final score = parts.values.fold<double>(0, (a, b) => a + b);
      final top = _topFactor(parts, factors);
      results.add(
        Recommendation(
          product: p,
          score: score,
          reason: _reason(top, p, profile, d, now),
          topFactor: top,
          contributions: parts,
        ),
      );
    }
    results.sort((a, b) => b.score.compareTo(a.score));
    return results.take(limit).toList();
  }

  /// 기여도(가중치 × 요소 점수)가 가장 큰 요소.
  /// 값을 몰라서 중간값으로 채운 요소는 이유로 쓰지 않음.
  RecFactor _topFactor(
    Map<RecFactor, double> parts,
    Map<RecFactor, double?> factors,
  ) {
    final known = parts.entries.where((e) => factors[e.key] != null);
    return known.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  String _reason(
    RecFactor top,
    Product p,
    TasteProfile profile,
    int? distance,
    DateTime now,
  ) {
    switch (top) {
      case RecFactor.category:
        return '자주 찾는 ${p.category.label}';
      case RecFactor.price:
        return '평소 가격대 ${formatWon(profile.averagePrice ?? p.discountPrice)} 근처';
      case RecFactor.urgency:
        return '곧 마감 · ${formatRemaining(p.remaining(now))}';
      case RecFactor.distance:
        return distance == null
            ? '가까운 매장'
            : '가까워요 · ${formatDistance(distance)}';
      case RecFactor.discount:
        return '${p.discountRate}% 할인 중';
    }
  }
}
