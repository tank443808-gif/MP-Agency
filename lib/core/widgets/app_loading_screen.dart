import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/core/widgets/app_logo.dart';

/// 불러오는 동안 보여 주는 화면 (웹 첫 화면(index.html)과 같은 모양: 크림색 + 로고)
class AppLoadingScreen extends StatelessWidget {
  const AppLoadingScreen({super.key, this.message = '오늘의 다먹음을 불러오는 중…'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LogoMark(size: 96),
            const SizedBox(height: 18),
            const SizedBox(
              width: 120,
              child: LinearProgressIndicator(
                color: AppColors.orange,
                backgroundColor: AppColors.peach,
                minHeight: 4,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              style: AppFonts.display(size: 15, color: AppColors.subText),
            ),
          ],
        ),
      ),
    );
  }
}
