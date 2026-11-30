// AI 추천 가중치 보정 테스트 (기능명세 AI-001~005)
// 실행: flutter test test/recommendation_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/favorite/services/favorite_service.dart';
import 'package:mp_agency/features/product/models/product.dart';
import 'package:mp_agency/features/product/services/product_service.dart';
import 'package:mp_agency/features/recommendation/models/recommendation_weights.dart';
import 'package:mp_agency/features/recommendation/services/behavior_service.dart';
import 'package:mp_agency/features/recommendation/services/recommendation_config_service.dart';
import 'package:mp_agency/features/recommendation/services/recommendation_service.dart';
import 'package:mp_agency/features/recommendation/services/weight_tuner.dart';
import 'package:mp_agency/features/reservation/services/reservation_service.dart';
import 'package:mp_agency/features/store/services/store_service.dart';

const _seller = AppUser(
  uid: 'rec-seller',
  email: 'r@example.com',
  nickname: '사장님',
  role: UserRole.seller,
  storeName: '추천 테스트 가게',
);

var _seq = 0;

Product _product({
  required int originalPrice,
  required int discountPrice,
  required Duration endIn,
  ProductCategory category = ProductCategory.meal,
}) {
  final store = StoreService.instance.storeOf(_seller);
  final end = DateTime.now().add(endIn);
  return ProductService.instance.add(
    store: store,
    name: '추천 테스트 ${_seq++}',
    category: category,
    originalPrice: originalPrice,
    discountPrice: discountPrice,
    stock: 5,
    saleEndAt: end,
    pickupEndAt: end.add(const Duration(minutes: 10)),
  );
}

/// 보정 재료가 되는 행동 기록 1건 (요소 점수를 직접 지정)
BehaviorEvent _event(
  String userId,
  BehaviorType type,
  Map<RecFactor, double> features, {
  int minutesAgo = 0,
}) => BehaviorEvent(
  userId: userId,
  type: type,
  occurredAt: DateTime.now().subtract(Duration(minutes: minutesAgo)),
  features: features,
);

double _sum(RecommendationWeights w) =>
    w.values.values.fold<double>(0, (a, b) => a + b);

final _base = RecommendationConfig.fallback;

