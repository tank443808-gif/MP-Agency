import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/mypage/services/profile_service.dart';
import 'package:mp_agency/features/notification/models/app_notification.dart';
import 'package:mp_agency/features/notification/screens/notification_screen.dart';
import 'package:mp_agency/features/notification/services/notification_service.dart';

/// 알림 설정 (기능명세 MY-001 알림 설정, NOTI-001)
///
/// 알림 종류별로 켜고 끔. 끈 종류의 알림은 오지 않고 알림 목록에서도 숨김.
/// 설정은 users.mutedNotificationGroups에 저장돼 다른 기기에서도 같음.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  /// 회원 유형별로 받을 수 있는 알림 종류
  static List<NotificationGroup> groupsFor(AppUser user) => user.isSeller
      ? const [NotificationGroup.store]
      : const [NotificationGroup.reservation, NotificationGroup.recommendation];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('알림 설정')),
      body: ValueListenableBuilder<AppUser?>(
        valueListenable: ProfileService.instance.current,
        builder: (context, user, _) {
          if (user == null) {
            return const Center(child: Text('로그인 정보가 없어요.'));
          }
          final service = NotificationService.instance;
          final groups = groupsFor(user);
          return StreamBuilder<Object?>(
            // 설정이 바뀌면 다시 그리기
            stream: service.watch(user.uid),
            builder: (context, _) {
              final allOn = groups.every((g) => service.isOn(user.uid, g));
              final allOff = groups.every((g) => !service.isOn(user.uid, g));
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  Text('받고 싶은 알림만 골라요', style: AppFonts.display(size: 22)),
                  const SizedBox(height: 4),
                  const Text(
                    '끈 알림은 오지 않고 알림 목록에서도 보이지 않아요.',
                    style: TextStyle(fontSize: 13, color: AppColors.subText),
                  ),
                  const SizedBox(height: 16),
                  _SwitchCard(
                    highlight: true,
                    icon: allOn
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_off_outlined,
                    title: '전체 알림',
                    subtitle: allOn
                        ? '모든 알림을 받고 있어요'
                        : allOff
                        ? '모든 알림이 꺼져 있어요'
                        : '일부 알림만 받고 있어요',
                    value: allOn,
                    onChanged: (v) {
                      for (final g in groups) {
                        service.setOn(user.uid, g, v);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  for (final g in groups)
                    _SwitchCard(
                      icon: switch (g) {
                        NotificationGroup.reservation =>
                          Icons.receipt_long_outlined,
                        NotificationGroup.recommendation =>
                          Icons.auto_awesome_outlined,
                        NotificationGroup.store => Icons.storefront_outlined,
                      },
                      title: g.label,
                      subtitle: g.description,
                      value: service.isOn(user.uid, g),
                      onChanged: (v) => service.setOn(user.uid, g, v),
                    ),
                  const SizedBox(height: 10),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => NotificationScreen(userId: user.uid),
                        ),
                      ),
                      icon: const Icon(Icons.inbox_outlined, size: 18),
                      label: const Text('받은 알림 보기'),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _SwitchCard extends StatelessWidget {
  const _SwitchCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// 전체 알림처럼 강조할 카드
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: highlight ? AppColors.peach : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlight
              ? AppColors.orange.withValues(alpha: 0.4)
              : AppColors.border,
        ),
      ),
      child: SwitchListTile(
        value: value,
        onChanged: onChanged,
        activeThumbColor: AppColors.orange,
        secondary: Icon(
          icon,
          color: value ? AppColors.orange : AppColors.subText,
        ),
        title: Text(
          title,
          style: highlight
              ? AppFonts.display(size: 17)
              : const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      ),
    );
  }
}
