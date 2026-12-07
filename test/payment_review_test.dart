// 결제 방법 · 노쇼 제한 · 후기 규칙 테스트 (메모리 모드, 화면 없음)
import 'package:flutter_test/flutter_test.dart';

import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/mypage/screens/change_password_screen.dart';
import 'package:mp_agency/features/mypage/services/profile_service.dart';
import 'package:mp_agency/features/payment/models/payment_card.dart';
import 'package:mp_agency/features/payment/services/payment_service.dart';
import 'package:mp_agency/features/product/models/product.dart';
import 'package:mp_agency/features/product/services/product_service.dart';
import 'package:mp_agency/features/reservation/models/no_show_policy.dart';
import 'package:mp_agency/features/reservation/models/reservation.dart';
import 'package:mp_agency/features/reservation/services/reservation_service.dart';
import 'package:mp_agency/features/review/models/review.dart';
import 'package:mp_agency/features/review/services/review_service.dart';
import 'package:mp_agency/features/store/services/store_service.dart';

const _seller = AppUser(
  uid: 'pay-seller',
  email: 's@example.com',
  nickname: '사장님',
  role: UserRole.seller,
  storeName: '결제 테스트 가게',
);

var _seq = 0;

Product _newProduct() {
  final store = StoreService.instance.storeOf(_seller);
  final end = DateTime.now().add(const Duration(hours: 2));
  return ProductService.instance.add(
    store: store,
    name: '결제 테스트 빵 ${_seq++}',
    category: ProductCategory.bakery,
    originalPrice: 4000,
    discountPrice: 1500,
    stock: 5,
    saleEndAt: end,
    pickupEndAt: end.add(const Duration(minutes: 10)),
  );
}

/// 마감이 [ago] 전에 지난(노쇼) 예약
Reservation _noShow(Duration ago) {
  final now = DateTime.now();
  final p = _newProduct().copyWith(
    saleEndAt: now.subtract(ago),
    pickupEndAt: now.subtract(ago),
  );
  return Reservation(
    id: 'ns${_seq++}',
    reservationNumber: 'N',
    pickupCode: '0000',
    userId: 'u',
    product: p,
    quantity: 1,
    unitOriginalPrice: 4000,
    unitDiscountPrice: 1500,
    reservedAt: now.subtract(ago + const Duration(hours: 1)),
  );
}

