import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/auth/screens/auth_gate.dart';
import 'package:mp_agency/features/auth/screens/social_signup_screen.dart';
import 'package:mp_agency/features/auth/services/auth_service.dart';
import 'package:mp_agency/features/auth/widgets/role_selector.dart';

/// 간편 로그인 버튼 묶음: 「또는」 구분선 + Google · Apple
///
/// 이미 가입한 계정이면 바로 홈으로, 처음이면 추가 정보 화면으로 이어짐.
class SocialLoginButtons extends StatefulWidget {
  const SocialLoginButtons({super.key, required this.role});

  /// 지금 화면에서 고른 회원 유형 (처음 가입할 때 기본값, 로그인 때 확인)
  final UserRole role;

  @override
  State<SocialLoginButtons> createState() => _SocialLoginButtonsState();
}

class _SocialLoginButtonsState extends State<SocialLoginButtons> {
  SocialProvider? _busy;

  Future<void> _continue(SocialProvider provider) async {
    setState(() => _busy = provider);
    try {
      final result = await AuthService.instance.signInWithSocial(provider);
      if (result == null || !mounted) return; // 창을 닫음
      final profile = result.profile;
      if (profile != null) {
        // 이미 가입한 계정: 고른 유형과 다르면 안내 (이메일 로그인과 같은 규칙)
        if (profile.role != widget.role) {
          await AuthService.instance.signOut();
          if (mounted) {
            showSnack(
              context,
              '${profile.role.label} 계정이에요. 위에서 "${profile.role.label}"를 고르고 다시 눌러 주세요.',
            );
          }
          return;
        }
        goHome(context, profile);
        return;
      }
      // 처음 온 사람: 추가 정보 받고 가입 마무리
      final done = await Navigator.of(context).push<AppUser>(
        MaterialPageRoute(
          builder: (_) =>
              SocialSignupScreen(signIn: result, initialRole: widget.role),
        ),
      );
      if (done == null) {
        // 가입을 마치지 않고 돌아오면 로그인 상태도 풀어 둠
        await AuthService.instance.signOut();
      } else if (mounted) {
        showSnack(context, '가입 완료! 이제 같이 다먹어요 🍽️');
        goHome(context, done);
      }
    } catch (e) {
      if (mounted) showSnack(context, authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _busy != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Expanded(child: Divider(color: AppColors.border)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                '또는 간편하게',
                style: TextStyle(fontSize: 13, color: AppColors.subText),
              ),
            ),
            Expanded(child: Divider(color: AppColors.border)),
          ],
        ),
        const SizedBox(height: 12),
        _ProviderButton(
          label: 'Google로 계속하기',
          busy: _busy == SocialProvider.google,
          onPressed: disabled ? null : () => _continue(SocialProvider.google),
          background: Colors.white,
          foreground: AppColors.text,
          border: AppColors.border,
          icon: const _GoogleMark(),
        ),
        const SizedBox(height: 8),
        _ProviderButton(
          label: 'Apple로 계속하기',
          busy: _busy == SocialProvider.apple,
          onPressed: disabled ? null : () => _continue(SocialProvider.apple),
          background: Colors.black,
          foreground: Colors.white,
          icon: const Icon(Icons.apple, color: Colors.white, size: 22),
        ),
      ],
    );
  }
}

class _ProviderButton extends StatelessWidget {
  const _ProviderButton({
    required this.label,
    required this.busy,
    required this.onPressed,
    required this.background,
    required this.foreground,
    required this.icon,
    this.border,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  final Color background;
  final Color foreground;
  final Color? border;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: background.withValues(alpha: 0.6),
        minimumSize: const Size.fromHeight(50),
        side: BorderSide(color: border ?? background),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      child: busy
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: foreground,
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(width: 24, height: 24, child: Center(child: icon)),
                const SizedBox(width: 10),
                Text(label, style: TextStyle(color: foreground)),
              ],
            ),
    );
  }
}

/// Google 로고 대신 쓰는 간단한 "G" 표시 (4색 원 + G)
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size(20, 20), painter: _GooglePainter());
  }
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const deg = 3.14159265 / 180;
    // 빨강(위) · 노랑(왼쪽 아래) · 초록(아래) · 파랑(오른쪽) 고리
    canvas.drawArc(
      rect,
      -150 * deg,
      110 * deg,
      false,
      arc(const Color(0xFFEA4335)),
    );
    canvas.drawArc(
      rect,
      140 * deg,
      70 * deg,
      false,
      arc(const Color(0xFFFBBC05)),
    );
    canvas.drawArc(
      rect,
      40 * deg,
      100 * deg,
      false,
      arc(const Color(0xFF34A853)),
    );
    canvas.drawArc(
      rect,
      -40 * deg,
      80 * deg,
      false,
      arc(const Color(0xFF4285F4)),
    );
    // G의 가로획
    canvas.drawLine(
      Offset(size.width / 2, size.height / 2),
      Offset(size.width - stroke / 2, size.height / 2),
      arc(const Color(0xFF4285F4)),
    );
  }

  @override
  bool shouldRepaint(_GooglePainter oldDelegate) => false;
}
