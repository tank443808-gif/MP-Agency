import 'package:flutter/material.dart';

import 'package:mp_agency/features/auth/widgets/login_prompt.dart';
import 'package:mp_agency/core/utils/app_clock.dart';
import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/home/screens/buyer_home_screen.dart';
import 'package:mp_agency/features/mypage/screens/my_page_screen.dart';
import 'package:mp_agency/features/mypage/services/profile_service.dart';
import 'package:mp_agency/features/nearby/screens/nearby_screen.dart';
import 'package:mp_agency/features/reservation/screens/reservation_list_screen.dart';
import 'package:mp_agency/features/reservation/services/reservation_service.dart';
import 'package:mp_agency/features/sync/widgets/sync_gate.dart';

/// 구매자 하단 탭 번호
class BuyerTab {
  static const home = 0;
  static const nearby = 1;
  static const reservations = 2;
  static const my = 3;

  /// 다른 화면에서 탭을 바꿀 때 사용 (예: 예약 완료 → 예약 내역)
  static final current = ValueNotifier<int>(home);
}

/// 구매자 하단 탭: 홈 · 내 주변 · 예약 내역 · 나의 다먹음
class BuyerMainScreen extends StatefulWidget {
  const BuyerMainScreen({super.key, required this.user});

  final AppUser user;

  @override
  State<BuyerMainScreen> createState() => _BuyerMainScreenState();
}

class _BuyerMainScreenState extends State<BuyerMainScreen> {
  int _index = BuyerTab.home;

  /// 공용 시계가 울릴 때마다(30초) 픽업 마감 확인 (노쇼 처리·알림)
  void _checkDeadlines() => ReservationService.instance.checkDeadlines();

  @override
  void initState() {
    super.initState();
    ProfileService.instance.start(widget.user);
    ReservationService.instance.checkDeadlines();
    AppClock.instance.addListener(_checkDeadlines);
    BuyerTab.current.value = BuyerTab.home;
    BuyerTab.current.addListener(_onTabRequested);
  }

  @override
  void dispose() {
    AppClock.instance.removeListener(_checkDeadlines);
    BuyerTab.current.removeListener(_onTabRequested);
    super.dispose();
  }

  void _onTabRequested() => setState(() => _index = BuyerTab.current.value);

  void _select(int i) {
    BuyerTab.current.value = i; // 리스너가 _index를 바꿈
  }

  @override
  Widget build(BuildContext context) {
    // 첫 데이터(Firestore)를 받은 뒤에 탭 화면을 그림
    return SyncGate(user: widget.user, builder: _buildTabs);
  }

  Widget _buildTabs(BuildContext context) {
    final guest = widget.user.isGuest;
    final pages = [
      BuyerHomeScreen(user: widget.user),
      NearbyScreen(userId: widget.user.uid),
      // 손님(로그인 전)은 내 기록이 없으니 로그인 안내
      if (guest)
        const GuestLoginPanel(
          icon: Icons.receipt_long_outlined,
          title: '예약 내역은 로그인 후 볼 수 있어요',
          message: '로그인하면 예약한 음식과 픽업 번호를 여기서 확인해요.',
        )
      else
        ReservationListScreen(
          userId: widget.user.uid,
          onBrowseFood: () => _select(BuyerTab.home),
        ),
      if (guest)
        const GuestLoginPanel(
          icon: Icons.eco_outlined,
          title: '나의 다먹음을 시작해 보세요',
          message: '로그인하면 내가 구한 음식, 아낀 금액, 다먹음 지수를 모아 볼 수 있어요.',
        )
      else
        MyPageScreen(user: widget.user),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        backgroundColor: Colors.white,
        indicatorColor: AppColors.peach,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => AppFonts.display(
            size: 12,
            color: states.contains(WidgetState.selected)
                ? AppColors.orange
                : AppColors.subText,
          ),
        ),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: AppColors.orange),
            label: '홈',
          ),
          NavigationDestination(
            icon: Icon(Icons.place_outlined),
            selectedIcon: Icon(Icons.place, color: AppColors.orange),
            label: '내 주변',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long, color: AppColors.orange),
            label: '예약 내역',
          ),
          NavigationDestination(
            icon: Icon(Icons.sentiment_satisfied_outlined),
            selectedIcon: Icon(
              Icons.sentiment_satisfied_alt,
              color: AppColors.orange,
            ),
            label: '나의 다먹음',
          ),
        ],
      ),
    );
  }
}
