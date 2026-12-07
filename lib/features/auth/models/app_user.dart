import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:mp_agency/features/payment/models/payment_card.dart';

/// 사용자 역할: 음식을 사는 구매자 / 음식을 파는 사업자
enum UserRole {
  customer('CUSTOMER', '구매자'),
  seller('SELLER', '사업자');

  const UserRole(this.code, this.label);

  /// Firestore에 저장되는 값
  final String code;

  /// 화면에 보여줄 이름
  final String label;

  static UserRole fromCode(String? code) => UserRole.values.firstWhere(
    (r) => r.code == code,
    orElse: () => UserRole.customer,
  );
}

/// Firestore `users/{uid}` 문서
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.nickname,
    required this.role,
    this.storeName,
    this.status = 'ACTIVE',
    this.paymentCards = const [],
  });

  final String uid;
  final String email;
  final String nickname;
  final UserRole role;

  /// 사업자만 사용 (매장명)
  final String? storeName;

  /// 계정 상태 (users.status): ACTIVE · WITHDRAWN
  final String status;

  /// 등록한 결제 카드 (users.paymentCards, 시연용)
  final List<PaymentCard> paymentCards;

  bool get isWithdrawn => status == 'WITHDRAWN';

  /// 로그인 없이 둘러보는 손님 (음식·매장 보기만 가능, 예약·찜은 로그인 필요)
  static const guestUid = 'guest';
  static const guest = AppUser(
    uid: guestUid,
    email: '',
    nickname: '손님',
    role: UserRole.customer,
  );

  bool get isGuest => uid == guestUid;

  static bool isGuestId(String userId) => userId == guestUid;

  AppUser copyWith({
    String? nickname,
    String? status,
    List<PaymentCard>? paymentCards,
  }) => AppUser(
    uid: uid,
    email: email,
    nickname: nickname ?? this.nickname,
    role: role,
    storeName: storeName,
    status: status ?? this.status,
    paymentCards: paymentCards ?? this.paymentCards,
  );

  bool get isSeller => role == UserRole.seller;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    return AppUser(
      uid: doc.id,
      email: data['email'] as String? ?? '',
      nickname: data['nickname'] as String? ?? '',
      role: UserRole.fromCode(data['role'] as String?),
      storeName: data['storeName'] as String?,
      status: data['status'] as String? ?? 'ACTIVE',
      paymentCards: [
        for (final c in data['paymentCards'] as List? ?? const [])
          if (c is Map) PaymentCard.fromMap(Map<String, dynamic>.from(c)),
      ],
    );
  }

  Map<String, dynamic> toMap() => {
    'email': email,
    'nickname': nickname,
    'role': role.code,
    'status': status,
    if (storeName != null) 'storeName': storeName,
  };
}
