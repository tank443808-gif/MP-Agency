import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/reservation/models/reservation.dart';
import 'package:mp_agency/features/review/models/review.dart';
import 'package:mp_agency/features/review/services/review_service.dart';
import 'package:mp_agency/features/review/widgets/review_sheet.dart';
import 'package:mp_agency/features/review/widgets/star_rating.dart';

/// 수령 완료한 예약의 내 후기: 없으면 "후기 쓰기", 있으면 내용 + 고치기·지우기
class MyReviewPanel extends StatefulWidget {
  const MyReviewPanel({super.key, required this.reservation});

  final Reservation reservation;

  @override
  State<MyReviewPanel> createState() => _MyReviewPanelState();
}

class _MyReviewPanelState extends State<MyReviewPanel> {
  late final Stream<Review?> _stream = ReviewService.instance.watchFor(
    widget.reservation.id,
  );

  Future<void> _write(Review? existing) async {
    final saved = await showReviewSheet(
      context,
      reservation: widget.reservation,
      existing: existing,
    );
    if (saved && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('후기를 남겼어요. 고마워요! ⭐')));
    }
  }

  Future<void> _delete(Review review) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: Text('후기를 지울까요?', style: AppFonts.display(size: 20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('그냥 둘게요'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.urgent),
            child: const Text('지우기'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ReviewService.instance.delete(review.id);
    } on ReviewException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Review?>(
      stream: _stream,
      builder: (context, snap) {
        final review = snap.data;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.border),
          ),
          child: review == null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('오늘 음식 어땠어요?', style: AppFonts.display(size: 16)),
                    const SizedBox(height: 2),
                    const Text(
                      '후기를 남기면 다른 손님이 매장을 고를 때 도움이 돼요.',
                      style: TextStyle(fontSize: 12, color: AppColors.subText),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      // 첫 응답 전에 눌러 이미 쓴 후기를 덮어쓰지 않게
                      onPressed: snap.connectionState == ConnectionState.waiting
                          ? null
                          : () => _write(null),
                      icon: const Icon(Icons.star_rounded, color: starColor),
                      label: const Text('후기 쓰기'),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('내 후기', style: AppFonts.display(size: 16)),
                        const SizedBox(width: 8),
                        StarDisplay(rating: review.rating.toDouble()),
                        const Spacer(),
                        TextButton(
                          onPressed: () => _write(review),
                          child: const Text('고치기'),
                        ),
                        TextButton(
                          onPressed: () => _delete(review),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.subText,
                          ),
                          child: const Text('지우기'),
                        ),
                      ],
                    ),
                    if (review.content.isNotEmpty)
                      Text(
                        review.content,
                        style: const TextStyle(fontSize: 13, height: 1.5),
                      ),
                  ],
                ),
        );
      },
    );
  }
}
