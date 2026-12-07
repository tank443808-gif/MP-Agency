import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/auth/screens/login_screen.dart';
import 'package:mp_agency/features/auth/services/auth_service.dart';
import 'package:mp_agency/features/mypage/screens/change_password_screen.dart';
import 'package:mp_agency/features/mypage/services/profile_service.dart';
import 'package:mp_agency/features/notification/screens/notification_settings_screen.dart';
import 'package:mp_agency/features/notification/services/notification_service.dart';

/// 프로필·설정 (기능명세 MY-001 사용자 정보 및 설정 관리)
/// 닉네임 수정 · 비밀번호 변경 · 알림 설정으로 이동 · 회원 탈퇴
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  /// 로그인 방법: 이메일 계정이면 비밀번호를 바꿀 수 있고,
  /// 구글·애플 간편 로그인이면 비밀번호가 없음.
  /// (Firebase가 없는 미리보기·테스트에서는 이메일 계정으로 봄)
  static ({bool usesPassword, String? social}) _signInKind() {
    try {
      final a = AuthService.instance;
      final social = a.socialProviderName;
      return (usesPassword: social == null || a.usesPassword, social: social);
    } catch (_) {
      return (usesPassword: true, social: null);
    }
  }

  Future<void> _editNickname(BuildContext context, AppUser user) async {
    final controller = TextEditingController(text: user.nickname);
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: Text('닉네임 바꾸기', style: AppFonts.display(size: 20)),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            maxLength: 12,
            validator: ProfileService.validateNickname,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(context, controller.text.trim());
              }
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.orange),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result == user.nickname) return;
    try {
      await ProfileService.instance.updateNickname(result);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$result님, 닉네임을 바꿨어요.')));
      }
    } on ProfileException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _withdraw(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: Text('정말 탈퇴할까요?', style: AppFonts.display(size: 20)),
        content: const Text(
          '탈퇴하면 이 계정으로 다시 로그인할 수 없어요.\n'
          '지금까지의 다먹음 기록도 더는 볼 수 없어요.',
          style: TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('더 써볼게요'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.urgent),
            child: const Text('탈퇴하기'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ProfileService.instance.withdraw();
      if (!context.mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    } on ProfileException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppUser?>(
      valueListenable: ProfileService.instance.current,
      builder: (context, user, _) {
        if (user == null) {
          return const Scaffold(body: Center(child: Text('로그인 정보가 없어요.')));
        }
        final groups = NotificationSettingsScreen.groupsFor(user);

        return Scaffold(
          appBar: AppBar(title: const Text('프로필·설정')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              const _Section('내 정보'),
              _Tile(
                label: '닉네임',
                value: user.nickname,
                action: '수정',
                onTap: () => _editNickname(context, user),
              ),
              _Tile(label: '이메일', value: user.email),
              if (_signInKind() case final kind)
                kind.usesPassword
                    ? _Tile(
                        label: '비밀번호',
                        value: '••••••••',
                        action: '변경',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ChangePasswordScreen(email: user.email),
                          ),
                        ),
                      )
                    : _Tile(
                        label: '로그인 방법',
                        value: '${kind.social} 간편 로그인 (비밀번호 없음)',
                      ),
              _Tile(
                label: '회원 유형',
                value: user.isSeller
                    ? '${user.role.label} · ${user.storeName ?? ''}'
                    : user.role.label,
              ),
              const SizedBox(height: 18),
              const _Section('알림'),
              StreamBuilder<Object?>(
                // 설정이 바뀌면 요약 다시 그리기
                stream: NotificationService.instance.watch(user.uid),
                builder: (context, _) {
                  final on = groups
                      .where(
                        (g) => NotificationService.instance.isOn(user.uid, g),
                      )
                      .length;
                  return _Tile(
                    label: '알림 설정',
                    value: on == groups.length
                        ? '모든 알림 받는 중'
                        : on == 0
                        ? '모든 알림 꺼짐'
                        : '${groups.length}개 중 $on개 받는 중',
                    action: '설정',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const NotificationSettingsScreen(),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              Center(
                child: TextButton(
                  onPressed: () => _withdraw(context),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.subText,
                  ),
                  child: const Text('회원 탈퇴'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title, style: AppFonts.display(size: 18)),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.value,
    this.action,
    this.onTap,
  });

  final String label;
  final String value;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: ListTile(
        onTap: onTap,
        title: Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.subText),
        ),
        subtitle: Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            color: AppColors.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        trailing: action == null
            ? null
            : Text(
                action!,
                style: const TextStyle(
                  color: AppColors.orange,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}
