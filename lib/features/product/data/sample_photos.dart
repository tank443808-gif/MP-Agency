import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 예시 매장 사장님이 등록한 음식 사진 (assets/images/foods, 출처: docs/image_credits.md)
///
/// 예시 상품도 실제 사장님과 똑같이 "상품 사진"(products.imageBytes)으로 등록됩니다.
/// 앱 시작 때 [preload]로 한 번 읽어 두고, 예시 상품을 만들 때 [of]로 꺼내 씁니다.
class SamplePhotos {
  SamplePhotos._();

  static const _dir = 'assets/images/foods';

  /// 예시 상품 사진 키 → 파일
  static const files = <String, String>{
    'croissant': '$_dir/croissant.jpg',
    'sandwich': '$_dir/sandwich.jpg',
    'onigiri': '$_dir/onigiri.jpg',
    'muffin_coffee': '$_dir/muffin_coffee.jpg',
    'lunchbox': '$_dir/lunchbox.jpg',
    'wheat_bread': '$_dir/wheat_bread.jpg',
    'matcha_roll': '$_dir/matcha_roll.jpg',
    'fried_rice': '$_dir/fried_rice.jpg',
    'salt_bread': '$_dir/salt_bread.jpg',
    'red_bean_bun': '$_dir/red_bean_bun.jpg',
    'strawberry_cake': '$_dir/strawberry_cake.jpg',
    'macaron': '$_dir/macaron.jpg',
    'chicken_salad': '$_dir/chicken_salad.jpg',
    'poke': '$_dir/poke.jpg',
    'banchan': '$_dir/banchan.jpg',
    'kimchi_stew': '$_dir/kimchi_stew.jpg',
    'fruit_cup': '$_dir/fruit_cup.jpg',
    'veggie_box': '$_dir/veggie_box.jpg',
  };

  static final _bytes = <String, Uint8List>{};

  /// 사진 파일 읽어 두기 (못 읽은 사진은 건너뜀 → 음식 그림으로 표시)
  static Future<void> preload() async {
    for (final e in files.entries) {
      if (_bytes.containsKey(e.key)) continue;
      try {
        final data = await rootBundle.load(e.value);
        _bytes[e.key] = data.buffer.asUint8List();
      } catch (err) {
        debugPrint('예시 사진 읽기 실패 ${e.value}: $err');
      }
    }
  }

  static Uint8List? of(String? key) => key == null ? null : _bytes[key];
}
