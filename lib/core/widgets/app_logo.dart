import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';

/// 다먹음 로고: 로고 마크(앱 아이콘 그림) + 「다먹음」 글자
///
/// [size]는 글자 크기 기준. 마크는 글자에 맞춰 자동으로 커짐.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 26, this.showMark = true});

  final double size;
  final bool showMark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showMark) ...[
          LogoMark(size: size * 1.25),
          SizedBox(width: size * 0.3),
        ],
        Text(
          '다먹음',
          style: AppFonts.display(size: size, color: AppColors.orange),
        ),
      ],
    );
  }
}

/// 로고 마크 (앱 아이콘과 같은 그림: 오렌지 사각형 + 「다먹음」 + 새싹 + 웃는 입)
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32});

  /// 로고 이미지 파일 (앱 아이콘·홈 화면 아이콘과 같은 그림)
  static const asset = 'assets/images/logo.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      // 그릴 크기에 맞춰 줄여서 풀기
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
    );
  }
}
