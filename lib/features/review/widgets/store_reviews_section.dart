import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/core/utils/formatters.dart';
import 'package:mp_agency/features/review/models/review.dart';
import 'package:mp_agency/features/review/services/review_service.dart';
import 'package:mp_agency/features/review/widgets/star_rating.dart';

/// 매장 상세의 손님 후기: 평균 별점 · 후기 수 · 최근 후기 목록
class StoreReviewsSection extends StatefulWidget {
  const StoreReviewsSection({super.key, required this.storeId});

  final String storeId;

  @override
  State<StoreReviewsSection> createState() => _StoreReviewsSectionState();
}

class _StoreReviewsSectionState extends State<StoreReviewsSection> {
  static const _preview = 3;

  late final Stream<List<Review>> _stream = ReviewService.instance.watchByStore(
    widget.storeId,
  );
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Review>>(
      stream: _stream,
      builder: (context, snap) {
        final reviews = snap.data ?? const <Review>[];
        final summary = ReviewSummary.of(reviews);
        final shown = _all ? reviews : reviews.take(_preview).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('손님 후기', style: AppFonts.display(size: 18)),
                const SizedBox(width: 6),
                Text(
                  '${summary.count}',
                  style: AppFonts.display(size: 18, color: AppColors.orange),
                ),
                const Spacer(),
                if (!summary.isEmpty) ...[
                  StarDisplay(rating: summary.average),
                  const SizedBox(width: 4),
                  Text(summary.averageText, style: AppFonts.display(size: 16)),
                ],
              ],
            ),
            const SizedBox(height: 10),
            if (reviews.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.muted,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  '아직 후기가 없어요. 음식을 받아 간 손님만 후기를 남길 수 있어요.',
                  style: TextStyle(fontSize: 13),
                ),
              )
            else ...[
              for (final r in shown) ReviewTile(review: r),
              if (reviews.length > _preview)
                TextButton(
                  onPressed: () => setState(() => _all = !_all),
                  child: Text(_all ? '접기' : '후기 ${reviews.length}개 모두 보기'),
                ),
            ],
          ],
        );
      },
    );
  }
}

/// 후기 한 개
class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    final r = review;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StarDisplay(rating: r.rating.toDouble(), size: 14),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${r.nickname} · ${r.productName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                formatDate(r.createdAt),
                style: const TextStyle(fontSize: 11, color: AppColors.subText),
              ),
            ],
          ),
          if (r.content.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(r.content, style: const TextStyle(fontSize: 13, height: 1.5)),
          ],
        ],
      ),
    );
  }
}

/// 상품 상세 등에 넣는 짧은 별점 (예: ★ 4.5 · 후기 12)
class StoreRatingBadge extends StatefulWidget {
  const StoreRatingBadge({super.key, required this.storeId});

  final String storeId;

  @override
  State<StoreRatingBadge> createState() => _StoreRatingBadgeState();
}

class _StoreRatingBadgeState extends State<StoreRatingBadge> {
  late final Stream<List<Review>> _stream = ReviewService.instance.watchByStore(
    widget.storeId,
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Review>>(
      stream: _stream,
      builder: (context, snap) {
        final s = ReviewSummary.of(snap.data ?? const []);
        if (s.isEmpty) return const SizedBox.shrink();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 16, color: starColor),
            const SizedBox(width: 2),
            Text(
              '${s.averageText} · 후기 ${s.count}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ],
        );
      },
    );
  }
}
