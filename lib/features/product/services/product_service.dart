import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:mp_agency/core/data/app_data.dart';
import 'package:mp_agency/core/utils/formatters.dart';
import 'package:mp_agency/features/favorite/services/favorite_service.dart';
import 'package:mp_agency/features/notification/models/app_notification.dart';
import 'package:mp_agency/features/notification/services/notification_service.dart';
import 'package:mp_agency/features/product/data/sample_photos.dart';
import 'package:mp_agency/features/product/models/product.dart';
import 'package:mp_agency/features/store/models/store.dart';
import 'package:mp_agency/features/store/services/store_service.dart';

/// 재고 부족 등으로 상품을 확보하지 못했을 때
class StockException implements Exception {
  const StockException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 상품 데이터 처리 (기능명세 HOME-001 목록, SELL-003 등록, SELL-004 수정·종료)
///
/// Firestore 모드: 필요한 상품만 실시간 구독해 사본을 유지.
/// - [bindRemote]: 판매 중이거나 막 끝난 상품 (판매 종료가 [liveWindow] 이내)
/// - [bindStore]: 사장님 내 매장의 모든 상품 (지난 상품 통계·다시 등록용)
/// 오래전에 끝난 남의 상품(사진 포함)은 받지 않아 로그인 때 받는 양이 늘지 않음.
/// 메모리 모드(미리보기·테스트): 예시 상품으로 시작, 앱을 새로 켜면 초기화.
class ProductService {
  ProductService._();
  static final instance = ProductService._();

  /// 사진은 상품 문서 안에 저장하므로 문서 한도(1MB) 안으로 제한
  static const maxImageBytes = 700 * 1024;

  late final List<Product> _products = AppData.useFirestore
      ? <Product>[]
      : sampleProducts(DateTime.now(), includeEnded: true);
  final _changes = StreamController<void>.broadcast();
  int _seq = 100;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _storeSub;
  String? _boundStoreId;

  /// 구독 결과 (문서 ID → 상품). 두 구독이 겹치는 상품은 한 번만.
  final _live = <String, Product>{};
  final _own = <String, Product>{};

  /// 판매가 끝난 뒤에도 이 시간 동안은 받아 둠 (예약 내역·노쇼 처리용)
  static const liveWindow = Duration(hours: 24);

  CollectionReference<Map<String, dynamic>> get _col =>
      AppData.db.collection('products');

  /// Firestore 실시간 구독 시작. 첫 데이터가 오면 완료.
  Future<void> bindRemote() {
    final ready = Completer<void>();
    _sub?.cancel();
    final since = DateTime.now().subtract(liveWindow);
    _sub = _col
        .where('saleEndAt', isGreaterThan: Timestamp.fromDate(since))
        .snapshots()
        .listen(
          (snap) => _apply(snap, _live, ready),
          onError: (Object e) {
            debugPrint('products 구독 실패: $e');
            if (!ready.isCompleted) ready.complete();
          },
        );
    return ready.future;
  }

  /// 사장님 내 매장 상품 전체 구독 (같은 매장이면 다시 구독하지 않음)
  Future<void> bindStore(String storeId) {
    if (!AppData.useFirestore || _boundStoreId == storeId) {
      return Future.value();
    }
    final ready = Completer<void>();
    _storeSub?.cancel();
    _own.clear();
    _boundStoreId = storeId;
    _storeSub = _col
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .listen(
          (snap) => _apply(snap, _own, ready),
          onError: (Object e) {
            debugPrint('내 매장 상품 구독 실패: $e');
            if (!ready.isCompleted) ready.complete();
          },
        );
    return ready.future;
  }

  /// 바뀐 문서만 반영 (그대로인 상품은 객체·사진 바이트를 그대로 재사용)
  void _apply(
    QuerySnapshot<Map<String, dynamic>> snap,
    Map<String, Product> into,
    Completer<void> ready,
  ) {
    for (final c in snap.docChanges) {
      if (c.type == DocumentChangeType.removed) {
        into.remove(c.doc.id);
      } else {
        into[c.doc.id] = Product.fromMap(c.doc.id, c.doc.data()!);
      }
    }
    _products
      ..clear()
      ..addAll({..._live, ..._own}.values);
    _changes.add(null);
    if (!ready.isCompleted) ready.complete();
  }

