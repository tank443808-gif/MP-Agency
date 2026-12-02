import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:mp_agency/features/product/models/product.dart';

/// 상품 사진: 사장님이 등록한 사진 → 사진 주소 → [placeholder](음식 그림) 순서
///
/// 최적화
/// - 보여 줄 크기에 맞춰 줄여서 풀기(cacheWidth): 92px 썸네일에 640px 사진을 그대로 풀지 않음
/// - 같은 사진이면 이미지 객체를 재사용: 재고만 바뀌어 상품 문서가 새로 와도 다시 풀지 않음
class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.product,
    required this.placeholder,
    this.width,
    this.height,
  });

  final Product product;
  final Widget placeholder;
  final double? width;
  final double? height;

  /// 최근 사진 이미지 객체 (상품 ID + 크기 기준, 오래된 것부터 버림)
  static final _providers = <String, MemoryImage>{}; // 순서 유지(LinkedHashMap)
  static const _maxProviders = 80;

  static MemoryImage _memoryImage(String id, Uint8List bytes) {
    final key = '$id:${bytes.length}:${_sample(bytes)}';
    final hit = _providers.remove(key);
    final provider = hit ?? MemoryImage(bytes);
    _providers[key] = provider; // 최근 사용으로 맨 뒤에
    if (_providers.length > _maxProviders) {
      _providers.remove(_providers.keys.first);
    }
    return provider;
  }

  /// 사진이 바뀌었는지 가볍게 구분하기 위한 값 (바이트 몇 개만 봄)
  static int _sample(Uint8List b) {
    var h = 17;
    for (var i = 0; i < b.length; i += (b.length ~/ 16) + 1) {
      h = h * 31 + b[i];
    }
    return h & 0x7fffffff;
  }

  @override
  Widget build(BuildContext context) {
    final p = product;
    Widget fallback(BuildContext _, Object _, StackTrace? _) => placeholder;

    // 화면에 그릴 실제 픽셀 너비. 가로·세로 비율을 풀기 전엔 몰라서(꽉 채우기 시
    // 한쪽이 더 커질 수 있음) 1.5배 여유. 크기를 모르는 큰 사진(상세)은 줄이지 않음.
    final cacheWidth = width == null
        ? null
        : (width! * MediaQuery.devicePixelRatioOf(context) * 1.5).round();

    if (p.imageBytes != null) {
      return Image(
        image: ResizeImage.resizeIfNeeded(
          cacheWidth,
          null,
          _memoryImage(p.id, p.imageBytes!),
        ),
        width: width,
        height: height,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: fallback,
      );
    }
    if (p.imageUrl != null) {
      return Image.network(
        p.imageUrl!,
        width: width,
        height: height,
        cacheWidth: cacheWidth,
        fit: BoxFit.cover,
        errorBuilder: fallback,
      );
    }
    return placeholder;
  }
}
