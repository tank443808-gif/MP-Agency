import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:mp_agency/core/data/app_data.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/favorite/services/favorite_service.dart';
import 'package:mp_agency/features/notification/services/notification_service.dart';
import 'package:mp_agency/features/product/services/product_service.dart';
import 'package:mp_agency/features/recommendation/services/behavior_service.dart';
import 'package:mp_agency/features/recommendation/services/recommendation_config_service.dart';
import 'package:mp_agency/features/reservation/services/reservation_service.dart';
import 'package:mp_agency/features/store/services/store_service.dart';

/// 로그인하면 Firestore 실시간 구독을 시작하고, 로그아웃하면 멈춤.
/// 메모리 모드(미리보기·테스트)에서는 아무것도 하지 않음.
class DataSync {
  DataSync._();
  static final instance = DataSync._();

  String? _uid;
  Future<void>? _ready;

  /// 구독 시작. 매장·상품·내 예약 등 첫 데이터를 다 받으면 완료.
  Future<void> start(AppUser user) {
    if (!AppData.useFirestore) return Future.value();
    if (_uid == user.uid && _ready != null) return _ready!;
    stop();
    _uid = user.uid;
    return _ready = _start(user);
  }

  Future<void> _start(AppUser user) async {
    await Future.wait([
      StoreService.instance.bindRemote(),
      ProductService.instance.bindRemote(),
    ]);
    // 손님(로그인 전)은 매장·상품만 보면 됨. 예약·알림·찜은 로그인 후.
    if (user.isGuest) return;
    // 사장님은 내 매장의 지난 상품까지 (통계·다시 등록)
    if (user.role == UserRole.seller) {
      await ProductService.instance.bindStore(
        StoreService.instance.storeOf(user).id,
      );
    }
    await _ensureDemoData();
    await Future.wait([
      ReservationService.instance.bindRemote(user.uid),
      NotificationService.instance.bindRemote(user.uid),
      FavoriteService.instance.bindRemote(user.uid),
      BehaviorService.instance.bindRemote(user.uid),
      RecommendationConfigService.instance.bindRemote(),
    ]);
    ReservationService.instance.checkDeadlines();
  }

  /// 로그아웃: 구독을 멈추고 들고 있던 사본을 비움
  void stop() {
    if (!AppData.useFirestore) return;
    StoreService.instance.unbind();
    ProductService.instance.unbind();
    ReservationService.instance.unbind();
    NotificationService.instance.unbind();
    FavoriteService.instance.unbind();
    BehaviorService.instance.unbind();
    RecommendationConfigService.instance.unbind();
    _uid = null;
    _ready = null;
  }

  /// 주인 없는 예시 매장의 끝난 예시 상품 삭제 (보안 규칙도 이 조건만 허용)
  Future<void> _deleteEndedSamples(Set<String> unownedStoreIds) async {
    try {
      final col = AppData.db.collection('products');
      final snap = await col.where('isSample', isEqualTo: true).get();
      final now = DateTime.now();
      var batch = AppData.db.batch();
      var n = 0;
      for (final d in snap.docs) {
        final end = AppData.date(d.data()['saleEndAt']);
        if (end == null || !end.isBefore(now)) continue;
        if (!unownedStoreIds.contains(d.data()['storeId'])) continue;
        batch.delete(d.reference);
        if (++n % 400 == 0) {
          await batch.commit();
          batch = AppData.db.batch();
        }
      }
      if (n % 400 != 0) await batch.commit();
      if (n > 0) debugPrint('끝난 예시 상품 $n개 정리');
    } catch (e) {
      debugPrint('끝난 예시 상품 정리 실패: $e');
    }
  }

  Future<void> _fillSamplePhotos(Set<String> unownedStoreIds) async {
    final samples = {
      for (final p in ProductService.instance.sampleProducts(DateTime.now()))
        if (p.imageBytes != null) p.name: p.imageBytes!,
    };
    final batch = AppData.db.batch();
    var writes = 0;
    for (final p in ProductService.instance.onSale()) {
      final photo = samples[p.name];
      if (photo == null || p.imageBytes != null || p.imageUrl != null) continue;
      if (!unownedStoreIds.contains(p.storeId)) continue;
      batch.update(AppData.db.collection('products').doc(p.id), {
        'imageBytes': Blob(photo),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      writes++;
    }
    if (writes > 0) await batch.commit();
  }

  /// 시연용 예시 데이터
  /// - 예시 매장 4곳이 없으면 만들기
  /// - 주인이 없는 예시 매장에 판매 중인 상품이 하나도 없으면 새로 채우기
  ///   (예시 상품은 마감 시간이 지금부터 몇 시간 뒤라, 시간이 지나면 다시 채움)
  Future<void> _ensureDemoData() async {
    try {
      final db = AppData.db;
      final stores = StoreService.instance;
      // 1) 매장 먼저 (보안 규칙이 상품을 만들 때 매장 주인을 확인하므로)
      final storeBatch = db.batch();
      var storeWrites = 0;
      for (final s in StoreService.sampleStores) {
        if (stores.findById(s.id) != null) continue;
        storeBatch.set(db.collection('stores').doc(s.id), {
          ...s.toMap(),
          'isSample': true,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        storeWrites++;
      }
      if (storeWrites > 0) await storeBatch.commit();

      // 2) 판매 중인 상품이 하나도 없는 예시 매장은 예시 상품으로 채우기
      //    (새로 추가된 예시 매장도 다음 로그인 때 바로 채워짐)
      final batch = db.batch();
      var writes = 0;
      final unowned = {
        for (final s in StoreService.sampleStores)
          if ((stores.findById(s.id)?.ownerId) == null) s.id,
      };
      final liveStores = {
        for (final p in ProductService.instance.onSale()) p.storeId,
      };
      final empty = unowned.difference(liveStores);
      final hasLive = unowned.any(liveStores.contains);
      if (empty.isNotEmpty) {
        // 새로 채우기 전에, 그 매장들의 판매가 끝난 예전 예시 상품(사진 포함)을 지움
        await _deleteEndedSamples(empty);
        final now = DateTime.now();
        final items = ProductService.instance
            .sampleProducts(
              now,
              idPrefix: 'sample${now.millisecondsSinceEpoch}-',
            )
            .where((p) => empty.contains(p.storeId));
        for (final p in items) {
          batch.set(db.collection('products').doc(p.id), {
            ...p.toMap(),
            'isSample': true,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          writes++;
        }
      }

      if (writes > 0) await batch.commit();

      // 3) 사진 없이 올라가 있던 예시 상품에 사장님 음식 사진 채우기
      //    (사진 기능 추가 전에 만든 예시 상품)
      if (hasLive) await _fillSamplePhotos(unowned);
    } catch (e) {
      debugPrint('예시 데이터 채우기 실패: $e');
    }
  }
}