  void unbind() {
    _sub?.cancel();
    _sub = null;
    _storeSub?.cancel();
    _storeSub = null;
    _boundStoreId = null;
    _live.clear();
    _own.clear();
    _products.clear();
  }

  // ───────── 구매자 ─────────

  /// 판매 중인 상품 목록 (마감이 가까운 순). 바뀔 때마다 다시 보내줌.
  /// 영업을 쉬는 매장의 상품은 빠짐.
  Stream<List<Product>> watchOnSale() async* {
    yield onSale();
    await for (final _ in _changes.stream) {
      yield onSale();
    }
  }

  List<Product> onSale() {
    final now = DateTime.now();
    return _products.where((p) {
      final store = StoreService.instance.findById(p.storeId);
      return p.isAvailable(now) && (store?.isOpen ?? true);
    }).toList()..sort((a, b) => a.saleEndAt.compareTo(b.saleEndAt));
  }

  Product? findById(String id) {
    for (final p in _products) {
      if (p.id == id) return p;
    }
    return null;
  }

  // ───────── 판매자 ─────────

  /// 매장의 모든 상품 (판매 중 먼저)
  List<Product> byStore(String storeId) {
    final now = DateTime.now();
    return _products.where((p) => p.storeId == storeId).toList()..sort((a, b) {
      final aa = a.isAvailable(now) ? 0 : 1;
      final bb = b.isAvailable(now) ? 0 : 1;
      if (aa != bb) return aa - bb;
      // 판매 중: 마감이 가까운 순 / 끝난 상품: 최근 것부터
      return aa == 0
          ? a.saleEndAt.compareTo(b.saleEndAt)
          : b.saleEndAt.compareTo(a.saleEndAt);
    });
  }

  Stream<List<Product>> watchByStore(String storeId) async* {
    yield byStore(storeId);
    await for (final _ in _changes.stream) {
      yield byStore(storeId);
    }
  }

