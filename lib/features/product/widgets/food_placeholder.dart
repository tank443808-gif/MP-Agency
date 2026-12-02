import 'package:flutter/material.dart';

import 'package:mp_agency/features/product/models/product.dart';

/// 사진이 없는 상품의 기본 그림: 카테고리 색 그라데이션 + 음식 이모지
/// (상품 카드 썸네일·상품 상세 큰 사진에서 같이 씀)
class FoodPlaceholder extends StatelessWidget {
  const FoodPlaceholder({
    super.key,
    required this.product,
    required this.emojiSize,
    this.width,
    this.height,
    this.fade = 0.55,
  });

  final Product product;
  final double emojiSize;
  final double? width;
  final double? height;

  /// 그라데이션 끝 색을 흰색 쪽으로 얼마나 옅게 할지 (0~1)
  final double fade;

  @override
  Widget build(BuildContext context) {
    final color = product.category.color;
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, Colors.white, fade)!],
        ),
      ),
      child: Text(product.displayEmoji, style: TextStyle(fontSize: emojiSize)),
    );
  }
}
