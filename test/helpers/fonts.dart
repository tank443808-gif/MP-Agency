// 테스트에서 앱 글꼴(assets/fonts)을 직접 등록 (테스트는 기본적으로 글꼴을 읽지 않음)
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:mp_agency/core/theme/app_theme.dart';

Future<void> loadAppFonts() async {
  const families = {
    AppFonts.jua: ['assets/fonts/Jua-Regular.ttf'],
    AppFonts.gowunDodum: ['assets/fonts/GowunDodum-Regular.ttf'],
    'NotoSansKRFallback': [
      'assets/fonts/NotoSansKR-Fallback-Regular.ttf',
      'assets/fonts/NotoSansKR-Fallback-Bold.ttf',
    ],
    // 글꼴을 지정하지 않은 기본 위젯용
    'Roboto': ['assets/fonts/GowunDodum-Regular.ttf'],
  };
  for (final e in families.entries) {
    final loader = FontLoader(e.key);
    for (final path in e.value) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
}
