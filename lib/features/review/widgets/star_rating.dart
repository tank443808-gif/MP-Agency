import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';

/// 별점 색
const starColor = Color(0xFFFFB300);

/// 별점 보여 주기 (반 개 단위)
class StarDisplay extends StatelessWidget {
  const StarDisplay({super.key, required this.rating, this.size = 16});

  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i
                ? Icons.star_rounded
                : rating >= i - 0.5
                ? Icons.star_half_rounded
                : Icons.star_outline_rounded,
            size: size,
            color: starColor,
          ),
      ],
    );
  }
}

/// 별점 고르기 (눌러서 1~5)
class StarPicker extends StatelessWidget {
  const StarPicker({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  static const _labels = ['', '별로예요', '그저 그래요', '괜찮아요', '좋아요', '최고예요!'];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: '별 $i개',
                iconSize: 40,
                padding: EdgeInsets.zero,
                onPressed: () => onChanged(i),
                icon: Icon(
                  value >= i ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: starColor,
                ),
              ),
          ],
        ),
        Text(
          value == 0 ? '별을 눌러 주세요' : _labels[value],
          style: AppFonts.display(
            size: 15,
            color: value == 0 ? AppColors.subText : AppColors.text,
          ),
        ),
      ],
    );
  }
}
