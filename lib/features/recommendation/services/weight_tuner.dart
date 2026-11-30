import 'dart:math';

import 'package:mp_agency/features/recommendation/models/recommendation_weights.dart';
import 'package:mp_agency/features/recommendation/services/behavior_service.dart';

/// 실사용 반응으로 추천 가중치를 보정 (기능명세 AI-005)
///
/// 사용자가 상품을 보고·찜하고·예약하고·받을 때마다, 그 순간 그 상품의
/// 요소 점수(할인율이 높았는지, 가까웠는지, 마감이 임박했는지, 선호 음식·가격대였는지)를
/// 행동 기록에 함께 남겨 둡니다 ([BehaviorEvent.features], 0~1).
///
/// 보정 방식 — 지수이동평균(EMA):
/// 1. 그 행동에서 값을 알 수 있었던 요소들만 봄 (모르는 요소는 건드리지 않음)
/// 2. 목표 = 그 요소들이 지금 가진 가중치 몫을, 요소 점수 비율대로 다시 나눈 값
/// 3. α = 학습률 × 행동 기여도 점수 (보기 1 · 추천 클릭 2 · 찜 2 · 예약 3 · 수령 4), 최대 0.3
/// 4. w ← (1 − α)·w + α·목표
/// 5. 범위 자르기(최소·최대) + 합 1로 맞추기
///
/// 같은 기록이면 언제 계산해도 같은 결과가 나오므로, 보정된 가중치를 따로
/// 저장하지 않고 행동 기록(user_behavior_events)에서 다시 계산합니다.
class WeightTuner {
  const WeightTuner._();

  static RecommendationWeights tune(
    RecommendationConfig config,
    Iterable<BehaviorEvent> events,
  ) {
    if (!config.personalize) return config.base;
    final sorted = events.where((e) => e.features != null).toList()
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    if (sorted.isEmpty) return config.base;

    var w = Map<RecFactor, double>.from(config.base.values);
    for (final e in sorted) {
      final score = config.actionScores[e.type.code] ?? e.type.feedbackScore;
      if (score <= 0) continue;
      final known = e.features!;
      final featureSum = known.values.fold<double>(0, (a, b) => a + b);
      if (known.isEmpty || featureSum <= 0) continue;

      final share = known.keys.fold<double>(0, (a, f) => a + w[f]!);
      final alpha = min(
        config.learningRate * score,
        RecommendationConfig.maxStep,
      );
      for (final f in known.keys) {
        final target = share * known[f]! / featureSum;
        w[f] = (1 - alpha) * w[f]! + alpha * target;
      }
      w = RecommendationWeights.clampNormalize(
        w,
        config.minWeight,
        config.maxWeight,
      );
    }
    return RecommendationWeights(
      w,
      minWeight: config.minWeight,
      maxWeight: config.maxWeight,
    );
  }
}
