// 주문·결제 화면: 결제수단 선택 → 동의 → 결제 진행 → 예약 완료
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/mypage/services/profile_service.dart';
import 'package:mp_agency/features/payment/screens/checkout_screen.dart';
import 'package:mp_agency/features/payment/services/payment_service.dart';
import 'package:mp_agency/features/product/models/product.dart';
import 'package:mp_agency/features/product/services/product_service.dart';
import 'package:mp_agency/features/reservation/models/reservation.dart';
import 'package:mp_agency/features/reservation/screens/reservation_complete_screen.dart';
import 'package:mp_agency/features/reservation/services/reservation_service.dart';
import 'package:mp_agency/features/store/services/store_service.dart';

import 'helpers/fonts.dart';

const _seller = AppUser(
  uid: 'checkout-seller',
  email: 's@example.com',
  nickname: '사장님',
  role: UserRole.seller,
  storeName: '결제 화면 테스트 가게',
);

var _seq = 0;

Product _newProduct() {
  final end = DateTime.now().add(const Duration(hours: 2));
  return ProductService.instance.add(
    store: StoreService.instance.storeOf(_seller),
    name: '결제 화면 빵 ${_seq++}',
    category: ProductCategory.bakery,
    originalPrice: 4000,
    discountPrice: 1500,
    stock: 5,
    saleEndAt: end,
    pickupEndAt: end,
  );
}

Future<void> _open(WidgetTester tester, String userId, Product p) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: CheckoutScreen(userId: userId, product: p, quantity: 2),
    ),
  );
  await tester.pump();
}

/// 결제 진행 단계를 끝까지 넘김
Future<void> _finish(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('카드 선택 → 동의 → 결제 → 예약 완료 (결제 완료 상태)', (tester) async {
    const uid = 'u-checkout-card';
    ProfileService.instance.current.value = const AppUser(
      uid: uid,
      email: '',
      nickname: '카드손님',
      role: UserRole.customer,
    );
    await PaymentService.instance.add(company: '현대카드', last4: '7777');
    await _open(tester, uid, _newProduct());

    // 등록 카드가 먼저 골라져 있음. 동의 전엔 결제 버튼이 꺼져 있음
    final pay = find.widgetWithText(FilledButton, '3,000원 결제하고 예약하기');
    expect(pay, findsOneWidget);
    expect(tester.widget<FilledButton>(pay).onPressed, isNull);
    expect(find.text('필수 동의에 체크해 주세요'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(tester.widget<FilledButton>(pay).onPressed, isNotNull);

    await tester.tap(pay);
    await tester.pump();
    expect(find.text('3,000원 결제 중'), findsOneWidget);
    expect(find.text('결제 승인 요청'), findsOneWidget);

    await _finish(tester);
    expect(find.byType(ReservationCompleteScreen), findsOneWidget);
    final r = ReservationService.instance.myReservations(uid).first;
    expect(r.paymentMethod, PaymentMethod.card);
    expect(r.paymentStatus, PaymentStatus.paid);
    expect(r.cardLabel, '현대카드 ··7777');
  });

  testWidgets('매장에서 결제 선택 → 예약 완료 (결제 전 상태)', (tester) async {
    const uid = 'u-checkout-onsite';
    ProfileService.instance.current.value = const AppUser(
      uid: uid,
      email: '',
      nickname: '현장손님',
      role: UserRole.customer,
    );
    await _open(tester, uid, _newProduct());

    // 카드가 없으면 아무것도 안 골라져 있음
    expect(find.text('결제수단을 골라 주세요'), findsOneWidget);
    await tester.tap(find.text('매장에서 결제'));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();

    await tester.tap(find.text('예약하기 (매장에서 3,000원 결제)'));
    await _finish(tester);
    expect(find.byType(ReservationCompleteScreen), findsOneWidget);
    final r = ReservationService.instance.myReservations(uid).first;
    expect(r.paymentMethod, PaymentMethod.onSite);
    expect(r.paymentStatus, PaymentStatus.unpaid);
  });
}
