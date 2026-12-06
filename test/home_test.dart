// 홈·상품 상세 화면 동작 테스트
// 실행: flutter test test/home_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/home/screens/buyer_home_screen.dart';
import 'package:mp_agency/features/product/screens/product_detail_screen.dart';
import 'package:mp_agency/features/product/services/product_service.dart';
import 'package:mp_agency/features/recommendation/widgets/recommendation_section.dart';
import 'package:mp_agency/features/store/screens/store_screen.dart';

import 'helpers/fonts.dart';

const _buyer = AppUser(
  uid: 'home-buyer',
  email: 'h@example.com',
  nickname: '손님',
  role: UserRole.customer,
);

void main() {
  setUpAll(loadAppFonts);

  testWidgets('배너 「마감 임박 음식 보기」를 누르면 AI 추천 영역으로 스크롤', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(body: BuyerHomeScreen(user: _buyer)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final section = find.byType(RecommendationSection);
    expect(section, findsOneWidget);
    final before = tester.getTopLeft(section).dy;
    // 처음엔 AI 추천이 화면 아래쪽에 있음
    expect(before, greaterThan(400));

    await tester.tap(find.text('마감 임박 음식 보기 →'));
    await tester.pump(); // 필터 정리 후 다시 그림
    // 스크롤 애니메이션(0.45초)이 끝날 때까지 여러 프레임 진행
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final after = tester.getTopLeft(section).dy;
    // 화면 맨 위 근처로 올라옴
    expect(after, lessThan(60));
    expect(after, lessThan(before));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('상품 상세에서 픽업 매장 이름을 누르면 매장 상세로 이동', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 1600);
    addTearDown(tester.view.reset);

    final product = ProductService.instance.onSale().first;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: ProductDetailScreen(product: product, userId: _buyer.uid),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(StoreScreen), findsNothing);

    // 픽업 카드의 매장 이름 (거리 정보가 없으면 이름만 표시)
    await tester.tap(find.text(product.storeName).first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(StoreScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('로그인 전 손님이 예약하기를 누르면 로그인 안내가 뜸', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 1600);
    addTearDown(tester.view.reset);

    final product = ProductService.instance.onSale().first;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: ProductDetailScreen(product: product, userId: AppUser.guestUid),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('다먹음 예약하기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('예약하려면 로그인이 필요해요'), findsOneWidget);
    expect(find.text('회원가입'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
