import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/core/widgets/app_logo.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/auth/screens/login_screen.dart';
import 'package:mp_agency/features/auth/screens/signup_screen.dart';

/// 둘러보기 중인 손님이 로그인이 필요한 일(예약·찜 등)을 하려 할 때 확인.
/// 로그인한 사용자면 true, 손님이면 로그인 안내를 띄우고 false.
bool requireLogin(BuildContext context, String userId, String action) {
  if (!AppUser.isGuestId(userId)) return true;
  showLoginPrompt(context, action);
  return false;
}

/// "○○하려면 로그인해 주세요" 안내 (로그인 / 회원가입)
Future<void> showLoginPrompt(BuildContext context, String action) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.cream,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LogoMark(size: 56),
            const SizedBox(height: 12),
            Text(
              '$action 로그인이 필요해요',
              textAlign: TextAlign.center,
              style: AppFonts.display(size: 20),
            ),
            const SizedBox(height: 6),
            const Text(
              '가입은 1분이면 끝나요. 마감 전에 구해 주세요!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: AppColors.subText),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () {
                Navigator.pop(sheet);
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const LoginScreen()));
              },
              child: const Text('로그인'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                Navigator.pop(sheet);
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const SignupScreen()));
              },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('회원가입'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// 로그인이 필요한 탭(예약 내역·나의 다먹음)을 손님이 열었을 때 보여 줄 화면
class GuestLoginPanel extends StatelessWidget {
  const GuestLoginPanel({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.lock_outline_rounded,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                  color: AppColors.peach,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 40, color: AppColors.orange),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppFonts.display(size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: AppColors.subText),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const LoginScreen())),
                child: const Text('로그인'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const SignupScreen())),
                child: const Text('처음이에요 · 회원가입'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
