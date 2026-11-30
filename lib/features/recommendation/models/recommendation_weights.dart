import 'package:mp_agency/core/data/app_data.dart';

/// 추천 점수를 이루는 요소 (기능명세 AI-003)
enum RecFactor {
  category('category', '선호 음식'),
  price('price', '평소 가격대'),
  discount('discount', '할인율'),
  urgency('urgency', '마감 임박'),
  distance('distance', '거리');

  const RecFactor(this.code, this.label);

  /// Firestore 필드 이름
  final String code;

  /// 화면에 보여 줄 이름
  final String label;

  /// 받침에 맞춘 목적격 조사 (예: 할인율을, 거리를)
  String get labelWithObject {
    final last = label.codeUnitAt(label.length - 1);
    final hasFinal =
        last >= 0xAC00 && last <= 0xD7A3 && (last - 0xAC00) % 28 != 0;
    return '$label${hasFinal ? '을' : '를'}';
  }

  static RecFactor? fromCode(String? code) {
    for (final f in values) {
      if (f.code == code) return f;
    }
    return null;
  }
}

/// 요소별 가중치 (항상 합 1, 각 값은 [minWeight]~[maxWeight])
class RecommendationWeights {
  RecommendationWeights._(this.values);

  /// [raw]를 범위 안으로 자르고 합이 1이 되게 맞춰서 만듦
  factory RecommendationWeights(
    Map<RecFactor, double> raw, {
    double minWeight = defaultMin,
    double maxWeight = defaultMax,
  }) => RecommendationWeights._(
    Map.unmodifiable(clampNormalize(raw, minWeight, maxWeight)),
  );

  final Map<RecFactor, double> values;

  static const defaultMin = 0.05;
  static const defaultMax = 0.5;

  /// 기존에 코드에 박혀 있던 값 (Firestore에 설정이 없을 때 그대로 사용)
  static const defaults = <RecFactor, double>{
    RecFactor.category: 0.35,
    RecFactor.price: 0.2,
    RecFactor.discount: 0.2,
    RecFactor.urgency: 0.15,
    RecFactor.distance: 0.1,
  };

  static final fallback = RecommendationWeights(defaults);

  double operator [](RecFactor f) => values[f] ?? 0;

  /// 가중치가 가장 큰 요소 (화면 안내 문구용)
  RecFactor get top =>
      values.entries.reduce((a, b) => a.value >= b.value ? a : b).key;

  Map<String, double> toMap() => {
    for (final e in values.entries) e.key.code: e.value,
  };

  /// 각 값을 [lo, hi] 안에 두면서 합이 1이 되게 맞춤.
  ///
  /// 단순히 "자르고 → 나누기"를 하면 나눈 뒤 다시 범위를 벗어날 수 있어서,
  /// 범위를 벗어난 요소는 경계값으로 고정하고 나머지 요소끼리 다시 나누는 일을
  /// 더 고정할 것이 없을 때까지 반복합니다.
  static Map<RecFactor, double> clampNormalize(
    Map<RecFactor, double> raw,
    double lo,
    double hi,
  ) {
    final n = RecFactor.values.length;
    // 범위가 말이 안 되면(모두 최소여도 1을 넘는 등) 기본 범위 사용
    if (lo < 0 || hi > 1 || lo > hi || lo * n > 1 || hi * n < 1) {
      lo = defaultMin;
      hi = defaultMax;
    }
    final src = {
      for (final f in RecFactor.values)
        f: (raw[f] ?? 0).isFinite ? (raw[f] ?? 0).clamp(0.0, 1.0) : 0.0,
    };
    final fixed = <RecFactor, double>{};
    for (var round = 0; round <= n; round++) {
      final free = RecFactor.values.where((f) => !fixed.containsKey(f));
      final left = 1 - fixed.values.fold<double>(0, (a, b) => a + b);
      if (free.isEmpty) {
        if ((left).abs() < 1e-9) return {...fixed};
        break;
      }
      final sum = free.fold<double>(0, (a, b) => a + src[b]!);
      final out = <RecFactor, double>{...fixed};
      for (final f in free) {
        out[f] = sum <= 0 ? left / free.length : src[f]! / sum * left;
      }
      final over = free.where((f) => out[f]! > hi).toList();
      final under = free.where((f) => out[f]! < lo).toList();
      if (over.isEmpty && under.isEmpty) return out;
      // 넘친 쪽을 먼저 고정해야 남은 몫이 모자란 요소들에게 돌아감
      if (over.isNotEmpty) {
        for (final f in over) {
          fixed[f] = hi;
        }
      } else {
        for (final f in under) {
          fixed[f] = lo;
        }
      }
    }
    return {for (final f in RecFactor.values) f: 1 / n};
  }
}