void main() {
  group('결제 방법', () {
    test('매장 결제: 예약 땐 결제 전, 수령 확인 때 결제 완료', () async {
      final r = await ReservationService.instance.reserve(
        userId: 'u-onsite',
        product: _newProduct(),
        quantity: 1,
      );
      expect(r.paymentMethod, PaymentMethod.onSite);
      expect(r.paymentStatus, PaymentStatus.unpaid);
      final done = await ReservationService.instance.markPickedUp(
        r.id,
        pickupCode: r.pickupCode,
      );
      expect(done.paymentStatus, PaymentStatus.paid);
      expect(done.paidAt, isNotNull);
    });

    test('매장 결제 취소는 낼 돈도 환불도 없음', () async {
      final r = await ReservationService.instance.reserve(
        userId: 'u-onsite-cancel',
        product: _newProduct(),
        quantity: 1,
      );
      final c = await ReservationService.instance.cancel(
        r.id,
        reason: CancelReason.productIssue,
      );
      expect(c.refundAmount, 0);
      expect(c.paymentStatus, PaymentStatus.unpaid);
      expect(c.refundText(CancelReason.productIssue), '결제 전이라 낼 돈 없음');
    });

    test('카드 결제: 예약 때 결제 완료, 단순 변심 취소는 환불 없음', () async {
      final r = await ReservationService.instance.reserve(
        userId: 'u-card',
        product: _newProduct(),
        quantity: 2,
        paymentMethod: PaymentMethod.card,
        cardLabel: 'KB국민카드 ··5678',
      );
      expect(r.paymentStatus, PaymentStatus.paid);
      expect(r.paymentLabel, '카드로 미리 결제 · KB국민카드 ··5678');
      final c = await ReservationService.instance.cancel(r.id);
      expect(c.refundAmount, 0);
      expect(c.paymentStatus, PaymentStatus.paid);
    });

    test('카드를 고르지 않고 카드 결제하면 실패', () {
      expect(
        () => ReservationService.instance.reserve(
          userId: 'u-nocard',
          product: _newProduct(),
          quantity: 1,
          paymentMethod: PaymentMethod.card,
        ),
        throwsA(isA<StockException>()),
      );
    });

    test('카드 등록: 끝 4자리 확인 · 등록·삭제', () async {
      expect(PaymentCard.validateLast4('12a4'), isNotNull);
      expect(PaymentCard.validateLast4('123'), isNotNull);
      expect(PaymentCard.validateLast4('1234'), isNull);

      ProfileService.instance.current.value = const AppUser(
        uid: 'u-cards',
        email: 'c@example.com',
        nickname: '카드손님',
        role: UserRole.customer,
      );
      final card = await PaymentService.instance.add(
        company: '삼성카드',
        last4: '4321',
        nickname: '  ',
      );
      expect(card.label, '삼성카드 ··4321');
      expect(card.nickname, isNull);
      expect(PaymentService.instance.cards, hasLength(1));
      await PaymentService.instance.remove(card.id);
      expect(PaymentService.instance.cards, isEmpty);
    });
  });

  group('노쇼 제한', () {
    test('30일 안 노쇼 2번은 경고, 3번이면 7일 제한', () {
      final now = DateTime.now();
      final two = [
        _noShow(const Duration(days: 1)),
        _noShow(const Duration(days: 5)),
      ];
      final p2 = NoShowPolicy.of(two, now);
      expect(p2.recentCount, 2);
      expect(p2.warning, isTrue);
      expect(p2.blocked, isFalse);

      final three = [...two, _noShow(const Duration(days: 10))];
      final p3 = NoShowPolicy.of(three, now);
      expect(p3.blocked, isTrue);
      // 가장 최근 노쇼(1일 전) + 7일 = 지금부터 약 6일 뒤까지
      expect(
        p3.blockedUntil!.difference(now).inHours,
        inInclusiveRange(142, 144),
      );
      expect(p3.message(now), contains('예약할 수 없어요'));
    });

    test('30일 지난 노쇼는 세지 않음 · 제한 기간이 지나면 풀림', () {
      final now = DateTime.now();
      final old = [
        _noShow(const Duration(days: 40)),
        _noShow(const Duration(days: 9)),
        _noShow(const Duration(days: 8)),
        _noShow(const Duration(days: 8, hours: 2)),
      ];
      final p = NoShowPolicy.of(old, now);
      expect(p.recentCount, 3);
      // 마지막 노쇼가 8일 전이라 7일 제한은 이미 끝남
      expect(p.blocked, isFalse);
    });

    test('노쇼 3번이면 예약이 막힘', () async {
      const user = 'u-blocked';
      final p = _newProduct();
      for (var i = 0; i < 3; i++) {
        final r = await ReservationService.instance.reserve(
          userId: user,
          product: p,
          quantity: 1,
        );
        // 픽업 마감 뒤로 시간을 돌려 노쇼 처리
        ReservationService.instance.checkDeadlines(
          r.pickupDeadline.add(const Duration(minutes: 1)),
        );
      }
      expect(ReservationService.instance.noShowPolicy(user).blocked, isTrue);
      expect(
        () => ReservationService.instance.reserve(
          userId: user,
          product: _newProduct(),
          quantity: 1,
        ),
        throwsA(isA<StockException>()),
      );
    });
  });

  group('후기', () {
    test('받아 간 예약에만 후기 · 고치기 · 평균 별점', () async {
      final r = await ReservationService.instance.reserve(
        userId: 'u-review',
        product: _newProduct(),
        quantity: 1,
      );
      expect(
        () => ReviewService.instance.write(
          reservation: r,
          nickname: '후기손님',
          rating: 5,
          content: '',
        ),
        throwsA(isA<ReviewException>()),
      );

      final done = await ReservationService.instance.markPickedUp(
        r.id,
        pickupCode: r.pickupCode,
      );
      final storeId = done.product.storeId;
      await ReviewService.instance.write(
        reservation: done,
        nickname: '후기손님',
        rating: 4,
        content: '  맛있어요  ',
      );
      var list = await ReviewService.instance.watchByStore(storeId).first;
      expect(list.single.content, '맛있어요');

      await ReviewService.instance.write(
        reservation: done,
        nickname: '후기손님',
        rating: 2,
        content: '식었어요',
        existing: list.single,
      );
      list = await ReviewService.instance.watchByStore(storeId).first;
      expect(list, hasLength(1));
      expect(ReviewSummary.of(list).averageText, '2.0');

      await ReviewService.instance.delete(done.id);
      list = await ReviewService.instance.watchByStore(storeId).first;
      expect(list, isEmpty);
    });

    test('별점 1~5 · 300자 확인', () {
      expect(ReviewService.validate(0, ''), isNotNull);
      expect(ReviewService.validate(6, ''), isNotNull);
      expect(ReviewService.validate(5, 'a' * 301), isNotNull);
      expect(ReviewService.validate(3, 'a' * 300), isNull);
    });

    test('평균 별점', () {
      Review rv(int rating) => Review(
        id: '$rating',
        userId: 'u',
        nickname: 'n',
        storeId: 's',
        productId: 'p',
        productName: '빵',
        rating: rating,
        content: '',
        createdAt: DateTime.now(),
      );
      final s = ReviewSummary.of([rv(5), rv(4), rv(4)]);
      expect(s.count, 3);
      expect(s.averageText, '4.3');
      expect(ReviewSummary.of(const []).isEmpty, isTrue);
    });
  });

  test('새 비밀번호 규칙: 6~64자, 지금 비밀번호와 달라야 함', () {
    expect(validateNewPassword('12345'), isNotNull);
    expect(validateNewPassword('a' * 65), isNotNull);
    expect(validateNewPassword('same12', current: 'same12'), isNotNull);
    expect(validateNewPassword('new123', current: 'old123'), isNull);
  });
}