  /// 상품 등록 (SELL-003)
  Product add({
    required Store store,
    required String name,
    required ProductCategory category,
    required int originalPrice,
    required int discountPrice,
    required int stock,
    required DateTime saleEndAt,
    String? emoji,
    String? description,
    Uint8List? imageBytes,
    DateTime? pickupStartAt,
    DateTime? pickupEndAt,
  }) {
    _validate(originalPrice, discountPrice, stock);
    _validatePickup(pickupStartAt, pickupEndAt, saleEndAt);
    _validateImage(imageBytes);
    final product = Product(
      id: AppData.useFirestore ? _col.doc().id : 'p${_seq++}',
      storeId: store.id,
      storeName: store.name,
      name: name,
      category: category,
      originalPrice: originalPrice,
      discountPrice: discountPrice,
      stockQuantity: stock,
      initialStock: stock,
      saleEndAt: saleEndAt,
      storeLatitude: store.latitude,
      storeLongitude: store.longitude,
      storeAddress: store.address,
      pickupGuide: store.pickupGuide,
      emoji: emoji,
      imageBytes: imageBytes,
      description: description,
      pickupStartAt: pickupStartAt,
      pickupEndAt: pickupEndAt,
      createdAt: DateTime.now(),
    );
    _products.add(product);
    _changes.add(null);
    AppData.write(
      '상품 등록',
      () => _col.doc(product.id).set({
        ...product.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
    _recommendToFans(product);
    return product;
  }

  /// 찜한 손님에게 새 음식 추천 알림 (notifications.type = RECOMMENDATION)
  Future<void> _recommendToFans(Product p) async {
    final fans = await FavoriteService.instance.fansOf(p.storeId);
    for (final userId in fans) {
      NotificationService.instance.send(
        userId: userId,
        type: NotificationType.recommendation,
        title: '찜한 ${p.storeName}에 새 음식이 올라왔어요',
        message:
            '${p.name} ${p.discountRate}% 할인 · ${formatWon(p.discountPrice)} · '
            '${formatClock(p.saleEndAt)}까지',
        referenceId: p.id,
      );
    }
  }

  /// 상품 수정 (SELL-004). 재고를 늘리면 처음 수량도 맞춰 늘려줌.
  Product update(Product updated) {
    _validate(
      updated.originalPrice,
      updated.discountPrice,
      updated.stockQuantity,
    );
    _validatePickup(
      updated.pickupStartAt,
      updated.pickupEndAt,
      updated.saleEndAt,
    );
    final i = _products.indexWhere((p) => p.id == updated.id);
    if (i < 0) throw const StockException('상품을 찾을 수 없어요.');
    final old = _products[i];
    final added = updated.stockQuantity - old.stockQuantity;
    final fixed = updated.copyWith(
      initialStock: old.totalStock + (added > 0 ? added : 0),
      status: updated.status == ProductStatus.ended
          ? ProductStatus.ended
          : (updated.stockQuantity > 0
                ? ProductStatus.onSale
                : ProductStatus.soldOut),
    );
    _validateImage(fixed.imageBytes);
    _products[i] = fixed;
    _changes.add(null);
    AppData.write('상품 수정', () {
      final data = {
        ...fixed.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      // 사진을 지웠으면 문서에서도 지움
      if (fixed.imageBytes == null) data['imageBytes'] = FieldValue.delete();
      return _col.doc(fixed.id).set(data, SetOptions(merge: true));
    });
    return fixed;
  }

  /// 판매 종료 (SELL-004). 남은 재고는 폐기로 집계됨.
  void endSale(String productId) {
    final i = _products.indexWhere((p) => p.id == productId);
    if (i < 0) return;
    _products[i] = _products[i].copyWith(status: ProductStatus.ended);
    _changes.add(null);
    AppData.write(
      '판매 종료',
      () => _col.doc(productId).update({
        'status': ProductStatus.ended.code,
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  /// 매장 정보가 바뀌면 그 매장 상품의 매장 정보도 갱신
  void syncStore(Store store) {
    final ids = <String>[];
    for (var i = 0; i < _products.length; i++) {
      if (_products[i].storeId == store.id) {
        _products[i] = _products[i].copyWith(
          storeName: store.name,
          storeAddress: store.address,
          pickupGuide: store.pickupGuide,
          storeLatitude: store.latitude,
          storeLongitude: store.longitude,
        );
        ids.add(_products[i].id);
      }
    }
    _changes.add(null);
    AppData.write('상품 매장 정보 갱신', () async {
      final batch = AppData.db.batch();
      for (final id in ids) {
        batch.update(_col.doc(id), {
          'storeName': store.name,
          'storeAddress': store.address,
          'pickupGuide': store.pickupGuide,
          'storeLatitude': store.latitude,
          'storeLongitude': store.longitude,
        });
      }
      await batch.commit();
    });
  }

  void _validateImage(Uint8List? bytes) {
    if (bytes != null && bytes.length > maxImageBytes) {
      throw const StockException('사진이 너무 커요. 더 작은 사진을 골라 주세요.');
    }
  }

  void _validatePickup(DateTime? start, DateTime? end, DateTime saleEnd) {
    if (start != null && end != null && !end.isAfter(start)) {
      throw const StockException('픽업 종료는 픽업 시작보다 늦어야 해요.');
    }
    if (end != null && end.isBefore(saleEnd)) {
      throw const StockException('픽업 종료는 판매 종료 이후여야 해요.');
    }
  }

  void _validate(int original, int discount, int stock) {
    if (original <= 0) throw const StockException('정가를 입력해 주세요.');
    if (discount < 0 || discount >= original) {
      throw const StockException('판매금액은 정가보다 낮아야 해요.');
    }
    if (stock < 0) throw const StockException('수량은 0개 이상이어야 해요.');
  }

  // ───────── 예약 연동 (메모리 모드. Firestore 모드는 예약 서비스의 트랜잭션이 처리) ─────────

  /// 재고 확보 (기능명세 RSV-002 재고 검증). 성공하면 재고가 줄어든 상품을 돌려줌.
  Product takeStock(String productId, int quantity) {
    final i = _products.indexWhere((p) => p.id == productId);
    if (i < 0) throw const StockException('상품을 찾을 수 없어요.');
    final p = _products[i];
    if (!p.isAvailable(DateTime.now())) {
      throw const StockException('판매가 끝난 상품이에요.');
    }
    if (p.stockQuantity < quantity) {
      throw StockException('남은 수량이 ${p.stockQuantity}개뿐이에요.');
    }
    final updated = p.copyWithStock(p.stockQuantity - quantity);
    _products[i] = updated;
    _changes.add(null);
    return updated;
  }

  /// 예약 취소 등으로 재고 되돌리기
  void restoreStock(String productId, int quantity) {
    final i = _products.indexWhere((p) => p.id == productId);
    if (i < 0) return;
    _products[i] = _products[i].copyWithStock(
      _products[i].stockQuantity + quantity,
    );
    _changes.add(null);
  }

  // ───────── 예시 데이터 ─────────

  /// 예시 상품. Firestore가 비었을 때도 이 데이터로 채움 ([idPrefix]로 새 ID).
  List<Product> sampleProducts(
    DateTime now, {
    String idPrefix = '',
    bool includeEnded = false,
  }) {
    Product make(
      String id,
      String storeId,
      String name,
      String emoji,
      ProductCategory category,
      int original,
      int discount,
      int stock,
      Duration endIn,
      String description, {
      int? initial,
      ProductStatus status = ProductStatus.onSale,
      String? photo,
    }) {
      final store =
          StoreService.instance.findById(storeId) ??
          StoreService.sampleStores.firstWhere((s) => s.id == storeId);
      return Product(
        id: '$idPrefix$id',
        storeId: storeId,
        storeName: store.name,
        name: name,
        emoji: emoji,
        category: category,
        originalPrice: original,
        discountPrice: discount,
        stockQuantity: stock,
        initialStock: initial ?? stock,
        saleEndAt: now.add(endIn),
        storeLatitude: store.latitude,
        storeLongitude: store.longitude,
        storeAddress: store.address,
        pickupGuide: store.pickupGuide,
        description: description,
        createdAt: now.subtract(const Duration(hours: 3)),
        status: status,
        // 예시 매장 사장님이 등록한 음식 사진
        imageBytes: SamplePhotos.of(photo),
      );
    }

    return [
      make(
        'p1',
        's1',
        '버터 크루아상',
        '🥐',
        ProductCategory.bakery,
        3500,
        1500,
        3,
        const Duration(minutes: 48),
        '오늘 아침 구운 버터 크루아상이에요. 겉은 바삭, 속은 촉촉해요. 오늘 안에 드시면 가장 맛있어요.',
        initial: 5,
        photo: 'croissant',
      ),
      make(
        'p2',
        's2',
        '햄에그 샌드위치',
        '🥪',
        ProductCategory.convenience,
        5000,
        2000,
        2,
        const Duration(hours: 1, minutes: 12),
        '햄과 계란이 듬뿍 들어간 샌드위치. 유통기한이 오늘까지라 반값 이하로 내놨어요.',
        photo: 'sandwich',
      ),
      make(
        'p3',
        's2',
        '참치 삼각김밥',
        '🍙',
        ProductCategory.convenience,
        1700,
        800,
        5,
        const Duration(hours: 2, minutes: 3),
        '든든한 참치마요 삼각김밥. 간단한 한 끼로 딱이에요.',
        photo: 'onigiri',
      ),
      make(
        'p4',
        's3',
        '아이스 아메리카노 + 머핀',
        '🧁',
        ProductCategory.cafe,
        6500,
        3000,
        4,
        const Duration(hours: 1, minutes: 35),
        '오늘 만든 블루베리 머핀과 아이스 아메리카노 세트예요.',
        photo: 'muffin_coffee',
      ),
      make(
        'p5',
        's4',
        '제육 도시락',
        '🍱',
        ProductCategory.meal,
        6900,
        3500,
        2,
        const Duration(minutes: 27),
        '매콤한 제육볶음에 반찬 3가지가 들어간 도시락이에요. 데워 드시면 더 맛있어요.',
        photo: 'lunchbox',
      ),
      make(
        'p6',
        's1',
        '통밀 식빵',
        '🍞',
        ProductCategory.bakery,
        4800,
        2400,
        1,
        const Duration(hours: 2, minutes: 40),
        '통밀 100%로 구운 담백한 식빵이에요. 토스트로 드셔도 좋아요.',
        initial: 2,
        photo: 'wheat_bread',
      ),
      make(
        'p7',
        's3',
        '말차 롤케이크',
        '🍰',
        ProductCategory.cafe,
        5500,
        2500,
        2,
        const Duration(hours: 3, minutes: 10),
        '부드러운 말차 크림이 가득한 롤케이크 한 조각이에요.',
        photo: 'matcha_roll',
      ),
      make(
        'p8',
        's4',
        '김치볶음밥',
        '🍳',
        ProductCategory.meal,
        6000,
        2900,
        3,
        const Duration(hours: 1, minutes: 50),
        '계란후라이를 올린 김치볶음밥. 전자레인지에 1분 데워 드세요.',
        photo: 'fried_rice',
      ),
      // 새 카테고리 (디저트·샐러드·반찬·과일·채소)
      make(
        'p11',
        's5',
        '딸기 생크림 케이크',
        '🍰',
        ProductCategory.dessert,
        6500,
        3000,
        3,
        const Duration(hours: 1, minutes: 5),
        '오늘 만든 딸기 생크림 케이크 조각이에요. 냉장 보관 후 오늘 안에 드세요.',
        photo: 'strawberry_cake',
      ),
      make(
        'p12',
        's5',
        '마카롱 4구 세트',
        '🍬',
        ProductCategory.dessert,
        9000,
        4500,
        2,
        const Duration(hours: 2, minutes: 20),
        '바닐라·초코·딸기·말차 마카롱 4개 세트예요.',
        photo: 'macaron',
      ),
      make(
        'p13',
        's6',
        '닭가슴살 샐러드',
        '🥗',
        ProductCategory.salad,
        8900,
        4500,
        4,
        const Duration(hours: 0, minutes: 55),
        '닭가슴살과 아침에 손질한 채소를 담았어요. 드레싱은 따로 드려요.',
        photo: 'chicken_salad',
      ),
      make(
        'p14',
        's6',
        '참치 포케',
        '🥙',
        ProductCategory.salad,
        11000,
        5500,
        2,
        const Duration(hours: 1, minutes: 40),
        '참치·아보카도·에다마메를 올린 포케 볼이에요.',
        photo: 'poke',
      ),
      make(
        'p15',
        's7',
        '오늘의 반찬 3종',
        '🥬',
        ProductCategory.sideDish,
        9000,
        5000,
        3,
        const Duration(hours: 1, minutes: 25),
        '멸치볶음·시금치나물·장조림 3가지 반찬 세트예요.',
        photo: 'banchan',
      ),
      make(
        'p16',
        's7',
        '두부 김치찌개',
        '🍲',
        ProductCategory.sideDish,
        7000,
        3500,
        2,
        const Duration(hours: 2, minutes: 35),
        '푹 끓인 두부 김치찌개 1인분. 냄비에 데워 드세요.',
        photo: 'kimchi_stew',
      ),
      make(
        'p17',
        's8',
        '컷과일 컵',
        '🍉',
        ProductCategory.produce,
        4500,
        2000,
        5,
        const Duration(hours: 0, minutes: 45),
        '오늘 손질한 제철 과일 컵이에요.',
        photo: 'fruit_cup',
      ),
      make(
        'p18',
        's8',
        '못난이 채소 꾸러미',
        '🥕',
        ProductCategory.produce,
        6000,
        2900,
        3,
        const Duration(hours: 3, minutes: 0),
        '모양은 못나도 신선한 당근·오이·토마토 꾸러미예요.',
        photo: 'veggie_box',
      ),
      // 판매자 통계용: 어제 끝난 상품 (메모리 모드만)
      if (includeEnded)
        make(
          'p90',
          's1',
          '소금빵',
          '🥖',
          ProductCategory.bakery,
          3000,
          1200,
          1,
          const Duration(hours: -20),
          '어제 마감 할인했던 소금빵이에요.',
          initial: 6,
          status: ProductStatus.ended,
          photo: 'salt_bread',
        ),
      if (includeEnded)
        make(
          'p91',
          's1',
          '단팥빵',
          '🍩',
          ProductCategory.bakery,
          2500,
          1000,
          0,
          const Duration(hours: -22),
          '어제 완판된 단팥빵이에요.',
          initial: 4,
          status: ProductStatus.ended,
          photo: 'red_bean_bun',
        ),
    ];
  }
}
