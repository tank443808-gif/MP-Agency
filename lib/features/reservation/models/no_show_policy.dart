import 'package:mp_agency/core/utils/formatters.dart';
import 'package:mp_agency/features/reservation/models/reservation.dart';

/// 노쇼 제한
///
/// 최근 30일 동안 픽업 시간을 놓친(노쇼) 예약이
/// - 2번이면 예약할 때 경고
/// - 3번이 되면 마지막 노쇼부터 7일 동안 새 예약 불가
///
/// 따로 저장하지 않고 내 예약 기록으로 계산합니다.
/// (서버 프로그램(Cloud Functions)이 생기면 서버에서도 막는 것이 안전)
class NoShowPolicy {
  const NoShowPolicy._({required this.recentCount, this.blockedUntil});

  static const window = Duration(days: 30);
  static const warnAt = 2;
  static const limit = 3;
  static const blockFor = Duration(days: 7);

  factory NoShowPolicy.of(List<Reservation> mine, DateTime now) {
    final times =
        [
            for (final r in mine)
              if (r.displayStatus(now) == ReservationStatus.expired)
                r.expiredAt ?? r.pickupDeadline,
          ].where((t) => now.difference(t) <= window).toList()
          ..sort((a, b) => b.compareTo(a));

    DateTime? until;
    if (times.length >= limit) {
      final end = times.first.add(blockFor);
      if (end.isAfter(now)) until = end;
    }
    return NoShowPolicy._(recentCount: times.length, blockedUntil: until);
  }

  /// 최근 30일 노쇼 횟수
  final int recentCount;

  /// 이 시각까지 예약 불가 (제한이 없으면 null)
  final DateTime? blockedUntil;

  bool get blocked => blockedUntil != null;

  /// 한 번 더 놓치면 제한되는 상태
  bool get warning => !blocked && recentCount >= warnAt;

  /// 예약 화면·마이페이지 안내 문구 (안내할 게 없으면 null)
  String? message(DateTime now) {
    if (blocked) {
      return '최근 30일 동안 픽업을 $recentCount번 놓쳐서 '
          '${formatClock(blockedUntil!, now: now)}까지 예약할 수 없어요.';
    }
    if (warning) {
      return '최근 30일 동안 픽업을 $recentCount번 놓쳤어요. '
          '$limit번이 되면 7일 동안 예약할 수 없어요.';
    }
    if (recentCount > 0) {
      return '최근 30일 노쇼 $recentCount번 · $limit번이 되면 7일 동안 예약할 수 없어요.';
    }
    return null;
  }
}
