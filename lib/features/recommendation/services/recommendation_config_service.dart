import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:mp_agency/core/data/app_data.dart';
import 'package:mp_agency/features/recommendation/models/recommendation_weights.dart';

/// 추천 기본 가중치·보정 설정을 Firestore에서 실시간으로 받아 옴
/// (app_config/ai_recommendation_weights).
///
/// 문서가 없거나, 권한이 없거나, 오프라인이라 못 읽으면 [RecommendationConfig.fallback]
/// (기존에 코드에 있던 가중치)을 그대로 씁니다. 설정은 관리자가 Firebase 콘솔에서 바꿉니다.
class RecommendationConfigService {
  RecommendationConfigService._();
  static final instance = RecommendationConfigService._();

  static const collection = 'app_config';
  static const docId = 'ai_recommendation_weights';

  /// 지금 쓰는 설정 (바뀌면 화면이 다시 그려짐)
  final config = ValueNotifier<RecommendationConfig>(
    RecommendationConfig.fallback,
  );

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  RecommendationConfig get current => config.value;

  /// 구독 시작. 첫 응답(또는 실패)까지 기다림.
  Future<void> bindRemote() {
    final ready = Completer<void>();
    _sub?.cancel();
    _sub = AppData.db
        .collection(collection)
        .doc(docId)
        .snapshots()
        .listen(
          (snap) {
            config.value = snap.exists
                ? RecommendationConfig.fromMap(snap.data())
                : RecommendationConfig.fallback;
            if (!ready.isCompleted) ready.complete();
          },
          onError: (Object e) {
            debugPrint('추천 설정 구독 실패 → 기본 가중치 사용: $e');
            config.value = RecommendationConfig.fallback;
            if (!ready.isCompleted) ready.complete();
          },
        );
    return ready.future;
  }

  void unbind() {
    _sub?.cancel();
    _sub = null;
    config.value = RecommendationConfig.fallback;
  }

  /// 테스트·미리보기에서 설정을 직접 바꿀 때
  @visibleForTesting
  void debugSet(RecommendationConfig c) => config.value = c;
}
