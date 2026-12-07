/// 등록한 결제 카드 (시연용)
///
/// 실제 카드 번호·유효기간·CVC는 받지 않고, 화면에 보여 줄 카드사와
/// 끝 4자리만 저장합니다. 실제 출시 때는 PG사(토스페이먼츠 등) 결제창에서
/// 카드를 등록하고, 앱에는 PG사가 주는 빌링키만 서버에 보관해야 합니다.
class PaymentCard {
  const PaymentCard({
    required this.id,
    required this.company,
    required this.last4,
    this.nickname,
  });

  /// 고를 수 있는 카드사
  static const companies = [
    '신한카드',
    'KB국민카드',
    '삼성카드',
    '현대카드',
    '롯데카드',
    '우리카드',
    '하나카드',
    'BC카드',
    'NH농협카드',
  ];

  final String id;
  final String company;

  /// 카드 번호 끝 4자리
  final String last4;

  /// 별칭 (예: 생활비 카드)
  final String? nickname;

  /// 예: "신한카드 ··1234"
  String get label => '$company ··$last4';

  /// 끝 4자리가 숫자 4개인지
  static String? validateLast4(String? v) {
    final t = v?.trim() ?? '';
    if (!RegExp(r'^\d{4}$').hasMatch(t)) return '카드 번호 끝 4자리를 숫자로 입력해 주세요';
    return null;
  }

  factory PaymentCard.fromMap(Map<String, dynamic> d) => PaymentCard(
    id: d['id'] as String? ?? '',
    company: d['company'] as String? ?? '',
    last4: d['last4'] as String? ?? '',
    nickname: d['nickname'] as String?,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'company': company,
    'last4': last4,
    if (nickname != null) 'nickname': nickname,
  };
}
