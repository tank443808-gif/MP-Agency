import 'package:mp_agency/core/data/app_data.dart';

/// 매장 후기 (reviews 컬렉션, 문서 ID = 예약 ID)
///
/// 음식을 실제로 받아 간(수령 완료) 예약에만, 예약 1건당 1개 쓸 수 있음.
class Review {
  const Review({
    required this.id,
    required this.userId,
    required this.nickname,
    required this.storeId,
    required this.productId,
    required this.productName,
    required this.rating,
    required this.content,
    required this.createdAt,
  });

  /// 후기 내용 최대 길이
  static const maxLength = 300;

  /// 예약 ID와 같음
  final String id;
  final String userId;
  final String nickname;
  final String storeId;
  final String productId;
  final String productName;

  /// 별점 1~5
  final int rating;
  final String content;
  final DateTime createdAt;

  factory Review.fromMap(String id, Map<String, dynamic> d) => Review(
    id: id,
    userId: d['userId'] as String? ?? '',
    nickname: d['nickname'] as String? ?? '손님',
    storeId: d['storeId'] as String? ?? '',
    productId: d['productId'] as String? ?? '',
    productName: d['productName'] as String? ?? '',
    rating: AppData.toInt(d['rating'], 5).clamp(1, 5),
    content: d['content'] as String? ?? '',
    createdAt: AppData.date(d['createdAt']) ?? DateTime.now(),
  );

  Map<String, dynamic> toMap() => {
    'userId': userId,
    'nickname': nickname,
    'storeId': storeId,
    'productId': productId,
    'productName': productName,
    'rating': rating,
    'content': content,
  };
}

/// 매장 별점 요약 (평균 · 개수)
class ReviewSummary {
  const ReviewSummary(this.average, this.count);

  factory ReviewSummary.of(List<Review> reviews) {
    if (reviews.isEmpty) return const ReviewSummary(0, 0);
    final sum = reviews.fold<int>(0, (s, r) => s + r.rating);
    return ReviewSummary(sum / reviews.length, reviews.length);
  }

  final double average;
  final int count;

  bool get isEmpty => count == 0;

  /// 예: "4.5"
  String get averageText => average.toStringAsFixed(1);
}
