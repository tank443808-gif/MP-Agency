/// 한국어 조사 붙이기 (받침에 따라 을/를, 이/가, 은/는, 와/과)
///
/// "이름을(를)"처럼 어색한 표기를 없애려고 씀.
bool hasFinalConsonant(String word) {
  if (word.isEmpty) return false;
  final c = word.codeUnitAt(word.length - 1);
  if (c >= 0xAC00 && c <= 0xD7A3) return (c - 0xAC00) % 28 != 0;
  // 숫자·영문 끝: 읽는 소리 기준으로 받침 있는 것
  return '013678LMNRlmnr'.contains(String.fromCharCode(c));
}

String withObject(String word) => '$word${hasFinalConsonant(word) ? '을' : '를'}';
String withSubject(String word) =>
    '$word${hasFinalConsonant(word) ? '이' : '가'}';
String withTopic(String word) => '$word${hasFinalConsonant(word) ? '은' : '는'}';
String withAnd(String word) => '$word${hasFinalConsonant(word) ? '과' : '와'}';
