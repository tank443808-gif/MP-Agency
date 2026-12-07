import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:mp_agency/core/data/app_data.dart';
import 'package:mp_agency/features/reservation/models/reservation.dart';
import 'package:mp_agency/features/review/models/review.dart';

/// 후기를 쓸 수 없을 때
class ReviewException implements Exception {
  const ReviewException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 매장 후기·별점
///
/// Firestore 모드: reviews 컬렉션을 매장별·예약별로 실시간 구독.
/// 보안 규칙이 "수령 완료한 본인 예약"인지, 별점 1~5·내용 300자 이하인지 확인함.
/// 메모리 모드(미리보기·테스트): 예시 후기로 시작.
class ReviewService {
  ReviewService._();
  static final instance = ReviewService._();

  late final List<Review> _memory = AppData.useFirestore ? [] : _samples();
  final _changes = StreamController<void>.broadcast();

  CollectionReference<Map<String, dynamic>> get _col =>
      AppData.db.collection('reviews');

  static List<Review> _sorted(Iterable<Review> list) =>
      list.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// 매장 후기 (최신순)
  Stream<List<Review>> watchByStore(String storeId) {
    if (!AppData.useFirestore) {
      return _watch(() => _sorted(_memory.where((r) => r.storeId == storeId)));
    }
    return _col
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .map((s) => _sorted(s.docs.map((d) => Review.fromMap(d.id, d.data()))))
        .handleError((Object e) => debugPrint('후기 구독 실패: $e'));
  }

  /// 이 예약에 쓴 내 후기 (없으면 null)
  Stream<Review?> watchFor(String reservationId) {
    if (!AppData.useFirestore) {
      return _watch(
        () => _memory.where((r) => r.id == reservationId).firstOrNull,
      );
    }
    return _col
        .doc(reservationId)
        .snapshots()
        .map((d) => d.exists ? Review.fromMap(d.id, d.data()!) : null)
        .handleError((Object e) => debugPrint('내 후기 구독 실패: $e'));
  }

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  static String? validate(int rating, String content) {
    if (rating < 1 || rating > 5) return '별점을 골라 주세요.';
    if (content.trim().length > Review.maxLength) {
      return '후기는 ${Review.maxLength}자까지 쓸 수 있어요.';
    }
    return null;
  }

  /// 후기 쓰기·고치기. 수령 완료한 내 예약에만 쓸 수 있음.
  Future<Review> write({
    required Reservation reservation,
    required String nickname,
    required int rating,
    required String content,
    Review? existing,
  }) async {
    final r = reservation;
    if (r.status != ReservationStatus.pickedUp) {
      throw const ReviewException('음식을 받아 간 뒤에 후기를 쓸 수 있어요.');
    }
    final err = validate(rating, content);
    if (err != null) throw ReviewException(err);

    final review = Review(
      id: r.id,
      userId: r.userId,
      nickname: nickname,
      storeId: r.product.storeId,
      productId: r.product.id,
      productName: r.product.name,
      rating: rating,
      content: content.trim(),
      createdAt: existing?.createdAt ?? DateTime.now(),
    );

    if (!AppData.useFirestore) {
      _memory
        ..removeWhere((x) => x.id == review.id)
        ..add(review);
      _changes.add(null);
      return review;
    }
    try {
      if (existing == null) {
        await _col.doc(review.id).set({
          ...review.toMap(),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        await _col.doc(review.id).update({
          'rating': rating,
          'content': review.content,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      debugPrint('후기 저장 실패: $e');
      throw const ReviewException('후기를 저장하지 못했어요. 잠시 후 다시 시도해 주세요.');
    }
    return review;
  }

  Future<void> delete(String reviewId) async {
    if (!AppData.useFirestore) {
      _memory.removeWhere((r) => r.id == reviewId);
      _changes.add(null);
      return;
    }
    try {
      await _col.doc(reviewId).delete();
    } catch (e) {
      debugPrint('후기 삭제 실패: $e');
      throw const ReviewException('후기를 지우지 못했어요. 잠시 후 다시 시도해 주세요.');
    }
  }

  // ───────── 예시 후기 (미리보기용) ─────────

  List<Review> _samples() {
    final now = DateTime.now();
    Review make(
      String id,
      String store,
      String nick,
      String product,
      int rating,
      String text,
      int daysAgo,
    ) => Review(
      id: id,
      userId: 'sample-$id',
      nickname: nick,
      storeId: store,
      productId: 'sample',
      productName: product,
      rating: rating,
      content: text,
      createdAt: now.subtract(Duration(days: daysAgo, hours: 3)),
    );
    return [
      make('rv1', 's1', '빵순이', '소금빵', 5, '마감 직전인데도 겉바속촉! 사장님도 친절하세요.', 1),
      make('rv2', 's1', '알뜰학생', '크루아상', 4, '양이 많아서 다음 날 아침까지 먹었어요.', 3),
      make('rv3', 's2', '점심요정', '제육 도시락', 5, '반찬이 푸짐하고 따뜻했어요.', 2),
    ];
  }
}
