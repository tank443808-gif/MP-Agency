/// 사업자등록번호 (000-00-00000) 확인
///
/// 국세청 검증 규칙(마지막 자리 검증 숫자)으로 잘못 입력한 번호를 걸러 냅니다.
/// 실제로 영업 중인 사업자인지(휴·폐업 여부)는 국세청 API 연결이 필요해 아직 확인하지 않습니다.
class BusinessNumber {
  BusinessNumber._();

  /// 숫자만 남김
  static String digits(String input) => input.replaceAll(RegExp(r'\D'), '');

  /// 000-00-00000 모양으로
  static String format(String input) {
    final d = digits(input);
    if (d.length <= 3) return d;
    if (d.length <= 5) return '${d.substring(0, 3)}-${d.substring(3)}';
    final end = d.length > 10 ? 10 : d.length;
    return '${d.substring(0, 3)}-${d.substring(3, 5)}-${d.substring(5, end)}';
  }

  /// 형식과 검증 숫자가 맞는지
  static bool isValid(String input) {
    final d = digits(input);
    if (d.length != 10) return false;
    const weights = [1, 3, 7, 1, 3, 7, 1, 3, 5];
    final n = [for (final c in d.split('')) int.parse(c)];
    var sum = 0;
    for (var i = 0; i < 9; i++) {
      sum += n[i] * weights[i];
    }
    sum += (n[8] * 5) ~/ 10;
    return (10 - sum % 10) % 10 == n[9];
  }

  /// 입력 칸 검사 문구 (괜찮으면 null)
  static String? validate(String? v) {
    final d = digits(v ?? '');
    if (d.isEmpty) return '사업자등록번호를 입력해 주세요';
    if (d.length != 10) return '사업자등록번호 10자리를 입력해 주세요';
    if (!isValid(d)) return '올바른 사업자등록번호가 아니에요. 다시 확인해 주세요';
    return null;
  }
}