void main() {
  tearDown(
    () => RecommendationConfigService.instance.debugSet(
      RecommendationConfig.fallback,
    ),
  );

  group('가중치 범위·정규화', () {
    test('한 요소로 몰려도 최대값에서 잘리고 합은 1', () {
      final w = RecommendationWeights({
        RecFactor.discount: 10,
        RecFactor.category: 0,
      });
      expect(_sum(w), closeTo(1, 1e-9));
      expect(
        w[RecFactor.discount],
        closeTo(RecommendationWeights.defaultMax, 1e-9),
      );
      for (final f in RecFactor.values) {
        expect(
          w[f],
          greaterThanOrEqualTo(RecommendationWeights.defaultMin - 1e-9),
        );
        expect(
          w[f],
          lessThanOrEqualTo(RecommendationWeights.defaultMax + 1e-9),
        );
      }
    });

    test('기본 가중치는 기존 값 그대로 (0.35·0.2·0.2·0.15·0.1)', () {
      final w = RecommendationWeights.fallback;
      expect(w[RecFactor.category], closeTo(0.35, 1e-9));
      expect(w[RecFactor.price], closeTo(0.2, 1e-9));
      expect(w[RecFactor.discount], closeTo(0.2, 1e-9));
      expect(w[RecFactor.urgency], closeTo(0.15, 1e-9));
      expect(w[RecFactor.distance], closeTo(0.1, 1e-9));
    });
  });

  group('Firestore 설정 (app_config/ai_recommendation_weights)', () {
    test('문서가 없으면 기본값', () {
      final c = RecommendationConfig.fromMap(null);
      expect(c.fromServer, isFalse);
      expect(c.base.values, RecommendationWeights.fallback.values);
    });

    test('잘못된 값은 무시하고 기본값으로 채움', () {
      final c = RecommendationConfig.fromMap({
        'weights': {'discount': 'abc', 'unknown': 3, 'distance': 0.3},
        'learningRate': 99,
        'minWeight': -1,
        'personalize': 'yes',
      });
      expect(c.fromServer, isTrue);
      expect(_sum(c.base), closeTo(1, 1e-9));
      expect(c.learningRate, 0.2); // 최대 0.2로 자름
      expect(c.minWeight, 0); // 0 아래는 0
      expect(c.personalize, isTrue);
      // distance만 0.3으로 바뀌고 나머지는 기본 비율 → 정규화 후 거리 비중이 커짐
      expect(
        c.base[RecFactor.distance],
        greaterThan(RecommendationWeights.fallback[RecFactor.distance]),
      );
    });

    test('설정을 바꾸면 추천 가중치도 바로 바뀜', () {
      RecommendationConfigService.instance.debugSet(
        RecommendationConfig.fromMap({
          'weights': {
            'category': 0.1,
            'price': 0.1,
            'discount': 0.5,
            'urgency': 0.2,
            'distance': 0.1,
          },
        }),
      );
      final w = RecommendationService.instance.weightsFor('u-config');
      expect(w.top, RecFactor.discount);
    });
  });

  group('실사용 반응으로 가중치 보정 (EMA)', () {
    test('보정 재료가 없으면 기본 가중치 그대로', () {
      final w = WeightTuner.tune(_base, [
        BehaviorEvent(
          userId: 'u',
          type: BehaviorType.viewProduct,
          occurredAt: DateTime.now(),
        ),
      ]);
      expect(w.values, _base.base.values);
    });

    test('할인 큰 상품을 계속 받으면 할인율 가중치가 오르고 마감 가중치는 내려감', () {
      final events = [
        for (var i = 0; i < 20; i++)
          _event('u', BehaviorType.pickup, {
            RecFactor.discount: 0.9,
            RecFactor.urgency: 0.1,
          }, minutesAgo: 20 - i),
      ];
      final w = WeightTuner.tune(_base, events);
      expect(w[RecFactor.discount], greaterThan(0.2));
      expect(w[RecFactor.urgency], lessThan(0.15));
      // 쏠림 방지: 최소·최대 범위 + 합 1
      expect(
        w[RecFactor.urgency],
        greaterThanOrEqualTo(_base.minWeight - 1e-9),
      );
      expect(w[RecFactor.discount], lessThanOrEqualTo(_base.maxWeight + 1e-9));
      expect(_sum(w), closeTo(1, 1e-9));
    });

    test('반응이 강할수록 (보기 < 수령) 더 많이 움직임', () {
      final f = {RecFactor.discount: 1.0, RecFactor.urgency: 0.0};
      final view = WeightTuner.tune(_base, [
        _event('u', BehaviorType.viewProduct, f),
      ]);
      final pickup = WeightTuner.tune(_base, [
        _event('u', BehaviorType.pickup, f),
      ]);
      expect(
        pickup[RecFactor.discount] - 0.2,
        greaterThan(view[RecFactor.discount] - 0.2),
      );
      expect(view[RecFactor.discount], greaterThan(0.2));
    });

    test('설정에서 행동 점수를 0으로 두면 그 행동은 반영 안 됨', () {
      final c = RecommendationConfig.fromMap({
        'actionScores': {'PICKUP': 0},
      });
      final w = WeightTuner.tune(c, [
        _event('u', BehaviorType.pickup, {RecFactor.discount: 1.0}),
      ]);
      expect(w.values, c.base.values);
    });

    test('개인화를 끄면(personalize: false) 모두 기본 가중치', () {
      final c = RecommendationConfig.fromMap({'personalize': false});
      final w = WeightTuner.tune(c, [
        _event('u', BehaviorType.pickup, {RecFactor.discount: 1.0}),
      ]);
      expect(w.values, c.base.values);
    });

    test('값을 모르는 요소(거리 등)는 보정에서 건드리지 않음', () {
      final w = WeightTuner.tune(_base, [
        for (var i = 0; i < 5; i++)
          _event('u', BehaviorType.reserve, {
            RecFactor.discount: 0.8,
            RecFactor.urgency: 0.2,
          }),
      ]);
      // 정규화 때문에 아주 조금 달라질 수는 있어도 거의 그대로
      expect(w[RecFactor.distance], closeTo(0.1, 0.01));
      expect(w[RecFactor.category], closeTo(0.35, 0.01));
    });
  });

  group('추천 순위·추천 이유가 보정에 따라 바뀜', () {
    test('할인 상품을 계속 받은 사용자는 순위와 이유가 할인 쪽으로 바뀜', () {
      const user = 'u-rank';
      // X: 80% 할인, 마감 여유, 멂 / Y: 10% 할인, 곧 마감, 가까움
      final x = _product(
        originalPrice: 5000,
        discountPrice: 1000,
        endIn: const Duration(hours: 4),
      );
      final y = _product(
        originalPrice: 5000,
        discountPrice: 4500,
        endIn: const Duration(minutes: 20),
      );
      final distance = {x.id: 1900, y.id: 100};
      List<Recommendation> rank() => RecommendationService.instance.recommend(
        userId: user,
        products: [x, y],
        now: DateTime.now(),
        distanceOf: (p) => distance[p.id],
      );

      final before = rank();
      expect(before.first.product.id, y.id);
      expect(before.first.topFactor, RecFactor.urgency);
      expect(before.first.reason, startsWith('곧 마감'));

      for (var i = 0; i < 20; i++) {
        BehaviorService.instance.debugAdd(
          _event(user, BehaviorType.pickup, {
            RecFactor.discount: 0.9,
            RecFactor.urgency: 0.1,
          }, minutesAgo: 30 - i),
        );
      }

      final after = rank();
      expect(after.first.product.id, x.id);
      expect(after.first.topFactor, RecFactor.discount);
      expect(after.first.reason, '80% 할인 중');
      final w = RecommendationService.instance.weightsFor(user);
      expect(w[RecFactor.discount], greaterThan(0.2));
      expect(w[RecFactor.urgency], lessThan(0.15));
      // 기여도 합 = 점수
      final c = after.first.contributions.values.fold<double>(
        0,
        (a, b) => a + b,
      );
      expect(c, closeTo(after.first.score, 1e-9));
    });
  });

  group('행동 기록 파이프라인', () {
    test('예약하면 그 순간 상품의 요소 점수가 함께 기록됨', () async {
      const user = 'u-pipe';
      final p = _product(
        originalPrice: 5000,
        discountPrice: 1000,
        endIn: const Duration(hours: 1),
      );
      await ReservationService.instance.reserve(
        userId: user,
        product: p,
        quantity: 1,
      );
      final e = BehaviorService.instance
          .of(user)
          .singleWhere((e) => e.type == BehaviorType.reserve);
      expect(e.features, isNotNull);
      expect(e.features![RecFactor.discount], closeTo(0.8, 1e-9));
      expect(e.features![RecFactor.urgency], greaterThan(0.6));
      // 기록 전엔 취향 정보가 없었고, 테스트에선 위치도 없음 → 모르는 요소는 빼고 저장
      expect(e.features!.containsKey(RecFactor.category), isFalse);
      expect(e.features!.containsKey(RecFactor.distance), isFalse);
    });

    test('수령 완료는 예약당 한 번만 기록되고 예약 번호가 남음', () async {
      const user = 'u-pickup';
      final r = await ReservationService.instance.reserve(
        userId: user,
        product: _product(
          originalPrice: 4000,
          discountPrice: 2000,
          endIn: const Duration(hours: 1),
        ),
        quantity: 1,
      );
      await ReservationService.instance.markPickedUp(r.id);
      final pickups = BehaviorService.instance
          .of(user)
          .where((e) => e.type == BehaviorType.pickup)
          .toList();
      expect(pickups, hasLength(1));
      expect(pickups.single.reservationId, r.id);
      expect(BehaviorService.instance.hasPickup(r.id), isTrue);
    });

    test('매장을 찜하면 찜 기록이 남아 취향에 반영됨', () {
      const user = 'u-fav-rec';
      final store = StoreService.instance.storeOf(_seller);
      FavoriteService.instance.toggle(user, store.id);
      final events = BehaviorService.instance.of(user);
      expect(
        events.where((e) => e.type == BehaviorType.favoriteStore),
        hasLength(1),
      );
      expect(
        RecommendationService.instance.profileOf(user).favoriteCategory,
        store.category,
      );
    });

    test('Firestore 저장 형식으로 바꿨다가 읽어도 요소 점수가 그대로', () {
      final e = _event('u', BehaviorType.pickup, {
        RecFactor.discount: 0.5,
        RecFactor.distance: 0.25,
      });
      final map = e.toMap();
      expect(map['features'], {'discount': 0.5, 'distance': 0.25});
      final back = BehaviorEvent.fromMap({...map, 'occurredAt': null});
      expect(back.features, e.features);
      expect(back.type, BehaviorType.pickup);
    });
  });
}
