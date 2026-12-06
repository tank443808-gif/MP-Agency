import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';

/// 처음 온 손님에게 "어떤 서비스인지" 짧게 소개 (로그인 전 홈 맨 위)
class ServiceIntro extends StatelessWidget {
  const ServiceIntro({super.key, required this.onClose});

  final VoidCallback onClose;

  static const _steps = [
    (Icons.search_rounded, '마감 임박 음식 고르기', '근처 빵집·카페·식당의 남은 음식'),
    (Icons.event_available_rounded, '앱에서 예약', '최대 60%까지 할인된 가격으로'),
    (Icons.storefront_rounded, '매장에서 픽업', '픽업 번호만 보여 주면 끝'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('다먹음은 이런 서비스예요', style: AppFonts.display(size: 17)),
              ),
              IconButton(
                tooltip: '소개 닫기',
                visualDensity: VisualDensity.compact,
                onPressed: onClose,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: AppColors.subText,
                ),
              ),
            ],
          ),
          const Text(
            '버려질 뻔한 음식을 싸게 사고, 음식물 쓰레기도 줄여요.',
            style: TextStyle(fontSize: 13, color: AppColors.subText),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8, right: 8),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: AppColors.iconBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _steps[i].$1,
                      size: 19,
                      color: AppColors.orange,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i + 1}. ${_steps[i].$2}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                        Text(
                          _steps[i].$3,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.subText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