/// 추천 설정 (Firestore app_config/ai_recommendation_weights)
///
/// ```
/// {
///   weights: {category: 0.35, price: 0.2, discount: 0.2, urgency: 0.15, distance: 0.1},
///   minWeight: 0.05, maxWeight: 0.5,
///   learningRate: 0.05,          // 행동 1점당 EMA 반영 비율
///   personalize: true,           // false면 모두 같은 기본 가중치
///   actionScores: {VIEW_PRODUCT: 1, CLICK_RECOMMENDATION: 2, FAVORITE_STORE: 2,
///                  RESERVE: 3, PICKUP: 4}
/// }
/// ```
/// 빠진 값·이상한 값은 모두 기본값으로 대신합니다.
class RecommendationConfig {
  const RecommendationConfig({
    required this.base,
    this.minWeight = RecommendationWeights.defaultMin,
    this.maxWeight = RecommendationWeights.defaultMax,
    this.learningRate = defaultLearningRate,
    this.personalize = true,
    this.actionScores = const {},
    this.fromServer = false,
  });

  static const defaultLearningRate = 0.05;

  /// 한 번의 행동으로 움직일 수 있는 최대 비율 (너무 크게 흔들리지 않게)
  static const maxStep = 0.3;

  final RecommendationWeights base;
  final double minWeight;
  final double maxWeight;
  final double learningRate;
  final bool personalize;

  /// 행동 코드 → 기여도 점수 (없으면 행동 유형의 기본 점수)
  final Map<String, double> actionScores;

  /// Firestore 문서에서 읽었는지 (false면 기본값)
  final bool fromServer;

  static final fallback = RecommendationConfig(
    base: RecommendationWeights.fallback,
  );

  factory RecommendationConfig.fromMap(Map<String, dynamic>? d) {
    if (d == null) return fallback;
    double num0(Object? v, double def, double lo, double hi) {
      if (v is! num || !v.isFinite) return def;
      return v.toDouble().clamp(lo, hi);
    }

    final minW = num0(d['minWeight'], RecommendationWeights.defaultMin, 0, 0.2);
    final maxW = num0(d['maxWeight'], RecommendationWeights.defaultMax, 0.2, 1);
    final rawWeights = d['weights'];
    final weights = <RecFactor, double>{...RecommendationWeights.defaults};
    if (rawWeights is Map) {
      for (final e in rawWeights.entries) {
        final f = RecFactor.fromCode(e.key as String?);
        if (f != null && e.value is num) {
          weights[f] = AppData.toDouble(e.value);
        }
      }
    }
    final scores = <String, double>{};
    final rawScores = d['actionScores'];
    if (rawScores is Map) {
      for (final e in rawScores.entries) {
        if (e.key is String && e.value is num) {
          scores[e.key as String] = (e.value as num).toDouble().clamp(0, 10);
        }
      }
    }
    return RecommendationConfig(
      base: RecommendationWeights(weights, minWeight: minW, maxWeight: maxW),
      minWeight: minW,
      maxWeight: maxW,
      learningRate: num0(d['learningRate'], defaultLearningRate, 0, 0.2),
      personalize: d['personalize'] is bool ? d['personalize'] as bool : true,
      actionScores: scores,
      fromServer: true,
    );
  }
}
