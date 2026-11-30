import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';

/// "AI 추천" 표시 배지 — AI 맞춤 추천(AI-001~005)으로 고른 것임을 알려 줌
class AiBadge extends StatelessWidget {
  const AiBadge({super.key, this.label = 'AI 추천', this.small = false});

  final String label;

  /// 카드 안처럼 좁은 곳에 쓰는 작은 크기
  final bool small;

  @override
  Widget build(BuildContext context) {
    final fontSize = small ? 10.0 : 12.0;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 8,
        vertical: small ? 2 : 3,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.orange, Color(0xFFFFA45C)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.auto_awesome_rounded,
            color: Colors.white,
            size: fontSize + 2,
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
